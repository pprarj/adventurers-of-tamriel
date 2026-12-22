void TickMain(){
    queued.store(false);
    Presentation::Observe();
    ContactDamage::Observe();
    if(waitingForShadow.load()){
        auto* ui=RE::UI::GetSingleton();
        if((ui&&ui->GameIsPaused())||steady_clock::now()-bufferedAt>1200ms){ClearBuffer();SKSE::log::info("Backstab02 | combo-buffer cancelled menu-or-timeout");return;}
        if(shadowSucceeded)StartMain(Backstab::Trigger::ShadowArrival);
        return;
    }
    if(!busy.load())return;
    auto* player=RE::PlayerCharacter::GetSingleton();auto* ui=RE::UI::GetSingleton();
    if(!Ready(player)||(ui&&ui->GameIsPaused())){Reset("state-or-menu");return;}
    auto target = selectedTarget.get();
    if (!targetGate.hit) {
        const auto sample = SampleTarget(player, target.get());
        if (const auto reason = targetGate.TrackingFailure(sample)) {
            SKSE::log::info("Backstab16 | contact-denied reason={} locked={:08X} current={:08X} drift={:.1f} player-yaw={:.3f} target-yaw={:.3f} dx={:.1f} dy={:.1f} dz={:.1f}",
                reason, targetGate.id, sample.id, std::hypot(sample.target.x-targetGate.origin.x, sample.target.y-targetGate.origin.y),
                sample.playerYaw, sample.targetYaw, sample.target.x-sample.player.x, sample.target.y-sample.player.y, sample.target.z-sample.player.z);
            Reset("target-invalid");
            return;
        }
    }
    const auto now = steady_clock::now();
    ClearMovement();
    if(!FirstPersonView(player)){
        if (!targetGate.hit) lockedYaw = Backstab::Aim(initialYaw, Point(player->GetPosition()), Point(target->GetPosition()));
        if(tdm&&yawOwned){
            if(tdm->SetPlayerYaw(SKSE::GetPluginHandle(),lockedYaw)!=TDM_API::APIResult::OK){Reset("yaw-lost");return;}
        }else player->SetAngle({0.f,0.f,lockedYaw});
    }
    if(!running){
        if(!FullPose14::HasOutput()){
            if(now-requestedAt>900ms){Reset("full-pose-not-applied");Notice("failed");}return;
        }
        running=true;startedAt=now;
        FullPose14::Inspect(player);
        SKSE::log::info("Backstab08 | animation-start full-pose-confirmed=true OAR-seen={} wait={:.3f}",seen.load(),duration<float>(now-requestedAt).count());
        Send("AoTBackstabStarted","strike",0.f);
    }
    const float time=duration<float>(now-startedAt).count();const float sampleTime=Backstab::PoseTime(time);poseTime.store(sampleTime);FullPose14::SetTime(sampleTime,Backstab::BlendWeight(time));
    if(Presentation::clock.Trail(time))Presentation::Trail(player);
    if(!impactSent&&time>=impactTime){
        impactSent=true;Send("AoTBackstabImpact","strike",time);
        AoT::Skills::Commit(skill,player);
        SKSE::log::info("Backstab02 | impact t={:.3f} contact-evaluated=separately",time);
    }
    if(!poseLogged&&time>=impactTime+.05f){poseLogged=true;LogPose(player,"strike");FullPose14::Inspect(player);}
    if(!targetGate.hit&&time>=impactTime&&time<=impactTime+Backstab::grace){
        const auto sample = SampleTarget(player, target.get());
        const bool struck = targetGate.TryImpact(sample, [&]{
            ContactDamage::Apply(player,target.get(),Presentation::PlayCritical);
            if(Presentation::clock.Contact())Presentation::Contact(player,target.get());
            SKSE::ModCallbackEvent event{RE::BSFixedString("AoTBackstabTargetHit"),RE::BSFixedString("contact"),time,target.get()};
            if(auto* source=SKSE::GetModCallbackEventSource())source->SendEvent(&event);
            SKSE::log::info("Backstab02 | target-contact target={:08X} t={:.3f} distance={:.1f} drift={:.1f} damage-result=see-Backstab16-contact-damage",target->GetFormID(),time,target->GetPosition().GetDistance(player->GetPosition()),std::hypot(target->GetPositionX()-targetGate.origin.x,target->GetPositionY()-targetGate.origin.y));
        });
        if (!struck) {
            if (const auto reason = targetGate.TrackingFailure(sample)) {
                SKSE::log::info("Backstab16 | contact-cancelled reason={} locked={:08X} current={:08X}", reason, targetGate.id, sample.id);
                Reset("target-invalid");
                return;
            }
            const auto reason = targetGate.ImpactFailure(sample);
            if (reason && lastWindowFailure != reason) {
                lastWindowFailure = reason;
                SKSE::log::info("Backstab16 | contact-deferred reason={} target={:08X} t={:.3f} dx={:.1f} dy={:.1f} dz={:.1f} yaw={:.3f}",
                    reason, targetGate.id, time, sample.target.x-sample.player.x, sample.target.y-sample.player.y,
                    sample.target.z-sample.player.z, sample.playerYaw);
            }
        }
    }
    if (time >= releaseTime && !targetGate.hit)
        SKSE::log::info("Backstab16 | contact-window-missed target={:08X} last-reason={} t={:.3f}",
            targetGate.id, lastWindowFailure.empty() ? "no-sample" : lastWindowFailure, time);
    if(time>=releaseTime){FullPose14::Inspect(player);Reset("complete");}
}
