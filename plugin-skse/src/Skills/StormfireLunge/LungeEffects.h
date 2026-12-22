#pragma once
#include <RE/I/ID.h>

namespace LungeEffects {
using Point = RE::NiPoint3;
constexpr auto arc = R"(meshes\AoT\Investida\Arc.nif)";
constexpr auto burst = R"(meshes\AoT\Investida\Contact.nif)";
constexpr auto advanceSound = R"(Sound\FX\AoT\Investida\Advance.wav)";
constexpr auto contactSound = R"(Sound\FX\AoT\Investida\Contact.wav)";
constexpr auto fireTrail = R"(meshes\AoT\Investida\FireTrail.nif)";
constexpr auto fireSound = R"(Sound\FX\AoT\Investida\FireSweep.wav)";
inline RE::BSResource::ID advanceFile{}, contactFile{}, fireFile{};

inline void Load(){
    advanceFile.GenerateFromPath(advanceSound);
    contactFile.GenerateFromPath(contactSound);
    fireFile.GenerateFromPath(fireSound);
    for(auto path : {arc,burst,advanceSound,contactSound,fireTrail,fireSound,R"(textures\AoT\Investida\White.dds)"}){
        RE::BSResourceNiBinaryStream resource(path);
        if(!resource.good())SKSE::log::error("Missing effect resource: {}",path);
    }
}

inline RE::BSSoundHandle Play(const RE::BSResource::ID& file,const Point& at,RE::NiAVObject* follow=nullptr){
    RE::BSSoundHandle handle;
    if(auto* audio=RE::BSAudioManager::GetSingleton()){
        audio->GetSoundHandleByFile(handle,file,0x1A,64);
        if(handle.IsValid()){
            handle.SetPosition(at);
            if(follow)handle.SetObjectToFollow(follow);
            handle.Play();
        }
    }
    return handle;
}

inline void Channel(RE::TESObjectCELL* cell,Point at,Point end,const char* mesh=arc,float duration=.14f){
    auto along=end-at;
    const float length=along.Unitize();
    if(!cell || length<1.f)return;
    auto side=along.Cross(std::abs(along.z)<.95f ? Point{0,0,1}:Point{0,1,0});
    side.Unitize();
    const auto up=side.Cross(along);
    RE::NiMatrix3 rotation;
    rotation.entry[0][0]=side.x; rotation.entry[1][0]=side.y; rotation.entry[2][0]=side.z;
    rotation.entry[0][1]=along.x; rotation.entry[1][1]=along.y; rotation.entry[2][1]=along.z;
    rotation.entry[0][2]=up.x; rotation.entry[1][2]=up.y; rotation.entry[2][2]=up.z;
    RE::BSTempEffectParticle::Spawn(cell,duration,mesh,rotation,at,length/44.f,7,nullptr);
}

struct Travel {
    RE::BSSoundHandle rush;
    float next{};
    unsigned pulses{};
    void End(){
        if(rush.IsValid()){rush.FadeOutAndRelease(35);rush=RE::BSSoundHandle{};}
        next=0.f;
        pulses=0;
    }
    void Advance(RE::PlayerCharacter* p,Point hilt,Point forward,Point right,float scale,float elapsed){
        if(elapsed<next)return;
        auto* cell=p->GetParentCell();
        auto* root=p->Get3D(false);
        auto shoulder=p->GetPosition()+Point{0,0,95.f*scale}+right*(16.f*scale);
        static const RE::BSFixedString upperArm("NPC R UpperArm [RUar]");
        if(auto* node=root ? root->GetObjectByName(upperArm) : nullptr)shoulder=node->world.translate;
        if(!pulses){
            rush=Play(advanceFile,hilt,root);
            Channel(cell,shoulder,hilt);
        }else{
            const auto hip=p->GetPosition()+Point{0,0,65.f*scale};
            const auto source=pulses%3==1 ? shoulder : pulses%3==2 ? hip : hilt;
            const float sign=pulses%2==1 ? 1.f : -1.f;
            Channel(cell,source,source+(-forward*48.f+right*(sign*6.f)+Point{0,0,sign*7.f})*scale);
        }
        ++pulses;
        next=elapsed+.055f;
    }
};

struct FireSweep {
    float next{};
    unsigned pulses{};
    Point lastEdge{};
    void Advance(RE::PlayerCharacter* p,Point guard,Point tip,float elapsed){
        if(elapsed<next)return;
        auto* cell=p->GetParentCell();
        const auto edge=tip-guard;
        const auto center=guard+edge*.72f;
        if(pulses==0)Play(fireFile,p->GetPosition()+Point{0,0,70.f});
        else if(center.GetDistance(lastEdge)<55.f)Channel(cell,lastEdge,center,fireTrail,.115f);
        Channel(cell,guard+edge*.32f,tip,fireTrail,.115f);
        lastEdge=center;
        ++pulses;
        next=elapsed+.025f;
    }
};

inline void Impact(RE::PlayerCharacter* p,const Point& at,float scale){
    if(auto* cell=p->GetParentCell())
        RE::BSTempEffectParticle::Spawn(cell,.13f,burst,RE::NiMatrix3{},at,scale,7,nullptr);
    Play(contactFile,at);
}
}
