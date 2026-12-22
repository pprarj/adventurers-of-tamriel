#include "CardGraph/CardPreload.h"

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstring>
#include <thread>

namespace AoT::CardPreload
{
	namespace
	{
		using Clock = std::chrono::steady_clock;

		// The clips of the card in the first person project; the open and the
		// turn first (D1912), the taps after them.
		constexpr std::string_view kFolder = "animations\\aotcard\\"sv;
		constexpr std::array<std::string_view, 6> kFirst{ "aot_card_enter"sv, "aot_card_hold"sv, "aot_card_exit"sv, "aot_card_flip"sv, "aot_card_back"sv, "aot_card_return"sv };

		// Where the game keeps them, as AnimationFileInfo names them: the
		// lowercase folder from "meshes" and the lowercase name without the
		// extension (D1913). The vanilla first person folder checks that the
		// names are written that way: loaded clips of it must match.
		constexpr std::string_view kCardDir = "meshes\\actors\\character\\_1stperson\\animations\\aotcard"sv;
		constexpr std::string_view kVanillaDir = "meshes\\actors\\character\\_1stperson\\animations"sv;
		constexpr std::string_view kEntryName = "aot_card_enter"sv;

		// hkbClipGenerator::animationBindingIndex (hkbClipGenerator.h, 0x70) in
		// a stand-in of the generator's size (0x110): the manager's Queue reads
		// the index, nothing else of the generator (D1912).
		constexpr std::size_t kGeneratorSize = 0x110;
		constexpr std::size_t kBindingIndexAt = 0x70;
		static_assert(sizeof(RE::hkbClipGenerator) == kGeneratorSize);

		constexpr auto kStep = std::chrono::milliseconds(250);
		constexpr std::int64_t kFindForMs = 20000;
		constexpr std::int64_t kWatchForMs = 60000;
		constexpr int kQueueLineEvery = 4;  // one queue line a second

		enum class Phase
		{
			kFind,
			kWatch,
			kDone
		};

		std::atomic<std::uint32_t> g_gen{ 0 };
		std::atomic<bool> g_done{ true };

		// Main thread only.
		struct State
		{
			std::uint32_t gen{ 0 };
			Clock::time_point loadedAt{};
			Phase phase{ Phase::kDone };
			std::int64_t queuedAtMs{ -1 };
			double queueMs{ 0.0 };
			std::uint32_t clips{ 0 };
			std::int32_t graph{ -1 };
			std::string project;
			std::int32_t entryIndex{ -1 };
			std::uint32_t queueAtQueue{ 0 };
			std::uint32_t loadedAtQueue{ 0 };
			int steps{ 0 };
		};
		State g_state;

		// D1921: which end of queuedAnimations the game serves next, as the
		// front step saw it (1 index 0, 0 the last index, -1 not known).
		std::atomic<int> g_serveEnd{ -1 };

		std::uint32_t Crc(std::string_view a_text)
		{
			return RE::BSCRC32<std::string_view>()(a_text);
		}

		std::string Lower(std::string_view a_text)
		{
			std::string out(a_text);
			for (auto& c : out) {
				c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
			}
			return out;
		}

		std::int64_t SinceLoadMs()
		{
			return std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now() - g_state.loadedAt).count();
		}

		struct ManagerView
		{
			std::uint32_t queued{ 0 };
			std::uint32_t loaded{ 0 };
			bool entryLoaded{ false };
			std::uint32_t vanillaHits{ 0 };
			std::uint32_t cardHits{ 0 };
		};

		// The manager's arrays, read under the lock the game's queue update
		// runs under (lockB, at 0x14).
		ManagerView ReadManager(RE::AnimationFileManagerSingleton* a_manager)
		{
			ManagerView view;
			if (!a_manager) {
				return view;
			}
			static const std::uint32_t cardDir = Crc(kCardDir);
			static const std::uint32_t vanillaDir = Crc(kVanillaDir);
			static const std::uint32_t entry = Crc(kEntryName);
			RE::BSSpinLockGuard guard(a_manager->lockB);
			view.queued = a_manager->queuedAnimations.size();
			view.loaded = a_manager->loadedAnimations.size();
			for (const auto& item : a_manager->loadedAnimations) {
				if (item.fileInfo.crc32Path == vanillaDir) {
					++view.vanillaHits;
				} else if (item.fileInfo.crc32Path == cardDir) {
					++view.cardHits;
					if (item.fileInfo.crc32Filename == entry) {
						view.entryLoaded = true;
					}
				}
			}
			return view;
		}

		// The card clips of one graph, by binding index: the first six in
		// kFirst order, then the rest.
		std::vector<std::uint16_t> CardClips(RE::BShkbAnimationGraph* a_graph, std::int32_t& a_entry)
		{
			std::vector<std::uint16_t> first(kFirst.size(), 0xFFFF);
			std::vector<std::uint16_t> rest;
			a_entry = -1;
			auto* setup = a_graph->characterInstance.setup.get();
			auto* data = setup ? setup->data.get() : nullptr;
			auto* strings = data ? data->stringData.get() : nullptr;
			if (!strings) {
				return {};
			}
			const auto& names = strings->animationNames;
			for (std::int32_t i = 0; i < names.size() && i < 0xFFFF; ++i) {
				const auto lower = Lower(names[i].c_str());
				const auto at = lower.find(kFolder);
				if (at == std::string::npos) {
					continue;
				}
				auto stem = std::string_view(lower).substr(at + kFolder.size());
				if (stem.ends_with(".hkx"sv)) {
					stem.remove_suffix(4);
				}
				const auto index = static_cast<std::uint16_t>(i);
				bool placed = false;
				for (std::size_t k = 0; k < kFirst.size(); ++k) {
					if (stem == kFirst[k]) {
						first[k] = index;
						placed = true;
						if (k == 0) {
							a_entry = i;
						}
						break;
					}
				}
				if (!placed) {
					rest.push_back(index);
				}
			}
			std::vector<std::uint16_t> out;
			for (auto index : first) {
				if (index != 0xFFFF) {
					out.push_back(index);
				}
			}
			out.insert(out.end(), rest.begin(), rest.end());
			return out;
		}

		void Queue(RE::AnimationFileManagerSingleton* a_manager, RE::BShkbAnimationGraph* a_graph, const std::vector<std::uint16_t>& a_clips)
		{
			// hkbContext holds an hkRefPtr to a type the library only declares, so
			// it cannot be built or destroyed here: a zeroed block of its size with
			// the character and the behavior graph written at their offsets.
			alignas(alignof(RE::hkbContext)) std::array<std::byte, sizeof(RE::hkbContext)> contextBytes{};
			RE::hkbCharacter* character = std::addressof(a_graph->characterInstance);
			RE::hkbBehaviorGraph* behavior = a_graph->behaviorGraph;
			std::memcpy(contextBytes.data() + offsetof(RE::hkbContext, character), &character, sizeof(character));
			std::memcpy(contextBytes.data() + offsetof(RE::hkbContext, behavior), &behavior, sizeof(behavior));
			const auto& context = *reinterpret_cast<const RE::hkbContext*>(contextBytes.data());
			alignas(16) std::array<std::byte, kGeneratorSize> generator{};
			for (auto index : a_clips) {
				generator.fill(std::byte{ 0 });
				std::memcpy(generator.data() + kBindingIndexAt, &index, sizeof(index));
				a_manager->Queue(context, reinterpret_cast<RE::hkbClipGenerator*>(generator.data()), nullptr);
			}
		}

		// Rank of a card clip by its name: the kFirst order, then the rest.
		std::size_t Rank(std::uint32_t a_crcName)
		{
			static const auto crcs = []() {
				std::array<std::uint32_t, kFirst.size()> out{};
				for (std::size_t k = 0; k < kFirst.size(); ++k) {
					out[k] = Crc(kFirst[k]);
				}
				return out;
			}();
			for (std::size_t k = 0; k < crcs.size(); ++k) {
				if (crcs[k] == a_crcName) {
					return k;
				}
			}
			return crcs.size();
		}

		struct FrontResult
		{
			std::uint32_t size{ 0 };
			std::uint32_t found{ 0 };
			std::int64_t firstAt{ -1 };
			std::int64_t lastAt{ -1 };
			int to{ -1 };  // 1 index 0, 0 the last index, -1 not moved
			std::int64_t entryAt{ -1 };
			double ms{ 0.0 };
		};

		// D1921: the card clips go to the end of the queue the game serves
		// next. Queue adds them at one end; the run of f22u measured that the
		// game serves the queue in the order it was filled (the clips came out
		// after the ~4460 asked before them), so the end they were added at is
		// the last one served and the other end is the first. Only the order of
		// the elements changes, under the lock the game's queue update runs
		// under (lockB): no element is added or removed, the array keeps its
		// size and its memory.
		FrontResult Front(RE::AnimationFileManagerSingleton* a_manager)
		{
			FrontResult result;
			if (!a_manager) {
				return result;
			}
			static const std::uint32_t cardDir = Crc(kCardDir);
			static const std::uint32_t entry = Crc(kEntryName);
			using Item = RE::AnimationFileManagerSingleton::QueuedAnimation;
			const auto start = Clock::now();
			RE::BSSpinLockGuard guard(a_manager->lockB);
			auto& queue = a_manager->queuedAnimations;
			const auto size = queue.size();
			result.size = size;
			std::vector<Item> ours;
			std::vector<Item> others;
			ours.reserve(32);
			others.reserve(size);
			for (std::uint32_t i = 0; i < size; ++i) {
				const auto& item = queue[i];
				if (item.fileInfo.crc32Path == cardDir) {
					if (result.firstAt < 0) {
						result.firstAt = i;
					}
					result.lastAt = i;
					ours.push_back(item);
				} else {
					others.push_back(item);
				}
			}
			result.found = static_cast<std::uint32_t>(ours.size());
			if (ours.empty() || ours.size() == size) {
				result.ms = std::chrono::duration<double, std::milli>(Clock::now() - start).count();
				return result;
			}
			if (result.lastAt == static_cast<std::int64_t>(size) - 1) {
				result.to = 1;
			} else if (result.firstAt == 0) {
				result.to = 0;
			} else {
				// Neither end: where Queue put them is not known, nothing moves.
				result.ms = std::chrono::duration<double, std::milli>(Clock::now() - start).count();
				return result;
			}
			std::stable_sort(ours.begin(), ours.end(), [](const Item& a_left, const Item& a_right) {
				return Rank(a_left.fileInfo.crc32Filename) < Rank(a_right.fileInfo.crc32Filename);
			});
			std::uint32_t at = 0;
			if (result.to == 1) {
				for (const auto& item : ours) {
					queue[at++] = item;
				}
				for (const auto& item : others) {
					queue[at++] = item;
				}
			} else {
				for (const auto& item : others) {
					queue[at++] = item;
				}
				for (auto it = ours.rbegin(); it != ours.rend(); ++it) {
					queue[at++] = *it;
				}
			}
			for (std::uint32_t i = 0; i < size; ++i) {
				if (queue[i].fileInfo.crc32Path == cardDir && queue[i].fileInfo.crc32Filename == entry) {
					result.entryAt = i;
					break;
				}
			}
			g_serveEnd.store(result.to);
			result.ms = std::chrono::duration<double, std::milli>(Clock::now() - start).count();
			return result;
		}

		// The entry clip's place in the queue, counted from the end served next
		// (0 = next); -1 when it is not queued or the end is not known.
		std::int64_t EntryPlace(RE::AnimationFileManagerSingleton* a_manager, std::uint32_t& a_size)
		{
			a_size = 0;
			const int end = g_serveEnd.load();
			if (!a_manager || end < 0) {
				return -1;
			}
			static const std::uint32_t cardDir = Crc(kCardDir);
			static const std::uint32_t entry = Crc(kEntryName);
			RE::BSSpinLockGuard guard(a_manager->lockB);
			const auto& queue = a_manager->queuedAnimations;
			a_size = queue.size();
			for (std::uint32_t i = 0; i < a_size; ++i) {
				if (queue[i].fileInfo.crc32Path == cardDir && queue[i].fileInfo.crc32Filename == entry) {
					return end == 1 ? static_cast<std::int64_t>(i) : static_cast<std::int64_t>(a_size) - 1 - i;
				}
			}
			return -1;
		}

		void Finish(const ManagerView& a_view, bool a_loaded)
		{
			const auto now = SinceLoadMs();
			if (a_loaded) {
				SKSE::log::info("CardPreload: preload clips={} graph={}:{} entry={} queued_at_ms={} queue_ms={:.2f} queue_at_queue={} loaded_at_queue={} loaded_at_ms={} ms={} vanilla_hits={} card_hits={}", g_state.clips, g_state.graph, g_state.project, g_state.entryIndex, g_state.queuedAtMs, g_state.queueMs, g_state.queueAtQueue, g_state.loadedAtQueue, now, now - g_state.queuedAtMs, a_view.vanillaHits, a_view.cardHits);
			} else {
				SKSE::log::info("CardPreload: preload clips={} graph={}:{} entry={} queued_at_ms={} queue_ms={:.2f} queue_at_queue={} loaded_at_queue={} loaded_at_ms=none ms=none watched_ms={} queue_now={} vanilla_hits={} card_hits={}", g_state.clips, g_state.graph, g_state.project, g_state.entryIndex, g_state.queuedAtMs, g_state.queueMs, g_state.queueAtQueue, g_state.loadedAtQueue, now - g_state.queuedAtMs, a_view.queued, a_view.vanillaHits, a_view.cardHits);
			}
			g_state.phase = Phase::kDone;
			g_done.store(true);
		}

		// Main thread, every kStep until done.
		void Step(std::uint32_t a_gen)
		{
			if (a_gen != g_state.gen || a_gen != g_gen.load() || g_state.phase == Phase::kDone) {
				return;
			}
			auto* manager = RE::AnimationFileManagerSingleton::GetSingleton();
			if (g_state.phase == Phase::kFind) {
				auto* player = RE::PlayerCharacter::GetSingleton();
				RE::BSAnimationGraphManagerPtr graphs;
				if (manager && player && player->GetAnimationGraphManager(graphs) && graphs) {
					std::uint32_t index = 0;
					for (auto& graph : graphs->graphs) {
						if (graph) {
							std::int32_t entry = -1;
							const auto clips = CardClips(graph.get(), entry);
							if (!clips.empty()) {
								const auto before = ReadManager(manager);
								const auto start = Clock::now();
								Queue(manager, graph.get(), clips);
								g_state.queueMs = std::chrono::duration<double, std::milli>(Clock::now() - start).count();
								g_state.queuedAtMs = SinceLoadMs();
								g_state.clips = static_cast<std::uint32_t>(clips.size());
								g_state.graph = static_cast<std::int32_t>(index);
								g_state.project = std::string(std::string_view(graph->projectName));
								g_state.entryIndex = entry;
								g_state.queueAtQueue = before.queued;
								g_state.loadedAtQueue = before.loaded;
								g_state.phase = Phase::kWatch;
								g_state.steps = 0;
								SKSE::log::info("CardPreload: queued clips={} graph={}:{} entry={} at_ms={} queue_ms={:.2f} queue={} loaded={} entry_loaded={}", g_state.clips, g_state.graph, g_state.project, entry, g_state.queuedAtMs, g_state.queueMs, before.queued, before.loaded, before.entryLoaded);
								const auto front = Front(manager);
								SKSE::log::info("CardPreload: front found={} at={}..{} size={} to={} entry_at={} at_ms={} ms={:.2f}", front.found, front.firstAt, front.lastAt, front.size, front.to == 1 ? "first"sv : (front.to == 0 ? "last"sv : "none"sv), front.entryAt, SinceLoadMs(), front.ms);
								break;
							}
						}
						++index;
					}
				}
				if (g_state.phase == Phase::kFind && SinceLoadMs() > kFindForMs) {
					SKSE::log::warn("CardPreload: no graph of the player lists the card clips in {} ms, nothing preloaded", kFindForMs);
					g_state.phase = Phase::kDone;
					g_done.store(true);
				}
				return;
			}
			// kWatch
			const auto view = ReadManager(manager);
			if (view.entryLoaded) {
				Finish(view, true);
				return;
			}
			if (++g_state.steps % kQueueLineEvery == 0) {
				std::uint32_t size = 0;
				const auto place = EntryPlace(manager, size);
				SKSE::log::info("CardPreload: queue at_ms={} queued={} loaded={} entry_place={} vanilla_hits={} card_hits={}", SinceLoadMs(), view.queued, view.loaded, place, view.vanillaHits, view.cardHits);
			}
			if (SinceLoadMs() - g_state.queuedAtMs > kWatchForMs) {
				Finish(view, false);
			}
		}
	}

	void OnGameLoaded()
	{
		const auto gen = g_gen.fetch_add(1) + 1;
		g_done.store(false);
		auto* task = SKSE::GetTaskInterface();
		if (!task) {
			return;
		}
		task->AddTask([gen]() {
			g_state = State{};
			g_state.gen = gen;
			g_state.loadedAt = Clock::now();
			g_state.phase = Phase::kFind;
			Step(gen);
		});
		std::thread([gen]() {
			const auto limit = (kFindForMs + kWatchForMs) / kStep.count() + 8;
			for (std::int64_t i = 0; i < limit; ++i) {
				std::this_thread::sleep_for(kStep);
				if (g_gen.load() != gen || g_done.load()) {
					return;
				}
				if (auto* task = SKSE::GetTaskInterface()) {
					task->AddTask([gen]() { Step(gen); });
				}
			}
		}).detach();
	}

	void Cancel()
	{
		g_gen.fetch_add(1);
		g_done.store(true);
		g_serveEnd.store(-1);
	}

	std::string Describe()
	{
		auto* manager = RE::AnimationFileManagerSingleton::GetSingleton();
		if (!manager) {
			return "entry_clip=none";
		}
		const auto view = ReadManager(manager);
		if (view.entryLoaded) {
			return "entry_clip=loaded";
		}
		std::uint32_t size = 0;
		const auto place = EntryPlace(manager, size);
		return fmt::format("entry_clip=not_loaded entry_place={} queued={}", place, view.queued);
	}
}
