#include "Skills/StormfireLunge/StormfireLunge.h"

#include "Skills/Backstab/ControlLease.h"
#include "Skills/Pose/FullPose14.h"
#include "Skills/Pose/Pose14.h"
#include "Skills/Pose/Resource.h"
#include "Skills/Poise.h"
#include "Skills/Skills.h"
#include "Skills/StormfireLunge/LungeEffects.h"
#include "Skills/StormfireLunge/SpinSweep.h"

#include <condition_variable>
#include <cstring>
#include <memory>

namespace {
using namespace AoT::Pose;
// The skill of the run: the Stormfire Lunge, or the Thunder Lunge - the same
// lunge with no spin (D1677). Set by Start before any notice of that start.
std::atomic<AoT::Skills::Id> skill{AoT::Skills::Id::StormfireLunge};
// The approved list (D1213): 1.5x the sword on the thrust, 15 fire on the spin.
constexpr float thrustScale = 1.5f;
constexpr float spinFire = 15.f;
// The resistance cap of the engine for fire (fPlayerMaxResistance default).
constexpr float maxResistance = 85.f;
using Clock = std::chrono::steady_clock;
using Player = RE::PlayerCharacter;
using Point = RE::NiPoint3;
using Control = RE::UserEvents::USER_EVENT_FLAG;
constexpr unsigned frames = 32;
constexpr float last = (frames-1)/30.f;
constexpr float recovery = .13f;
constexpr unsigned windupSlot = 33, firstSpinSlot = 34, spinFrames = 19;
constexpr unsigned spinSamples = spinFrames+2;
constexpr float landingTime = 8.f/60.f, spinTime = spinFrames/60.f;
constexpr float windupTime = .45f*landingTime;
constexpr float sampleRate = 180.f;
constexpr float windupPose = windupSlot/sampleRate;
constexpr float firstSpinPose = firstSpinSlot/sampleRate;
constexpr float lastSpinPose = (firstSpinSlot+spinFrames)/sampleRate;
constexpr float airbornePose = 7.f/sampleRate;
static_assert(firstSpinSlot+spinFrames<Pose14::frames);
// The preview's JSON defaults, compiled in (D1213): the range grows with the
// Strength Matters STR when that mod is installed, and is the base without it.
struct TravelSettings {
    float baseRange = 2.60f;
    float rangePerStrength = .0015f;
    float maxRange = 3.05f;
    float speed = 4.5f;
};
constexpr TravelSettings settings{};
float rangeMultiplier{}, playbackRate{};
RE::TESQuest* strengthQuest{};

std::optional<float> ReadStrength(){
    if(!strengthQuest || settings.rangePerStrength==0.f)return {};
    auto* vm=RE::BSScript::Internal::VirtualMachine::GetSingleton();
    auto* handles=vm ? vm->GetObjectHandlePolicy() : nullptr;
    if(!handles)return {};
    auto handle=handles->GetHandleForObject(RE::FormType::Quest,strengthQuest);
    RE::BSTSmartPointer<RE::BSScript::Object> script;
    if(!vm->FindBoundObject(handle,"SM_MainQuestScript",script) || !script)return {};
    // These autos are returned directly by SM's API_IsInitialized, API_IsEnabled and API_GetStrength.
    RE::BSScript::Variable initialized,enabled,strength;
    if(!vm->GetPropertyValue(script,"IsInitialized",initialized) || !initialized.IsBool() || !initialized.GetBool() ||
       !vm->GetPropertyValue(script,"SystemEnabled",enabled) || !enabled.IsBool() || !enabled.GetBool() ||
       !vm->GetPropertyValue(script,"EffectiveStrength",strength) || !strength.IsFloat())return {};
    const float value=strength.GetFloat();
    if(!std::isfinite(value) || value<0.f)return {};
    return value;
}
struct Frame {
    Pose14::Joint bones[Pose14::bones];
    Point guard, tip;
    float travel;
};
static_assert(sizeof(Frame) == 700*sizeof(float));
Frame banks[2][frames];
struct SightFrame {
    Pose14::Joint bones[Pose14::bones];
    Point guard, tip;
};
static_assert(sizeof(SightFrame)==699*sizeof(float));
SightFrame firstPersonBanks[2][frames];
SightFrame spinBanks[2][2][spinSamples];
// The clip image the pose engine plays, built once from the four banks and
// copied into the shared buffer on each start (D1214).
std::unique_ptr<Pose14::Joint[][Pose14::frames][Pose14::bones]> image;
bool loaded{};
std::atomic_bool active{}, queued{};
std::atomic_uint generation{};
std::condition_variable_any wake;
std::mutex mutex;
std::jthread timer;
ControlLease movement;
ControlLease spinLook;
LungeEffects::Travel effects;
LungeEffects::FireSweep fire;
Clock::time_point started, stopping;
Point origin, forward, right, lastTip;
bool bound{}, recovering{}, haveTip{};
bool withSpin{}, spinning{}, firstPerson{}, turningCamera{}, spinStarted{};
unsigned advanceTicks{};
// D1966: why the lunge stopped early on terrain, with no contact (no cost then).
const char* terrainStop{};
std::string terrainDetail;
unsigned sex;
float scale, heldPose, contactPose, spinHeading;
RE::TESObjectCELL* startCell{};
RE::FormID swordID{};
RE::ActorHandle openingTarget;
Point openingAnchor;
unsigned checkedSpinFrames{};
std::vector<RE::FormID> sweepVictims;
// D1946: what one use did, for the use line at its end.
RE::FormID useTarget{};
std::vector<RE::FormID> useVictims;
float useDamage{};

RE::TESObjectWEAP* Sword(Player* player){
    auto* item=player ? player->GetEquippedObject(false) : nullptr;
    auto* weapon=item ? item->As<RE::TESObjectWEAP>() : nullptr;
    return weapon && weapon->IsOneHandedSword() ? weapon : nullptr;
}
bool MenuReady(){
    auto* ui=RE::UI::GetSingleton();
    auto* map=RE::ControlMap::GetSingleton();
    return ui && map && !ui->GameIsPaused() && !ui->IsItemMenuOpen() &&
        !ui->IsMenuOpen(RE::Console::MENU_NAME) && !ui->IsMenuOpen(RE::DialogueMenu::MENU_NAME) &&
        !ui->IsMenuOpen(RE::TweenMenu::MENU_NAME) && map->GetRuntimeData().textEntryCount==0 &&
        map->IsFightingControlsEnabled();
}
bool Ready(Player* player){
    return player && player->GetCharController() && player->Is3DLoaded() && !player->IsDead() &&
        !player->IsOnMount() && !player->AsActorState()->IsSwimming() && !player->IsStaggering() &&
        !player->IsInRagdollState() && player->AsActorState()->IsWeaponDrawn();
}
void ReleaseSpinLook(Player* p){
    if(turningCamera && p && p->GetParentCell()==startCell)p->SetHeading(spinHeading);
    turningCamera=false;
    const auto flags=spinLook.Release();
    if(auto* map=RE::ControlMap::GetSingleton();map && flags)
        map->ToggleControls(static_cast<Control>(flags),true,false);
}
void StopRun(const char* reason){
    if(!active.exchange(false))return;
    AoT::Skills::Poise::Release(skill);
    effects.End();
    auto* p=Player::GetSingleton();
    ReleaseSpinLook(p);
    if(p)SKSE::log::info("StormfireLunge | end {} actual travel={:.1f} full range={:.1f} movement updates={}",reason,(p->GetPosition()-origin).Dot(forward),banks[sex][31].travel*scale*rangeMultiplier,advanceTicks);
    // D1967: a terrain stop without contact is a cut, even when the recovery pose completes.
    const bool cutByTerrain=terrainStop && std::string_view(reason)=="complete";
    AoT::Skills::LogEnd(skill,useTarget,static_cast<std::uint32_t>(useVictims.size()),useDamage,cutByTerrain?terrainStop:reason,
        p?fmt::format("travel={:.1f}{}{}",(p->GetPosition()-origin).Dot(forward),terrainDetail.empty()?"":" ",terrainDetail):std::string{});
    FullPose14::Reset();
    const auto flags=movement.Release();
    if(auto* map=RE::ControlMap::GetSingleton();map && flags)map->ToggleControls(static_cast<Control>(flags),true,false);
    ++generation;
}
void Recover(Player* p,float poseTime,const char* why){
    effects.End();
    heldPose=poseTime;
    stopping=Clock::now();
    recovering=true;
    SKSE::log::info("StormfireLunge | recovery {} pose frame={:.1f} travel={:.1f}{}{}",why,poseTime*sampleRate,(p->GetPosition()-origin).Dot(forward),terrainDetail.empty()?"":" ",terrainDetail);
}
float Ease(float fraction){
    const float u=std::clamp(fraction,0.f,1.f);
    return u*u*(3.f-2.f*u);
}
Point ToWorld(Point local,Player* p){
    return p->GetPosition()+(right*local.x+forward*local.y+Point{0,0,local.z})*scale;
}
struct Sight {
    Point eye, lateral, aim, up;
    Point At(Point local) const { return eye+(lateral*local.x+aim*local.y+up*local.z)*scale; }
};
Sight ReadSight(Player* p,RE::PlayerCamera* camera){
    if(camera->cameraRoot){
        const auto eye=RE::PlayerCamera::GetActiveCameraPosition();
        if(eye.GetDistance(p->GetPosition())<210.f){
            const auto& axes=camera->cameraRoot->world.rotate;
            return {eye,axes*Point{1,0,0},axes*Point{0,1,0},axes*Point{0,0,1}};
        }
    }
    const float pitch=p->GetAimAngle();
    const auto aim=forward*std::cos(pitch)-Point{0,0,std::sin(pitch)};
    return {p->GetPosition()+Point{0,0,.88f*p->GetHeight()},right,aim,right.Cross(aim)};
}
void ApplySpinDamage(Player* p,RE::TESObjectWEAP* weapon,unsigned endFrame,const Sight& poseSpace);
void ApplySpinArea(Player* p);
void TickSpin(Player* p,RE::TESObjectWEAP* weapon,Clock::time_point now){
    const float elapsed=std::chrono::duration<float>(now-stopping).count();
    if(elapsed<landingTime){
        if(contactPose<airbornePose){
            // A close hit can happen before takeoff. Use the grounded entry.
            FullPose14::SetTransition(contactPose,firstSpinPose,Ease(elapsed/landingTime));
        }else if(elapsed<windupTime){
            FullPose14::SetTransition(contactPose,windupPose,Ease(elapsed/windupTime));
        }else{
            FullPose14::SetTransition(windupPose,firstSpinPose,Ease((elapsed-windupTime)/(landingTime-windupTime)));
        }
        return;
    }

    const float progress=std::clamp((elapsed-landingTime)/spinTime,0.f,1.f);
    FullPose14::SetTime(std::lerp(firstSpinPose,lastSpinPose,progress),1.f);
    if(!spinStarted){
        spinHeading=p->GetAngleZ();
        spinStarted=true;
        turningCamera=firstPerson;
        if(auto* map=RE::ControlMap::GetSingleton();map&&turningCamera){
            std::uint32_t enabled{},stored{};
            map->GetControlsState(enabled,stored);
            const auto flags=spinLook.Acquire(enabled,static_cast<unsigned>(Control::kLooking));
            if(flags)map->ToggleControls(static_cast<Control>(flags),false,false);
        }
    }
    constexpr float tau=2.f*std::numbers::pi_v<float>;
    const float turn=tau*(.45f*progress+.55f*Ease(progress));
    const float yaw=firstPerson?std::fmod(spinHeading+turn+tau,tau):p->GetAngleZ();
    if(firstPerson)p->SetHeading(yaw);

    const float sample=progress*spinFrames;
    const unsigned index=std::min(static_cast<unsigned>(sample),spinFrames-1);
    const float fraction=sample-index;
    const auto& bank=spinBanks[firstPerson?1:0][sex];
    const auto& from=bank[index+1];
    const auto& to=bank[index+2];
    const auto guard=from.guard+(to.guard-from.guard)*fraction;
    const auto tip=from.tip+(to.tip-from.tip)*fraction;
    const Point side{std::cos(yaw),-std::sin(yaw),0};
    const Point heading{std::sin(yaw),std::cos(yaw),0};
    Sight poseSpace{p->GetPosition(),side,heading,{0,0,1}};
    if(firstPerson){
        auto eye=RE::PlayerCamera::GetActiveCameraPosition();
        if(eye.GetDistance(p->GetPosition())>=210.f)
            eye=p->GetPosition()+Point{0,0,.88f*p->GetHeight()};
        const auto pitch=p->GetAimAngle();
        const auto aim=heading*std::cos(pitch)-Point{0,0,std::sin(pitch)};
        poseSpace={eye,side,aim,side.Cross(aim)};
    }
    fire.Advance(p,poseSpace.At(guard),poseSpace.At(tip),elapsed-landingTime);
    const Sight combatSpace{p->GetPosition(),{std::cos(spinHeading),-std::sin(spinHeading),0},
                            {std::sin(spinHeading),std::cos(spinHeading),0},{0,0,1}};
    ApplySpinDamage(p,weapon,static_cast<unsigned>(sample),combatSpace);
    if(progress>=1.f){
        ReleaseSpinLook(p);
        ApplySpinArea(p);
        SKSE::log::info("StormfireLunge | spin complete view={} fire pulses={} sweep targets={}",firstPerson?"1P":"3P",fire.pulses,sweepVictims.size());
        spinning=false;
        Recover(p,lastSpinPose,"spin complete");
    }
}
struct Hit { bool blocked{}; RE::ActorHandle actor{}; float fraction{1}; float normalZ{}; Point point{}; };
Hit Trace(Player* p,Point a,Point b,RE::COL_LAYER layer=RE::COL_LAYER::kProjectile){
    auto* cell=p->GetParentCell();
    auto* world=cell ? cell->GetbhkWorld() : nullptr;
    auto* physics=world ? world->GetWorld1() : nullptr;
    if(!physics)return {true};
    RE::CFilter filter{};
    p->GetCharController()->GetCollisionFilterInfo(filter);
    filter.SetCollisionLayer(layer);
    filter.SetNoCollision(false);
    const float u=RE::bhkWorld::GetWorldScale();
    RE::hkpWorldRayCastInput in{};
    in.from.quad=_mm_setr_ps(a.x*u,a.y*u,a.z*u,0);
    in.to.quad=_mm_setr_ps(b.x*u,b.y*u,b.z*u,0);
    in.filterInfo=filter;
    in.enableShapeCollectionFilter=true;
    RE::hkpWorldRayCastOutput out{};
    out.Reset();
    world->worldLock.LockForRead();
    physics->CastRay(in,out);
    Hit hit;
    if(out.HasHit() && out.rootCollidable){
        auto* ref=RE::TESHavokUtilities::FindCollidableRef(*out.rootCollidable);
        hit.blocked=ref!=p;
        hit.fraction=hit.blocked ? out.hitFraction : 1.f;
        hit.point=a+(b-a)*hit.fraction;
        alignas(16) float normal[4];
        _mm_store_ps(normal,out.normal.quad);
        hit.normalZ=normal[2];
        if(ref && ref!=p)if(auto* actor=ref->As<RE::Actor>())hit.actor=actor->GetHandle();
    }
    world->worldLock.UnlockForRead();
    return hit;
}
// Some character controllers expose a phantom with no reference on a ray hit.
// Check the visible actors along just the unobstructed part of the segment.
void ResolveActor(Player* p,Point start,Point end,Hit& hit){
    if(hit.actor.get())return;
    Point axis=end-start;
    float length=axis.Unitize();
    if(length<.01f)return;
    float nearest=length*hit.fraction;
    auto consider=[&](RE::Actor* actor){
        if(!actor||actor==p||actor->IsDisabled()||actor->IsDeleted()||actor->IsDead()||
           !actor->Is3DLoaded()||actor->GetParentCell()!=startCell||
           actor->GetPosition().GetDistance(start)>length+220.f)return;
        auto* node=actor->Get3D(false);
        static const std::array<RE::BSFixedString,4> anchors{
            "NPC Spine2 [Spn2]","NPC Pelvis [Pelv]","NPC Head [Head]","NPC Spine [Spn0]"};
        if(!node)return;
        for(auto& name:anchors){
            auto* bone=node->GetObjectByName(name);
            if(!bone)continue;
            auto offset=bone->world.translate-start;
            float along=offset.Dot(axis);
            float radius=std::clamp(16.f*actor->GetScale(),8.f,28.f);
            float cross2=(offset-axis*along).SqrLength();
            if(cross2>radius*radius||along<0.f)continue;
            float entry=std::max(0.f,along-std::sqrt(radius*radius-cross2));
            if(entry>nearest+.1f)continue;
            bool extra{};
            if(!p->HasLineOfSight(actor,extra))continue;
            hit.blocked=true; hit.actor=actor->GetHandle(); nearest=entry;
            hit.fraction=std::clamp(entry/length,0.f,1.f);
            hit.point=start+axis*(length*hit.fraction);
        }
    };
    if(auto* list=RE::ProcessLists::GetSingleton()){
        list->ForEachHighActor([&](RE::Actor* actor){
            consider(actor);return RE::BSContainer::ForEachResult::kContinue;
        });
    }
}
bool CanDamage(Player* p,RE::Actor* actor){
    return actor&&actor!=p&&!actor->IsDead()&&!actor->IsGhost()&&!actor->IsPlayerTeammate();
}
// D1947: a lunge that passes close beside a hostile actor hits it. The blade
// rays above are lines and the body probes reach 17 units off the axis, so an
// enemy one step to the side was passed without a test. Every tick, a hostile
// actor whose body lies within the lunge's lateral reach, between the chest
// and the blade tip along the lunge axis, is a contact.
constexpr float lateralReach = 46.f;
constexpr float behindReach = 10.f;
constexpr float heightReach = 110.f;
void ProximityContact(Player* p,const Point& tip,Hit& hit){
    if(hit.blocked)return;
    const auto feet=p->GetPosition();
    const float reach=std::max((tip-feet).Dot(forward),0.f)+8.f*scale;
    RE::Actor* best{};
    float bestAlong=1e9f;
    Point bestPoint{};
    if(auto* list=RE::ProcessLists::GetSingleton()){
        list->ForEachHighActor([&](RE::Actor* actor){
            if(!CanDamage(p,actor)||actor->IsDisabled()||actor->IsDeleted()||!actor->Is3DLoaded()||
               actor->GetParentCell()!=startCell||!actor->IsHostileToActor(p))
                return RE::BSContainer::ForEachResult::kContinue;
            auto* root=actor->Get3D(false);
            if(!root)return RE::BSContainer::ForEachResult::kContinue;
            const auto center=root->worldBound.center;
            const auto d=center-feet;
            const float along=d.Dot(forward);
            const float body=std::clamp(.45f*root->worldBound.radius,14.f,60.f);
            const float side=std::abs(d.Dot(right))-body;
            if(along<-behindReach*scale||along>reach+body||side>lateralReach*scale||
               std::abs(actor->GetPosition().z-feet.z)>heightReach*scale)
                return RE::BSContainer::ForEachResult::kContinue;
            bool extra{};
            if(along<bestAlong&&p->HasLineOfSight(actor,extra)){
                best=actor;bestAlong=along;bestPoint=center;
            }
            return RE::BSContainer::ForEachResult::kContinue;
        });
    }
    if(!best)return;
    hit.blocked=true;hit.actor=best->GetHandle();hit.point=bestPoint;hit.fraction=0.f;
    SKSE::log::info("StormfireLunge | proximity contact target={:08X} along={:.1f} side={:.1f}",
        best->GetFormID(),bestAlong,(bestPoint-feet).Dot(right));
}
// D1862: measurement for the next round. Logs the closest damageable actor
// ahead of the lunge: distance along the lunge axis from the body and from the
// blade tip, and the lateral offset from the axis.
void Nearest(Player* p,const Point& tip,const char* when){
    RE::Actor* best{};
    float bestAlong{},bestSide{},bestDistance=1e9f;
    if(auto* list=RE::ProcessLists::GetSingleton()){
        list->ForEachHighActor([&](RE::Actor* actor){
            if(CanDamage(p,actor)&&actor->Is3DLoaded()&&actor->GetParentCell()==startCell){
                const auto d=actor->GetPosition()-p->GetPosition();
                const float distance=std::sqrt(d.x*d.x+d.y*d.y);
                if(distance<bestDistance){best=actor;bestDistance=distance;bestAlong=d.Dot(forward);bestSide=d.Dot(right);}
            }
            return RE::BSContainer::ForEachResult::kContinue;
        });
    }
    if(!best){SKSE::log::info("StormfireLunge | nearest {} none",when);return;}
    SKSE::log::info("StormfireLunge | nearest {} target={:08X} along body={:.1f} along tip={:.1f} side={:.1f} distance={:.1f} hostile={}",
        when,best->GetFormID(),bestAlong,(best->GetPosition()-tip).Dot(forward),bestSide,bestDistance,best->IsHostileToActor(p));
}
bool Damage(Player* p,RE::Actor* actor,float amount,const char* stage){
    auto* values=actor->AsActorValueOwner();
    const float before=values->GetActorValue(RE::ActorValue::kHealth);
    if(amount<=0 || before<=0)return false;
    actor->DoDamage(amount,p,false);
    const float after=values->GetActorValue(RE::ActorValue::kHealth);
    const bool damaged=after<before;
    if(damaged){
        useDamage+=before-after;
        if(std::ranges::find(useVictims,actor->GetFormID())==useVictims.end())useVictims.push_back(actor->GetFormID());
    }
    if(damaged && after>0 && !actor->IsDead() && !actor->IsInCombat() &&
       !actor->IsInRagdollState() && !actor->AsActorState()->IsBleedingOut())actor->StartCombat(p);
    SKSE::log::info("StormfireLunge | {} target={:08X} amount={:.1f} HP={:.1f}->{:.1f} delta={:.1f}",
        stage,actor->GetFormID(),amount,before,after,before-after);
    return damaged;
}

void ApplySpinDamage(Player* p,RE::TESObjectWEAP* weapon,unsigned endFrame,const Sight& poseSpace){
    endFrame=std::min(endFrame,spinFrames);
    if(endFrame<=checkedSpinFrames)return;
    const auto& bank=spinBanks[0][sex];
    std::array<SpinSweep::Slice<Point>,spinFrames> slices;
    unsigned count=0;
    // Consume every crossed blade interval, including frames skipped by the game loop.
    for(unsigned i=checkedSpinFrames;i<endFrame;++i){
        const auto& a=bank[i+1];
        const auto& b=bank[i+2];
        slices[count++]={poseSpace.At(a.guard),poseSpace.At(a.tip),poseSpace.At(b.tip),poseSpace.At(b.guard)};
    }
    checkedSpinFrames=endFrame;
    std::vector<RE::ActorHandle> candidates;
    const auto opened=openingTarget.get();
    const auto touches=[&](RE::Actor* actor,const Point& anchor,float tolerance){
        for(unsigned i=0;i<count;++i){
            if(!SpinSweep::Reaches(slices[i],anchor,tolerance))continue;
            const Point center{poseSpace.eye.x,poseSpace.eye.y,slices[i].fromGuard.z};
            const auto wall=Trace(p,center,anchor);
            const auto blocker=wall.actor.get();
            if(!wall.blocked || blocker.get()==actor)return true;
            if(!blocker && wall.fraction>.87f){
                bool extra{};
                if(p->HasLineOfSight(actor,extra))return true;
            }
        }
        return false;
    };
    const auto consider=[&](RE::Actor* actor){
        if(!CanDamage(p,actor)||actor->IsDisabled()||actor->IsDeleted()||
           actor->GetParentCell()!=startCell||actor->GetPosition().GetDistance(poseSpace.eye)>155.f*scale+32.f||
           std::ranges::find(sweepVictims,actor->GetFormID())!=sweepVictims.end())return;
        auto* root=actor->Get3D(false);
        if(!root)return;
        const float tolerance=std::clamp(17.f*actor->GetScale(),9.f,32.f)+5.f*scale;
        // The thrust is slightly longer than the sweep at its forward endpoint.
        // Allow a small margin at the recorded contact as it moves with this actor.
        if(actor==opened.get() && touches(actor,actor->GetPosition()+openingAnchor,tolerance+6.f*scale)){
            candidates.push_back(actor->GetHandle());
            return;
        }
        static const std::array<RE::BSFixedString,5> anchors{
            "NPC Spine2 [Spn2]","NPC Spine1 [Spn1]","NPC Spine [Spn0]","NPC Neck [Neck]","NPC Pelvis [Pelv]"};
        bool humanoidAnchor=false;
        for(const auto& name:anchors){
            if(auto* bone=root->GetObjectByName(name)){
                humanoidAnchor=true;
                if(touches(actor,bone->world.translate,tolerance)){
                    candidates.push_back(actor->GetHandle());
                    return;
                }
            }
        }
        if(!humanoidAnchor && touches(actor,root->worldBound.center,tolerance))
            candidates.push_back(actor->GetHandle());
    };
    if(opened)consider(opened.get());
    if(auto* list=RE::ProcessLists::GetSingleton()){
        list->ForEachHighActor([&](RE::Actor* actor){
            if(actor!=opened.get())consider(actor);
            return RE::BSContainer::ForEachResult::kContinue;
        });
    }
    (void)weapon;
    for(const auto& handle:candidates){
        const auto actor=handle.get();
        if(!CanDamage(p,actor.get()))continue;
        const auto id=actor->GetFormID();
        if(std::ranges::find(sweepVictims,id)!=sweepVictims.end())continue;
        sweepVictims.push_back(id);
        // Fire damage: the target's fire resistance applies, capped (D1213).
        const float resist=std::clamp(actor->AsActorValueOwner()->GetActorValue(RE::ActorValue::kResistFire),0.f,maxResistance);
        Damage(p,actor.get(),spinFire*(1.f-resist/100.f),"spin fire");
    }
}
// D1957: the spin ends in a ring of fire. Every hostile actor around the
// player that the blade's sweep did not already burn takes the spin's fire
// once, and the log names each one ("spin area").
// D1974: 150 left the ring inside the blade's own reach (contacts at 168 along
// the axis stayed out); 260 covers the contact target and the ones beside it.
constexpr float spinAreaRadius = 260.f;
constexpr float spinAreaHeight = 110.f;
void ApplySpinArea(Player* p){
    const auto origin=p->GetPosition();
    const float radius=spinAreaRadius*scale;
    std::vector<RE::ActorHandle> ring;
    // D1974: the log counts every filter, so a ring of zero says which one emptied it.
    unsigned hostile=0,swept=0,outside=0,hidden=0;
    float nearest=-1.f;
    if(auto* list=RE::ProcessLists::GetSingleton()){
        list->ForEachHighActor([&](RE::Actor* actor){
            if(!CanDamage(p,actor)||actor->IsDisabled()||actor->IsDeleted()||!actor->Is3DLoaded()||
               actor->GetParentCell()!=startCell||!actor->IsHostileToActor(p))
                return RE::BSContainer::ForEachResult::kContinue;
            ++hostile;
            if(std::ranges::find(sweepVictims,actor->GetFormID())!=sweepVictims.end()){++swept;return RE::BSContainer::ForEachResult::kContinue;}
            const auto delta=actor->GetPosition()-origin;
            const float flat=std::sqrt(delta.x*delta.x+delta.y*delta.y);
            if(nearest<0.f||flat<nearest)nearest=flat;
            if(std::abs(delta.z)>spinAreaHeight*scale||flat>radius){++outside;return RE::BSContainer::ForEachResult::kContinue;}
            bool extra{};
            if(!p->HasLineOfSight(actor,extra)){++hidden;return RE::BSContainer::ForEachResult::kContinue;}
            ring.push_back(actor->GetHandle());
            return RE::BSContainer::ForEachResult::kContinue;
        });
    }
    SKSE::log::info("StormfireLunge | spin area filter hostile={} already-swept={} outside={} no-sight={} nearest={:.1f}",hostile,swept,outside,hidden,nearest);
    unsigned burned=0;
    for(const auto& handle:ring){
        const auto actor=handle.get();
        if(!CanDamage(p,actor.get()))continue;
        sweepVictims.push_back(actor->GetFormID());
        const float resist=std::clamp(actor->AsActorValueOwner()->GetActorValue(RE::ActorValue::kResistFire),0.f,maxResistance);
        if(Damage(p,actor.get(),spinFire*(1.f-resist/100.f),"spin area"))++burned;
    }
    SKSE::log::info("StormfireLunge | spin area radius={:.1f} targets={} burned={}",radius,ring.size(),burned);
}
void Contact(Player* p,RE::TESObjectWEAP* weapon,const Hit& hit,float time){
    auto actor=hit.actor.get();
    if(actor && !useTarget)useTarget=actor->GetFormID();
    const Point contactAnchor=actor ? hit.point-actor->GetPosition() : Point{};
    const bool damaged=CanDamage(p,actor.get()) && Damage(p,actor.get(),thrustScale*static_cast<float>(weapon->GetAttackDamage()),"contact");
    if(damaged)LungeEffects::Impact(p,hit.point,scale);
    const float poseTime=time/6.f;
    // D1966: an actor contact is the effect; a blade stopped by scenery is a terrain stop.
    if(actor)AoT::Skills::Commit(skill,p);
    else{terrainStop="obstacle";terrainDetail="blade-on-scenery";}
    if(withSpin && damaged){
        effects.End();
        fire={};
        spinStarted=false;
        checkedSpinFrames=0;
        sweepVictims.clear();
        openingTarget=hit.actor;
        openingAnchor=contactAnchor;
        contactPose=poseTime;
        stopping=Clock::now();
        spinning=true;
        SKSE::log::info("StormfireLunge | spin start target={:08X} contact frame={:.2f} travel={:.1f}",
            actor->GetFormID(),poseTime*sampleRate,(p->GetPosition()-origin).Dot(forward));
        return;
    }
    Recover(p,poseTime,actor?"actor":"obstacle");
}

// Move the actor and its controller together, only across the short part of
// the authored trajectory due this tick. Probe ahead of the body envelope
// and follow local ground rather than setting an endpoint at activation.
constexpr float stepUpHeight=30.f;
constexpr float stepDownDepth=40.f;
constexpr float minWalkableNormal=.6f;
const char* Advance(Player* p,float step,Hit* blocker=nullptr){
    if(step<=.001f)return nullptr;
    const auto feet=p->GetPosition();
    Point next=feet+forward*step;
    constexpr auto layer=RE::COL_LAYER::kCharController;
    const float radius=22.f*scale;
    const Point up{0,0,1};
    // D1972: the ground probe starts a low step above the feet and reaches a
    // short drop below, so a ramp or a stair step carries the lunge as it
    // carries a walk. The body rays start at the stepped height.
    const float stepUp=stepUpHeight*scale,stepDown=stepDownDepth*scale;
    auto floor=Trace(p,next+up*stepUp,next-up*stepDown,layer);
    const float dz=stepUp-floor.fraction*(stepUp+stepDown);
    const auto why=!floor.blocked?"no walkable ground":floor.actor.get()?"actor underfoot":floor.normalZ<minWalkableNormal?"slope too steep":nullptr;
    if(why){
        terrainDetail=fmt::format("ground-dz={:.1f} normal-z={:.2f} hit={}",floor.blocked?dz:-stepDown,floor.normalZ,floor.blocked);
        return why;
    }
    next.z=feet.z+dz+.3f*scale;
    for(float side:{-.8f,0.f,.8f}){
        const auto offset=right*(radius*side);
        const auto nose=forward*(radius*std::sqrt(1-side*side));
        for(float height:{15.f,57.f,100.f}){
            const auto h=up*(height*scale);
            // A ray starts at the height the body will have on the step, so the step edge is not a wall.
            const auto from=feet+offset+h+up*std::max(dz,0.f),to=next+offset+nose+h;
            auto body=Trace(p,from,to,layer);
            if(body.blocked){
                // D1861: an actor in the body's path is a contact, not a wall.
                if(blocker){ResolveActor(p,from,to,body);*blocker=body;}
                terrainDetail=fmt::format("ray-height={:.0f} side={:.1f} fraction={:.2f} ground-dz={:.1f}",height,side,body.fraction,dz);
                return "body obstructed";
            }
        }
    }
    p->SetPosition(next,true);
    ++advanceTicks;
    return nullptr;
}
void Tick(){
    auto* p=Player::GetSingleton();
    auto* w=Sword(p);
    auto* camera=RE::PlayerCamera::GetSingleton();
    if(!MenuReady()||!Ready(p)||!w||w->GetFormID()!=swordID||p->GetParentCell()!=startCell||
       !camera||camera->IsInFirstPerson()!=firstPerson||!FullPose14::MatchesView(p,firstPerson)){
        StopRun("state changed");return;
    }
    auto now=Clock::now();
    float t=std::chrono::duration<float>(now-started).count();
    if(!bound){
        if(!FullPose14::HasOutput()){
            if(t>.4f){StopRun("no graph output");AoT::Skills::Notice(skill,"failed");}
            return;
        }
        started=now; t=0; bound=true;
    }
    if(spinning){
        TickSpin(p,w,now);
        return;
    }
    if(recovering){
        float blend=1.f-std::chrono::duration<float>(now-stopping).count()/recovery;
        if(blend<=0){StopRun("complete");return;}
        FullPose14::SetTime(heldPose,Ease(blend));return;
    }
    // Recovery and graph acquisition above use real seconds. The pose and
    // travel below share the accelerated clip clock, including early contact.
    const float clipTime=std::min(t*playbackRate,last);
    float frame=clipTime*30;
    unsigned a=std::min(static_cast<unsigned>(frame),frames-2);
    float f=frame-a;
    const auto& left=banks[sex][a];const auto& next=banks[sex][a+1];
    Point tip,base;
    if(firstPerson){
        const auto& from=firstPersonBanks[sex][a];
        const auto& to=firstPersonBanks[sex][a+1];
        const auto sight=ReadSight(p,camera);
        tip=sight.At(from.tip+(to.tip-from.tip)*f);
        base=sight.At(from.guard+(to.guard-from.guard)*f);
    }else{
        tip=ToWorld(left.tip+(next.tip-left.tip)*f,p);
        base=ToWorld(left.guard+(next.guard-left.guard)*f,p);
    }
    FullPose14::SetTime(frame/180.f,std::min(clipTime/.055f,1.f));
    if(frame>=2)effects.Advance(p,base,forward,right,scale,t);
    // D1860: the blade is tested from the first frame. The authored tip is
    // already 77 units ahead at frame 0, and a target that close used to stop
    // the body before frame 3 without a blade test.
    {
        // Trace outwards from the body as well as the blade tip's previous position.
        auto chest=p->GetPosition()+Point{0,0,base.z-p->GetPosition().z};
        auto hit=Trace(p,chest,tip);
        ResolveActor(p,chest,tip,hit);
        if(!hit.blocked && haveTip && tip.GetDistance(lastTip)>.1f){
            hit=Trace(p,lastTip,tip);
            if(hit.blocked && !hit.actor.get())ResolveActor(p,lastTip,tip,hit);
        }
        ProximityContact(p,tip,hit);
        if(hit.blocked){
            Contact(p,w,hit,clipTime);return;
        }
    }
    float actual=(p->GetPosition()-origin).Dot(forward);
    float expected=std::lerp(left.travel,next.travel,f)*scale*rangeMultiplier;
    float remaining=std::clamp(expected-actual,0.f,banks[sex][31].travel*scale*rangeMultiplier);
    while(remaining>.001f){
        float step=std::min(remaining,7.f*scale);
        const auto from=p->GetPosition();
        auto hit=Trace(p,tip,tip+forward*step);
        if(hit.blocked){
            if(!hit.actor.get())ResolveActor(p,tip,tip+forward*step,hit);
            step*=hit.fraction;
        }
        Hit body;
        if(auto why=Advance(p,step,&body)){
            if(CanDamage(p,body.actor.get().get())){
                SKSE::log::info("StormfireLunge | body contact target={:08X} frame={:.2f}",body.actor.get()->GetFormID(),frame);
                Contact(p,w,body,clipTime);return;
            }
            // D1973: an enemy right ahead whose collider the ray did not resolve is still a contact.
            Hit closeHit;
            ProximityContact(p,tip,closeHit);
            if(closeHit.blocked){Contact(p,w,closeHit,clipTime);return;}
            Nearest(p,tip,"obstructed");
            terrainStop=why;
            Recover(p,clipTime/6.f,why);return;
        }
        if(hit.blocked){Contact(p,w,hit,clipTime);return;}
        tip+=p->GetPosition()-from;
        remaining-=step;
        Hit beside;
        ProximityContact(p,tip,beside);
        if(beside.blocked){Contact(p,w,beside,clipTime);return;}
    }
    haveTip=true;lastTip=tip;
    if(clipTime>=last){
        // D1966: the whole travel is the effect, with or without a hit.
        AoT::Skills::Commit(skill,p);
        Nearest(p,tip,"end of travel");Recover(p,last/6.f,"end of travel");
    }
}
// D1213 kept the preview's lunge-only key out of the Stormfire Lunge; D1677
// makes it its own skill, the Thunder Lunge: the same start, no spin on a hit.
void Start(AoT::Skills::Id id){
    auto* p=Player::GetSingleton();
    if(!p)return;
    if(active){AoT::Skills::Notice(id,"busy");return;}
    skill=id;
    if(!MenuReady()){AoT::Skills::Notice(skill,"controls");return;}
    auto* w=Sword(p);
    if(!w||!p->AsActorState()->IsWeaponDrawn()){AoT::Skills::Notice(skill,"weapon_sword");return;}
    if(!Ready(p)||p->IsInMidair()){AoT::Skills::Notice(skill,"state");return;}
    auto* camera=RE::PlayerCamera::GetSingleton();
    if(!camera||!AoT::Skills::Afford(skill,p))return;
    const bool first=camera->IsInFirstPerson();
    std::memcpy(Pose14::clips,image.get(),sizeof(Pose14::clips));
    // D1948: the camera tracks (Camera3rd, Camera Control, AnimObjectA/B) keep
    // the live graph, as in the other full-body skills: the spin turns the body,
    // never the third-person camera.
    if(!FullPose14::Begin(p,first,true)){AoT::Skills::Notice(skill,"failed");return;}
    AoT::Skills::Arm(skill);
    AoT::Skills::Poise::Hold(skill);
    firstPerson=first;
    terrainStop=nullptr;terrainDetail.clear();
    float yaw=first?p->GetAimHeading():p->GetAngleZ();
    forward={std::sin(yaw),std::cos(yaw),0};right={forward.y,-forward.x,0};
    sex=p->GetActorBase()&&static_cast<int>(p->GetActorBase()->GetSex())==1;
    origin=p->GetPosition();scale=std::clamp(p->GetScale(),.3f,3.f);swordID=w->GetFormID();startCell=p->GetParentCell();
    const auto strength=ReadStrength();
    rangeMultiplier=std::min(settings.maxRange,settings.baseRange+settings.rangePerStrength*strength.value_or(0.f));
    playbackRate=settings.speed/rangeMultiplier;
    auto* map=RE::ControlMap::GetSingleton();
    std::uint32_t enabled{},stored{};
    map->GetControlsState(enabled,stored);
    auto flags=movement.Acquire(enabled,static_cast<unsigned>(Control::kMovement)|static_cast<unsigned>(Control::kJumping));
    if(flags)map->ToggleControls(static_cast<Control>(flags),false,false);
    if(auto* controls=RE::PlayerControls::GetSingleton()){
        controls->data.moveInputVec={}; controls->data.prevMoveVec={};
    }
    haveTip=bound=recovering=spinning=false;
    useTarget=0;useVictims.clear();useDamage=0.f;
    withSpin=skill==AoT::Skills::Id::StormfireLunge;
    advanceTicks=0;
    started=Clock::now();
    FullPose14::SetTime(0,0);
    {std::lock_guard lock(mutex);active=true;}
    wake.notify_one();
    SKSE::log::info("StormfireLunge | start skill={} spin={} sword={:08X} bank={} heading={:.2f} STR={} range={:.3f} speed={:.2f} full travel={:.1f}",
        static_cast<int>(skill.load()),withSpin,swordID,sex,yaw,strength ? fmt::format("{:.1f}",*strength) : "base only",rangeMultiplier,settings.speed,banks[sex][frames-1].travel*scale*rangeMultiplier);
    SKSE::log::info("StormfireLunge | perspective={}",firstPerson?"1P":"3P");
    Nearest(p,ToWorld(banks[sex][0].tip,p),"start");
}
bool LoadBanks(){
    const auto read=[](int id,void* out,std::size_t size){
        const auto bytes=AoT::Pose::Embedded(id);
        if(bytes.size()!=size){SKSE::log::error("StormfireLunge | pose bank {} missing or wrong size ({} bytes)",id,bytes.size());return false;}
        std::memcpy(out,bytes.data(),size);
        return true;
    };
    if(!read(kStormfireThrust,banks,sizeof(banks))||!read(kStormfireSpin,spinBanks[0],sizeof(spinBanks[0]))||
       !read(kStormfireSpinFirst,spinBanks[1],sizeof(spinBanks[1]))||!read(kStormfireThrustFirst,firstPersonBanks,sizeof(firstPersonBanks)))
        return false;
    image.reset(new Pose14::Joint[4][Pose14::frames][Pose14::bones]{});
    for(unsigned s=0;s<2;++s)for(unsigned i=0;i<frames;++i)
        std::memcpy(image[s][i],banks[s][i].bones,sizeof(Frame::bones));
    for(unsigned s=0;s<2;++s)std::memcpy(image[s][32],banks[s][31].bones,sizeof(Frame::bones));
    for(unsigned view=0;view<2;++view)
        for(unsigned s=0;s<2;++s)
            for(unsigned i=0;i<spinSamples;++i)
                std::memcpy(image[view*2+s][windupSlot+i],spinBanks[view][s][i].bones,sizeof(SightFrame::bones));
    for(unsigned s=0;s<2;++s){
        for(unsigned i=0;i<frames;++i)
            std::memcpy(image[2+s][i],firstPersonBanks[s][i].bones,sizeof(SightFrame::bones));
        std::memcpy(image[2+s][frames],firstPersonBanks[s][frames-1].bones,sizeof(SightFrame::bones));
    }
    return true;
}
}

namespace AoT::StormfireLunge
{
	void OnPostPostLoad() { loaded = LoadBanks(); }

	void OnDataLoaded()
	{
		LungeEffects::Load();
		if (auto* data = RE::TESDataHandler::GetSingleton(); data && data->LookupModByName("StrengthMatters_Core.esp")) {
			strengthQuest = data->LookupForm<RE::TESQuest>(0x000001, "StrengthMatters_Core.esp");
		}
		SKSE::log::info("StormfireLunge | Strength Matters quest={}", strengthQuest != nullptr);
		FullPose14::Install();
		if (timer.joinable()) {
			return;
		}
		timer = std::jthread([](std::stop_token token) {
			while (!token.stop_requested()) {
				std::unique_lock lock(mutex);
				wake.wait(lock, token, [] { return active.load(); });
				lock.unlock();
				if (token.stop_requested()) {
					break;
				}
				if (!queued.exchange(true)) {
					auto g = generation.load();
					SKSE::GetTaskInterface()->AddTask([g] {
						if (active && g == generation) {
							Tick();
						}
						queued = false;
					});
				}
				std::this_thread::sleep_for(std::chrono::milliseconds(8));
			}
		});
	}

	void OnPreLoadGame()
	{
		++generation;
		StopRun("lifecycle");
	}

	void OnPostLoadGame() { StopRun("load-reset"); }

	void Request(Skills::Id a_id)
	{
		if (Supported()) {
			Start(a_id);
		}
	}

	void Stop(Skills::Id a_id)
	{
		if (skill == a_id) {
			StopRun("stop");
		}
	}

	bool Running(Skills::Id a_id) { return active.load() && skill == a_id; }

	bool Supported() { return loaded; }
}
