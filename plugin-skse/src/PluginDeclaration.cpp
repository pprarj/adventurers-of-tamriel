// PluginDeclaration - the SKSE version data this DLL exports.
//
// Hand-written because add_commonlibsse_plugin hardcodes
// StructCompatibility::Independent, which leaves the Address Library format 5
// bit clear; SKSE for runtime 1.7.x refuses such a plugin. The generated
// translation unit is dropped in CMakeLists.txt.
//
//     bit 0  kVersionIndependentEx_NoStructUse      == StructCompatibility::Independent
//     bit 1  kVersionIndependentEx_AddressLibraryV5
//
// SKSE for runtime 1.6.1170 ignores the bit it does not know, so one DLL
// covers both runtimes. Every address is resolved through the Address Library.

#include "REL/Relocation.h"
#include "SKSE/SKSE.h"

#include "Version.h"

namespace
{
	inline constexpr auto kStructCompatibility = static_cast<SKSE::StructCompatibility>(
		static_cast<std::uint32_t>(SKSE::StructCompatibility::Independent) |
		static_cast<std::uint32_t>(SKSE::PluginVersionData::kVersionIndependentEx_AddressLibraryV5));
}

SKSEPluginInfo(
	.Version = REL::Version{
		AoT::Version::kMajor,
		AoT::Version::kMinor,
		AoT::Version::kPatch,
		0 },
	.Name = AoT::Version::kProjectName,
	.Author = "Awrawra"sv,
	.SupportEmail = ""sv,
	.StructCompatibility = kStructCompatibility,
	.RuntimeCompatibility = SKSE::VersionIndependence::AddressLibrary,
	.MinimumSKSEVersion = REL::Version{ 0, 0, 0, 0 })
