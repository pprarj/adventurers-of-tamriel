#pragma once
#include <RE/I/ID.h>

// Called by the existing TickMain paths, once per successful group.
namespace AoT::SalvoSound {
inline void Play(const char* path, const RE::NiPoint3& origin)
{
    auto* audio = RE::BSAudioManager::GetSingleton();
    if (!audio) return;
    RE::BSResource::ID file{};
    file.GenerateFromPath(path);
    RE::BSSoundHandle handle;
    audio->GetSoundHandleByFile(handle, file, 0x1A, 64);
    if (!handle.IsValid()) {
        SKSE::log::warn("AoT salvo: unavailable {}", path);
        return;
    }
    handle.SetPosition(origin);
    const auto played = handle.Play();
    SKSE::log::info("AoT salvo: {} play={}", path, played);
}

inline void Spray(bool crossbow, unsigned wave, const RE::NiPoint3& at)
{
    constexpr const char* cues[][3] = {
        { R"(Sound\FX\AoT\ArrowSpray\Bow1.wav)", R"(Sound\FX\AoT\ArrowSpray\Bow2.wav)", R"(Sound\FX\AoT\ArrowSpray\Bow3.wav)" },
        { R"(Sound\FX\AoT\ArrowSpray\Crossbow1.wav)", R"(Sound\FX\AoT\ArrowSpray\Crossbow2.wav)", R"(Sound\FX\AoT\ArrowSpray\Crossbow3.wav)" }
    };
    Play(cues[crossbow][wave % 3], at);
}
inline void Release(const RE::NiPoint3& at)
{
    Play(R"(Sound\FX\AoT\ArrowBarrage\Release.wav)", at);
}
inline void Rain(RE::NiPoint3 at)
{
    at.z += 100.f;
    Play(R"(Sound\FX\AoT\ArrowBarrage\Rain.wav)", at);
}
}
