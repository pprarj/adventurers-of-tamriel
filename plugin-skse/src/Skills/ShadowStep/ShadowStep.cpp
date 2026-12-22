#include "Skills/ShadowStep/ShadowStep.h"

#include "OpenAnimationReplacer/OpenAnimationReplacerAPI-Animations.h"
#include "Skills/ShadowStep/AimRay.h"
#include "Skills/ShadowStep/Landing.h"
#include "Skills/Skills.h"
#include "TrueDirectionalMovement/TrueDirectionalMovementAPI.h"

#include <RE/I/ID.h>

using namespace std::chrono;
namespace {
constexpr auto skill=AoT::Skills::Id::ShadowStep;
// The OAR global of the skill: 0x840 + id in the skills plugin (D1201).
constexpr RE::FormID selectorID=0x843;
// The mod name of the OAR folder; the clip hook only touches its clips.
constexpr auto oarName="AoT - Shadow Step";
constexpr float maxRange=1500.f;
constexpr float clipDuration=.5f,blinkTime=.22f;
constexpr auto smokeMesh=R"(meshes\AoT\Skills\ShadowStep01\Smoke.nif)";
constexpr auto departureWav=R"(Sound\FX\AoT\Skills\ShadowStep01\Departure.wav)";
constexpr auto arrivalWav=R"(Sound\FX\AoT\Skills\ShadowStep01\Arrival.wav)";
OAR_API::Animations::IAnimationsInterface* oar{};
TDM_API::IVTDM2* tdm{};
RE::TESGlobal* mode{};
RE::ActorHandle targetHandle;
enum class Phase {Idle,WaitAnimation,Prepare,Verify};
Phase phase{Phase::Idle};
bool yawOwned{};
std::atomic_bool busy{},queued{};
std::atomic_uint epoch{};
std::jthread worker;
steady_clock::time_point phaseAt;
steady_clock::time_point startedAt,movedAt;
std::atomic<float> poseTime{};
std::atomic_bool poseSeen{};
bool cloudStarted{},settled{},alphaOwned{},poseActive{};
float savedAlpha{1.f};
RE::ActorHandle alphaOwner;
RE::BSResource::ID departureFile{},arrivalFile{};
RE::BSSoundHandle departureHandle,arrivalHandle;
ShadowLanding::Vec original,expected,targetAtMove;
float targetYaw{},travelled{};
const char* targetSource="none";

using GenerateFn=void (*)(RE::hkbClipGenerator*,const RE::hkbContext&,const RE::hkbGeneratorOutput**,RE::hkbGeneratorOutput&,float);
REL::Relocation<GenerateFn> previousGenerate;
void Generate(RE::hkbClipGenerator* clip,const RE::hkbContext& context,const RE::hkbGeneratorOutput** children,RE::hkbGeneratorOutput& output,float offset){
    if(busy.load(std::memory_order_acquire)&&oar&&clip->animationControl&&clip->animationControl->binding&&
       clip->animationControl->binding->animation&&std::abs(clip->animationControl->binding->animation->duration-clipDuration)<.002f){
        const auto info=oar->GetCurrentReplacementAnimationInfo(clip);
        if(std::string_view(info.modName.c_str())==oarName){
            const float t=std::clamp(poseTime.load(),0.f,clipDuration-.001f);
            clip->localTime=t;clip->animationControl->localTime=t;poseSeen.store(true,std::memory_order_release);
        }
    }
    previousGenerate(clip,context,children,output,offset);
}

ShadowLanding::Vec Point(const RE::NiPoint3& p){return {p.x,p.y,p.z};}
RE::NiPoint3 Point(ShadowLanding::Vec p){return {p.x,p.y,p.z};}
void Event(const char* name,const char* detail,float value){
    if(auto* source=SKSE::GetModCallbackEventSource()){
        SKSE::ModCallbackEvent e{RE::BSFixedString(name),RE::BSFixedString(detail),value,RE::PlayerCharacter::GetSingleton()};source->SendEvent(&e);
    }
}
void RestoreAlpha(){
    if(!alphaOwned)return;
    if(auto actor=alphaOwner.get();actor){
        const float current=actor->GetAlpha();
        const bool stillOurs=std::isfinite(current)&&std::abs(current)<.025f;
        if(stillOurs)actor->SetAlpha(savedAlpha);
        SKSE::log::info("ShadowStep | alpha-release captured={:.3f} current={:.3f} restored={}",savedAlpha,current,stillOurs);
    }
    alphaOwned=false;alphaOwner.reset();
}
void HideBriefly(RE::Actor* actor){
    const float current=actor->GetAlpha();
    if(!std::isfinite(current)||current<0.f||current>1.f)return;
    savedAlpha=current;alphaOwner=actor->GetHandle();alphaOwned=true;actor->SetAlpha(0.f);
}
void ProbeResources(){
    for(const auto* path:{smokeMesh,R"(textures\AoT\Skills\ShadowStep01\Smoke.dds)",departureWav,arrivalWav}){
        RE::BSResourceNiBinaryStream stream(path);
        if(!stream.good())SKSE::log::error("ShadowStep | missing resource {}",path);
    }
}
void Smoke(RE::Actor* actor,const RE::NiPoint3& position,const char* stage){
    RE::NiMatrix3 rotation;rotation=RE::NiPoint3{0.f,0.f,actor->GetAngleZ()};
    auto* effect=RE::BSTempEffectParticle::Spawn(actor->GetParentCell(),.85f,smokeMesh,rotation,position,1.f,7,nullptr);
    SKSE::log::info("ShadowStep | smoke stage={} spawned={}",stage,effect!=nullptr);
}
// Played by file, like the other skills (D1199): no sound descriptor record.
void Sound(const RE::BSResource::ID& file,RE::BSSoundHandle& handle,const RE::NiPoint3& position,const char* stage){
    auto* audio=RE::BSAudioManager::GetSingleton();
    bool played=false;
    if(audio){
        audio->GetSoundHandleByFile(handle,file,0x1A,64);
        if(handle.IsValid()){
            handle.SetPosition(position);
            if(auto* actor=RE::PlayerCharacter::GetSingleton();actor)handle.SetObjectToFollow(actor->Get3D(false));
            played=handle.Play();
        }
    }
    SKSE::log::info("ShadowStep | sound stage={} played={}",stage,played);
}
void Reset(const char* reason){
    const bool wasBusy=busy.exchange(false);
    // D1967: the use line; the teleport is the effect (D1966), so a cut before it costs nothing.
    if(wasBusy){const auto target=targetHandle.get();AoT::Skills::LogEnd(skill,target?target->GetFormID():0,0,0.f,reason,fmt::format("travel={:.1f}",travelled));}
    RestoreAlpha();
    if(std::string_view(reason)!="complete"){
        if(departureHandle.IsValid())departureHandle.Stop();
        if(arrivalHandle.IsValid())arrivalHandle.Stop();
    }
    if(tdm&&yawOwned){tdm->ReleaseYawControl(SKSE::GetPluginHandle());yawOwned=false;}
    if(mode)mode->value=0.f;
    phase=Phase::Idle;targetHandle.reset();poseTime.store(0.f);poseSeen.store(false);
    // The Backstab waits for this event to strike on arrival ("complete").
    if(wasBusy){SKSE::log::info("ShadowStep | finished reason={}",reason);Event("AoTShadowStepFinished",reason,travelled);}
}
void Reject(const char* code,const char* notice){SKSE::log::info("ShadowStep | rejected reason={}",code);Reset(code);AoT::Skills::Notice(skill,notice);}
RE::TESObjectWEAP* Dagger(RE::Actor* actor){
    for(bool left:{false,true})if(auto* item=actor->GetEquippedObject(left))
        if(auto* w=item->As<RE::TESObjectWEAP>();w&&w->IsOneHandedDagger())return w;
    return nullptr;
}
RE::bhkWorld* Physics(RE::Actor* actor){auto* cell=actor?actor->GetParentCell():nullptr;return cell?cell->GetbhkWorld():nullptr;}
// The first rule a target fails, or nullptr when it is valid. The text goes to
// the select line for the actor nearest the view ray.
const char* Invalid(RE::Actor* target,RE::Actor* player){
    if(!target)return "none";
    if(target==player)return "player";
    if(target->IsDead())return "dead";
    if(!target->Is3DLoaded())return "no-3d";
    if(!target->GetCharController())return "no-controller";
    if(target->IsOnMount())return "mounted";
    if(target->IsInMidair())return "midair";
    if(target->AsActorState()->IsSwimming())return "swimming";
    auto* race=target->GetRace();
    if(!race||!race->HasKeywordString("ActorTypeNPC"))return "not-npc";
    const auto distance=target->GetPosition().GetDistance(player->GetPosition());
    if(!std::isfinite(distance)||distance>maxRange)return "range";
    if(Physics(target)!=Physics(player))return "physics";
    if(target->GetWorldspace()!=player->GetWorldspace())return "worldspace";
    return nullptr;
}
bool ValidTarget(RE::Actor* target,RE::Actor* player){return Invalid(target,player)==nullptr;}
ShadowLanding::Body Body(RE::Actor* actor);
// The view ray: the camera position and the camera root's forward axis, the
// same axis the Crosscut reads in first person. Falls back to the character's
// gameplay aim from the chest when the camera reads wrong.
struct Ray {ShadowLanding::Vec origin,dir;const char* kind{"none"};};
Ray ViewRay(RE::Actor* player){
    auto* camera=RE::PlayerCamera::GetSingleton();
    if(camera&&camera->cameraRoot){
        const auto& m=camera->cameraRoot->world.rotate.entry;
        RE::NiPoint3 forward{m[0][1],m[1][1],m[2][1]};
        const auto origin=RE::PlayerCamera::GetActiveCameraPosition();
        if(forward.Unitize()>.95f&&std::isfinite(origin.x)&&origin.GetDistance(player->GetPosition())<1000.f)
            return {Point(origin),Point(forward),"camera"};
    }
    const float yaw=player->GetAimHeading(),pitch=player->GetAimAngle(),cp=std::cos(pitch);
    const auto chest=player->GetPosition()+RE::NiPoint3{0,0,.67f*player->GetHeight()};
    return {Point(chest),{cp*std::sin(yaw),cp*std::cos(yaw),-std::sin(pitch)},"aim"};
}
struct RayPick {RE::ActorHandle handle;RE::FormID id{};float along{},miss{},distance{};int candidates{},sight{-1},high{};
    // The actor closest to the ray (in front of the origin), valid or not, and why it was or was not a candidate.
    RE::FormID nearId{};float nearAlong{},nearMiss{-1.f},nearDistance{-1.f},nearZ{};const char* nearWhy{"none"};};
// The nearest valid actor the view ray passes within tolerance of; among those,
// the first the player has line of sight to (the nearest when none has).
RayPick CastAim(RE::Actor* player,const Ray& ray){
    struct Candidate {RE::Actor* actor;ShadowAim::Approach at;};
    std::vector<Candidate> found;
    const float length=maxRange+ShadowLanding::Distance(ray.origin,Point(player->GetPosition()));
    RayPick out;
    auto consider=[&](RE::Actor* a){
        if(!a||a==player)return;
        for(const auto& c:found)if(c.actor==a)return;
        ++out.high;
        const auto body=Body(a);const auto feet=Point(a->GetPosition());
        const auto at=ShadowAim::Closest(ray.origin,ray.dir,length,feet+ShadowLanding::Vec{0,0,body.radius*.5f},feet+ShadowLanding::Vec{0,0,body.height});
        const bool within=at.along>0.f&&at.miss<=ShadowAim::Tolerance(body.radius,at.along);
        const char* why=Invalid(a,player);
        if(at.along>0.f&&(out.nearMiss<0.f||at.miss<out.nearMiss)){
            out.nearId=a->GetFormID();out.nearAlong=at.along;out.nearMiss=at.miss;out.nearZ=a->GetPosition().z;
            out.nearDistance=a->GetPosition().GetDistance(player->GetPosition());out.nearWhy=why?why:(within?"ok":"off-ray");
        }
        if(!why&&within)found.push_back({a,at});
    };
    if(auto* lists=RE::ProcessLists::GetSingleton())lists->ForEachHighActor([&](RE::Actor* a){consider(a);return RE::BSContainer::ForEachResult::kContinue;});
    std::sort(found.begin(),found.end(),[](const Candidate& a,const Candidate& b){return a.at.along<b.at.along;});
    out.candidates=int(found.size());
    if(found.empty())return out;
    const Candidate* chosen=&found.front();out.sight=0;
    for(const auto& c:found){bool extra{};if(player->HasLineOfSight(c.actor,extra)){chosen=&c;out.sight=1;break;}}
    out.handle=chosen->actor->GetHandle();out.id=chosen->actor->GetFormID();out.along=chosen->at.along;out.miss=chosen->at.miss;
    out.distance=chosen->actor->GetPosition().GetDistance(player->GetPosition());
    return out;
}
RE::ActorHandle SelectTarget(RE::Actor* player){
    RE::ActorHandle chosen;
    const bool locked=tdm&&tdm->GetTargetLockState();
    if(locked)if(auto a=tdm->GetCurrentTarget().get();ValidTarget(a.get(),player)){targetSource="TDM-lock";chosen=a->GetHandle();}
    RE::FormID pickActive{},pickActor{};
    if(auto* pick=RE::CrosshairPickData::GetSingleton()){
        if(auto ref=pick->GetActiveTarget().get())pickActive=ref->GetFormID();
        if(auto ref=pick->targetActor.get())pickActor=ref->GetFormID();
        if(!chosen)for(auto handle:{pick->GetActiveTarget(),pick->targetActor})if(auto ref=handle.get();ref&&!chosen)
            if(auto* a=ref->As<RE::Actor>();ValidTarget(a,player)){targetSource="crosshair";chosen=a->GetHandle();}
    }
    // Cast every use, so the log shows what the ray saw beside the pick.
    const auto ray=ViewRay(player);
    const auto cast=CastAim(player,ray);
    if(!chosen&&cast.handle){targetSource="ray";chosen=cast.handle;}
    if(!chosen)targetSource="none";
    const auto selected=chosen.get();
    SKSE::log::info("ShadowStep | select targetSource={} target={:08X} distance={:.1f} lock={} pick-active={:08X} pick-actor={:08X} ray={} origin={:.1f},{:.1f},{:.1f} dir={:.3f},{:.3f},{:.3f} ray-target={:08X} ray-distance={:.1f} ray-along={:.1f} ray-miss={:.1f} ray-candidates={} ray-sight={} ray-high={} ray-near={:08X} near-why={} near-distance={:.1f} near-along={:.1f} near-miss={:.1f} near-z={:.1f} player-z={:.1f}",
        targetSource,selected?selected->GetFormID():0,selected?selected->GetPosition().GetDistance(player->GetPosition()):-1.f,locked,pickActive,pickActor,
        ray.kind,ray.origin.x,ray.origin.y,ray.origin.z,ray.dir.x,ray.dir.y,ray.dir.z,cast.id,cast.distance,cast.along,cast.miss,cast.candidates,cast.sight,
        cast.high,cast.nearId,cast.nearWhy,cast.nearDistance,cast.nearAlong,cast.nearMiss,cast.nearZ,player->GetPosition().z);
    return chosen;
}
ShadowLanding::Body Body(RE::Actor* actor){
    ShadowLanding::Body b;
    const float inverse=RE::bhkWorld::GetWorldScaleInverse();
    if(auto* cc=actor->GetCharController()){
        const float r=cc->radius,h=cc->actorHeight;
        if(std::isfinite(r)&&r>0.f)b.radius=std::clamp(r<5.f?r*inverse:r,18.f,40.f);
        if(std::isfinite(h)&&h>0.f)b.height=std::clamp(h<5.f?h*inverse:h,96.f,168.f);
    }
    return b;
}
struct ReadWorld {
    RE::bhkWorld* world;
    explicit ReadWorld(RE::bhkWorld* w):world(w){world->worldLock.LockForRead();}
    ~ReadWorld(){world->worldLock.UnlockForRead();}
};
bool StableLayer(RE::COL_LAYER layer){
    switch(layer){
    case RE::COL_LAYER::kStatic:case RE::COL_LAYER::kAnimStatic:case RE::COL_LAYER::kTerrain:
    case RE::COL_LAYER::kGround:case RE::COL_LAYER::kStairHelper:case RE::COL_LAYER::kProps:return true;
    default:return false;
    }
}
ShadowLanding::Plan Landing(RE::Actor* player,RE::Actor* target,ShadowLanding::Body playerBody,ShadowLanding::Body enemyBody){
    auto* world=Physics(player);auto* native=world?world->GetWorld1():nullptr;
    if(!native)return {};
    RE::CFilter playerFilter{},targetFilter{};
    player->GetCharController()->GetCollisionFilterInfo(playerFilter);
    target->GetCharController()->GetCollisionFilterInfo(targetFilter);
    playerFilter.SetCollisionLayer(RE::COL_LAYER::kCharController);playerFilter.SetNoCollision(false);
    targetFilter.SetCollisionLayer(RE::COL_LAYER::kCharController);targetFilter.SetNoCollision(false);
    const float scale=RE::bhkWorld::GetWorldScale();
    if(!std::isfinite(scale)||scale<=0.f)return {};
    ReadWorld lock(world);
    auto ray=[&](ShadowLanding::Vec a,ShadowLanding::Vec b,bool fromTarget)->std::optional<ShadowLanding::Hit>{
        RE::hkpWorldRayCastInput input{};
        input.from.quad=_mm_setr_ps(a.x*scale,a.y*scale,a.z*scale,0.f);
        input.to.quad=_mm_setr_ps(b.x*scale,b.y*scale,b.z*scale,0.f);
        input.enableShapeCollectionFilter=true;input.filterInfo=fromTarget?targetFilter:playerFilter;
        RE::hkpWorldRayCastOutput output{};output.Reset();native->CastRay(input,output);
        if(!output.HasHit())return std::nullopt;
        alignas(16) float normal[4];_mm_store_ps(normal,output.normal.quad);
        const auto hit=a+(b-a)*output.hitFraction;
        return ShadowLanding::Hit{hit,normal[2],StableLayer(output.rootCollidable->GetCollisionLayer())};
    };
    return ShadowLanding::FindLanding(Point(target->GetPosition()),target->GetAngleZ(),playerBody,enemyBody,ray);
}
bool Occupied(RE::Actor* player,ShadowLanding::Vec position,ShadowLanding::Body body,RE::FormID& occupant){
    auto* lists=RE::ProcessLists::GetSingleton();if(!lists)return true;
    bool blocked=false;
    lists->ForEachHighActor([&](RE::Actor* actor){
        if(actor&&actor!=player&&actor->Is3DLoaded()&&Physics(actor)==Physics(player)&&
           ShadowLanding::Overlaps(position,body,Point(actor->GetPosition()),Body(actor))){
            blocked=true;occupant=actor->GetFormID();return RE::BSContainer::ForEachResult::kStop;
        }
        return RE::BSContainer::ForEachResult::kContinue;
    });return blocked;
}
bool PlayerReady(RE::PlayerCharacter* p){
    return p&&p->Is3DLoaded()&&!p->IsDead()&&!p->IsOnMount()&&!p->IsInMidair()&&p->GetCharController()&&
        !p->IsStaggering()&&!p->AsActorState()->IsSwimming()&&Dagger(p)&&p->AsActorState()->IsWeaponDrawn();
}
std::optional<ShadowLanding::Plan> CheckPlan(RE::PlayerCharacter* p,RE::Actor* target,const char* stage){
    if(!ValidTarget(target,p)){Reject("target-invalid","no_target");return std::nullopt;}
    bool extra{};
    if(!p->HasLineOfSight(target,extra)){Reject("no-line-of-sight","no_sight");return std::nullopt;}
    const auto body=Body(p),enemy=Body(target);
    const auto plan=Landing(p,target,body,enemy);
    SKSE::log::info("ShadowStep | landing stage={} target={:08X} source={} xyz={:.1f},{:.1f},{:.1f} probes={} result={}",stage,target->GetFormID(),targetSource,plan.position.x,plan.position.y,plan.position.z,plan.probes,ShadowLanding::Name(plan.failure));
    if(plan.failure!=ShadowLanding::Failure::None){Reject(ShadowLanding::Name(plan.failure),"no_landing");return std::nullopt;}
    RE::FormID occupant{};
    if(Occupied(p,plan.position,body,occupant)){SKSE::log::info("ShadowStep | occupied actor={:08X}",occupant);Reject("actor-occupied","no_landing");return std::nullopt;}
    return plan;
}
void TickMain(){
    queued.store(false);if(!busy.load())return;
    auto* p=RE::PlayerCharacter::GetSingleton();auto target=targetHandle.get();auto* ui=RE::UI::GetSingleton();
    if(!PlayerReady(p)||(ui&&ui->GameIsPaused())){Reject("player-state","failed");return;}
    const auto now=steady_clock::now();
    if(phase==Phase::WaitAnimation){
        const bool seen=poseSeen.load(std::memory_order_acquire);
        if(!seen&&now-phaseAt<450ms&&oar)return;
        poseActive=seen;if(!seen&&mode)mode->value=0.f;
        startedAt=now;phase=Phase::Prepare;
        SKSE::log::info("ShadowStep | presentation-start OAR-seen={} wait={:.3f}",seen,duration<float>(now-phaseAt).count());
        return;
    }
    const float t=duration<float>(now-startedAt).count();poseTime.store(t);
    if(t>=.27f)RestoreAlpha();
    if(!cloudStarted&&t>=.05f){
        cloudStarted=true;Smoke(p,p->GetPosition(),"departure");Sound(departureFile,departureHandle,p->GetPosition(),"departure");
    }
    if(!alphaOwned&&phase==Phase::Prepare&&t>=.18f&&t<blinkTime)HideBriefly(p);
    if(phase==Phase::Prepare&&t>=blinkTime){
        if(t>.75f){Reject("presentation-late","failed");return;}
        const auto safe=CheckPlan(p,target.get(),"blink");if(!safe)return;const auto& plan=*safe;
        original=Point(p->GetPosition());expected=plan.position;targetAtMove=Point(target->GetPosition());targetYaw=target->GetAngleZ();
        travelled=ShadowLanding::Distance(original,expected);
        p->SetPosition(Point(expected),true);
        AoT::Skills::Commit(skill,p);
        if(auto* controller=p->GetCharController()){RE::hkVector4 zero{};zero.quad=_mm_setzero_ps();controller->SetLinearVelocityImpl(zero);}
        if(tdm&&yawOwned)tdm->SetPlayerYaw(SKSE::GetPluginHandle(),plan.yaw);
        else p->SetAngle({0.f,0.f,plan.yaw});
        phase=Phase::Verify;movedAt=steady_clock::now();
        Smoke(p,Point(expected),"arrival");Sound(arrivalFile,arrivalHandle,Point(expected),"arrival");
        SKSE::log::info("ShadowStep | teleported target={:08X} travel={:.1f} target-yaw={:.3f} player-yaw={:.3f}",target->GetFormID(),travelled,targetYaw,plan.yaw);
        Event("AoTShadowStepTeleported",targetSource,travelled);
    }else if(phase==Phase::Verify&&!settled&&now-movedAt>=100ms){
        const auto actual=Point(p->GetPosition());const float error=ShadowLanding::Distance(actual,expected);
        SKSE::log::info("ShadowStep | settled expected-error={:.1f} rear-dot={:.1f}",error,ShadowLanding::RearDot(actual,targetAtMove,targetYaw));
        if(error>96.f){Reject("position-not-settled","failed");return;}
        settled=true;
    }
    if(phase==Phase::Verify&&settled&&t>=clipDuration)Reset("complete");
}
void StartMain(){
    auto* p=RE::PlayerCharacter::GetSingleton();auto* ui=RE::UI::GetSingleton();
    if(!p||busy.load())return;
    if(!Dagger(p)||!p->AsActorState()->IsWeaponDrawn()){AoT::Skills::Notice(skill,"weapon_dagger");return;}
    if(!PlayerReady(p)||(ui&&ui->GameIsPaused())){AoT::Skills::Notice(skill,"state");return;}
    if(auto* controls=RE::ControlMap::GetSingleton();!controls||!controls->IsMovementControlsEnabled()){AoT::Skills::Notice(skill,"controls");return;}
    if(!AoT::Skills::Afford(skill,p))return;
    targetHandle=SelectTarget(p);
    if(!targetHandle){AoT::Skills::Notice(skill,"no_target");return;}
    auto selected=targetHandle.get();if(!CheckPlan(p,selected.get(),"preflight"))return;
    if(tdm){const auto result=tdm->RequestYawControl(SKSE::GetPluginHandle(),0.f);
        if(result!=TDM_API::APIResult::OK&&result!=TDM_API::APIResult::AlreadyGiven){Reject("yaw-unavailable","yaw");return;}yawOwned=true;}
    travelled=0.f;cloudStarted=false;settled=false;poseActive=false;poseTime.store(0.f);poseSeen.store(false);
    phase=Phase::WaitAnimation;phaseAt=steady_clock::now();if(mode)mode->value=oar?1.f:0.f;busy.store(true);
    AoT::Skills::Arm(skill);
    p->NotifyAnimationGraph(RE::BSFixedString("shoutStop"));
    SKSE::log::info("ShadowStep | requested target={:08X} source={} range={:.1f} OAR={}",selected->GetFormID(),targetSource,selected->GetPosition().GetDistance(p->GetPosition()),oar!=nullptr);
}
void LoadForms(){
    auto* data=RE::TESDataHandler::GetSingleton();
    mode=data?data->LookupForm<RE::TESGlobal>(selectorID,AoT::Skills::kPlugin):nullptr;if(mode)mode->value=0.f;
    SKSE::log::info("ShadowStep | forms selector={}",mode!=nullptr);
}
}

namespace AoT::ShadowStep
{
	void OnPostPostLoad()
	{
		const auto animationModule = GetModuleHandleW(L"OpenAnimationReplacer.dll");
		const auto animationAPI = animationModule ? reinterpret_cast<OAR_API::Animations::_RequestPluginAPI_Animations>(GetProcAddress(animationModule, "RequestPluginAPI_Animations")) : nullptr;
		if (animationAPI) {
			oar = animationAPI(OAR_API::Animations::InterfaceVersion::V1, "AdventurersOfTamriel", { 1, 6, 0, 0 });
		}
		if (oar) {
			REL::Relocation<std::uintptr_t> table{ RE::VTABLE_hkbClipGenerator[0] };
			previousGenerate = table.write_vfunc(0x17, Generate);
		}
		const auto module = GetModuleHandleW(L"TrueDirectionalMovement.dll");
		const auto request = module ? reinterpret_cast<TDM_API::_RequestPluginAPI>(GetProcAddress(module, "RequestPluginAPI")) : nullptr;
		if (request) {
			tdm = static_cast<TDM_API::IVTDM2*>(request(TDM_API::InterfaceVersion::V2));
		}
		SKSE::log::info("ShadowStep | OAR={} TDM={}", oar != nullptr, tdm != nullptr);
	}

	void OnDataLoaded()
	{
		departureFile.GenerateFromPath(departureWav);
		arrivalFile.GenerateFromPath(arrivalWav);
		ProbeResources();
		LoadForms();
		if (worker.joinable()) {
			return;
		}
		worker = std::jthread([](std::stop_token stop) {
			while (!stop.stop_requested()) {
				if (busy.load() && !queued.exchange(true)) {
					const auto request = epoch.load();
					SKSE::GetTaskInterface()->AddTask([request] {
						if (request == epoch.load()) {
							TickMain();
						} else {
							queued.store(false);
						}
					});
				}
				std::this_thread::sleep_for(busy.load() ? 16ms : 60ms);
			}
		});
	}

	void OnPreLoadGame()
	{
		epoch.fetch_add(1);
		Reset("save-preload");
	}

	void OnPostLoadGame()
	{
		epoch.fetch_add(1);
		Reset("load-reset");
		LoadForms();
	}

	void Request()
	{
		if (Supported()) {
			StartMain();
		}
	}

	void Stop() { Reset("stop"); }

	bool Running() { return busy.load(); }

	bool Supported() { return mode != nullptr; }
}
