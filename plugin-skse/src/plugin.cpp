#include "CardGraph/CardGraph.h"
#include "CardGraph/CardPreload.h"
#include "EscGuard/EscGuard.h"
#include "Skills/Skills.h"
#include "Version.h"

namespace
{
	void InitLog()
	{
		auto path = SKSE::log::log_directory();
		if (!path) {
			return;
		}
		*path /= fmt::format("{}.log", AoT::Version::kProjectName);
		auto sink = std::make_shared<spdlog::sinks::basic_file_sink_mt>(path->string(), true);
		auto logger = std::make_shared<spdlog::logger>(AoT::Version::kProjectName, std::move(sink));
		spdlog::set_default_logger(std::move(logger));
		spdlog::set_level(spdlog::level::info);
		spdlog::flush_on(spdlog::level::info);
	}

	void OnMessage(SKSE::MessagingInterface::Message* a_message)
	{
		if (!a_message) {
			return;
		}
		switch (a_message->type) {
		case SKSE::MessagingInterface::kPostPostLoad:
			AoT::Skills::OnPostPostLoad();
			break;
		case SKSE::MessagingInterface::kInputLoaded:
			AoT::EscGuard::Install();
			break;
		case SKSE::MessagingInterface::kDataLoaded:
			AoT::EscGuard::Install();
			AoT::Skills::OnDataLoaded();
			break;
		case SKSE::MessagingInterface::kPreLoadGame:
			AoT::CardPreload::Cancel();
			AoT::Skills::OnPreLoadGame();
			break;
		case SKSE::MessagingInterface::kSaveGame:
			AoT::Skills::OnPreLoadGame();
			break;
		case SKSE::MessagingInterface::kPostLoadGame:
		case SKSE::MessagingInterface::kNewGame:
			AoT::EscGuard::Reset();
			AoT::CardGraph::Reset();
			AoT::CardPreload::OnGameLoaded();
			AoT::Skills::OnPostLoadGame();
			break;
		default:
			break;
		}
	}
}

SKSEPluginLoad(const SKSE::LoadInterface* a_skse)
{
	if (a_skse->IsEditor() || REL::Module::IsVR()) {
		return false;
	}
	InitLog();
	SKSE::Init(a_skse, false);
	SKSE::GetMessagingInterface()->RegisterListener(OnMessage);
	SKSE::GetPapyrusInterface()->Register(AoT::Skills::RegisterPapyrus);
	SKSE::GetPapyrusInterface()->Register(AoT::EscGuard::RegisterPapyrus);
	SKSE::GetPapyrusInterface()->Register(AoT::CardGraph::RegisterPapyrus);
	SKSE::log::info("{} {} loaded runtime={}", AoT::Version::kProjectName, AoT::Version::kString, a_skse->RuntimeVersion().string());
	return true;
}
