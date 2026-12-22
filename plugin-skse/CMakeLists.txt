cmake_minimum_required(VERSION 3.21)

# ---------------------------------------------------------------------------
# Adventurers of Tamriel - the native module of the guild skills.
#
# One DLL for every skill (D1192). Each skill is a module under src/Skills/;
# Papyrus starts them through the natives of AoT_Skills (src/Skills/Skills.cpp).
# The DLL owns no key: the key and the power live in Papyrus (D1194).
# ---------------------------------------------------------------------------

project(
    AdventurersOfTamriel
    VERSION 1.6.15
    LANGUAGES CXX RC
)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

configure_file(
    "${CMAKE_CURRENT_SOURCE_DIR}/src/Version.h.in"
    "${CMAKE_CURRENT_BINARY_DIR}/generated/Version.h"
    @ONLY
)

# CommonLibSSE-NG comes from the git submodule at extern/commonlibsse-ng
# (alandtse/CommonLibVR, branch ng), pinned to v6.7.1 = 70c1acd.
# SE and AE in one DLL; no VR build.
set(BUILD_TESTS OFF CACHE BOOL "Disable CommonLibSSE-NG tests in consumer" FORCE)
set(ENABLE_SKYRIM_SE ON CACHE BOOL "SE/AE build" FORCE)
set(ENABLE_SKYRIM_AE ON CACHE BOOL "SE/AE build" FORCE)
set(ENABLE_SKYRIM_VR OFF CACHE BOOL "The SE/AE DLL does not target VR" FORCE)
add_subdirectory(extern/commonlibsse-ng EXCLUDE_FROM_ALL)

include(extern/commonlibsse-ng/cmake/CommonLibSSE.cmake)

add_commonlibsse_plugin(
    ${PROJECT_NAME}
    AUTHOR "Awrawra"
    SOURCES
        src/plugin.cpp
        src/PluginDeclaration.cpp
        src/Skills/Skills.cpp
        src/EscGuard/EscGuard.cpp
        src/CardGraph/CardGraph.cpp
        src/CardGraph/CardPreload.cpp
        src/Skills/Backstab/Backstab.cpp
        src/Skills/Backstab/RootOutput14.cpp
        src/Skills/Backstab/Pose14Data.cpp
        src/Skills/ArrowSpray/ArrowSpray.cpp
        src/Skills/Pose/RootOutput.cpp
        src/Skills/Pose/Skeleton.cpp
        src/Skills/ShadowStep/ShadowStep.cpp
        src/Skills/CrosscutFlurry/CrosscutFlurry.cpp
        src/Skills/StormfireLunge/StormfireLunge.cpp
        src/Skills/StillbladeCounter/StillbladeCounter.cpp
        src/Skills/FaultlineSlam/FaultlineSlam.cpp
        src/Skills/ElementalConvergence/ElementalConvergence.cpp
        src/Skills/ArrowBarrage/ArrowBarrage.cpp
        src/Skills/ArcaneLift/ArcaneLift.cpp
        src/Skills/skills.rc
)

# Drop the generated SKSE declaration: it cannot express the Address Library
# format 5 bit that runtime 1.7.x requires; src/PluginDeclaration.cpp replaces
# it. Leaving both would fail to link on SKSEPlugin_Version.
get_target_property(aot_sources ${PROJECT_NAME} SOURCES)
list(REMOVE_ITEM aot_sources "${CMAKE_CURRENT_BINARY_DIR}/__${PROJECT_NAME}Plugin.cpp")
set_target_properties(${PROJECT_NAME} PROPERTIES SOURCES "${aot_sources}")

target_compile_features(${PROJECT_NAME} PRIVATE cxx_std_23)

find_package(nlohmann_json CONFIG REQUIRED)
target_link_libraries(${PROJECT_NAME} PRIVATE nlohmann_json::nlohmann_json)

target_compile_options(${PROJECT_NAME} PRIVATE "/utf-8")
# windows.h would otherwise turn std::min/std::max into macros.
target_compile_definitions(${PROJECT_NAME} PRIVATE NOMINMAX)

# extern/ holds the two third-party API headers, copied as their own text
# invites ("Copy this file into your own project"):
#   OpenAnimationReplacer/OpenAnimationReplacerAPI-Animations.h
#   TrueDirectionalMovement/TrueDirectionalMovementAPI.h
target_include_directories(${PROJECT_NAME} PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/src"
    "${CMAKE_CURRENT_SOURCE_DIR}/extern"
    "${CMAKE_CURRENT_BINARY_DIR}/generated"
)

target_precompile_headers(${PROJECT_NAME} PRIVATE src/PCH.h)

# Reproducible build: without /Brepro the linker stamps the wall clock into the
# PE header, two builds of one source differ, and copy_if_different below never
# skips.
if(MSVC)
    target_link_options(${PROJECT_NAME} PRIVATE "/Brepro")
endif()

# ---------------------------------------------------------------------------
# Copies the DLL to the mod folder's SKSE/Plugins/ after each build. The mod
# folder mirrors Data/ and sits two levels above this file. Override with
# -DAOT_OUTPUT_FOLDER=... (empty skips the deploy).
# ---------------------------------------------------------------------------
if(NOT DEFINED AOT_OUTPUT_FOLDER AND DEFINED ENV{AOT_OUTPUT_FOLDER})
    set(AOT_OUTPUT_FOLDER "$ENV{AOT_OUTPUT_FOLDER}")
endif()
if(NOT DEFINED AOT_OUTPUT_FOLDER)
    set(AOT_OUTPUT_FOLDER "${CMAKE_CURRENT_SOURCE_DIR}/../../SKSE/Plugins")
endif()

if(AOT_OUTPUT_FOLDER)
    message(STATUS "DLL deploy folder: ${AOT_OUTPUT_FOLDER}")
    add_custom_command(
        TARGET ${PROJECT_NAME}
        POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E make_directory "${AOT_OUTPUT_FOLDER}"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "$<TARGET_FILE:${PROJECT_NAME}>" "${AOT_OUTPUT_FOLDER}"
        VERBATIM
    )
    add_custom_command(
        TARGET ${PROJECT_NAME}
        POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E echo
            "*** AdventurersOfTamriel.dll deploy: config=$<CONFIG> -> ${AOT_OUTPUT_FOLDER} -- a Debug build links the debug CRT and must never be packaged. ***"
        VERBATIM
    )
endif()
