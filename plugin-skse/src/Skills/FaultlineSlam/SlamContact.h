#pragma once

#include <algorithm>
#include <array>
#include <cmath>
#include <optional>
#include <vector>

namespace SlamContact {
using Player = RE::PlayerCharacter;
using Point = RE::NiPoint3;

// The approved list (D1232): 2.0x the base damage of the equipped two-handed
// weapon to every target around the ground contact, plus a stagger of
// magnitude 0.5. Each target is hit once per use. D1949: the radius grows from
// 115 to 190, so enemies at the side of the one struck are inside it, and a
// slam whose floor point was not found still uses a circle in front.
constexpr float damageScale = 2.f;
constexpr float staggerMagnitude = .5f;
constexpr float groundRadius = 190.f;
// The visual contact point is calibrated to the reference iron greatsword.
constexpr float bladeReach = 136.f;
constexpr float groundHeight = 45.f;

inline Point Forward(const Player* player)
{
    const auto angle = player->GetAngleZ();
    return {std::sin(angle), std::cos(angle), 0.f};
}

// The strip the blade sweeps on its way down, in front of the player.
constexpr bool Reaches(float along, float across, float height, float scale, float bodyMargin)
{
    return along >= 12.f * scale && along <= bladeReach * scale + bodyMargin &&
        across >= -(19.f * scale + bodyMargin) && across <= 19.f * scale + bodyMargin &&
        height >= -18.f * scale && height <= 154.f * scale;
}

constexpr bool InGroundArea(float dx, float dy, float dz, float scale)
{
    const float radius = groundRadius * scale;
    return dx * dx + dy * dy <= radius * radius &&
        dz >= -groundHeight * scale && dz <= groundHeight * scale;
}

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

// D1946: what the slam did, for the use line.
struct Result {
    RE::FormID first{};
    std::uint32_t hits{};
    float damage{};
};

inline Result Damage(Player* player, const RE::TESObjectWEAP& weapon, std::optional<Point> ground)
{
    Result result;
    auto* actors = RE::ProcessLists::GetSingleton();
    const float amount = damageScale * static_cast<float>(weapon.GetAttackDamage());
    if (!actors || amount <= 0.f) {
        return result;
    }
    const Point origin = player->GetPosition();
    const Point forward = Forward(player);
    const Point right{forward.y, -forward.x, 0.f};
    const float scale = player->GetScale();
    const bool floorFound = ground.has_value();
    if (!ground) {
        ground = origin + forward * (bladeReach * scale);
    }
    struct Candidate {
        RE::ActorHandle handle;
        bool blade;
        bool ground;
    };
    std::vector<Candidate> targets;
    static const std::array<RE::BSFixedString, 5> anchors{
        "NPC Spine2 [Spn2]", "NPC Pelvis [Pelv]", "NPC Head [Head]", "NPC L Calf [LClf]", "NPC R Calf [RClf]"};

    actors->ForEachHighActor([&](RE::Actor* actor) {
        if (!Eligible(player, actor)) {
            return RE::BSContainer::ForEachResult::kContinue;
        }
        const auto feet = actor->GetPosition();
        if (feet.GetDistance(origin) > (bladeReach + groundRadius + 48.f) * scale) {
            return RE::BSContainer::ForEachResult::kContinue;
        }
        auto* root = actor->Get3D(false);
        if (!root) {
            return RE::BSContainer::ForEachResult::kContinue;
        }
        const auto margin = std::clamp(15.f * actor->GetScale(), 8.f, 30.f);
        const auto touches = [&](const Point& point) {
            const auto delta = point - origin;
            return Reaches(delta.Dot(forward), delta.Dot(right), delta.z, scale, margin);
        };
        const auto inArea = [&](const Point& point) {
            const auto delta = point - *ground;
            return InGroundArea(delta.x, delta.y, delta.z, scale);
        };
        const bool insideGround = ground && (inArea(feet) ||
            (actor->IsInRagdollState() && inArea(root->worldBound.center)));
        const bool insideBlade = touches(root->worldBound.center) ||
            std::ranges::any_of(anchors, [&](const auto& name) {
                auto* node = root->GetObjectByName(name);
                return node && touches(node->world.translate);
            });
        bool extra{};
        if ((insideBlade || insideGround) && player->HasLineOfSight(actor, extra)) {
            const auto handle = actor->GetHandle();
            if (std::ranges::find(targets, handle, &Candidate::handle) == targets.end()) {
                targets.push_back({handle, insideBlade, insideGround});
            }
        }
        return RE::BSContainer::ForEachResult::kContinue;
    });
    unsigned hits = 0;
    for (const auto& candidate : targets) {
        const auto target = candidate.handle.get();
        if (!Eligible(player, target.get())) {
            continue;
        }
        auto* values = target->AsActorValueOwner();
        const auto before = values->GetActorValue(RE::ActorValue::kHealth);
        if (!(before > 0.f)) {
            continue;
        }
        target->DoDamage(amount, player, false);
        const auto after = values->GetActorValue(RE::ActorValue::kHealth);
        bool stagger{};
        if (after < before) {
            ++hits;
            result.damage += before - after;
            if (!result.first) {
                result.first = target->GetFormID();
            }
            if (after > 0.f && !target->IsDead() && !target->IsInRagdollState() &&
                !target->AsActorState()->IsBleedingOut()) {
                if (!target->IsInCombat()) {
                    target->StartCombat(player);
                }
                if (!target->IsStaggering()) {
                    target->SetGraphVariableFloat("staggerMagnitude", staggerMagnitude);
                    stagger = target->NotifyAnimationGraph("staggerStart");
                }
            }
        }
        SKSE::log::info("FaultlineSlam | target={:08X} blade={} ground={} amount={:.1f} HP={:.1f}->{:.1f} delta={:.1f} stagger-event={}",
            target->GetFormID(), candidate.blade, candidate.ground, amount, before, after, before - after, stagger);
    }
    SKSE::log::info("FaultlineSlam | damage candidates={} hits={} radius={:.1f} floor-found={}", targets.size(), hits,
        groundRadius * scale, floorFound);
    result.hits = hits;
    return result;
}
}
