#pragma once

// Pose banks embedded in this DLL as RCDATA (src/Skills/skills.rc, D1214).
// Each skill copies its bank into the shared clip buffer when it starts; only
// one skill runs at a time (AoT::Skills::Afford), so the buffer has one owner.
#include <Windows.h>
#include <cstddef>
#include <span>

extern "C" IMAGE_DOS_HEADER __ImageBase;

namespace AoT::Pose
{
	inline std::span<const std::byte> Embedded(int a_id)
	{
		const auto module = reinterpret_cast<HMODULE>(&__ImageBase);
		const auto resource = FindResourceW(module, MAKEINTRESOURCEW(a_id), MAKEINTRESOURCEW(10));
		if (!resource) {
			return {};
		}
		const auto size = SizeofResource(module, resource);
		const auto* data = static_cast<const std::byte*>(LockResource(LoadResource(module, resource)));
		return data ? std::span<const std::byte>(data, size) : std::span<const std::byte>{};
	}

	// Resource ids: 100 * skill id + bank (D1214).
	inline constexpr int kCrosscutFlurry = 401;
	inline constexpr int kStormfireThrust = 501;
	inline constexpr int kStormfireSpin = 502;
	inline constexpr int kStormfireThrustFirst = 503;
	inline constexpr int kStormfireSpinFirst = 504;
	inline constexpr int kStillbladeCounter = 601;
}
