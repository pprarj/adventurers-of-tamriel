#pragma once
#include "DamageRules.h"
namespace ContactDamage {
inline Backstab::DamageGate gate;
// D1198: the approved list - three times the dagger's base damage, never below 30.
inline constexpr float minimumDamage=30.f, weaponMultiplier=3.f;
inline float amount=minimumDamage;
inline bool enabled=true;
inline std::atomic_bool pending{};
inline RE::ActorHandle observed;
inline float healthBefore{};
inline std::chrono::steady_clock::time_point appliedAt;
inline unsigned samples{};
inline float DamageFor(const RE::TESObjectWEAP* dagger){
    const float base=dagger?static_cast<float>(dagger->GetAttackDamage()):0.f;
    return std::max(minimumDamage,weaponMultiplier*base);
}
inline void Reset(bool completed){
    gate.Reset();
    if(!completed){observed.reset();pending.store(false);}
}
inline bool CanTakeHit(RE::Actor* actor) {
    if (!actor || actor->IsDead() || actor->IsGhost()) return false;
    // The SDK reads both down states directly through the runtime-aware actor-state accessor.
    if (actor->AsActorState()->IsBleedingOut()) return false;
    const auto* base = actor->GetActorBase();
    return base && !base->IsInvulnerable();
}
template<class PlaySound>
inline void Apply(RE::PlayerCharacter* player,RE::Actor* target,PlaySound&& playSound){
    if (!player || !CanTakeHit(target)) return;
    auto* item = player->GetEquippedObject(false);
    auto* dagger = item ? item->As<RE::TESObjectWEAP>() : nullptr;
    auto* events = RE::CriticalHit::GetEventSource();
    if (!dagger || !dagger->IsOneHandedDagger() || !events) return;
    amount = DamageFor(dagger);
    if (!gate.Take(enabled, amount)) return;

    auto* values = target->AsActorValueOwner();
    healthBefore = values->GetActorValue(RE::ActorValue::kHealth);
    if (!(std::isfinite(healthBefore) && healthBefore > 0.f)) return;
    // Charge Health's damage modifier once. DoDamage scaled even with its bypass flag in 1.6.1170.
    values->DamageActorValue(RE::ActorValue::kHealth, amount);
    const float after = values->GetActorValue(RE::ActorValue::kHealth);
    const float delta = healthBefore - after;
    bool combat = false;
    bool criticalSound = false;
    if (delta > 0.f) {
        RE::CriticalHit::Event critical{player, dagger, player->IsSneaking()};
        events->SendEvent(&critical);
        criticalSound = playSound();
        if (after > 0.f && !target->IsDead() && !target->IsInCombat()) {
            combat = target->StartCombat(player);
        }
    }
    observed = target->GetHandle();
    appliedAt = std::chrono::steady_clock::now();
    samples = 0;
    pending.store(true);
    SKSE::log::info("Backstab16 | contact-damage target={:08X} requested={:.2f} route=damage-actor-value exact={} hp-before={:.3f} hp-after={:.3f} delta={:.3f} critical-event={} critical-sound-played={} weapon={:08X} combat-requested={} dead={} once-per-cast=true", target->GetFormID(), amount, std::abs(delta - amount) < .01f, healthBefore, after, delta, delta > 0.f, criticalSound, dagger->GetFormID(), combat, target->IsDead());
}
inline void Observe(){
    if(!pending.load())return;
    using namespace std::chrono;
    const auto age=duration<float>(steady_clock::now()-appliedAt).count();
    if(age>=.08f+.12f*samples){
        ++samples;
        if(auto target=observed.get()){
            const float current=target->AsActorValueOwner()->GetActorValue(RE::ActorValue::kHealth);
            SKSE::log::info("Backstab16 | damage-observe target={:08X} age={:.3f} hp-before={:.3f} hp-now={:.3f} delta={:.3f} dead={}",target->GetFormID(),age,healthBefore,current,healthBefore-current,target->IsDead());
        }
    }
    if(samples>=2||age>.4f){pending.store(false);observed.reset();}
}
}
