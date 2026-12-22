#include "Skills/ElementalConvergence/ElementalConvergence.h"

#include "Skills/Backstab/ControlLease.h"
#include "Skills/ElementalConvergence/ConvergenceEffects.h"
#include "Skills/ElementalConvergence/ConvergenceHands.h"
#include "Skills/Pose/FullPose14.h"
#include "Skills/Pose/Pose14.h"
#include "Skills/Pose/Resource.h"
#include "Skills/Skills.h"

#include "TrueDirectionalMovement/TrueDirectionalMovementAPI.h"

#include <condition_variable>
#include <cstring>
#include <memory>

namespace AoT::ElementalConvergence
{
	namespace
	{
		using Clock = std::chrono::steady_clock;
		using Player = RE::PlayerCharacter;
		using Point = RE::NiPoint3;
		using Controls = RE::UserEvents::USER_EVENT_FLAG;
		namespace FullPose14 = Pose::FullPose14;
		namespace Pose14 = Pose::Pose14;

		constexpr auto skill = Skills::Id::ElementalConvergence;
		// The pose bank: 100 * skill id + bank (D1214).
		constexpr int bankResource = 801;

		// The approved list (D1233): 25 fire, 25 frost and 25 shock to every
		// target within reach of the burst. Each element is reduced by the
		// target's resistance to it, read from 0 to the engine cap of 85.
		// D1955: the reach rose from 92 to 150 units; the burst's look is the
		// same as before.
		constexpr float elementDamage = 25.f;
		constexpr float burstRadius = 150.f;
		constexpr float maxResistance = 85.f;

		// The preview's flight, compiled in (D1233).
		// D1975: 425 ended the flight at 437.8 before the locked enemy; 1100 at
		// 1100 per second reaches 2.6 times as far in the same one second of
		// held pose, so a longer reach does not lengthen the cast.
		constexpr float range = 1100.f, speed = 1100.f;
		constexpr float orbRadius = 12.f;
		constexpr float blendIn = .10f, blendOut = .13f;
		constexpr auto bindTimeout = std::chrono::milliseconds(400);
		constexpr float lastSample = (Timing::frames - 1) / Timing::fps;
		static_assert(Timing::frames <= Pose14::frames);

		std::atomic_bool active{}, queued{};
		std::atomic_uint generation{};
		std::mutex timerMutex;
		std::condition_variable_any wake;
		std::jthread timer;
		ControlLease controls;
		Hands::Visuals hands;
		Effects effects;
		// First-person orb origin per rig and frame, in camera space
		// (right, ahead, up), baked with the pose.
		float firstOrigins[2][Timing::frames][3]{};
		// The clip image the pose engine plays, copied into the shared buffer
		// on each start (D1214).
		std::unique_ptr<Pose14::Joint[][Pose14::frames][Pose14::bones]> image;
		bool loaded{}, resourcesReady{};

		struct Cast
		{
			RE::TESObjectCELL* cell{};
			Clock::time_point begun;
			Point position{}, direction{};
			float travelled{}, hitTime{}, scale{ 1.f };
			bool first{}, female{}, bound{}, gathered{}, released{}, hit{}, poseDone{};
			// D1956: the enemy under the crosshair at the release, followed by
			// the orb while it stays a valid target.
			RE::ActorHandle homing;
			// What the burst did, for the use line of the skill (D1946).
			RE::FormID useTarget{};
			std::uint32_t useHits{};
			float useDamage{};
		} cast;

		float Ease(float a_time)
		{
			const auto u = std::clamp(a_time, 0.f, 1.f);
			return u * u * (3.f - 2.f * u);
		}

		bool MenuReady()
		{
			auto* ui = RE::UI::GetSingleton();
			const auto* map = RE::ControlMap::GetSingleton();
			return ui && map && !ui->GameIsPaused() && !ui->IsItemMenuOpen() &&
			       !ui->IsMenuOpen(RE::Console::MENU_NAME) && !ui->IsMenuOpen(RE::DialogueMenu::MENU_NAME) &&
			       !ui->IsMenuOpen(RE::TweenMenu::MENU_NAME) && map->GetRuntimeData().textEntryCount == 0;
		}

		Point Forward(const Player* a_player)
		{
			const auto angle = a_player->GetAngleZ();
			return { std::sin(angle), std::cos(angle), 0.f };
		}

		Point Aim(Player* a_player)
		{
			const float yaw = a_player->GetAimHeading();
			const float pitch = a_player->GetAimAngle();
			return { std::sin(yaw) * std::cos(pitch), std::cos(yaw) * std::cos(pitch), -std::sin(pitch) };
		}

		// An actor the orb and the burst may touch: loaded, alive, not a
		// follower, not invulnerable, in the player's cell or worldspace.
		bool Eligible(Player* a_player, RE::Actor* a_actor)
		{
			if (!a_actor || a_actor == a_player || !a_actor->Is3DLoaded() || a_actor->IsDeleted() ||
				a_actor->IsDisabled() || a_actor->IsDead() || a_actor->IsGhost() || a_actor->IsPlayerTeammate()) {
				return false;
			}
			if (a_actor->GetParentCell() != a_player->GetParentCell() &&
				(!a_player->GetWorldspace() || a_actor->GetWorldspace() != a_player->GetWorldspace())) {
				return false;
			}
			const auto* base = a_actor->GetActorBase();
			return base && !base->IsInvulnerable() && a_actor->Get3D(false);
		}

		struct Sight
		{
			Point eye, right, ahead, up;
		};

		Sight FirstSight(Player* a_player)
		{
			const auto* camera = RE::PlayerCamera::GetSingleton();
			if (camera && camera->cameraRoot) {
				const auto eye = RE::PlayerCamera::GetActiveCameraPosition();
				if (eye.GetDistance(a_player->GetPosition()) < 210.f * cast.scale) {
					const auto& axes = camera->cameraRoot->world.rotate;
					return { eye, axes * Point{ 1, 0, 0 }, axes * Point{ 0, 1, 0 }, axes * Point{ 0, 0, 1 } };
				}
			}
			const auto yaw = a_player->GetAimHeading();
			const Point right{ std::cos(yaw), -std::sin(yaw), 0.f };
			const auto ahead = Aim(a_player);
			return { a_player->GetPosition() + Point{ 0, 0, .88f * a_player->GetHeight() }, right, ahead, right.Cross(ahead) };
		}

		bool CanCast(Player* a_player)
		{
			return a_player && a_player->GetCharController() && a_player->Is3DLoaded() && !a_player->IsDead() &&
			       !a_player->IsOnMount() && !a_player->IsInMidair() && !a_player->IsInRagdollState() &&
			       !a_player->IsStaggering() && !a_player->IsSneaking() && !a_player->IsAttacking() &&
			       !a_player->IsBlocking() && !a_player->AsActorState()->IsSwimming();
		}

		void ReleasePose()
		{
			if (!cast.poseDone) {
				FullPose14::Reset();
				hands.Release();
				const auto flags = controls.Release();
				if (auto* map = RE::ControlMap::GetSingleton(); map && flags) {
					map->ToggleControls(static_cast<Controls>(flags), true, false);
				}
				cast.poseDone = true;
			}
		}

		void StopRun(const char* a_reason)
		{
			if (!active.exchange(false)) {
				return;
			}
			++generation;
			ReleasePose();
			effects.Reset();
			SKSE::log::info("ElementalConvergence | end {} released={} impact={}", a_reason, cast.released, cast.hit);
			Skills::LogEnd(skill, cast.useTarget, cast.useHits, cast.useDamage, a_reason);
		}

		Point OrbOrigin(Player* a_player, float a_time)
		{
			if (cast.first) {
				const auto sight = FirstSight(a_player);
				const auto sample = std::clamp(a_time, 0.f, Timing::release) * Timing::fps;
				const auto index = static_cast<unsigned>(sample);
				const auto weight = sample - static_cast<float>(index);
				const auto& a = firstOrigins[cast.female][index];
				const auto& b = firstOrigins[cast.female][index + 1];
				return sight.eye + (sight.right * std::lerp(a[0], b[0], weight) +
									   sight.ahead * std::lerp(a[1], b[1], weight) + sight.up * std::lerp(a[2], b[2], weight)) *
				                       cast.scale;
			}
			static const RE::BSFixedString leftName("NPC L Hand [LHnd]"), rightName("NPC R Hand [RHnd]");
			auto* root = a_player->Get3D(false);
			const auto* left = root ? root->GetObjectByName(leftName) : nullptr;
			const auto* right = root ? root->GetObjectByName(rightName) : nullptr;
			const auto ahead = Forward(a_player);
			if (!left || !right) {
				return a_player->GetPosition() + ahead * (51.f * cast.scale) + Point{ 0.f, 0.f, 102.f * cast.scale };
			}
			return (left->world.translate + right->world.translate) * .5f +
			       ahead * (13.f * cast.scale) + Point{ 0.f, 0.f, 2.f * cast.scale };
		}

		struct Contact
		{
			Point point;
			RE::FormID actor{};
		};

		std::optional<Contact> PhysicalContact(Player* a_player, const Point& a_from, const Point& a_to)
		{
			auto* scene = cast.cell ? cast.cell->GetbhkWorld() : nullptr;
			auto* physics = scene ? scene->GetWorld1() : nullptr;
			if (!physics) {
				return std::nullopt;
			}
			RE::CFilter filter{};
			a_player->GetCharController()->GetCollisionFilterInfo(filter);
			filter.SetCollisionLayer(RE::COL_LAYER::kProjectile);
			filter.SetNoCollision(false);
			const float conversion = RE::bhkWorld::GetWorldScale();
			RE::hkpWorldRayCastInput input{};
			input.from.quad = _mm_setr_ps(a_from.x * conversion, a_from.y * conversion, a_from.z * conversion, 0.f);
			input.to.quad = _mm_setr_ps(a_to.x * conversion, a_to.y * conversion, a_to.z * conversion, 0.f);
			input.filterInfo = filter;
			input.enableShapeCollectionFilter = true;
			RE::hkpWorldRayCastOutput output{};
			output.Reset();
			scene->worldLock.LockForRead();
			physics->CastRay(input, output);
			auto* ref = output.HasHit() && output.rootCollidable ?
			                RE::TESHavokUtilities::FindCollidableRef(*output.rootCollidable) :
			                nullptr;
			const auto hit = output.HasHit() && ref != a_player;
			const auto* actor = ref ? ref->As<RE::Actor>() : nullptr;
			const RE::FormID id = actor ? actor->GetFormID() : 0;
			scene->worldLock.UnlockForRead();
			if (!hit) {
				return std::nullopt;
			}
			return Contact{ a_from + (a_to - a_from) * output.hitFraction, id };
		}

		// The ray above, then the visible actors along the step: a character
		// controller can answer the ray with a phantom that has no reference.
		// The body center the orb flies at: the upper spine, else the bound.
		Point BodyCenter(RE::Actor* a_actor)
		{
			static const RE::BSFixedString torso("NPC Spine2 [Spn2]");
			auto* root = a_actor->Get3D(false);
			auto* node = a_actor->IsInRagdollState() ? nullptr : root->GetObjectByName(torso);
			return node ? node->world.translate : root->worldBound.center;
		}

		TDM_API::IVTDM2* tdm{};

		// Read once at release. Changing locks in flight must never redirect
		// an existing cast. No yaw control, no hard dependency on TDM.
		RE::ActorHandle ReleaseEnemy(Player* a_player)
		{
			if (tdm && tdm->GetTargetLockState()) {
				const auto locked = tdm->GetCurrentTarget().get();
				if (Eligible(a_player, locked.get()) && locked->IsHostileToActor(a_player)) {
					SKSE::log::info("ElementalConvergence | TDM-lock={:08X}", locked->GetFormID());
					return locked->GetHandle();
				}
			}
			// D1956: keep the hostile crosshair fallback.
			auto* pick = RE::CrosshairPickData::GetSingleton();
			if (!pick) {
				return {};
			}
			for (const auto& handle : { pick->GetActiveTarget(), pick->targetActor }) {
				const auto ref = handle.get();
				auto* actor = ref ? ref->As<RE::Actor>() : nullptr;
				if (Eligible(a_player, actor) && actor->IsHostileToActor(a_player)) {
					return actor->GetHandle();
				}
			}
			return {};
		}

		// The live homing target, or null once it died, vanished or left reach.
		RE::Actor* HomingTarget(Player* a_player)
		{
			auto actor = cast.homing.get();
			if (!actor || !Eligible(a_player, actor.get())) {
				return nullptr;
			}
			return actor.get();
		}

		std::optional<Contact> SweptContact(Player* a_player, const Point& a_from, const Point& a_to)
		{
			auto contact = PhysicalContact(a_player, a_from, a_to);
			auto* actors = RE::ProcessLists::GetSingleton();
			const float length = a_from.GetDistance(a_to);
			if (!actors || length < .001f) {
				return contact;
			}
			float closest = contact ? a_from.GetDistance(contact->point) : length;
			const auto direction = (a_to - a_from) * (1.f / length);
			static const RE::BSFixedString torso("NPC Spine2 [Spn2]");
			actors->ForEachHighActor([&](RE::Actor* a_actor) {
				if (!Eligible(a_player, a_actor)) {
					return RE::BSContainer::ForEachResult::kContinue;
				}
				auto* root = a_actor->Get3D(false);
				auto* node = a_actor->IsInRagdollState() ? nullptr : root->GetObjectByName(torso);
				const auto center = node ? node->world.translate : root->worldBound.center;
				const float radius = orbRadius * cast.scale + std::clamp(root->worldBound.radius * .28f, 10.f, 34.f);
				const auto delta = center - a_from;
				const float along = delta.Dot(direction);
				const float perpendicular = (delta - direction * along).SqrLength();
				if (perpendicular < radius * radius) {
					const float margin = std::sqrt(radius * radius - perpendicular);
					const float entry = std::max(0.f, along - margin);
					bool extra{};
					if (along + margin >= 0.f && entry <= closest && a_player->HasLineOfSight(a_actor, extra)) {
						closest = entry;
						contact = Contact{ a_from + direction * entry, a_actor->GetFormID() };
					}
				}
				return RE::BSContainer::ForEachResult::kContinue;
			});
			return contact;
		}

		void Damage(Player* a_player, const Contact& a_contact)
		{
			auto* actors = RE::ProcessLists::GetSingleton();
			if (!actors) {
				return;
			}
			constexpr std::array resistances{ RE::ActorValue::kResistFire, RE::ActorValue::kResistFrost,
				RE::ActorValue::kResistShock };
			std::vector<RE::ActorHandle> targets;
			actors->ForEachHighActor([&](RE::Actor* a_actor) {
				if (!Eligible(a_player, a_actor)) {
					return RE::BSContainer::ForEachResult::kContinue;
				}
				// The actor the orb touched is always in; the others need their
				// body center within the radius and in the player's sight.
				const bool direct = a_actor->GetFormID() == a_contact.actor;
				const auto center = a_actor->Get3D(false)->worldBound.center;
				bool extra{};
				if (direct || (center.GetDistance(a_contact.point) <= burstRadius && a_player->HasLineOfSight(a_actor, extra))) {
					const auto handle = a_actor->GetHandle();
					if (std::ranges::find(targets, handle) == targets.end()) {
						targets.push_back(handle);
					}
				}
				return RE::BSContainer::ForEachResult::kContinue;
			});
			unsigned hits = 0;
			for (const auto& handle : targets) {
				const auto actor = handle.get();
				if (!Eligible(a_player, actor.get())) {
					continue;
				}
				auto* values = actor->AsActorValueOwner();
				const float before = values->GetActorValue(RE::ActorValue::kHealth);
				if (!(before > 0.f)) {
					continue;
				}
				// D1233: each element takes the target's own resistance, capped.
				std::array<float, resistances.size()> amount{};
				float total{};
				for (std::size_t i = 0; i < amount.size(); ++i) {
					const auto resist = std::clamp(values->GetActorValue(resistances[i]), 0.f, maxResistance);
					amount[i] = elementDamage * (1.f - resist / 100.f);
					total += amount[i];
				}
				if (total > 0.f) {
					actor->DoDamage(total, a_player, false);
				}
				const float after = values->GetActorValue(RE::ActorValue::kHealth);
				if (after < before) {
					++hits;
					cast.useDamage += before - after;
					if (!cast.useTarget) {
						cast.useTarget = actor->GetFormID();
					}
				}
				const bool react = after < before && after > 0.f && !actor->IsDead() &&
				                   !actor->IsInRagdollState() && !actor->AsActorState()->IsBleedingOut();
				const bool requested = react && (!actor->IsInCombat() || !actor->IsHostileToActor(a_player));
				const bool accepted = requested && actor->StartCombat(a_player);
				SKSE::log::info("ElementalConvergence | target={:08X} fire={:.1f} frost={:.1f} shock={:.1f} HP={:.1f}->{:.1f} "
								"combat-request={} combat-accepted={}",
					actor->GetFormID(), amount[0], amount[1], amount[2], before, after, requested, accepted);
			}
			SKSE::log::info("ElementalConvergence | burst candidates={} hits={} radius={:.1f}", targets.size(), hits, burstRadius);
			cast.useHits = hits;
		}

		void Impact(Player* a_player, const Contact& a_contact, float a_time, const char* a_cause)
		{
			cast.hit = true;
			cast.hitTime = a_time;
			cast.position = a_contact.point;
			effects.EndFlight();
			effects.Burst(cast.position, cast.scale, 0.f);
			const bool audio = effects.Play(Effects::impact, cast.position);
			SKSE::log::info("ElementalConvergence | impact cause={} direct={:08X} distance={:.1f} sound={}",
				a_cause, a_contact.actor, cast.travelled, audio);
			Damage(a_player, a_contact);
		}

		void Tick()
		{
			auto* player = Player::GetSingleton();
			if (!player || player->GetParentCell() != cast.cell || !MenuReady()) {
				StopRun("menu or cell changed");
				return;
			}
			const auto* camera = RE::PlayerCamera::GetSingleton();
			const bool inView = camera && (cast.first ? camera->IsInFirstPerson() : camera->IsInThirdPerson());
			if (!cast.poseDone && (!CanCast(player) || !hands.Matches(player) ||
									  !Hands::SpellIdle(player) || !inView || !FullPose14::MatchesView(player, cast.first))) {
				StopRun("cast interrupted");
				return;
			}
			const auto now = Clock::now();
			if (!cast.bound) {
				if (!FullPose14::HasOutput()) {
					if (now - cast.begun > bindTimeout) {
						StopRun("no graph output");
						Skills::Notice(skill, "failed");
					}
					return;
				}
				cast.bound = true;
				cast.begun = now;
			}
			const float elapsed = std::chrono::duration<float>(now - cast.begun).count();
			if (elapsed < blendIn) {
				FullPose14::SetTime(0.f, Ease(elapsed / blendIn));
				return;
			}
			const float time = elapsed - blendIn;
			if (!cast.released) {
				const auto origin = OrbOrigin(player, time);
				if (time >= Timing::gather) {
					if (!cast.gathered) {
						cast.gathered = true;
						SKSE::log::info("ElementalConvergence | gather sound={}", effects.Play(Effects::gather, origin));
					}
					const float grow = Ease((time - Timing::gather) / (Timing::release - Timing::gather));
					if (!effects.Orb(origin, cast.scale * (.09f + .91f * grow), time)) {
						StopRun("orb model unavailable");
						return;
					}
				}
				if (time >= Timing::release) {
					cast.released = true;
					// D1966: the release of the orb is the effect.
					Skills::Commit(skill, player);
					cast.direction = Aim(player);
					if (cast.first) {
						// Aim the orb from the hands at what the camera points at.
						const auto sight = FirstSight(player);
						const auto rangeEnd = sight.eye + sight.ahead * (range * cast.scale);
						const auto aimed = PhysicalContact(player, sight.eye + sight.ahead * (18.f * cast.scale), rangeEnd);
						const auto toAim = (aimed ? aimed->point : rangeEnd) - origin;
						cast.direction = toAim.Dot(sight.ahead) > 2.f ? toAim / toAim.Length() : sight.ahead;
					}
					cast.position = origin;
					cast.homing = ReleaseEnemy(player);
					if (auto* enemy = HomingTarget(player)) {
						const auto toEnemy = BodyCenter(enemy) - origin;
						if (toEnemy.Length() > 1.f) {
							cast.direction = toEnemy / toEnemy.Length();
						}
					}
					SKSE::log::info("ElementalConvergence | release view={} homing={:08X} flight sound={}",
						cast.first ? "1P" : "3P", HomingTarget(player) ? HomingTarget(player)->GetFormID() : 0,
						effects.Play(Effects::fly, origin));
				}
			} else if (!cast.hit) {
				const auto wanted = std::min(range * cast.scale, (time - Timing::release) * speed * cast.scale);
				const auto step = std::max(0.f, wanted - cast.travelled);
				if (step > 0.f) {
					// D1956: the orb turns toward the enemy it follows, each step.
					if (auto* enemy = HomingTarget(player)) {
						const auto toEnemy = BodyCenter(enemy) - cast.position;
						if (toEnemy.Length() > 1.f) {
							cast.direction = toEnemy / toEnemy.Length();
						}
					}
					const auto next = cast.position + cast.direction * step;
					if (auto collision = SweptContact(player, cast.position, next)) {
						cast.travelled += cast.position.GetDistance(collision->point);
						Impact(player, *collision, time, "collision");
					} else {
						cast.travelled = wanted;
						cast.position = next;
						if (wanted >= range * cast.scale) {
							Impact(player, Contact{ next }, time, "max range");
						} else if (!effects.Orb(next, cast.scale, time)) {
							StopRun("orb flight model unavailable");
							return;
						}
					}
				}
			}
			const auto age = cast.hit ? time - cast.hitTime : 0.f;
			if (cast.hit) {
				effects.Burst(cast.position, cast.scale, age);
			}
			const auto sample = cast.hit ? Timing::contact + age : std::min(time, Timing::release);
			if (!cast.poseDone) {
				const auto weight = 1.f - Ease((sample - lastSample) / blendOut);
				FullPose14::SetTime(std::min(sample, lastSample) * Timing::fps / 180.f, weight);
				if (sample >= lastSample + blendOut) {
					ReleasePose();
				}
			}
			if (cast.hit && cast.poseDone && age >= Timing::blastEnd / Timing::fps) {
				StopRun("complete");
			}
		}

		// The preview's test key is out: Papyrus starts the skill (D1197).
		void Start()
		{
			auto* player = Player::GetSingleton();
			if (!player || active) {
				return;
			}
			auto* map = RE::ControlMap::GetSingleton();
			const auto* camera = RE::PlayerCamera::GetSingleton();
			if (!MenuReady() || !map || !map->IsMovementControlsEnabled() || !map->IsFightingControlsEnabled() ||
				!camera || (!camera->IsInFirstPerson() && !camera->IsInThirdPerson())) {
				Skills::Notice(skill, "controls");
				return;
			}
			if (!CanCast(player) || !player->GetParentCell()) {
				Skills::Notice(skill, "state");
				return;
			}
			// Any equipment is fine (D1233); a draw, sheathe or spell cast in
			// progress is not.
			if (!Hands::Stable(player) || !Hands::SpellIdle(player)) {
				Skills::Notice(skill, "hands_busy");
				return;
			}
			if (!Skills::Afford(skill, player)) {
				return;
			}
			const bool first = camera->IsInFirstPerson();
			std::memcpy(Pose14::clips, image.get(), sizeof(Pose14::clips));
			if (!FullPose14::Begin(player, false, true)) {
				Skills::Notice(skill, "failed");
				return;
			}
			if (!effects.Begin(player)) {
				FullPose14::Reset();
				Skills::Notice(skill, "failed");
				return;
			}
			Skills::Arm(skill);
			hands.Hide(player);
			cast = {};
			cast.cell = player->GetParentCell();
			cast.scale = std::clamp(player->GetScale(), .3f, 3.f);
			cast.first = first;
			const auto* base = player->GetActorBase();
			cast.female = base && base->GetSex() == RE::SEX::kFemale;
			cast.begun = Clock::now();
			std::uint32_t enabled{}, stored{};
			map->GetControlsState(enabled, stored);
			constexpr auto mask = static_cast<unsigned>(Controls::kMovement) | static_cast<unsigned>(Controls::kJumping);
			if (const auto flags = controls.Acquire(enabled, mask)) {
				map->ToggleControls(static_cast<Controls>(flags), false, false);
			}
			if (auto* input = RE::PlayerControls::GetSingleton()) {
				input->data.moveInputVec = {};
				input->data.prevMoveVec = {};
			}
			FullPose14::SetTime(0.f, 0.f);
			{
				std::lock_guard lock(timerMutex);
				active = true;
			}
			wake.notify_one();
			SKSE::log::info("ElementalConvergence | start view={} bank={} scale={:.2f}",
				cast.first ? "1P" : "3P", cast.female ? "female" : "male", cast.scale);
		}

		// RCDATA 801: four banks (third person male, female, first person
		// male, female) of 77 frames, then the first-person orb origin track.
		bool LoadBank()
		{
			constexpr auto bankSize = Timing::frames * sizeof(Pose14::clips[0][0]);
			const auto bytes = Pose::Embedded(bankResource);
			if (bytes.size() != 4 * bankSize + sizeof(firstOrigins)) {
				SKSE::log::error("ElementalConvergence | pose bank {} missing or wrong size ({} bytes)", bankResource, bytes.size());
				return false;
			}
			image.reset(new Pose14::Joint[4][Pose14::frames][Pose14::bones]{});
			for (unsigned bank = 0; bank < 4; ++bank) {
				std::memcpy(image[bank], bytes.data() + bank * bankSize, bankSize);
				// Hold the last frame past the clip, so no sample reads another
				// skill's leftover pose.
				for (unsigned frame = Timing::frames; frame < Pose14::frames; ++frame) {
					std::memcpy(image[bank][frame], image[bank][Timing::frames - 1], sizeof(image[bank][frame]));
				}
			}
			std::memcpy(firstOrigins, bytes.data() + 4 * bankSize, sizeof(firstOrigins));
			return true;
		}
	}

	void OnPostPostLoad()
	{
		loaded = LoadBank();
		const auto module = GetModuleHandleW(L"TrueDirectionalMovement.dll");
		const auto request = module ? reinterpret_cast<TDM_API::_RequestPluginAPI>(GetProcAddress(module, "RequestPluginAPI")) : nullptr;
		tdm = request ? static_cast<TDM_API::IVTDM2*>(request(TDM_API::InterfaceVersion::V2)) : nullptr;
		SKSE::log::info("ElementalConvergence | optional TDM API available={}", tdm != nullptr);
	}

	void OnDataLoaded()
	{
		resourcesReady = effects.Load();
		SKSE::log::info("ElementalConvergence | resources ready={} bank={}", resourcesReady, loaded);
		FullPose14::Install();
		if (timer.joinable()) {
			return;
		}
		timer = std::jthread([](std::stop_token a_token) {
			while (!a_token.stop_requested()) {
				std::unique_lock lock(timerMutex);
				wake.wait(lock, a_token, [] { return active.load(); });
				lock.unlock();
				if (a_token.stop_requested()) {
					break;
				}
				if (!queued.exchange(true)) {
					const auto requested = generation.load();
					SKSE::GetTaskInterface()->AddTask([requested] {
						if (active && generation == requested) {
							Tick();
						}
						queued = false;
					});
				}
				std::this_thread::sleep_for(std::chrono::milliseconds(8));
			}
		});
	}

	void OnPreLoadGame()
	{
		++generation;
		StopRun("lifecycle");
	}

	void OnPostLoadGame() { StopRun("load-reset"); }

	void Request()
	{
		if (Supported()) {
			Start();
		}
	}

	void Stop() { StopRun("stop"); }

	bool Running() { return active.load(); }

	bool Supported() { return loaded && resourcesReady; }
}
