#pragma once

#include "Skills/Pose/Pose14.h"
#include "Skills/Pose/PoseBlend.h"
#include <RE/B/BSModelDB.h>
#include <RE/I/ID.h>

namespace KatanaEffects {
using namespace AoT::Pose;
enum class Sound { field, draw, sweep, impact };

class Scene {
public:
    void Load()
    {
        for (std::size_t i = 0; i < models.size(); ++i) {
            const auto error = RE::BSModelDB::Demand(modelPaths[i], models[i], RE::BSModelDB::DBTraits::ArgsType{});
            SKSE::log::info("StillbladeCounter | model {}: resource={} loaded={}", modelPaths[i],
                static_cast<int>(error), static_cast<bool>(models[i]));
        }
        for (std::size_t i = 0; i < sounds.size(); ++i) {
            sounds[i].GenerateFromPath(soundPaths[i]);
        }
    }

    bool Attach(RE::PlayerCharacter* player, const RE::TESObjectWEAP& weapon)
    {
        auto* root = player->Get3D(false);
        static const RE::BSFixedString rightName("NPC R Hand [RHnd]"), leftName("NPC L Hand [LHnd]");
        static const RE::BSFixedString weaponName("Weapon");
        auto* right = root ? root->GetObjectByName(rightName) : nullptr;
        auto* left = root ? root->GetObjectByName(leftName) : nullptr;
        auto* equipped = right ? right->GetObjectByName(weaponName) : nullptr;
        if (!right || !left || !equipped || !root->AsNode() || !right->AsNode() || !left->AsNode()) {
            return false;
        }
        field = Clone(models[0].get());
        if (!field) {
            return false;
        }
        actorRoot.reset(root->AsNode());
        AttachSheath(left->AsNode(), weapon.GetModel());
        return true;
    }

    void Pose(const Pose14::Joint& from, const Pose14::Joint& to, float portion)
    {
        if (!sheath) {
            return;
        }
        sheath->local = Interpolate(from, to, portion) * sheathInModel;
        if (beltSheath && !beltSheath->GetAppCulled()) {
            beltSheath->SetAppCulled(true);
        }
    }

    bool OpenField()
    {
        field->local.translate.z = 2.f;
        actorRoot->AttachChild(field.get());
        return field->parent == actorRoot.get();
    }

    void CloseField()
    {
        Detach(field);
        if (fieldSound.IsValid()) {
            fieldSound.FadeOutAndRelease(70);
        }
        fieldSound = RE::BSSoundHandle{};
    }

    void Sweep()
    {
        slash = Clone(models[1].get());
        if (slash) {
            actorRoot->AttachChild(slash.get());
        }
    }

    void ClearSweep() { Detach(slash); }

    void Play(Sound cue, const RE::NiPoint3& at)
    {
        if (auto* audio = RE::BSAudioManager::GetSingleton()) {
            RE::BSSoundHandle sound;
            audio->GetSoundHandleByFile(sound, sounds[static_cast<unsigned>(cue)], 0x1A, 64);
            if (sound.IsValid()) {
                sound.SetPosition(at);
                sound.Play();
                if (cue == Sound::field) {
                    fieldSound = sound;
                }
            }
        }
    }

    void Reset()
    {
        CloseField();
        ClearSweep();
        Detach(sheath);
        if (beltSheath) {
            beltSheath->SetAppCulled(beltWasHidden);
            beltSheath.reset();
        }
        actorRoot.reset();
    }

private:
    template <class F>
    static void Visit(RE::NiAVObject* object, const F& visit)
    {
        visit(object);
        if (auto* node = object->AsNode()) {
            for (const auto& child : node->GetChildren()) {
                if (child) {
                    Visit(child.get(), visit);
                }
            }
        }
    }

    static RE::BSTriShape* FirstShape(RE::NiAVObject* node)
    {
        RE::BSTriShape* result{};
        Visit(node, [&](RE::NiAVObject* child) {
            if (!result) {
                result = child->AsTriShape();
            }
        });
        return result;
    }

    void AttachSheath(RE::NiNode* hand, const char* path)
    {
        RE::NiPointer<RE::NiNode> model;
        if (!path || !*path ||
            RE::BSModelDB::Demand(path, model, RE::BSModelDB::DBTraits::ArgsType{}) != RE::BSResource::ErrorCode::kNone ||
            !model) {
            SKSE::log::warn("StillbladeCounter | could not read equipped model '{}' for scabbard", path ? path : "");
            return;
        }
        static const RE::BSFixedString scabbardName("Scb"), alternativeName("Scabbard");
        auto* scabbard = model->GetObjectByName(scabbardName);
        if (!scabbard) {
            scabbard = model->GetObjectByName(alternativeName);
        }
        if (!scabbard || scabbard == model.get()) {
            SKSE::log::info("StillbladeCounter | model '{}' has no separate scabbard; using equipped sword", path);
            return;
        }

        // Keep the offset authored in the weapon's NIF. Scb can also be a
        // group of meshes under its own transform.
        sheathInModel = scabbard->local;
        for (auto* parent = scabbard->parent; parent; parent = parent->parent) {
            sheathInModel = parent->local * sheathInModel;
            if (parent == model.get()) {
                break;
            }
        }
        auto* sourceShape = FirstShape(scabbard);
        RE::NiAVObject* worn{};
        unsigned matching{};
        if (sourceShape) {
            const auto& sourceData = sourceShape->GetTrishapeRuntimeData();
            const auto& sourceBound = sourceShape->GetModelData().modelBound;
            Visit(actorRoot.get(), [&](RE::NiAVObject* node) {
                if (node->name != scabbard->name || node->GetAppCulled()) {
                    return;
                }
                const auto* shape = FirstShape(node);
                if (!shape) {
                    return;
                }
                const auto& data = shape->GetTrishapeRuntimeData();
                const auto& bound = shape->GetModelData().modelBound;
                if (data.vertexCount == sourceData.vertexCount && data.triangleCount == sourceData.triangleCount &&
                    std::abs(sourceBound.radius - bound.radius) < .02f &&
                    sourceBound.center.GetDistance(bound.center) < .02f) {
                    worn = node;
                    ++matching;
                }
            });
        }
        sheath = Clone(matching == 1 ? worn : scabbard);
        if (!sheath) {
            return;
        }
        Visit(sheath.get(), [](RE::NiAVObject* object) {
            object->collisionObject.reset();
            object->controllers.reset();
            object->SetUserData(nullptr);
        });
        sheath->SetAppCulled(false);
        sheath->name = RE::BSFixedString("AoT held katana scabbard");
        if (matching == 1) {
            beltSheath.reset(worn);
            beltWasHidden = worn->GetAppCulled();
            worn->SetAppCulled(true);
        }
        sheath->local = sheathInModel;
        hand->AttachChild(sheath.get());
        SKSE::log::info("StillbladeCounter | model '{}' scabbard '{}' moved to hand; matching worn meshes={}",
            path, scabbard->name.c_str(), matching);
    }

    static RE::NiPointer<RE::NiAVObject> Clone(RE::NiAVObject* model)
    {
        return RE::NiPointer<RE::NiAVObject>{model ? static_cast<RE::NiAVObject*>(model->Clone()) : nullptr};
    }

    static void Detach(RE::NiPointer<RE::NiAVObject>& node)
    {
        if (node && node->parent) {
            node->parent->DetachChild(node.get());
        }
        node.reset();
    }

    static RE::NiTransform Interpolate(const Pose14::Joint& from, const Pose14::Joint& to, float portion)
    {
        const auto unpack = [](const Pose14::Joint& joint) -> Pose14::Transform {
            return {{joint.t[0], joint.t[1], joint.t[2], 0.f},
                {joint.q[0], joint.q[1], joint.q[2], joint.q[3]}, {1.f, 1.f, 1.f, 0.f}};
        };
        const auto pose = Pose14::Blend(unpack(from), unpack(to), portion);
        RE::NiTransform result;
        result.translate = {pose.t[0], pose.t[1], pose.t[2]};
        result.rotate = RE::NiQuaternion(pose.q[3], pose.q[0], pose.q[1], pose.q[2]).ToRotation();
        return result;
    }

    static constexpr std::array modelPaths{R"(AoT\KatanaCounter\Field.nif)", R"(AoT\KatanaCounter\Sweep.nif)"};
    static constexpr std::array soundPaths{R"(Sound\FX\AoT\KatanaCounter\Field.wav)",
        R"(Sound\FX\AoT\KatanaCounter\Draw.wav)", R"(Sound\FX\AoT\KatanaCounter\Sweep.wav)",
        R"(Sound\FX\AoT\KatanaCounter\Impact.wav)"};
    std::array<RE::NiPointer<RE::NiNode>, modelPaths.size()> models{};
    std::array<RE::BSResource::ID, soundPaths.size()> sounds{};
    RE::NiPointer<RE::NiNode> actorRoot;
    RE::NiPointer<RE::NiAVObject> sheath, beltSheath, field, slash;
    RE::NiTransform sheathInModel;
    bool beltWasHidden{};
    RE::BSSoundHandle fieldSound;
};
}
