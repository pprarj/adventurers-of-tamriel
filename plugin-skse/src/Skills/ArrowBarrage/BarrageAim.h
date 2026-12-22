#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>

namespace ArrowBarrage {
// Launch creates a reference before the engine initializes its physical flight state.
// Commit after that boundary, once per arrow; do not overwrite gravity or steer it later.
struct FlightHandoff {
    bool committed{}, aborted{};
    template <class Apply>
    bool TryCommit(bool initialized, bool has3D, bool impacted, Apply apply)
    {
        if (committed || aborted) return false;
        if (impacted) { aborted = true; return false; }
        if (!initialized || !has3D || !apply()) return false;
        committed = true;
        return true;
    }
};
// Restore only the controls this activation actually disabled, never a whole snapshot.
struct ControlLease {
    std::uint32_t owned{};
    std::uint32_t Acquire(std::uint32_t enabled, std::uint32_t requested) { return owned = enabled & requested; }
    std::uint32_t Release()
    {
        const auto result = owned;
        owned = 0;
        return result;
    }
};
template <class V>
V RainOffset(unsigned index)
{
    // A solid centre matters: a 35-unit minimum radius could miss a humanoid entirely.
    if (index == 0) return {0.f, 0.f, 0.f};
    if (index <= 4) {
        const float a = static_cast<float>(index - 1) * 1.570796327f;
        return {std::cos(a) * 8.f, std::sin(a) * 8.f, 0.f};
    }
    const float a = static_cast<float>(index) * 2.39996323f;
    const float r = 32.f + 78.f * std::sqrt(static_cast<float>(index - 5) / 27.f);
    return {std::cos(a) * r, std::sin(a) * r, 0.f};
}
template <class V>
V SampleVelocity(const V& previous, const V& current, float dt)
{
    if (!std::isfinite(dt) || dt < .005f || dt > .25f) return {};
    auto v = (current - previous) * (1.f / dt);
    const float speed = std::sqrt(v.x * v.x + v.y * v.y + v.z * v.z);
    // A teleport is not a velocity to extrapolate across the arena.
    return std::isfinite(speed) && speed <= 1000.f ? v : V{};
}
template <class V>
V PredictImpact(const V& origin, const V& target, const V& velocity, float speed)
{
    if (!std::isfinite(speed) || speed < 100.f) return target;
    const auto delta = target - origin;
    const float travel = std::clamp(std::sqrt(delta.x * delta.x + delta.y * delta.y + delta.z * delta.z) / speed, 0.f, .5f);
    // Only lead on the ground plane. Animated bones and gravity do not imply vertical running.
    return target + V{velocity.x * travel, velocity.y * travel, 0.f};
}
}
