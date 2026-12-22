#include "EscGuard/EscGuard.h"

namespace AoT::EscGuard
{
	namespace
	{
		constexpr std::uint32_t kEscScanCode = 1;
		constexpr auto kEventName = "AoT_EscGuard"sv;

		std::atomic<std::int32_t> g_bits{ 0 };
		// The press was stopped: stop its release too, so no sink sees half a key.
		std::atomic<bool> g_heldStopped{ false };
		std::atomic<bool> g_installed{ false };

		// Game menus that own Esc themselves. While one of them is open the
		// guard steps aside: Esc closes that menu, as the game does.
		constexpr std::array kGameMenus{
			"Journal Menu"sv, "TweenMenu"sv, "InventoryMenu"sv, "MagicMenu"sv,
			"MapMenu"sv, "StatsMenu"sv, "ContainerMenu"sv, "BarterMenu"sv,
			"Dialogue Menu"sv, "MessageBoxMenu"sv, "Console"sv, "Sleep/Wait Menu"sv,
			"Lockpicking Menu"sv, "Book Menu"sv, "FavoritesMenu"sv, "Crafting Menu"sv,
			"Training Menu"sv, "LevelUp Menu"sv, "GiftMenu"sv, "Main Menu"sv,
			"Loading Menu"sv, "RaceSex Menu"sv, "Tutorial Menu"sv, "Credits Menu"sv
		};

		bool GameMenuOpen()
		{
			auto* ui = RE::UI::GetSingleton();
			if (!ui) {
				return true;
			}
			for (const auto name : kGameMenus) {
				if (ui->IsMenuOpen(name)) {
					return true;
				}
			}
			return false;
		}

		void SendGuardEvent(std::int32_t a_bits)
		{
			auto* task = SKSE::GetTaskInterface();
			auto send = [a_bits]() {
				auto* source = SKSE::GetModCallbackEventSource();
				if (!source) {
					return;
				}
				SKSE::ModCallbackEvent ev{ RE::BSFixedString(kEventName), RE::BSFixedString("esc"), static_cast<float>(a_bits), nullptr };
				source->SendEvent(&ev);
			};
			if (task) {
				task->AddTask(send);
			} else {
				send();
			}
		}

		class Sink final : public RE::BSTEventSink<RE::InputEvent*>
		{
		public:
			static Sink* Get()
			{
				static Sink sink;
				return &sink;
			}

			RE::BSEventNotifyControl ProcessEvent(RE::InputEvent* const* a_event, RE::BSTEventSource<RE::InputEvent*>*) override
			{
				if (!a_event) {
					return RE::BSEventNotifyControl::kContinue;
				}
				for (auto* e = *a_event; e; e = e->next) {
					if (e->GetEventType() != RE::INPUT_EVENT_TYPE::kButton || e->GetDevice() != RE::INPUT_DEVICE::kKeyboard) {
						continue;
					}
					auto* button = e->AsButtonEvent();
					if (!button || button->GetIDCode() != kEscScanCode) {
						continue;
					}
					if (button->IsDown()) {
						const auto bits = g_bits.load();
						if (bits == 0 || GameMenuOpen()) {
							return RE::BSEventNotifyControl::kContinue;
						}
						g_heldStopped.store(true);
						SKSE::log::info("EscGuard: Esc stopped, bits={}", bits);
						SendGuardEvent(bits);
						return RE::BSEventNotifyControl::kStop;
					}
					if (g_heldStopped.load()) {
						if (button->IsUp()) {
							g_heldStopped.store(false);
						}
						return RE::BSEventNotifyControl::kStop;
					}
				}
				return RE::BSEventNotifyControl::kContinue;
			}
		};

		void PapyrusSet(RE::StaticFunctionTag*, std::int32_t a_bit, bool a_on)
		{
			const auto bit = a_bit & (kCard | kPortrait | kGuildPage);
			if (bit == 0) {
				return;
			}
			const auto bits = a_on ? (g_bits.fetch_or(bit) | bit) : (g_bits.fetch_and(~bit) & ~bit);
			SKSE::log::info("EscGuard: bit {} {} -> bits={}", bit, a_on ? "on" : "off", bits);
		}

		std::int32_t PapyrusState(RE::StaticFunctionTag*)
		{
			return g_installed.load() ? g_bits.load() : -1;
		}
	}

	void Install()
	{
		if (g_installed.load()) {
			return;
		}
		auto* input = RE::BSInputDeviceManager::GetSingleton();
		if (!input) {
			SKSE::log::warn("EscGuard: no input manager, guard not installed");
			return;
		}
		input->PrependEventSink(Sink::Get());
		g_installed.store(true);
		SKSE::log::info("EscGuard: sink placed first in the input chain");
	}

	void Reset()
	{
		g_bits.store(0);
		g_heldStopped.store(false);
	}

	bool RegisterPapyrus(RE::BSScript::IVirtualMachine* a_vm)
	{
		constexpr auto script = "AoT_Skills"sv;
		a_vm->RegisterFunction("EscGuardSet"sv, script, PapyrusSet);
		a_vm->RegisterFunction("EscGuardState"sv, script, PapyrusState);
		return true;
	}
}
