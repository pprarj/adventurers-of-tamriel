#include "ControlLease.h"
#include "TargetGate.h"
#include "FullPose14.h"
#include "Presentation.h"
#include "ContactDamage.h"
#include "TrueDirectionalMovement/TrueDirectionalMovementAPI.h"
#include "Skills/Backstab/Backstab.h"
#include "Skills/Skills.h"
using namespace std::chrono;
namespace {
constexpr float releaseTime=Backstab::end,impactTime=Backstab::impact;
constexpr auto skill=AoT::Skills::Id::Backstab;
TDM_API::IVTDM2* tdm{};
std::atomic_bool busy{},queued{},seen{};
std::atomic_bool waitingForShadow{};
std::atomic_uint epoch{};
std::atomic<float> poseTime{};
std::jthread worker;
ControlLease movement;
bool running{},impactSent{},yawOwned{};
std::string_view lastWindowFailure{};
bool shadowSucceeded{};
bool poseLogged{};
float lockedYaw{},initialYaw{};
RE::ActorHandle selectedTarget,bufferedTarget;
Backstab::TargetGate targetGate;
steady_clock::time_point bufferedAt;
steady_clock::time_point requestedAt,startedAt;
void Notice(const char* reason){AoT::Skills::Notice(skill,reason);}
void Send(const char* name,const char* detail,float value){
    if(auto* source=SKSE::GetModCallbackEventSource()){
        SKSE::ModCallbackEvent e{RE::BSFixedString(name),RE::BSFixedString(detail),value,RE::PlayerCharacter::GetSingleton()};source->SendEvent(&e);
    }
}
void ClearMovement(){
    if(auto* controls=RE::PlayerControls::GetSingleton()){
        controls->data.moveInputVec={};controls->data.prevMoveVec={};controls->data.autoMove=false;
    }
}
void LogPose(RE::PlayerCharacter* player,const char* stage){
    const auto* camera=RE::PlayerCamera::GetSingleton();
    auto* root=player&&camera?player->Get3D(camera->IsInFirstPerson()):nullptr;if(!root)return;
    auto* weapon=root->GetObjectByName(RE::BSFixedString("Weapon"));
    auto* hand=root->GetObjectByName(RE::BSFixedString("NPC R Hand [RHnd]"));
    auto* shoulder=root->GetObjectByName(RE::BSFixedString("NPC R UpperArm [RUar]"));
    if(!weapon||!hand||!shoulder){SKSE::log::info("Backstab04 | pose-probe stage={} weapon={} hand={} shoulder={}",stage,weapon!=nullptr,hand!=nullptr,shoulder!=nullptr);return;}
    const auto blade=weapon->world.rotate*RE::NiPoint3{0.f,1.f,0.f};
    const auto h=hand->world.translate-shoulder->world.translate;const float yaw=player->GetAngleZ();
    SKSE::log::info("Backstab04 | pose-probe stage={} yaw={:.3f} blade-forward={:.3f} blade-side={:.3f} blade-z={:.3f} hand-forward={:.1f} hand-side={:.1f} hand-z={:.1f}",stage,yaw,
        blade.x*std::sin(yaw)+blade.y*std::cos(yaw),blade.x*std::cos(yaw)-blade.y*std::sin(yaw),blade.z,
        h.x*std::sin(yaw)+h.y*std::cos(yaw),h.x*std::cos(yaw)-h.y*std::sin(yaw),h.z);
}
bool FirstPersonView(RE::PlayerCharacter* player){return FullPose14::MatchesView(player,true);}
void ClearBuffer(){waitingForShadow.store(false);bufferedTarget.reset();shadowSucceeded=false;}
void Reset(const char* reason){
    // D1967: the use line, read before the target and the gate are cleared.
    if(busy.load()){
        const auto target=selectedTarget.get();
        AoT::Skills::LogEnd(skill,target?target->GetFormID():0,targetGate.hit?1u:0u,targetGate.hit?ContactDamage::amount:0.f,reason);
    }
    FullPose14::Reset();
    ClearBuffer();selectedTarget.reset();targetGate = {};
    ContactDamage::Reset(std::string_view(reason)=="complete");
    Presentation::Reset(std::string_view(reason)=="complete");
    const bool wasBusy=busy.exchange(false);
    if(tdm&&yawOwned)tdm->ReleaseYawControl(SKSE::GetPluginHandle());yawOwned=false;
    if(const auto owned=movement.Release();owned)
        if(auto* map=RE::ControlMap::GetSingleton())map->ToggleControls(static_cast<RE::UserEvents::USER_EVENT_FLAG>(owned),true,false);
    running=false;impactSent=false;poseTime.store(0.f);seen.store(false);
    if(wasBusy){SKSE::log::info("Backstab01 | finished reason={} controls-restored=true menu-flags=untouched",reason);Send("AoTBackstabFinished",reason,0.f);}
}
Backstab::Vec Point(RE::NiPoint3 p){return {p.x,p.y,p.z};}
bool ValidTarget(RE::Actor* target,RE::PlayerCharacter* p){
    if (!target || target == p || target->IsDisabled() || target->IsDeleted() ||
        !ContactDamage::CanTakeHit(target) || !target->Is3DLoaded() ||
        target->GetParentCell() != p->GetParentCell()) return false;
    auto* race = target->GetRace();
    return race && race->HasKeywordString("ActorTypeNPC") &&
           target->AsActorValueOwner()->GetActorValue(RE::ActorValue::kHealth) > 0.f;
}
Backstab::TargetSample SampleTarget(RE::PlayerCharacter* player, RE::Actor* target) {
    if (!ValidTarget(target, player)) return {};
    bool extra{};
    return {target->GetFormID(), Point(player->GetPosition()), Point(target->GetPosition()),
            player->GetAngleZ(), target->GetAngleZ(), player->HasLineOfSight(target, extra)};
}
RE::ActorHandle SelectTarget(RE::PlayerCharacter* p,float maxRange=Backstab::range){
    auto acceptable=[&](RE::Actor* target){return ValidTarget(target,p)&&target->GetPosition().GetDistance(p->GetPosition())<=maxRange;};
    if (tdm && tdm->GetTargetLockState()) {
        auto locked = tdm->GetCurrentTarget().get();
        return acceptable(locked.get()) ? locked->GetHandle() : RE::ActorHandle{};
    }
    if (auto* pick = RE::CrosshairPickData::GetSingleton()) {
        auto reference = pick->GetActiveTarget().get();
        auto* actor = reference ? reference->As<RE::Actor>() : nullptr;
        if (acceptable(actor)) return actor->GetHandle();
    }
    return {};
}
// The Shadow Step combo: a request made while Shadow Step runs waits for its arrival.
bool ShadowStepRunning(){return AoT::Skills::Running(AoT::Skills::Id::ShadowStep);}
void StartMain(Backstab::Trigger trigger);
bool Ready(RE::PlayerCharacter* player){
    if(!player||!player->Is3DLoaded()||player->IsDead()||player->IsOnMount()||player->IsInMidair()||player->IsStaggering()||!player->GetCharController()||player->AsActorState()->IsSwimming()||!player->AsActorState()->IsWeaponDrawn())return false;
    auto* item=player->GetEquippedObject(false);auto* weapon=item?item->As<RE::TESObjectWEAP>():nullptr;
    auto* camera=RE::PlayerCamera::GetSingleton();return weapon&&weapon->IsOneHandedDagger()&&camera&&(!busy.load()||FullPose14::MatchesView(player,camera->IsInFirstPerson()));
}
#include "TickMain.inl"
void BeginAccepted(RE::PlayerCharacter* player, RE::ControlMap* map, Backstab::Trigger trigger) {
    const bool fromBuffer = trigger == Backstab::Trigger::ShadowArrival;
    initialYaw=lockedYaw=player->GetAngleZ();
    if(tdm && !RE::PlayerCamera::GetSingleton()->IsInFirstPerson()){const auto result=tdm->RequestYawControl(SKSE::GetPluginHandle(),0.f);
        if(result!=TDM_API::APIResult::OK&&result!=TDM_API::APIResult::AlreadyGiven){Notice("yaw");return;}yawOwned=true;}
    using Flag=RE::UserEvents::USER_EVENT_FLAG;
    constexpr auto mask=static_cast<std::uint32_t>(Flag::kMovement)|static_cast<std::uint32_t>(Flag::kSneaking)|static_cast<std::uint32_t>(Flag::kJumping);
    static_assert((mask&(static_cast<std::uint32_t>(Flag::kMenu)|static_cast<std::uint32_t>(Flag::kMainFour)|static_cast<std::uint32_t>(Flag::kConsole)))==0);
    std::uint32_t enabled{},stored{};map->GetControlsState(enabled,stored);
    const auto owned=movement.Acquire(enabled,mask);if(owned)map->ToggleControls(static_cast<Flag>(owned),false,false);
    if(!FullPose14::Begin(player)){Reset("full-pose-graph-unavailable");Notice("failed");return;}
    // D1966: accepted is not yet the strike; the cost waits for the impact frame.
    AoT::Skills::Arm(skill);
    ContactDamage::gate.Reset();
    Presentation::clock.Reset();
    LogPose(player,"before");poseLogged=false;
    // Native full-body pose; no OAR replacement (D1199). Blend against the live idle.
    ClearMovement();running=false;impactSent=false;lastWindowFailure={};poseTime.store(Backstab::poseStart);seen.store(false);requestedAt=steady_clock::now();busy.store(true);
    player->NotifyAnimationGraph(RE::BSFixedString("shoutStop"));
    const auto target=selectedTarget.get();
    SKSE::log::info("Backstab16 | requested input={} combo={} target={:08X} speed={} impact={:.3f} release={:.3f} controls={:X}",static_cast<int>(trigger),fromBuffer,target?target->GetFormID():0,Backstab::speed,impactTime,releaseTime,owned);
}
void StartMain(Backstab::Trigger trigger){
    const bool fromBuffer = trigger == Backstab::Trigger::ShadowArrival;
    if(busy.load())return;
    auto* player=RE::PlayerCharacter::GetSingleton();auto* ui=RE::UI::GetSingleton();auto* map=RE::ControlMap::GetSingleton();
    if(!Ready(player)||(ui&&ui->GameIsPaused())){Notice("weapon_dagger");return;}
    if(ShadowStepRunning()){
        if(!fromBuffer && !waitingForShadow.load()){
            // Cache before the teleport: its original crosshair target can leave the crosshair on arrival.
            bufferedTarget=SelectTarget(player,1500.f);
            if (!bufferedTarget.get()) return;
            bufferedAt=steady_clock::now();shadowSucceeded=false;waitingForShadow.store(true);
            const auto target=bufferedTarget.get();
            SKSE::log::info("Backstab02 | combo-buffer queued target={:08X}",target?target->GetFormID():0);
        }
        return;
    }
    if (!map || !map->IsMovementControlsEnabled()) { if(fromBuffer) ClearBuffer(); return; }
    if (waitingForShadow.load() && !fromBuffer) return;
    // D1196: one skill at a time, the cooldown, the stamina.
    if(!AoT::Skills::Afford(skill,player)){if(fromBuffer)ClearBuffer();return;}
    selectedTarget=fromBuffer?bufferedTarget:SelectTarget(player);ClearBuffer();
    const auto candidate = selectedTarget.get();
    const auto sample = SampleTarget(player, candidate.get());
    if (!targetGate.TryStart(trigger, sample, [&](auto accepted){ BeginAccepted(player, map, accepted); })) {
        SKSE::log::info("Backstab16 | start-denied target={:08X} combo={} visible={} player-yaw={:.3f} target-yaw={:.3f} dx={:.1f} dy={:.1f}",
                        sample.id, fromBuffer, sample.visible, sample.playerYaw, sample.targetYaw,
                        sample.target.x - sample.player.x, sample.target.y - sample.player.y);
        selectedTarget.reset();
        Notice("no_target");
        return;
    }

}
class ShadowSink final:public RE::BSTEventSink<SKSE::ModCallbackEvent>{
public:RE::BSEventNotifyControl ProcessEvent(const SKSE::ModCallbackEvent* event,RE::BSTEventSource<SKSE::ModCallbackEvent>*)override{
    if(event&&waitingForShadow.load()&&event->eventName=="AoTShadowStepFinished"&&event->sender==RE::PlayerCharacter::GetSingleton()){
        const bool success=event->strArg=="complete";const auto generation=epoch.load();
        SKSE::GetTaskInterface()->AddTask([success,generation]{if(generation==epoch.load()&&waitingForShadow.load()){
            if(success)shadowSucceeded=true;else ClearBuffer();
            SKSE::log::info("Backstab02 | shadow-finished success={} queued={}",success,waitingForShadow.load());
        }});
    }
    return RE::BSEventNotifyControl::kContinue;
}}shadowSink;
void StartWorker(){
    if(worker.joinable())return;
    worker=std::jthread([](std::stop_token stop){while(!stop.stop_requested()){
        const bool active=busy.load()||waitingForShadow.load()||Presentation::pending.load()||ContactDamage::pending.load();
        if(active&&!queued.exchange(true)){const auto generation=epoch.load();SKSE::GetTaskInterface()->AddTask([generation]{if(generation==epoch.load())TickMain();else queued.store(false);});}
        std::this_thread::sleep_for(active?16ms:80ms);
    }});
}
}

namespace AoT::Backstab
{
	void OnPostPostLoad()
	{
		FullPose14::Install();
		const auto module = GetModuleHandleW(L"TrueDirectionalMovement.dll");
		const auto request = module ? reinterpret_cast<TDM_API::_RequestPluginAPI>(GetProcAddress(module, "RequestPluginAPI")) : nullptr;
		if (request) {
			tdm = static_cast<TDM_API::IVTDM2*>(request(TDM_API::InterfaceVersion::V2));
		}
		SKSE::log::info("Backstab | ready TDM={}", tdm != nullptr);
	}

	void OnDataLoaded()
	{
		Presentation::Load();
		if (auto* source = SKSE::GetModCallbackEventSource()) {
			source->AddEventSink(&shadowSink);
		}
		StartWorker();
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
	}

	void Request()
	{
		const auto generation = epoch.load();
		if (generation != epoch.load()) {
			return;
		}
		SKSE::log::info("Backstab | request busy={} shadow-buffer={}", busy.load(), waitingForShadow.load());
		StartMain(::Backstab::Trigger::Request);
	}

	void Stop() { Reset("stop"); }

	bool Running() { return busy.load() || waitingForShadow.load(); }

	bool Supported() { return true; }
}
