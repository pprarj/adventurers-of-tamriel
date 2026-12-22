#pragma once
#include "FlurryHits.h"
#include "TrueDirectionalMovement/TrueDirectionalMovementAPI.h"

namespace FlurryContact {
inline TDM_API::IVTDM2* tdm{};
inline RE::ActorHandle aimed{};
inline void FindLockAPI(){
    const auto module=GetModuleHandleW(L"TrueDirectionalMovement.dll");
    const auto request=module?reinterpret_cast<TDM_API::_RequestPluginAPI>(GetProcAddress(module,"RequestPluginAPI")):nullptr;
    if(request)tdm=static_cast<TDM_API::IVTDM2*>(request(TDM_API::InterfaceVersion::V2));
}
struct Aim {
    RE::NiPoint3 chest,origin,direction;
    bool first{};
};
inline Aim ReadAim(RE::PlayerCharacter* player){
    auto* camera=RE::PlayerCamera::GetSingleton();
    const bool first=camera&&camera->IsInFirstPerson();
    // The third-person camera may orbit behind a shoulder or face the actor.
    // Use the character's gameplay aim for that view and the live view axis for 1P.
    const float yaw=player->GetAimHeading(),pitch=player->GetAimAngle();
    const float cp=std::cos(pitch);
    const auto chest=player->GetPosition()+RE::NiPoint3{0,0,.67f*player->GetHeight()};
    Aim aim{chest,chest,
            {cp*std::sin(yaw),cp*std::cos(yaw),-std::sin(pitch)},first};
    if(first&&camera->cameraRoot){
        auto& transform=camera->cameraRoot->world;
        auto& rotation=transform.rotate.entry;
        RE::NiPoint3 forward{rotation[0][1],rotation[1][1],rotation[2][1]};
        auto origin=RE::PlayerCamera::GetActiveCameraPosition();
        if(forward.Unitize()>.95f&&origin.GetDistance(player->GetPosition())<210.f){
            aim.origin=origin;aim.direction=forward;
        }
    }
    return aim;
}
// Why a target is not eligible, or nullptr when it is.
inline const char* Ineligible(RE::PlayerCharacter* player,RE::Actor* target){
    if(!target)return "none";
    if(target==player)return "player";
    if(!target->Is3DLoaded())return "no-3d";
    if(target->IsDeleted()||target->IsDisabled())return "disabled";
    if(target->IsDead())return "dead";
    if(target->IsGhost())return "ghost";
    if(target->IsPlayerTeammate())return "teammate";
    if(target->GetParentCell()!=player->GetParentCell() &&
       (!player->GetWorldspace()||target->GetWorldspace()!=player->GetWorldspace()))return "other-cell";
    auto* base=target->GetActorBase();
    if(!base)return "no-base";
    if(base->IsInvulnerable())return "invulnerable";
    if(!(target->AsActorValueOwner()->GetActorValue(RE::ActorValue::kHealth)>0.f))return "no-health";
    return nullptr;
}
inline bool Eligible(RE::PlayerCharacter* player,RE::Actor* target){return !Ineligible(player,target);}
// The parts of one Score, kept for the miss line (Fase 22 etapa 34).
struct Why {
    const char* stop{"ok"};
    int points{};
    float nearest{-1.f},along{},perpendicular{},best{-1.f};
    bool direct{};
    int sight{-1};
};
inline float Score(RE::PlayerCharacter* player,RE::Actor* target,const Aim& aim,bool picked,Why* why=nullptr){
    Why local;Why& w=why?*why:local;
    if(const char* reason=Ineligible(player,target)){w.stop=reason;return -1.f;}
    auto* root=target->Get3D(false);
    if(!root){w.stop="no-root";return -1.f;}
    float best=-1.f;
    auto consider=[&](RE::NiPoint3 point){
        const auto delta=point-aim.origin;
        const float distance=point.GetDistance(aim.chest);
        ++w.points;
        const float along=delta.Dot(aim.direction);
        if(w.nearest<0||distance<w.nearest){w.nearest=distance;w.along=along;w.perpendicular=(delta-aim.direction*along).Length();}
        if(!(distance<=FlurryHits::reach))return;
        // A current engine pick already resolved the reticle onto the model.
        // In 3P still reject a target clearly behind the character's attack.
        const bool direct=picked&&(aim.first||along>=-.1f*distance);
        float score=direct ? distance/FlurryHits::reach :
            FlurryHits::AimScore(along,(delta-aim.direction*along).Length(),distance);
        if(score>=0 && (best<0||score<best)){best=score;w.direct=direct;}
    };
    static const std::array<RE::BSFixedString,7> nodes{
        "NPC Spine2 [Spn2]","NPC Spine [Spn0]","NPC Pelvis [Pelv]","NPC Head [Head]",
        "NPC L Calf [LClf]","NPC R Calf [RClf]","NPC Neck [Neck]"};
    bool found=false;
    for(const auto& name:nodes){
        if(auto* bone=root->GetObjectByName(name)){consider(bone->world.translate);found=true;}
    }
    if(!found){consider(root->worldBound.center);consider(target->GetLookingAtLocation());}
    w.best=best;
    if(best<0){w.stop=w.nearest>FlurryHits::reach?"reach":"cone";return -1.f;}
    bool extra{};
    // For a first-person direct pick the engine has already traced the visible
    // collider. The AI LOS endpoint may be above a ragdoll under furniture.
    if(!(picked&&aim.first)){
        w.sight=player->HasLineOfSight(target,extra)?1:0;
        if(!w.sight){w.stop="sight";return -1.f;}
    }
    return best;
}
// One miss line per contact: the reticle's actor and the nearest high actor,
// each with the part of the Score that refused it.
inline std::string Explain(RE::PlayerCharacter* player,RE::Actor* target,const Aim& aim,bool picked){
    if(!target)return "none";
    Why w;const float score=Score(player,target,aim,picked,&w);
    return fmt::format("{:08X} score={:.2f} stop={} points={} nearest={:.1f} along={:.1f} perp={:.1f} direct={} sight={} ai={} hostile={} distance={:.1f}",
        target->GetFormID(),score,w.stop,w.points,w.nearest,w.along,w.perpendicular,w.direct,w.sight,target->IsAIEnabled(),
        target->IsHostileToActor(player),target->GetPosition().GetDistance(player->GetPosition()));
}
inline RE::Actor* NearestOther(RE::PlayerCharacter* player){
    RE::Actor* nearest{};float best=330.f;
    if(auto* lists=RE::ProcessLists::GetSingleton())lists->ForEachHighActor([&](RE::Actor* a){
        if(a&&a!=player){const float d=a->GetPosition().GetDistance(player->GetPosition());if(d<best){best=d;nearest=a;}}
        return RE::BSContainer::ForEachResult::kContinue;});
    return nearest;
}
inline RE::ActorHandle Select(RE::PlayerCharacter* player){
    const auto aim=ReadAim(player);
    RE::NiPointer<RE::TESObjectREFR> picked;
    if(auto* picker=RE::CrosshairPickData::GetSingleton())picked=picker->GetActiveTarget().get();
    if(tdm&&tdm->GetTargetLockState()){
        auto locked=tdm->GetCurrentTarget().get();
        return Score(player,locked.get(),aim,locked&&picked.get()==locked.get())>=0?locked->GetHandle():RE::ActorHandle{};
    }
    if(auto* actor=picked?picked->As<RE::Actor>():nullptr;Score(player,actor,aim,true)>=0)
        return actor->GetHandle();
    RE::ActorHandle best{};
    float bestScore=2.f;
    if(auto previous=aimed.get()){
        const float score=Score(player,previous.get(),aim,false);
        if(score>=0){best=aimed;bestScore=score-.08f;}
    }
    if(auto* lists=RE::ProcessLists::GetSingleton()){
        lists->ForEachHighActor([&](RE::Actor* actor){
            if(actor&&actor!=player&&actor->GetPosition().GetDistance(player->GetPosition())<330.f&&actor->IsHostileToActor(player)){
                float score=Score(player,actor,aim,false);
                if(score>=0&&score<bestScore){bestScore=score;best=actor->GetHandle();}
            }
            return RE::BSContainer::ForEachResult::kContinue;
        });
    }
    return best;
}
inline float WeaponBase(RE::PlayerCharacter* player,bool left){
    auto* item=player->GetEquippedObject(left);
    auto* sword=item?item->As<RE::TESObjectWEAP>():nullptr;
    return sword&&sword->IsOneHandedSword()?float(sword->GetAttackDamage()):0.f;
}
inline RE::NiPointer<RE::Actor> Apply(RE::PlayerCharacter* player,std::size_t index,FlurryHits::Hand hand){
    aimed=Select(player);
    auto target=aimed.get();
    if(!target){
        const auto aim=ReadAim(player);
        auto* picker=RE::CrosshairPickData::GetSingleton();
        auto ref=picker?picker->GetActiveTarget().get():RE::NiPointer<RE::TESObjectREFR>{};
        SKSE::log::info("contact {} miss view={} aim=({:.2f},{:.2f},{:.2f}) reticle={:08X} lock={}",index+1,
            aim.first?"1P":"3P",aim.direction.x,aim.direction.y,aim.direction.z,ref?ref->GetFormID():0,tdm&&tdm->GetTargetLockState());
        auto* reticleActor=ref?ref->As<RE::Actor>():nullptr;
        auto* closest=NearestOther(player);
        SKSE::log::info("contact {} why reticle=[{}] nearest=[{}]",index+1,Explain(player,reticleActor,aim,true),
            closest&&closest!=reticleActor?Explain(player,closest,aim,false):std::string(closest?"same":"none"));
        return {};
    }
    const float amount=FlurryHits::Amount(hand,WeaponBase(player,false),WeaponBase(player,true));
    if(amount<=0)return {};
    auto* hp=target->AsActorValueOwner();
    const float before=hp->GetActorValue(RE::ActorValue::kHealth);
    if(!(before>0.f))return {};
    target->DoDamage(amount,player,false);
    const float after=hp->GetActorValue(RE::ActorValue::kHealth);
    if(after<before&&after>0.f&&!target->AsActorState()->IsBleedingOut()&&!target->IsInRagdollState()&&!target->IsDead()&&!target->IsInCombat())target->StartCombat(player);
    SKSE::log::info("contact {} target={:08X} base={:.2f} HP={:.2f}->{:.2f} delta={:.2f} bleeding={} ragdoll={}",index+1,target->GetFormID(),amount,before,after,before-after,target->AsActorState()->IsBleedingOut(),target->IsInRagdollState());
    return after<before ? target : RE::NiPointer<RE::Actor>{};
}
}

