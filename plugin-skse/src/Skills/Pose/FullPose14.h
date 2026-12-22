#pragma once
namespace RE {class PlayerCharacter;}
namespace AoT::Pose {
namespace FullPose14 {
void Install();
bool Begin(RE::PlayerCharacter* player,bool rightOnly=false,bool preserveThirdPersonCamera=false);
void SetTime(float time,float weight);
void SetTransition(float fromTime,float toTime,float progress);
bool HasOutput();
bool MatchesView(RE::PlayerCharacter* player,bool first);
void Inspect(RE::PlayerCharacter* player);
void Reset();
}
}  // namespace AoT::Pose
