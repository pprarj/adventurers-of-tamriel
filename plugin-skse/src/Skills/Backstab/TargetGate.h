#pragma once
#include "PreviewRules.h"
#include <cstdint>

namespace Backstab {
enum class Trigger { Hotkey, Power, Request, ShadowArrival };
struct TargetSample {
    std::uint32_t id{};
    Vec player{}, target{};
    float playerYaw{}, targetYaw{};
    bool visible{};
};

struct TargetGate {
    static constexpr float startCos = .64278761f;   // 50 degrees from directly behind
    static constexpr float arrivalCos = .61566148f; // 52 degrees after Shadow Step
    std::uint32_t id{};
    Vec origin{};
    bool hit{};

    static const char* ReachFailure(const TargetSample& s) {
        if (!s.id) return "invalid-target";
        if (!s.visible) return "sight";
        if (!std::isfinite(s.playerYaw)) return "invalid-yaw";
        const float dx = s.target.x - s.player.x, dy = s.target.y - s.player.y;
        const float dz = s.target.z - s.player.z;
        const float flat = std::hypot(dx, dy);
        if (!(std::abs(dz) <= height)) return "height";
        if (!(flat >= 1.f && std::hypot(flat, dz) <= range)) return "range";
        const float aim = (dx * std::sin(s.playerYaw) + dy * std::cos(s.playerYaw)) / flat;
        if (!(aim >= .5f)) return "aim";
        return nullptr;
    }

    static bool IsBehind(const TargetSample& s, float rearCos) {
        const float dx = s.target.x - s.player.x, dy = s.target.y - s.player.y;
        return dx * std::sin(s.targetYaw) + dy * std::cos(s.targetYaw) >= rearCos * std::hypot(dx, dy);
    }

    bool Begin(const TargetSample& s, Trigger trigger = Trigger::Hotkey) {
        id = 0;
        hit = false;
        const float rearCos = trigger == Trigger::ShadowArrival ? arrivalCos : startCos;
        if (ReachFailure(s) || !IsBehind(s, rearCos)) return false;
        id = s.id;
        origin = s.target;
        return true;
    }

    const char* TrackingFailure(const TargetSample& s) const {
        if (!s.id) return "invalid-target";
        if (!id || s.id != id) return "identity";
        return nullptr;
    }

    const char* ImpactFailure(const TargetSample& s) const {
        if (const auto reason = TrackingFailure(s)) return reason;
        return ReachFailure(s);
    }
    template<class F>
    bool TryStart(Trigger trigger, const TargetSample& sample, F&& start) {
        if (!Begin(sample, trigger)) return false;
        start(trigger);
        return true;
    }

    template<class F>
    bool TryImpact(const TargetSample& sample, F&& apply) {
        if (hit || ImpactFailure(sample)) return false;
        hit = true;
        apply();
        return true;
    }

};
}
