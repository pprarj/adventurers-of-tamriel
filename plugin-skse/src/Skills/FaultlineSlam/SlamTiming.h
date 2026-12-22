#pragma once

// The time map of the slam: 75 baked samples at 60 per second, played with a
// slow continuous lift and a fast fall. Sample 45 is the ground contact.
namespace SlamTiming {
constexpr unsigned sampleCount = 75;
constexpr float sampleRate = 60.f;
constexpr float clipDuration = (sampleCount - 1) / sampleRate;
constexpr float windupStart = 16.f / sampleRate;
constexpr float swingStart = 88.f / sampleRate;
constexpr float groundContact = 103.f / sampleRate;
constexpr float playbackDuration = (103.f + 29.f) / sampleRate;

constexpr float SampleTime(float elapsed)
{
    const float frame = elapsed * sampleRate;
    constexpr float liftSpeed = 1.f / 12.f;
    if (frame < 11.f) {
        return elapsed;
    }
    if (frame < 16.f) {
        const auto u = (frame - 11.f) / 5.f;
        const auto remaining = 1.f - u;
        return (11.f + 3.f * u * u * (3.f - 2.f * u) +
            5.f * (u * remaining * remaining - liftSpeed * u * u * remaining)) / sampleRate;
    }
    if (frame < 88.f) {
        return (14.f + liftSpeed * (frame - 16.f)) / sampleRate;
    }
    if (frame < 103.f) {
        constexpr float ramp = 2.4f;
        constexpr float speed = (45.f - 20.f - liftSpeed * ramp / 2.f) / (15.f - ramp / 2.f);
        const auto swing = frame - 88.f;
        const auto distance = swing < ramp ?
            liftSpeed * swing + (speed - liftSpeed) * swing * swing / (2.f * ramp) :
            speed * swing - (speed - liftSpeed) * ramp / 2.f;
        return (20.f + distance) / sampleRate;
    }
    return (45.f + frame - 103.f) / sampleRate;
}
}
