#pragma once
#include "FlurryHits.h"
#include <RE/I/ID.h>

namespace FlurryEffects {
using Point = RE::NiPoint3;
constexpr auto trail = R"(meshes\AoT\CrosscutFlurry\Trail.nif)";
constexpr auto touch = R"(meshes\AoT\CrosscutFlurry\Touch.nif)";
constexpr auto cut = R"(meshes\AoT\CrosscutFlurry\Cut.nif)";
constexpr auto cross = R"(meshes\AoT\CrosscutFlurry\Cross.nif)";
constexpr std::array<const char*,6> audioPaths{
    R"(Sound\FX\AoT\CrosscutFlurry\Thrust1.wav)", R"(Sound\FX\AoT\CrosscutFlurry\Thrust2.wav)",
    R"(Sound\FX\AoT\CrosscutFlurry\Thrust3.wav)", R"(Sound\FX\AoT\CrosscutFlurry\Thrust4.wav)",
    R"(Sound\FX\AoT\CrosscutFlurry\Sweep.wav)", R"(Sound\FX\AoT\CrosscutFlurry\Impact.wav)"
};
inline std::array<RE::BSResource::ID,6> audioFiles{};
inline void Load() {
    auto check=[](const char* path){
        RE::BSResourceNiBinaryStream stream(path);
        if(!stream.good()) SKSE::log::error("FX asset missing: {}",path);
    };
    for(size_t i=0;i<audioPaths.size();++i){
        check(audioPaths[i]);
        audioFiles[i].GenerateFromPath(audioPaths[i]);
    }
    for(auto path:{trail,touch,cut,cross,R"(textures\AoT\CrosscutFlurry\White.dds)"}) check(path);
}

struct Blade {
    RE::NiTransform transform;
    Point At(float length) const { return transform*Point{-.85f,length,0}; }
};
using Pair=std::array<std::optional<Blade>,2>;
inline Pair Blades(RE::PlayerCharacter* player,bool first) {
    Pair out{};
    auto* root=player->Get3D(first);
    if(!root)return out;
    static const std::array<RE::BSFixedString,2> names{"Weapon","Shield"};
    for(size_t i=0;i<names.size();++i){
        auto* node=root->GetObjectByName(names[i]);
        if(node && node->world.translate.GetDistance(player->GetPosition())<250.f)
            out[i]=Blade{node->world};
    }
    return out;
}

// Closest pair of points on the visible blade lengths at the authored crossing.
inline Point Crossing(const Blade& right,const Blade& left) {
    const Point a=right.At(8), b=right.At(53), c=left.At(8), d=left.At(53);
    const auto u=b-a, v=d-c;
    float best=std::numeric_limits<float>::max();
    Point center=(a+c)*.5f;
    for(int i=0;i<=24;++i){
        auto p=a+u*(i/24.f);
        auto q=c+v*std::clamp((p-c).Dot(v)/std::max(1.e-5f,v.Dot(v)),0.f,1.f);
        const float distance=p.GetSquaredDistance(q);
        if(distance<best){best=distance;center=(p+q)*.5f;}
    }
    return center;
}

struct Player {
    size_t nextAir{};
    int lastTrailTick{-100};
    bool crossed{};
    unsigned spawns{},sounds{},hits{};
    void Spawn(RE::PlayerCharacter* player,const char* path, const Point& where,
               const RE::NiMatrix3& rotation,float lifetime) {
        if(auto* cell=player->GetParentCell())
            if(RE::BSTempEffectParticle::Spawn(cell,lifetime,path,rotation,where,1.f,7,nullptr)) ++spawns;
    }
    void Sound(size_t cue,const Point& where) {
        auto* audio=RE::BSAudioManager::GetSingleton();
        if(!audio)return;
        RE::BSSoundHandle handle;
        audio->GetSoundHandleByFile(handle,audioFiles[cue],0x1A,64);
        if(!handle.IsValid())return;
        handle.SetPosition(where);
        if(handle.Play())++sounds;
    }
    void Advance(RE::PlayerCharacter* player,const Pair& blades,float elapsed) {
        const int tick=static_cast<int>(elapsed*180.f);
        // The wave files already include their rise to peak.
        constexpr std::array<int,5> starts{14,34,54,74,103};
        while(nextAir<starts.size() && tick>=starts[nextAir]){
            const auto cue=nextAir++;
            const auto& blade=blades[cue%2];
            Sound(cue,blade?blade->At(16):player->GetLookingAtLocation());
        }
        if(tick>=126 && !crossed && blades[0] && blades[1]){
            crossed=true;
            Spawn(player,cross,Crossing(*blades[0],*blades[1]),{},.21f);
        }
        if(tick-lastTrailTick<4)return;
        for(size_t side=0;side<2;++side){
            bool visible=tick>=102 && tick<=139;
            for(size_t i=side;i<4;i+=2){
                const int beat=static_cast<int>(FlurryHits::sequence[i].tick);
                visible|=tick>=beat-13 && tick<=beat+4;
            }
            if(visible && blades[side]){
                Spawn(player,trail,blades[side]->At(48),blades[side]->transform.rotate,.105f);
                lastTrailTick=tick;
            }
        }
    }
    void Hit(RE::PlayerCharacter* player,RE::Actor& target,const Pair& blades,size_t index) {
        ++hits;
        const auto& blade=blades[index%2];
        const auto tip=blade?blade->At(53):player->GetLookingAtLocation();
        auto point=target.GetPosition()+Point{0,0,.62f*target.GetHeight()};
        if(auto* root=target.Get3D(false)){
            static const std::array<RE::BSFixedString,5> nodes{
                "NPC Spine2 [Spn2]","NPC Spine [Spn0]","NPC Pelvis [Pelv]","NPC Head [Head]","NPC Neck [Neck]"};
            float best=std::numeric_limits<float>::max();
            for(const auto& name:nodes){
                if(auto* obj=root->GetObjectByName(name)){
                    const float distance=tip.GetSquaredDistance(obj->world.translate);
                    if(distance<best){best=distance;point=obj->world.translate;}
                }
            }
        }
        auto toward=player->GetPosition()+Point{0,0,.67f*player->GetHeight()}-point;
        if(toward.Unitize()>0.f)point+=toward*10.f;
        Spawn(player,touch,point,{},.145f);
        if(index==4){
            // Align the X to the target plane even when aiming at a fallen actor.
            auto right=Point{0,0,1}.Cross(toward);
            if(right.Unitize()<.001f)right=Point{1,0,0};
            const auto up=toward.Cross(right);
            RE::NiMatrix3 rotation;
            rotation.entry[0][0]=right.x;rotation.entry[1][0]=right.y;rotation.entry[2][0]=right.z;
            rotation.entry[0][1]=-toward.x;rotation.entry[1][1]=-toward.y;rotation.entry[2][1]=-toward.z;
            rotation.entry[0][2]=up.x;rotation.entry[1][2]=up.y;rotation.entry[2][2]=up.z;
            Spawn(player,cut,point,rotation,.17f);
            Sound(5,point);
        }
    }
};
}
