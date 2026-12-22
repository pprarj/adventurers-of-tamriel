#pragma once

#include "Skills/FaultlineSlam/SlamContact.h"
#include "Skills/FaultlineSlam/SlamTiming.h"
#include <RE/I/ID.h>

#include <optional>

namespace SlamEffects {
using Point = RE::NiPoint3;
using Player = RE::PlayerCharacter;

// Lift starts at 16/60 s, Swing at 88/60 + 0.02 s, Ground at the ground
// contact (103/60 s), on the contact point.
constexpr auto lift = R"(Sound\FX\AoT\FaultlineSlam\Lift.wav)";
constexpr auto swing = R"(Sound\FX\AoT\FaultlineSlam\Swing.wav)";
constexpr auto contact = R"(Sound\FX\AoT\FaultlineSlam\Ground.wav)";
constexpr auto cloud = R"(meshes\AoT\FaultlineSlam\DustAndStone.nif)";
constexpr auto crack = R"(meshes\AoT\FaultlineSlam\Fissure.nif)";
inline RE::BSResource::ID liftFile{}, swingFile{}, contactFile{};

inline void Load()
{
    liftFile.GenerateFromPath(lift);
    swingFile.GenerateFromPath(swing);
    contactFile.GenerateFromPath(contact);
    for (auto path : {lift, swing, contact, cloud, crack,
             R"(textures\AoT\FaultlineSlam\Dust.dds)", R"(textures\AoT\FaultlineSlam\White.dds)"}) {
        if (!RE::BSResourceNiBinaryStream(path).good()) {
            SKSE::log::error("FaultlineSlam | missing effect resource {}", path);
        }
    }
}

inline RE::BSSoundHandle Play(const RE::BSResource::ID& file, const Point& at, RE::NiAVObject* follow = nullptr)
{
    RE::BSSoundHandle handle;
    if (auto* audio = RE::BSAudioManager::GetSingleton()) {
        audio->GetSoundHandleByFile(handle, file, 0x1A, 64);
        if (handle.IsValid()) {
            handle.SetPosition(at);
            if (follow) {
                handle.SetObjectToFollow(follow);
            }
            handle.Play();
        }
    }
    return handle;
}

struct Cues {
    RE::BSSoundHandle rise, air;
    RE::NiPointer<RE::BSTempEffectParticle> dust;
    bool began{}, released{};

    void Advance(Player* player, float elapsed)
    {
        if (!began && elapsed >= SlamTiming::windupStart) {
            began = true;
            if (elapsed < SlamTiming::swingStart) {
                rise = Play(liftFile, player->GetPosition(), player->Get3D(false));
                SKSE::log::info("FaultlineSlam | lift sound handle={}", rise.IsValid());
            }
        }
        if (!released && elapsed >= SlamTiming::swingStart + .02f) {
            released = true;
            if (elapsed < SlamTiming::groundContact) {
                air = Play(swingFile, player->GetPosition(), player->Get3D(false));
            }
        }
        if (dust && elapsed >= SlamTiming::groundContact + .25f) {
            auto* object = dust->particleObject.get();
            static const RE::BSFixedString cardName("Dust 0 0 card");
            auto* card = object ? object->GetObjectByName(cardName) : nullptr;
            auto* geometry = card ? card->AsGeometry() : nullptr;
            auto* shader = geometry ? geometry->GetGeometryRuntimeData().shaderProperty.get() : nullptr;
            auto* material = shader && shader->material && shader->material->GetType() == RE::BSShaderMaterial::Type::kEffect ?
                static_cast<RE::BSEffectShaderMaterial*>(shader->material) : nullptr;
            SKSE::log::info("FaultlineSlam | dust initialized={} shape={} loaded-texture={} alpha={:.3f} bound={:.1f}",
                dust->initialized, geometry != nullptr, material && material->sourceTexture,
                material ? material->baseColor.alpha : -1.f, object ? object->worldBound.radius : 0.f);
            dust.reset();
        }
    }

    void Reset()
    {
        for (auto* handle : {&rise, &air}) {
            if (handle->IsValid()) {
                handle->FadeOutAndRelease(35);
            }
            *handle = RE::BSSoundHandle{};
        }
        began = released = false;
        dust.reset();
    }
};

inline bool ProbeFloor(Player* player, RE::TESObjectCELL* cell, Point& point, Point& normal, float scale)
{
    auto* world = cell->GetbhkWorld();
    auto* physics = world ? world->GetWorld1() : nullptr;
    if (!physics) {
        return false;
    }
    RE::CFilter filter{};
    player->GetCharController()->GetCollisionFilterInfo(filter);
    filter.SetCollisionLayer(RE::COL_LAYER::kProjectile);
    filter.SetNoCollision(false);
    const float conversion = RE::bhkWorld::GetWorldScale();
    const auto top = point + Point{0.f, 0.f, 40.f * scale};
    const auto bottom = point - Point{0.f, 0.f, 46.f * scale};
    RE::hkpWorldRayCastInput input{};
    input.from.quad = _mm_setr_ps(top.x * conversion, top.y * conversion, top.z * conversion, 0.f);
    input.to.quad = _mm_setr_ps(bottom.x * conversion, bottom.y * conversion, bottom.z * conversion, 0.f);
    input.filterInfo = filter;
    input.enableShapeCollectionFilter = true;
    RE::hkpWorldRayCastOutput output{};
    output.Reset();
    world->worldLock.LockForRead();
    physics->CastRay(input, output);
    bool hit = false;
    if (output.HasHit() && output.rootCollidable) {
        const auto* ref = RE::TESHavokUtilities::FindCollidableRef(*output.rootCollidable);
        alignas(16) float axes[4];
        _mm_store_ps(axes, output.normal.quad);
        if ((!ref || !ref->As<RE::Actor>()) && axes[2] >= .7f) {
            point = top + (bottom - top) * output.hitFraction;
            normal = {axes[0], axes[1], axes[2]};
            hit = true;
        }
    }
    world->worldLock.UnlockForRead();
    return hit;
}

struct FloorImpact {
    std::optional<Point> point;
    RE::NiPointer<RE::BSTempEffectParticle> dust;
};

// Finds the ground under the blade tip and spawns the dust, the stones, the
// fissure and the ground sound there. No floor: no effects and no area hit.
inline FloorImpact Impact(Player* player)
{
    auto* cell = player->GetParentCell();
    if (!cell) {
        return {};
    }
    const auto direction = SlamContact::Forward(player);
    const auto scale = player->GetScale();
    auto contactPoint = player->GetPosition() + direction * (SlamContact::bladeReach * scale);
    Point normal{0.f, 0.f, 1.f};
    bool floor = ProbeFloor(player, cell, contactPoint, normal, scale);
    if (!floor) {
        // An actor at the tip can hide the ground from the centre ray.
        const Point lateral{direction.y, -direction.x, 0.f};
        for (const float distance : {-26.f, 26.f}) {
            const auto offset = lateral * (distance * scale);
            auto nearby = contactPoint + offset;
            if (ProbeFloor(player, cell, nearby, normal, scale)) {
                contactPoint.z = nearby.z + normal.Dot(offset) / normal.z;
                floor = true;
                break;
            }
        }
    }
    if (!floor) {
        SKSE::log::info("FaultlineSlam | no floor at the contact point");
        return {};
    }
    auto forward = direction - normal * direction.Dot(normal);
    forward.Unitize();
    const auto right = forward.Cross(normal);
    RE::NiMatrix3 rotation;
    rotation.entry[0][0] = right.x;
    rotation.entry[1][0] = right.y;
    rotation.entry[2][0] = right.z;
    rotation.entry[0][1] = forward.x;
    rotation.entry[1][1] = forward.y;
    rotation.entry[2][1] = forward.z;
    rotation.entry[0][2] = normal.x;
    rotation.entry[1][2] = normal.y;
    rotation.entry[2][2] = normal.z;
    const auto origin = contactPoint + normal * (.85f * scale);
    auto* dust = RE::BSTempEffectParticle::Spawn(cell, 1.35f, cloud, rotation, origin + normal * (3.f * scale), scale, 7, nullptr);
    const bool crackSpawned = RE::BSTempEffectParticle::Spawn(cell, 2.15f, crack, rotation, origin, scale, 7, nullptr);
    SKSE::log::info("FaultlineSlam | floor effects dust and stone={} fissure={} sound={}",
        dust != nullptr, crackSpawned, Play(contactFile, contactPoint).IsValid());
    return {contactPoint, RE::NiPointer<RE::BSTempEffectParticle>(dust)};
}
}
