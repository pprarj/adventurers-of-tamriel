#pragma once

// The guild skills: one registry for every skill module (D1192, D1193).
//
// A skill is a module under src/Skills/<Name>/ with the same five entry points
// (see Backstab.h). This file holds what every skill shares: the id, the cost
// and cooldown of the approved list, the "one skill at a time" rule, and the
// notice the DLL sends to Papyrus instead of writing text on the HUD (D1197).

namespace AoT::Skills
{
	// Ids are the order of the approved list, and they are save data: the
	// Papyrus side stores the key and the power of a skill under its id.
	enum class Id : std::int32_t
	{
		None = 0,
		Backstab = 1,
		ArrowSpray = 2,
		ShadowStep = 3,
		CrosscutFlurry = 4,
		StormfireLunge = 5,
		StillbladeCounter = 6,
		FaultlineSlam = 7,
		ElementalConvergence = 8,
		ArrowBarrage = 9,
		ArcaneLift = 10,
		// D1677: the lunge of the Stormfire Lunge alone, without the fire spin.
		ThunderLunge = 11
	};
	inline constexpr std::int32_t kMaxId = 11;

	// The plugin that holds the records of the skills (books, powers, the
	// globals OAR reads). Form ids follow the id: see Docs of the plugin.
	inline constexpr auto kPlugin = "AdventurersOfTamriel_Skills.esp";

	struct Cost
	{
		float stamina{};
		float cooldownSeconds{};
		std::int32_t ammo{};
		// D1237: the two spells of ranks B and A cost magicka, not stamina.
		float magicka{};
	};

	Cost CostOf(Id a_id);

	// D1680: each skill needs the Matter of its family started - fighting
	// Strength Matters, magic Intelligence Matters, bow and stealth Agility
	// Matters. A Matter not installed counts as not started (D1681).
	enum class Matter : std::int32_t
	{
		None = 0,
		Strength = 1,
		Intelligence = 2,
		Agility = 3
	};

	Matter MatterOf(Id a_id);
	bool MatterReady(Id a_id);
	// D1715: the plugin of the skill's Matter is loaded (started or not). Buying and learning need only this.
	bool MatterPresent(Id a_id);

	// Sends the mod event "AoT_SkillNotice" (strArg = reason, numArg = id). The
	// Papyrus side shows the translated line for the reason.
	void Notice(Id a_id, const char* a_reason);
	// The same event with a_reason; the log line also says which check refused
	// ("notice state:staggering"), D1931.
	void Notice(Id a_id, const char* a_reason, const char* a_detail);

	// True when no other skill is running, the cooldown is over and the actor
	// has the stamina. On false a notice was already sent.
	bool Afford(Id a_id, RE::Actor* a_actor);

	// Takes the stamina and starts the cooldown. Called once, when the skill is
	// accepted - never for a refused start.
	void Charge(Id a_id, RE::Actor* a_actor);

	// D1946: one line per use of a skill, at its end: the target, how many were
	// hit, the damage dealt, whether the use was interrupted and whether the
	// cost and the cooldown were taken.
	void LogUse(Id a_id, RE::FormID a_target, std::uint32_t a_hits, float a_damage, bool a_interrupted, bool a_charged);

	// D1966: the cost and the cooldown wait for the effect. Arm marks a use as
	// started (nothing taken); Commit takes the cost and starts the cooldown the
	// first time the effect happens in that use (later calls do nothing) and
	// returns true when it charged now. A use cut before Commit costs nothing.
	void Arm(Id a_id);
	bool Commit(Id a_id, RE::Actor* a_actor);
	bool Committed(Id a_id);

	// D1967: the one line per use, at its end. a_reason "complete" is a whole
	// use; anything else is the cut reason. cooldown-charged reads Commit.
	// a_extra (may be empty) is appended as is.
	void LogEnd(Id a_id, RE::FormID a_target, std::uint32_t a_hits, float a_damage, std::string_view a_reason, std::string_view a_extra = {});

	float CooldownLeft(Id a_id);
	bool Running(Id a_id);
	bool AnyRunning(Id a_except);
	void ResetCooldowns();

	void OnPostPostLoad();
	void OnDataLoaded();
	void OnPreLoadGame();
	void OnPostLoadGame();

	bool RegisterPapyrus(RE::BSScript::IVirtualMachine* a_vm);
}
