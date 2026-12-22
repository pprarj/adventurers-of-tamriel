#pragma once
#include "PresentationClock.h"
#include <RE/I/ID.h>
namespace Presentation {
inline Backstab::PresentationClock clock;
inline std::atomic_bool pending{};
inline RE::BGSSoundDescriptorForm* criticalDescriptor{};
inline RE::BSSoundHandle sound;
inline std::chrono::steady_clock::time_point contactAt;
inline bool audioObserved{};
struct Probe {RE::NiPointer<RE::BSTempEffectParticle> effect;std::chrono::steady_clock::time_point at;bool observed{};};
inline std::vector<Probe> probes;
inline constexpr auto redPath="meshes\\AoT\\Skills\\Backstab01\\Impact.nif";
inline constexpr auto trailPath="meshes\\AoT\\Skills\\Backstab01\\Trail.nif";
inline constexpr auto impactSoundPath="Sound\\FX\\AoT\\Skills\\Backstab01\\Impact.wav";
inline void Load(){
    auto* data=RE::TESDataHandler::GetSingleton();
    criticalDescriptor = data ? data->LookupForm<RE::BGSSoundDescriptorForm>(0x0C06CE, "Skyrim.esm") : nullptr;
    SKSE::log::info("Backstab14 | critical-audio UISneakAttack descriptor={:08X}", criticalDescriptor ? criticalDescriptor->GetFormID() : 0);
    for(const auto* path:{redPath,trailPath,"textures\\AoT\\Skills\\Backstab01\\Smoke.dds",impactSoundPath}){
        RE::BSResourceNiBinaryStream stream(path);
        SKSE::log::info("Backstab09 | resource path={} readable={} error={}",path,stream.good(),static_cast<int>(stream.lastError));
    }
}
inline bool PlayCritical() {
    auto* audio = RE::BSAudioManager::GetSingleton();
    if (!audio || !criticalDescriptor) return false;
    RE::BSSoundHandle accent;
    return audio->GetSoundHandle(accent, criticalDescriptor) && accent.Play();
}
inline void Reset(bool completed){
    clock.Reset();
    if(!completed){
        if(sound.IsValid())sound.Stop();
        probes.clear();pending.store(false);
    }
}
inline RE::BSTempEffectParticle* Spawn(RE::Actor* player,const char* path,const RE::NiPoint3& position,float life){
    RE::NiMatrix3 rotation;rotation=RE::NiPoint3{0.f,0.f,player->GetAngleZ()};
    return RE::BSTempEffectParticle::Spawn(player->GetParentCell(),life,path,rotation,position,1.f,7,nullptr);
}
inline void Trail(RE::PlayerCharacter* player){
    const auto* camera=RE::PlayerCamera::GetSingleton();
    auto* root=camera?player->Get3D(camera->IsInFirstPerson()):nullptr;auto* weapon=root?root->GetObjectByName(RE::BSFixedString("Weapon")):nullptr;
    if(!weapon)return;
    // Native steel dagger tip is 32.4 game units from its attachment origin.
    const auto tip=weapon->world*RE::NiPoint3{0.f,29.16f,0.f};
    const auto* effect=Spawn(player,trailPath,tip,.14f);
    SKSE::log::info("Backstab09 | blade-trail sample={} spawned={} xyz={:.1f},{:.1f},{:.1f}",clock.trails,effect!=nullptr,tip.x,tip.y,tip.z);
}
inline void Contact(RE::PlayerCharacter* player,RE::Actor* target){
    auto position=target->GetPosition()+RE::NiPoint3{0.f,0.f,80.f};
    if(auto* root=target->Get3D(false))if(auto* spine=root->GetObjectByName(RE::BSFixedString("NPC Spine2 [Spn2]")))position=spine->world.translate;
    const auto toward=player->GetPosition()-target->GetPosition();
    const auto horizontal=std::hypot(toward.x,toward.y);
    if(horizontal>1.f){position.x+=toward.x/horizontal*12.f;position.y+=toward.y/horizontal*12.f;}
    auto* effect=Spawn(player,redPath,position,.40f);
    if(effect)probes.push_back({RE::NiPointer<RE::BSTempEffectParticle>(effect),std::chrono::steady_clock::now(),false});
    auto* audio=RE::BSAudioManager::GetSingleton();
    // The impact sound is played by file: the skill needs no sound record (D1199).
    if(audio){RE::BSResource::ID file{};file.GenerateFromPath(impactSoundPath);audio->GetSoundHandleByFile(sound,file,0x1A,64);}
    const bool built=audio&&sound.IsValid();
    bool played=false;
    if(built){sound.SetPosition(position);sound.SetObjectToFollow(target->Get3D(false));sound.SetVolume(1.f);played=sound.Play();}
    contactAt=std::chrono::steady_clock::now();audioObserved=false;pending.store(true);
    SKSE::log::info("Backstab09 | contact-fx target={:08X} red-spawned={} sound-built={} sound-played={} xyz={:.1f},{:.1f},{:.1f} damage-result=see-contact-damage",target->GetFormID(),effect!=nullptr,built,played,position.x,position.y,position.z);
}
inline void Observe(){
    if(!pending.load())return;
    using namespace std::chrono;
    const auto now=steady_clock::now();
    if(!audioObserved&&now-contactAt>40ms){
        audioObserved=true;
        SKSE::log::info("Backstab09 | sound-observe valid={} playing={} duration-ms={}",sound.IsValid(),sound.IsValid()&&sound.IsPlaying(),sound.IsValid()?sound.GetDuration():0);
    }
    for(auto& probe:probes)if(!probe.observed&&now-probe.at>90ms){
        probe.observed=true;auto* object=probe.effect?probe.effect->particleObject.get():nullptr;
        SKSE::log::info("Backstab09 | red-observe initialized={} object={} radius={:.1f}",probe.effect&&probe.effect->initialized,object!=nullptr,object?object->worldBound.radius:0.f);
    }
    std::erase_if(probes,[&](const auto& probe){return now-probe.at>450ms;});
    if(probes.empty()&&now-contactAt>450ms)pending.store(false);
}
}
