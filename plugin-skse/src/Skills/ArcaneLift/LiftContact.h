#pragma once

// Ray, floor, orb sweep and the area hit of Arcane Lift (D1236).
#include "Skills/ArcaneLift/LiftTiming.h"

namespace AoT::ArcaneLift::LiftContact
{
	using Player = RE::PlayerCharacter;
	using Point = RE::NiPoint3;
	struct Hit
	{
		Point point;
		RE::FormID actor;
		float normalZ;
	};

	// The approved list (D1236): a radius of 168, once per target. D1951: the
	// damage rose from 90 to 160, the highest of the guild's spells.
	// D1970: the radius rose from 168 to 240, so a burst at an enemy's feet
	// reaches the ones beside it.
	inline constexpr float areaRadius = 240.f;
	inline constexpr float areaHeight = 88.f;
	inline constexpr float baseDamage = 160.f;

	// What one burst did, for the use line of the skill (D1946).
	struct Result
	{
		RE::FormID first{};
		std::uint32_t hits{};
		float damage{};
	};

	// Who the orb and the burst can touch: the same rule as Faultline Slam,
	// kept here as this skill's own copy (D1236).
	inline bool Eligible(Player* player, RE::Actor* actor)
	{
		if (!actor || actor == player || !actor->Is3DLoaded() || actor->IsDeleted() ||
			actor->IsDisabled() || actor->IsDead() || actor->IsGhost() || actor->IsPlayerTeammate()) {
			return false;
		}
		if (actor->GetParentCell() != player->GetParentCell() &&
			(!player->GetWorldspace() || actor->GetWorldspace() != player->GetWorldspace())) {
			return false;
		}
		const auto* base = actor->GetActorBase();
		return base && !base->IsInvulnerable();
	}

	inline std::optional<Hit> Ray(Player* player, const Point& from, const Point& to)
	{
		auto* cell = player->GetParentCell();
		auto* world = cell ? cell->GetbhkWorld() : nullptr;
		auto* physics = world ? world->GetWorld1() : nullptr;
		auto* controller = player->GetCharController();
		if (!physics || !controller) {
			return std::nullopt;
		}
		RE::CFilter filter{};
		controller->GetCollisionFilterInfo(filter);
		filter.SetCollisionLayer(RE::COL_LAYER::kProjectile);
		filter.SetNoCollision(false);
		const auto convert = RE::bhkWorld::GetWorldScale();
		RE::hkpWorldRayCastInput input{};
		input.from.quad = _mm_setr_ps(from.x * convert, from.y * convert, from.z * convert, 0.f);
		input.to.quad = _mm_setr_ps(to.x * convert, to.y * convert, to.z * convert, 0.f);
		input.filterInfo = filter;
		input.enableShapeCollectionFilter = true;
		RE::hkpWorldRayCastOutput result{};
		result.Reset();
		world->worldLock.LockForRead();
		physics->CastRay(input, result);
		auto* ref = result.HasHit() && result.rootCollidable ?
		                RE::TESHavokUtilities::FindCollidableRef(*result.rootCollidable) :
		                nullptr;
		const bool hit = result.HasHit() && ref != player;
		const auto* actor = ref ? ref->As<RE::Actor>() : nullptr;
		const RE::FormID id = actor ? actor->GetFormID() : 0;
		world->worldLock.UnlockForRead();
		if (!hit) {
			return std::nullopt;
		}
		alignas(16) float normal[4];
		_mm_store_ps(normal, result.normal.quad);
		return Hit{ from + (to - from) * result.hitFraction, id, normal[2] };
	}

	inline std::optional<Point> Floor(Player* player, const Point& around, float scale)
	{
		constexpr std::array<Point, 5> offsets{ { { 0, 0, 0 }, { 29, 0, 0 }, { -29, 0, 0 }, { 0, -31, 0 }, { 0, 31, 0 } } };
		for (const auto& offset : offsets) {
			const auto base = around + offset * scale;
			const auto ray = Ray(player, base + Point{ 0, 0, 42.f * scale }, base - Point{ 0, 0, 620.f * scale });
			if (ray && !ray->actor && ray->normalZ >= .60f) {
				return Point{ around.x, around.y, ray->point.z };
			}
		}
		return std::nullopt;
	}

	struct Touch
	{
		Point center, surface;
		RE::FormID actor{};
	};

	inline std::optional<Touch> Sweep(Player* player, const Point& from, const Point& to, float scale)
	{
		const auto path = to - from;
		const auto distance = path.Length();
		if (distance < .001f) {
			return std::nullopt;
		}
		const auto direction = path * (1.f / distance);
		const float radius = LiftTiming::orbRadius * .86f * scale;
		std::optional<Touch> touch;
		float closest = distance;
		const auto front = direction * radius;
		if (const auto ray = Ray(player, from + front, to + front)) {
			closest = (ray->point - (from + front)).Length();
			touch = Touch{ from + direction * closest, ray->point, ray->actor };
		}
		auto* actors = RE::ProcessLists::GetSingleton();
		if (!actors) {
			return touch;
		}
		static const RE::BSFixedString head("NPC Head [Head]");
		actors->ForEachHighActor([&](RE::Actor* actor) {
			if (!Eligible(player, actor)) {
				return RE::BSContainer::ForEachResult::kContinue;
			}
			auto* root = actor->Get3D(false);
			auto* bone = actor->IsInRagdollState() ? nullptr : root->GetObjectByName(head);
			const auto center = bone ? bone->world.translate : root->worldBound.center;
			const auto delta = center - from;
			const auto along = delta.Dot(direction);
			const auto normal = delta - direction * along;
			// Test in the orb's ellipsoid space so a high arc can graze its target.
			const float vertical = LiftTiming::orbRadius * scale;
			const float margin = std::clamp(root->worldBound.radius * .18f, 8.f, 25.f);
			const auto scaled = [radius, vertical, margin](const Point& v) {
				return Point{ v.x / (radius + margin), v.y / (radius + margin), v.z / (vertical + margin) };
			};
			if (along < -vertical - margin || along > closest + vertical + margin || scaled(normal).SqrLength() > 1.75f) {
				return RE::BSContainer::ForEachResult::kContinue;
			}
			const Point step = scaled(direction), rel = scaled(delta);
			const float a = step.SqrLength(), half = step.Dot(rel), c = rel.SqrLength() - 1.f;
			const auto discriminant = half * half - a * c;
			if (discriminant >= 0.f) {
				const auto rootTerm = std::sqrt(discriminant);
				const auto entry = std::max(0.f, (half - rootTerm) / a);
				bool extra{};
				if ((half + rootTerm) >= 0.f && entry <= closest && player->HasLineOfSight(actor, extra)) {
					closest = entry;
					touch = Touch{ from + direction * entry, center, actor->GetFormID() };
				}
			}
			return RE::BSContainer::ForEachResult::kContinue;
		});
		return touch;
	}

	// One call per burst. Magic damage: the target's Resist Magic applies,
	// clamped to [0, 85] like the other guild skills (D1236), and the game difficulty applies (DoDamage with
	// a_dontAdjustDifficulty = false), as in the approved build (D1236).
	inline Result Damage(Player* player, const Point& point, float scale, float damage)
	{
		auto* actors = RE::ProcessLists::GetSingleton();
		if (!actors) {
			SKSE::log::info("ArcaneLift | blast: no process lists");
			return {};
		}
		const auto radius = areaRadius * scale;
		std::vector<RE::ActorHandle> targets;
		unsigned eligible = 0;
		Result result;
		actors->ForEachHighActor([&](RE::Actor* actor) {
			if (!Eligible(player, actor)) {
				return RE::BSContainer::ForEachResult::kContinue;
			}
			++eligible;
			const auto location = actor->IsInRagdollState() ? actor->Get3D(false)->worldBound.center : actor->GetPosition();
			const auto delta = location - point;
			bool extra{};
			const auto handle = actor->GetHandle();
			if (std::abs(delta.z) <= areaHeight * scale && delta.x * delta.x + delta.y * delta.y <= radius * radius &&
				player->HasLineOfSight(actor, extra) && std::ranges::find(targets, handle) == targets.end()) {
				targets.push_back(handle);
			}
			return RE::BSContainer::ForEachResult::kContinue;
		});
		unsigned hits = 0;
		for (const auto& handle : targets) {
			const auto actor = handle.get();
			if (!Eligible(player, actor.get())) {
				continue;
			}
			auto* values = actor->AsActorValueOwner();
			const auto before = values->GetActorValue(RE::ActorValue::kHealth);
			const auto resistance = std::clamp(values->GetActorValue(RE::ActorValue::kResistMagic), 0.f, 85.f);
			const auto amount = damage * (1.f - resistance / 100.f);
			if (before > 0.f && amount > 0.f) {
				actor->DoDamage(amount, player, false);
			}
			const auto after = values->GetActorValue(RE::ActorValue::kHealth);
			if (after < before) {
				++hits;
				result.damage += before - after;
				if (!result.first) {
					result.first = actor->GetFormID();
				}
			}
			const bool canReact = after < before && after > 0.f && !actor->IsDead() &&
			                      !actor->IsInRagdollState() && !actor->AsActorState()->IsBleedingOut();
			const bool combat = canReact && (!actor->IsInCombat() || !actor->IsHostileToActor(player)) &&
			                    actor->StartCombat(player);
			SKSE::log::info("ArcaneLift | blast target={:08X} resist={:.0f} amount={:.1f} HP={:.1f}->{:.1f} combat={}",
				actor->GetFormID(), resistance, amount, before, after, combat);
		}
		// Written on every burst, so a round with no target says so (the
		// approved build logged only per target).
		SKSE::log::info("ArcaneLift | blast summary eligible-high-actors={} in-area={} hits={} radius={:.1f}",
			eligible, targets.size(), hits, radius);
		result.hits = hits;
		return result;
	}
}
