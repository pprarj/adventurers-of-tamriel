#include "Skills/Skills.h"

#include "Skills/ArcaneLift/ArcaneLift.h"
#include "Skills/ArrowBarrage/ArrowBarrage.h"
#include "Skills/ArrowSpray/ArrowSpray.h"
#include "Skills/Backstab/Backstab.h"
#include "Skills/CrosscutFlurry/CrosscutFlurry.h"
#include "Skills/ElementalConvergence/ElementalConvergence.h"
#include "Skills/FaultlineSlam/FaultlineSlam.h"
#include "Skills/ShadowStep/ShadowStep.h"
#include "Skills/StillbladeCounter/StillbladeCounter.h"
#include "Skills/StormfireLunge/StormfireLunge.h"
#include "Skills/Poise.h"
#include "Version.h"

namespace AoT::Skills
{
	namespace
	{
		using Clock = std::chrono::steady_clock;

		std::mutex cooldownLock;
		std::array<Clock::time_point, kMaxId + 1> readyAt{};
		std::array<bool, kMaxId + 1> armed{};
		std::array<bool, kMaxId + 1> committed{};

		bool Valid(std::int32_t a_id) { return a_id > 0 && a_id <= kMaxId; }

		// Native entry points, called from Papyrus (AoT_Skills.psc).
		bool PapyrusStart(RE::StaticFunctionTag*, std::int32_t a_id)
		{
			if (!Valid(a_id)) {
				return false;
			}
			const auto id = static_cast<Id>(a_id);
			switch (id) {
			case Id::Backstab:
				if (!Backstab::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { Backstab::Request(); });
				return true;
			case Id::ArrowSpray:
				if (!ArrowSpray::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { ArrowSpray::Request(); });
				return true;
			case Id::ShadowStep:
				if (!ShadowStep::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { ShadowStep::Request(); });
				return true;
			case Id::CrosscutFlurry:
				if (!CrosscutFlurry::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { CrosscutFlurry::Request(); });
				return true;
			case Id::StormfireLunge:
				if (!StormfireLunge::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { StormfireLunge::Request(Id::StormfireLunge); });
				return true;
			case Id::ThunderLunge:
				if (!StormfireLunge::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { StormfireLunge::Request(Id::ThunderLunge); });
				return true;
			case Id::StillbladeCounter:
				if (!StillbladeCounter::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { StillbladeCounter::Request(); });
				return true;
			case Id::FaultlineSlam:
				if (!FaultlineSlam::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { FaultlineSlam::Request(); });
				return true;
			case Id::ElementalConvergence:
				if (!ElementalConvergence::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { ElementalConvergence::Request(); });
				return true;
			case Id::ArrowBarrage:
				if (!ArrowBarrage::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { ArrowBarrage::Request(); });
				return true;
			case Id::ArcaneLift:
				if (!ArcaneLift::Supported()) {
					return false;
				}
				SKSE::GetTaskInterface()->AddTask([] { ArcaneLift::Request(); });
				return true;
			default:
				return false;
			}
		}

		void PapyrusStop(RE::StaticFunctionTag*, std::int32_t a_id)
		{
			switch (static_cast<Id>(a_id)) {
			case Id::Backstab:
				SKSE::GetTaskInterface()->AddTask([] { Backstab::Stop(); });
				break;
			case Id::ArrowSpray:
				SKSE::GetTaskInterface()->AddTask([] { ArrowSpray::Stop(); });
				break;
			case Id::ShadowStep:
				SKSE::GetTaskInterface()->AddTask([] { ShadowStep::Stop(); });
				break;
			case Id::CrosscutFlurry:
				SKSE::GetTaskInterface()->AddTask([] { CrosscutFlurry::Stop(); });
				break;
			case Id::StormfireLunge:
				SKSE::GetTaskInterface()->AddTask([] { StormfireLunge::Stop(Id::StormfireLunge); });
				break;
			case Id::ThunderLunge:
				SKSE::GetTaskInterface()->AddTask([] { StormfireLunge::Stop(Id::ThunderLunge); });
				break;
			case Id::StillbladeCounter:
				SKSE::GetTaskInterface()->AddTask([] { StillbladeCounter::Stop(); });
				break;
			case Id::FaultlineSlam:
				SKSE::GetTaskInterface()->AddTask([] { FaultlineSlam::Stop(); });
				break;
			case Id::ElementalConvergence:
				SKSE::GetTaskInterface()->AddTask([] { ElementalConvergence::Stop(); });
				break;
			case Id::ArrowBarrage:
				SKSE::GetTaskInterface()->AddTask([] { ArrowBarrage::Stop(); });
				break;
			case Id::ArcaneLift:
				SKSE::GetTaskInterface()->AddTask([] { ArcaneLift::Stop(); });
				break;
			default:
				break;
			}
		}

		bool PapyrusIsRunning(RE::StaticFunctionTag*, std::int32_t a_id)
		{
			return Valid(a_id) && Running(static_cast<Id>(a_id));
		}

		bool PapyrusIsSupported(RE::StaticFunctionTag*, std::int32_t a_id)
		{
			switch (static_cast<Id>(a_id)) {
			case Id::Backstab:
				return Backstab::Supported();
			case Id::ArrowSpray:
				return ArrowSpray::Supported();
			case Id::ShadowStep:
				return ShadowStep::Supported();
			case Id::CrosscutFlurry:
				return CrosscutFlurry::Supported();
			case Id::StormfireLunge:
			case Id::ThunderLunge:
				return StormfireLunge::Supported();
			case Id::StillbladeCounter:
				return StillbladeCounter::Supported();
			case Id::FaultlineSlam:
				return FaultlineSlam::Supported();
			case Id::ElementalConvergence:
				return ElementalConvergence::Supported();
			case Id::ArrowBarrage:
				return ArrowBarrage::Supported();
			case Id::ArcaneLift:
				return ArcaneLift::Supported();
			default:
				return false;
			}
		}

		float PapyrusCooldownLeft(RE::StaticFunctionTag*, std::int32_t a_id)
		{
			return Valid(a_id) ? CooldownLeft(static_cast<Id>(a_id)) : 0.f;
		}

		bool PapyrusMatterReady(RE::StaticFunctionTag*, std::int32_t a_id)
		{
			return Valid(a_id) && MatterReady(static_cast<Id>(a_id));
		}

		bool PapyrusMatterPresent(RE::StaticFunctionTag*, std::int32_t a_id)
		{
			return Valid(a_id) && MatterPresent(static_cast<Id>(a_id));
		}

		std::int32_t PapyrusMatterOf(RE::StaticFunctionTag*, std::int32_t a_id)
		{
			return Valid(a_id) ? static_cast<std::int32_t>(MatterOf(static_cast<Id>(a_id))) : 0;
		}

		// D1680: where each Matter says it was started, read without touching
		// the mod. Strength and Intelligence keep an auto property on the quest
		// script; Agility keeps its flag private and mirrors it in a global.
		struct MatterSource
		{
			const char* plugin;
			RE::FormID form;
			const char* script;
			const char* property;
		};

		// D1800: the reading in steps, so a refusal says where it stopped.
		// 1 yes, 0 no; negative is the step that failed: -1 quest, -2 handle
		// policy, -3 script not bound, -4 not found or not a Bool.
		struct QuestFlagRead
		{
			std::int32_t viaGetPropertyValue{ -1 };
			std::int32_t viaObjectProperty{ -1 };
		};

		QuestFlagRead ReadQuestFlagSteps(const MatterSource& a_source)
		{
			QuestFlagRead read;
			auto* data = RE::TESDataHandler::GetSingleton();
			auto* quest = data ? data->LookupForm<RE::TESQuest>(a_source.form, a_source.plugin) : nullptr;
			if (!quest) {
				return read;
			}
			auto* vm = RE::BSScript::Internal::VirtualMachine::GetSingleton();
			auto* handles = vm ? vm->GetObjectHandlePolicy() : nullptr;
			if (!handles) {
				read.viaGetPropertyValue = read.viaObjectProperty = -2;
				return read;
			}
			const auto handle = handles->GetHandleForObject(RE::FormType::Quest, quest);
			RE::BSTSmartPointer<RE::BSScript::Object> script;
			if (!vm->FindBoundObject(handle, a_source.script, script) || !script) {
				read.viaGetPropertyValue = read.viaObjectProperty = -3;
				return read;
			}
			RE::BSScript::Variable value;
			if (vm->GetPropertyValue(script, a_source.property, value) && value.IsBool()) {
				read.viaGetPropertyValue = value.GetBool() ? 1 : 0;
			} else {
				read.viaGetPropertyValue = -4;
			}
			// D1801: the auto property's own variable, read in place (Object::GetProperty).
			const auto* stored = script->GetProperty(RE::BSFixedString(a_source.property));
			if (stored && stored->IsBool()) {
				read.viaObjectProperty = stored->GetBool() ? 1 : 0;
			} else {
				read.viaObjectProperty = -4;
			}
			return read;
		}

		// D1801: started when either reading says so.
		bool ReadQuestFlag(const MatterSource& a_source)
		{
			const auto read = ReadQuestFlagSteps(a_source);
			return read.viaGetPropertyValue == 1 || read.viaObjectProperty == 1;
		}

		std::optional<MatterSource> QuestSourceOf(Matter a_matter)
		{
			switch (a_matter) {
			case Matter::Strength:
				return MatterSource{ "StrengthMatters_Core.esp", 0x000001, "SM_MainQuestScript", "IsInitialized" };
			case Matter::Intelligence:
				return MatterSource{ "IntelligenceMatters_Core.esp", 0x000801, "IM_Core", "bInitialized" };
			default:
				return std::nullopt;
			}
		}

		// D1802: the readings behind MatterReady, for the refusal line and the probe.
		RE::BSFixedString PapyrusMatterWhy(RE::StaticFunctionTag*, std::int32_t a_id)
		{
			if (!Valid(a_id)) {
				return "invalid";
			}
			const auto id = static_cast<Id>(a_id);
			std::string text = "present=" + std::to_string(MatterPresent(id) ? 1 : 0);
			if (MatterPresent(id)) {
				if (const auto source = QuestSourceOf(MatterOf(id))) {
					const auto read = ReadQuestFlagSteps(*source);
					text += " gpv=" + std::to_string(read.viaGetPropertyValue) + " prop=" + std::to_string(read.viaObjectProperty);
				} else if (MatterOf(id) == Matter::Agility) {
					auto* data = RE::TESDataHandler::GetSingleton();
					auto* flag = data ? data->LookupForm<RE::TESGlobal>(0x000D6A, "AgilityMatters_Core.esp") : nullptr;
					text += flag ? " global=" + std::to_string(flag->value) : std::string(" global=none");
				}
			}
			text += " ready=" + std::to_string(MatterReady(id) ? 1 : 0);
			SKSE::log::info("Skills | matter of skill {}: {}", a_id, text);
			return text;
		}

		std::int32_t PapyrusGetVersion(RE::StaticFunctionTag*)
		{
			return static_cast<std::int32_t>(Version::kMajor * 10000 + Version::kMinor * 100 + Version::kPatch);
		}
	}

	Cost CostOf(Id a_id)
	{
		// The approved list of 2026-12-15 (D1196).
		switch (a_id) {
		case Id::Backstab:
			return { 25.f, 10.f, 0 };
		case Id::ArrowSpray:
			return { 30.f, 15.f, 3 };
		case Id::ShadowStep:
			return { 40.f, 12.f, 0 };
		case Id::CrosscutFlurry:
			return { 40.f, 12.f, 0 };
		case Id::StormfireLunge:
			return { 45.f, 15.f, 0 };
		case Id::StillbladeCounter:
			return { 35.f, 25.f, 0 };
		case Id::FaultlineSlam:
			return { 50.f, 20.f, 0 };
		case Id::ElementalConvergence:
			return { 0.f, 20.f, 0, 120.f };
		case Id::ArrowBarrage:
			return { 60.f, 45.f, 10 };
		case Id::ArcaneLift:
			return { 0.f, 40.f, 0, 150.f };
		case Id::ThunderLunge:
			// D1678: the lunge alone, cheaper and sooner back than the Stormfire Lunge.
			return { 30.f, 10.f, 0 };
		default:
			return {};
		}
	}

	Matter MatterOf(Id a_id)
	{
		// D1680: the family of each skill, the same as the vendor table.
		switch (a_id) {
		case Id::Backstab:
		case Id::ArrowSpray:
		case Id::ShadowStep:
		case Id::ArrowBarrage:
			return Matter::Agility;
		case Id::CrosscutFlurry:
		case Id::StormfireLunge:
		case Id::StillbladeCounter:
		case Id::FaultlineSlam:
		case Id::ThunderLunge:
			return Matter::Strength;
		case Id::ElementalConvergence:
		case Id::ArcaneLift:
			return Matter::Intelligence;
		default:
			return Matter::None;
		}
	}

	bool MatterReady(Id a_id)
	{
		// D1715: not loaded is not started, without looking up a form of a plugin that is not there.
		if (!MatterPresent(a_id)) {
			return false;
		}
		switch (MatterOf(a_id)) {
		case Matter::Strength:
			return ReadQuestFlag(*QuestSourceOf(Matter::Strength));
		case Matter::Intelligence:
			return ReadQuestFlag(*QuestSourceOf(Matter::Intelligence));
		case Matter::Agility:
			{
				// AM_Core keeps _initialized private; AM_Initialized (0xD6A) is its mirror.
				auto* data = RE::TESDataHandler::GetSingleton();
				auto* flag = data ? data->LookupForm<RE::TESGlobal>(0x000D6A, "AgilityMatters_Core.esp") : nullptr;
				return flag && flag->value >= 1.f;
			}
		default:
			// D1681: a Matter not installed (no quest, no global) is not started.
			return false;
		}
	}

	bool MatterPresent(Id a_id)
	{
		std::string_view plugin;
		switch (MatterOf(a_id)) {
		case Matter::Strength:
			plugin = "StrengthMatters_Core.esp"sv;
			break;
		case Matter::Intelligence:
			plugin = "IntelligenceMatters_Core.esp"sv;
			break;
		case Matter::Agility:
			plugin = "AgilityMatters_Core.esp"sv;
			break;
		default:
			return false;
		}
		auto* data = RE::TESDataHandler::GetSingleton();
		return data && (data->LookupLoadedModByName(plugin) || data->LookupLoadedLightModByName(plugin));
	}

	void Notice(Id a_id, const char* a_reason)
	{
		SKSE::log::info("skill {} notice {}", static_cast<std::int32_t>(a_id), a_reason);
		if (auto* source = SKSE::GetModCallbackEventSource()) {
			SKSE::ModCallbackEvent event{ RE::BSFixedString("AoT_SkillNotice"), RE::BSFixedString(a_reason),
				static_cast<float>(static_cast<std::int32_t>(a_id)), RE::PlayerCharacter::GetSingleton() };
			source->SendEvent(&event);
		}
	}

	void Notice(Id a_id, const char* a_reason, const char* a_detail)
	{
		SKSE::log::info("skill {} notice {}:{}", static_cast<std::int32_t>(a_id), a_reason, a_detail);
		if (auto* source = SKSE::GetModCallbackEventSource()) {
			SKSE::ModCallbackEvent event{ RE::BSFixedString("AoT_SkillNotice"), RE::BSFixedString(a_reason),
				static_cast<float>(static_cast<std::int32_t>(a_id)), RE::PlayerCharacter::GetSingleton() };
			source->SendEvent(&event);
		}
	}

	bool Afford(Id a_id, RE::Actor* a_actor)
	{
		if (!a_actor) {
			return false;
		}
		if (AnyRunning(a_id)) {
			Notice(a_id, "busy");
			return false;
		}
		if (CooldownLeft(a_id) > 0.f) {
			Notice(a_id, "cooldown");
			return false;
		}
		const auto cost = CostOf(a_id);
		const auto stamina = a_actor->AsActorValueOwner()->GetActorValue(RE::ActorValue::kStamina);
		if (!(stamina >= cost.stamina)) {
			Notice(a_id, "stamina");
			return false;
		}
		if (cost.magicka > 0.f) {
			const auto magicka = a_actor->AsActorValueOwner()->GetActorValue(RE::ActorValue::kMagicka);
			if (!(magicka >= cost.magicka)) {
				Notice(a_id, "magicka");
				return false;
			}
		}
		return true;
	}

	void Charge(Id a_id, RE::Actor* a_actor)
	{
		const auto cost = CostOf(a_id);
		if (a_actor && cost.stamina > 0.f) {
			a_actor->AsActorValueOwner()->DamageActorValue(RE::ActorValue::kStamina, cost.stamina);
		}
		if (a_actor && cost.magicka > 0.f) {
			a_actor->AsActorValueOwner()->DamageActorValue(RE::ActorValue::kMagicka, cost.magicka);
		}
		{
			std::scoped_lock lock(cooldownLock);
			readyAt[static_cast<std::size_t>(a_id)] = Clock::now() +
				std::chrono::duration_cast<Clock::duration>(std::chrono::duration<float>(cost.cooldownSeconds));
		}
		SKSE::log::info("skill {} charged stamina={:.0f} magicka={:.0f} cooldown={:.0f}s", static_cast<std::int32_t>(a_id), cost.stamina, cost.magicka, cost.cooldownSeconds);
	}

	void LogUse(Id a_id, RE::FormID a_target, std::uint32_t a_hits, float a_damage, bool a_interrupted, bool a_charged)
	{
		SKSE::log::info("skill {} use target={:08X} hit={} damage={:.1f} interrupted={} cooldown-charged={}",
			static_cast<std::int32_t>(a_id), a_target, a_hits, a_damage, a_interrupted ? "yes" : "no", a_charged ? "yes" : "no");
	}

	void Arm(Id a_id)
	{
		const auto i = static_cast<std::size_t>(a_id);
		if (i > static_cast<std::size_t>(kMaxId)) {
			return;
		}
		armed[i] = true;
		committed[i] = false;
		SKSE::log::info("skill {} armed: cost and cooldown wait for the effect", static_cast<std::int32_t>(a_id));
	}

	bool Commit(Id a_id, RE::Actor* a_actor)
	{
		const auto i = static_cast<std::size_t>(a_id);
		if (i > static_cast<std::size_t>(kMaxId) || committed[i]) {
			return false;
		}
		committed[i] = true;
		Charge(a_id, a_actor);
		return true;
	}

	bool Committed(Id a_id)
	{
		const auto i = static_cast<std::size_t>(a_id);
		return i <= static_cast<std::size_t>(kMaxId) && committed[i];
	}

	void LogEnd(Id a_id, RE::FormID a_target, std::uint32_t a_hits, float a_damage, std::string_view a_reason, std::string_view a_extra)
	{
		const auto i = static_cast<std::size_t>(a_id);
		if (i > static_cast<std::size_t>(kMaxId)) {
			return;
		}
		const bool complete = a_reason == "complete";
		SKSE::log::info("skill {} use target={:08X} hit={} damage={:.1f} interrupted={} cut={} cooldown-charged={}{}{}",
			static_cast<std::int32_t>(a_id), a_target, a_hits, a_damage, complete ? "no" : "yes",
			complete ? std::string_view("none") : a_reason, committed[i] ? "yes" : "no", a_extra.empty() ? "" : " ", a_extra);
		armed[i] = false;
		committed[i] = false;
	}

	float CooldownLeft(Id a_id)
	{
		std::scoped_lock lock(cooldownLock);
		const auto left = std::chrono::duration<float>(readyAt[static_cast<std::size_t>(a_id)] - Clock::now()).count();
		return left > 0.f ? left : 0.f;
	}

	bool Running(Id a_id)
	{
		switch (a_id) {
		case Id::Backstab:
			return Backstab::Running();
		case Id::ArrowSpray:
			return ArrowSpray::Running();
		case Id::ShadowStep:
			return ShadowStep::Running();
		case Id::CrosscutFlurry:
			return CrosscutFlurry::Running();
		case Id::StormfireLunge:
			return StormfireLunge::Running(Id::StormfireLunge);
		case Id::ThunderLunge:
			return StormfireLunge::Running(Id::ThunderLunge);
		case Id::StillbladeCounter:
			return StillbladeCounter::Running();
		case Id::FaultlineSlam:
			return FaultlineSlam::Running();
		case Id::ElementalConvergence:
			return ElementalConvergence::Running();
		case Id::ArrowBarrage:
			return ArrowBarrage::Running();
		case Id::ArcaneLift:
			return ArcaneLift::Running();
		default:
			return false;
		}
	}

	bool AnyRunning(Id a_except)
	{
		for (std::int32_t id = 1; id <= kMaxId; ++id) {
			if (static_cast<Id>(id) != a_except && Running(static_cast<Id>(id))) {
				return true;
			}
		}
		return false;
	}

	void ResetCooldowns()
	{
		// D1197: a cooldown does not cross a load; it lives in this session only.
		std::scoped_lock lock(cooldownLock);
		readyAt.fill({});
	}

	void OnPostPostLoad()
	{
		Backstab::OnPostPostLoad();
		ArrowSpray::OnPostPostLoad();
		ShadowStep::OnPostPostLoad();
		CrosscutFlurry::OnPostPostLoad();
		StormfireLunge::OnPostPostLoad();
		StillbladeCounter::OnPostPostLoad();
		FaultlineSlam::OnPostPostLoad();
		ElementalConvergence::OnPostPostLoad();
		ArrowBarrage::OnPostPostLoad();
		ArcaneLift::OnPostPostLoad();
	}

	void OnDataLoaded()
	{
		Backstab::OnDataLoaded();
		ArrowSpray::OnDataLoaded();
		ShadowStep::OnDataLoaded();
		CrosscutFlurry::OnDataLoaded();
		StormfireLunge::OnDataLoaded();
		StillbladeCounter::OnDataLoaded();
		FaultlineSlam::OnDataLoaded();
		ElementalConvergence::OnDataLoaded();
		ArrowBarrage::OnDataLoaded();
		ArcaneLift::OnDataLoaded();
	}

	void OnPreLoadGame()
	{
		Backstab::OnPreLoadGame();
		ArrowSpray::OnPreLoadGame();
		ShadowStep::OnPreLoadGame();
		CrosscutFlurry::OnPreLoadGame();
		StormfireLunge::OnPreLoadGame();
		StillbladeCounter::OnPreLoadGame();
		FaultlineSlam::OnPreLoadGame();
		ElementalConvergence::OnPreLoadGame();
		ArrowBarrage::OnPreLoadGame();
		ArcaneLift::OnPreLoadGame();
	}

	void OnPostLoadGame()
	{
		ResetCooldowns();
		Backstab::OnPostLoadGame();
		ArrowSpray::OnPostLoadGame();
		ShadowStep::OnPostLoadGame();
		CrosscutFlurry::OnPostLoadGame();
		StormfireLunge::OnPostLoadGame();
		StillbladeCounter::OnPostLoadGame();
		FaultlineSlam::OnPostLoadGame();
		ElementalConvergence::OnPostLoadGame();
		ArrowBarrage::OnPostLoadGame();
		ArcaneLift::OnPostLoadGame();
		Poise::Clear();
	}

	bool RegisterPapyrus(RE::BSScript::IVirtualMachine* a_vm)
	{
		constexpr auto script = "AoT_Skills"sv;
		a_vm->RegisterFunction("Start"sv, script, PapyrusStart);
		a_vm->RegisterFunction("Stop"sv, script, PapyrusStop);
		a_vm->RegisterFunction("IsRunning"sv, script, PapyrusIsRunning);
		a_vm->RegisterFunction("IsSupported"sv, script, PapyrusIsSupported);
		a_vm->RegisterFunction("CooldownLeft"sv, script, PapyrusCooldownLeft);
		a_vm->RegisterFunction("GetVersion"sv, script, PapyrusGetVersion);
		a_vm->RegisterFunction("MatterReady"sv, script, PapyrusMatterReady);
		a_vm->RegisterFunction("MatterOf"sv, script, PapyrusMatterOf);
		a_vm->RegisterFunction("MatterPresent"sv, script, PapyrusMatterPresent);
		a_vm->RegisterFunction("MatterWhy"sv, script, PapyrusMatterWhy);
		return true;
	}
}
