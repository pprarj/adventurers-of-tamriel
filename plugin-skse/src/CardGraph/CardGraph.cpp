#include "CardGraph/CardGraph.h"
#include "CardGraph/CardPreload.h"

#include <functional>

namespace AoT::CardGraph
{
	namespace
	{
		using Clock = std::chrono::steady_clock;

		std::atomic<bool> g_watching{ false };
		std::atomic<std::int64_t> g_armedAt{ 0 };

		// The event sources the sink sits on, with the graph's index and
		// project name, so a line says which graph sent the event. Written on
		// the main thread, read from the threads that run the graphs.
		struct Source
		{
			const RE::BSTEventSource<RE::BSAnimationGraphEvent>* source;
			std::uint32_t index;
			std::string project;
		};
		std::mutex g_lock;
		std::vector<Source> g_sources;

		std::int64_t NowTicks()
		{
			return std::chrono::duration_cast<std::chrono::microseconds>(Clock::now().time_since_epoch()).count();
		}

		double SinceArmedMs()
		{
			return static_cast<double>(NowTicks() - g_armedAt.load()) / 1000.0;
		}

		bool Wanted(std::string_view a_tag)
		{
			return a_tag.starts_with("AoTCard"sv) || a_tag.starts_with("AnimObj"sv);
		}

		std::int32_t ActiveGraph(RE::BSAnimationGraphManager* a_manager)
		{
			return a_manager ? static_cast<std::int32_t>(a_manager->GetRuntimeData().activeGraph) : -1;
		}

		// D1851: what the world clock and the menus are doing, for a graph
		// that takes an event and sends nothing back (f22e48, Magelight). Main
		// thread only: it walks the menu stack. Each open menu is written with
		// its name, its flags (hex, UI_MENU_FLAGS) and its depth.
		std::string WorldState()
		{
			auto* ui = RE::UI::GetSingleton();
			auto* main = RE::Main::GetSingleton();
			std::string menus;
			bool paused = false;
			std::uint32_t pauses = 0;
			if (ui) {
				paused = ui->GameIsPaused();
				pauses = ui->numPausesGame;
				for (const auto& menu : ui->menuStack) {
					if (!menu) {
						continue;
					}
					std::string_view name = "?"sv;
					for (const auto& item : ui->menuMap) {
						if (item.second.menu.get() == menu.get()) {
							name = item.first;
							break;
						}
					}
					menus += fmt::format("{}{}:{:x}:{}", menus.empty() ? "" : ",", name, menu->menuFlags.underlying(), static_cast<int>(menu->depthPriority));
				}
			}
			const bool freeze = main && main->GetRuntimeData().freezeTime;
			return fmt::format("paused={} pauses={} freeze={} mult={:.3f} menus=[{}]", paused, pauses, freeze, RE::BSTimer::QGlobalTimeMultiplier(), menus);
		}

		class Sink final : public RE::BSTEventSink<RE::BSAnimationGraphEvent>
		{
		public:
			static Sink* Get()
			{
				static Sink sink;
				return &sink;
			}

			RE::BSEventNotifyControl ProcessEvent(const RE::BSAnimationGraphEvent* a_event, RE::BSTEventSource<RE::BSAnimationGraphEvent>* a_source) override
			{
				if (!a_event || !g_watching.load()) {
					return RE::BSEventNotifyControl::kContinue;
				}
				const std::string_view tag = a_event->tag;
				if (!Wanted(tag)) {
					return RE::BSEventNotifyControl::kContinue;
				}
				const auto t = SinceArmedMs();
				std::int32_t index = -1;
				std::string project;
				{
					std::scoped_lock guard(g_lock);
					for (const auto& s : g_sources) {
						if (s.source == a_source) {
							index = static_cast<std::int32_t>(s.index);
							project = s.project;
							break;
						}
					}
				}
				const std::string_view payload = a_event->payload;
				SKSE::log::info("CardGraph: event {} t={:.1f} graph={} project={} payload={}", tag, t, index, project, payload);
				return RE::BSEventNotifyControl::kContinue;
			}
		};

		// Main thread: takes the sink off every graph of the player, and puts
		// it back on each of them when a_on.
		void Rewire(bool a_on)
		{
			auto* player = RE::PlayerCharacter::GetSingleton();
			RE::BSAnimationGraphManagerPtr manager;
			if (!player || !player->GetAnimationGraphManager(manager) || !manager) {
				SKSE::log::warn("CardGraph: watch {} with no graph manager on the player", a_on ? "on" : "off");
				std::scoped_lock guard(g_lock);
				g_sources.clear();
				return;
			}
			std::vector<Source> sources;
			std::uint32_t index = 0;
			for (auto& graph : manager->graphs) {
				if (graph) {
					graph->RemoveEventSink<RE::BSAnimationGraphEvent>(Sink::Get());
					if (a_on) {
						graph->AddEventSink<RE::BSAnimationGraphEvent>(Sink::Get());
						sources.push_back({ graph->GetEventSource<RE::BSAnimationGraphEvent>(), index, std::string(std::string_view(graph->projectName)) });
					}
				}
				++index;
			}
			std::string names;
			for (const auto& s : sources) {
				names += fmt::format(" [{}]={}", s.index, s.project);
			}
			{
				std::scoped_lock guard(g_lock);
				g_sources = std::move(sources);
			}
			auto* camera = RE::PlayerCamera::GetSingleton();
			SKSE::log::info("CardGraph: watch {} t={:.1f} graphs={} active={} firstPerson={}{} {}", a_on ? "on" : "off", SinceArmedMs(), index, ActiveGraph(manager.get()), camera && camera->IsInFirstPerson(), names, WorldState());
		}

		void RunOnMain(std::function<void()> a_fn)
		{
			auto* task = SKSE::GetTaskInterface();
			if (task) {
				task->AddTask(std::move(a_fn));
			} else {
				a_fn();
			}
		}

		void PapyrusWatch(RE::StaticFunctionTag*, bool a_on)
		{
			if (a_on) {
				g_armedAt.store(NowTicks());
				g_watching.store(true);
			} else {
				g_watching.store(false);
			}
			RunOnMain([a_on]() { Rewire(a_on); });
		}

		void PapyrusMark(RE::StaticFunctionTag*, RE::BSFixedString a_what)
		{
			if (!g_watching.load()) {
				return;
			}
			const std::string what{ std::string_view{ a_what } };
			SKSE::log::info("CardGraph: mark {} t={:.1f}", what, SinceArmedMs());
			// D1851: the world as the main thread sees it next, on the same clock.
			RunOnMain([what]() {
				if (g_watching.load()) {
					SKSE::log::info("CardGraph: state after {} t={:.1f} {} {}", what, SinceArmedMs(), WorldState(), AoT::CardPreload::Describe());
				}
			});
		}

		// The send of AoTCardFlip/AoTCardReturn: the same NotifyAnimationGraph
		// the game runs for Debug.SendAnimationEvent, on the main thread, with
		// its return and the active graph written down.
		void PapyrusSend(RE::StaticFunctionTag*, RE::BSFixedString a_event)
		{
			const std::string name{ std::string_view{ a_event } };
			const auto queued = SinceArmedMs();
			RunOnMain([name, queued]() {
				auto* player = RE::PlayerCharacter::GetSingleton();
				if (!player) {
					SKSE::log::warn("CardGraph: send {} with no player", name);
					return;
				}
				RE::BSAnimationGraphManagerPtr manager;
				player->GetAnimationGraphManager(manager);
				const auto active = ActiveGraph(manager.get());
				const bool took = player->NotifyAnimationGraph(RE::BSFixedString(name));
				SKSE::log::info("CardGraph: send {} notify={} queued={:.1f} t={:.1f} active={} {}", name, took, queued, SinceArmedMs(), active, WorldState());
			});
		}
	}

	void Reset()
	{
		g_watching.store(false);
		std::scoped_lock guard(g_lock);
		g_sources.clear();
	}

	bool RegisterPapyrus(RE::BSScript::IVirtualMachine* a_vm)
	{
		constexpr auto script = "AoT_Skills"sv;
		a_vm->RegisterFunction("CardGraphWatch"sv, script, PapyrusWatch);
		a_vm->RegisterFunction("CardGraphMark"sv, script, PapyrusMark);
		a_vm->RegisterFunction("CardGraphSend"sv, script, PapyrusSend);
		return true;
	}
}
