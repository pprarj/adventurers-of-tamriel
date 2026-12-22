#pragma once
#include <cmath>
#include <cstdint>

namespace ArrowSpray {
struct Config {
    std::int32_t salvos{3};
    float coneDegrees{50.f};
    std::int32_t arrowsPerSalvo{5};
    bool lockDirection{true};
};
inline bool Valid(const Config& c) noexcept
{
    return c.salvos >= 1 && c.salvos <= 8 && c.arrowsPerSalvo >= 1 && c.arrowsPerSalvo <= 21 &&
        std::isfinite(c.coneDegrees) && c.coneDegrees >= 1.f && c.coneDegrees <= 150.f;
}
inline float Duration(const Config& c) noexcept { return 1.1f + .8f * c.salvos; }
inline float WaveTime(std::int32_t zeroBased) noexcept { return .94f + .8f * zeroBased; }
inline float AngleDegrees(const Config& c, std::int32_t arrow) noexcept
{
    return c.arrowsPerSalvo == 1 ? 0.f : -.5f * c.coneDegrees + c.coneDegrees * arrow / (c.arrowsPerSalvo - 1);
}
inline float Selector(const Config& c, bool crossbow) noexcept
{
    const int weapon = crossbow ? 2 : 1;
    return static_cast<float>(c.salvos == 3 ? weapon : 10 * c.salvos + weapon);
}
}
