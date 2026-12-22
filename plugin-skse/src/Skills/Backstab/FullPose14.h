#pragma once
namespace RE {class PlayerCharacter;}
namespace FullPose14 {
void Install();
bool Begin(RE::PlayerCharacter* player);
void SetTime(float time,float weight);
bool HasOutput();
bool MatchesView(RE::PlayerCharacter* player,bool first);
void Inspect(RE::PlayerCharacter* player);
void Reset();
}
