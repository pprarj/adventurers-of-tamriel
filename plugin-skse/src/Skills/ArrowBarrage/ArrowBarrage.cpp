#include "OpenAnimationReplacer/OpenAnimationReplacerAPI-Animations.h"
#include "TrueDirectionalMovement/TrueDirectionalMovementAPI.h"
#include "Skills/ArrowBarrage/ArrowBarrage.h"
#include "Skills/ArrowBarrage/BarrageAim.h"
#include "Skills/ArrowBarrage/VisualCloneGraph.h"
#include "Skills/SalvoSound.h"
#include "Skills/Skills.h"

#include <random>

using namespace std::chrono;
namespace {
constexpr auto skill = AoT::Skills::Id::ArrowBarrage;
// D1235: the OAR global of the skill is 0x840 + id in the skills plugin. It
// replaces the global of a plugin of its own; a running Arrow Spray is refused
// by the "one skill at a time" rule of Afford, not by reading its global.
constexpr RE::FormID selectorID = 0x849;
// The mod name of the OAR folder; the clip hook only touches its clips.
constexpr auto oarName = "AoT - Arrow Barrage";
// D1234 set 0.4x the arrow's damage per projectile; D1953 raised it to the
// arrow's full damage, as a volley of real arrows.
constexpr float projectileDamageScale = 1.f;
// The approved timeline: the clip is 6.00 s; the salvo leaves at 2.25 s, rises
// for 1.10 s, the real arrows fall from about 3.35 s and the run ends at 4.65 s.
constexpr float clipDuration = 6.f, releaseTime = 2.25f, flightTime = 1.1f, endTime = 4.65f;
// Eleven archers (the player and ten copies) x three arrows = 33.
constexpr int copiesPerSide = 5, arrowsPerArcher = 3;
constexpr float copySpacing = 70.f;

OAR_API::Animations::IAnimationsInterface* oar{};
TDM_API::IVTDM2* tdm{};
RE::TESGlobal* selector{};
RE::ActorHandle owner;
RE::ActorHandle aimedActor;
RE::FormID weaponID{}, ammoID{};
RE::TESObjectCELL* initialCell{};
RE::NiPoint3 initialPosition, target;
float lockedYaw{}, maxDisplacement{};
RE::NiPoint3 previousTargetPosition, targetVelocity;
steady_clock::time_point targetSampleAt;
const char* aimSource = "forward";
ArrowBarrage::ControlLease movementLease;
unsigned incomingHits{}, matchingHits{}, selectedActorHits{}, otherActorHits{}, sceneryImpacts{};
unsigned flightHandoffs{}, flightAborts{}, damageRescaled{};
float arrowDamage{};
unsigned sweptHits{};
float sweptDamage{};
// D1954: measurement only - where the hostile actors around the archer stood
// when the run began, to tell in the log whether they kept moving during it.
struct Watched {
    RE::ActorHandle actor;
    RE::NiPoint3 position;
};
std::vector<Watched> watched;
void WatchHostiles(RE::Actor* archer)
{
    watched.clear();
    auto* lists = RE::ProcessLists::GetSingleton();
    if (!lists || !archer) return;
    const auto origin = archer->GetPosition();
    lists->ForEachHighActor([&](RE::Actor* other) {
        if (other && other != archer && !other->IsDead() && other->Is3DLoaded() && other->IsHostileToActor(archer) &&
            other->GetPosition().GetDistance(origin) < 3000.f)
            watched.push_back({other->GetHandle(), other->GetPosition()});
        return RE::BSContainer::ForEachResult::kContinue;
    });
}
// D1976: every half second, what each watched hostile does during the salvo.
float lastProbe{};
void ProbeHostiles(RE::Actor* archer, float t)
{
    if (t - lastProbe < .5f) return;
    lastProbe = t;
    unsigned attacking{}, fighting{}, closeCount{};
    float nearest{-1.f};
    for (const auto& entry : watched) {
        const auto other = entry.actor.get();
        if (!other || other->IsDead()) continue;
        const float distance = other->GetPosition().GetDistance(archer->GetPosition());
        if (nearest < 0.f || distance < nearest) nearest = distance;
        if (distance < 200.f) ++closeCount;
        if (other->IsAttacking()) ++attacking;
        if (other->IsInCombat()) ++fighting;
    }
    SKSE::log::info("ArrowBarrage | hostiles-probe t={:.2f} in-combat={} attacking={} within-200={} nearest={:.1f} incoming-hits={}",
        t, fighting, attacking, closeCount, nearest, incomingHits);
}
void ReportHostiles()
{
    unsigned alive{}, moved{}, fighting{};
    float largest{};
    for (const auto& entry : watched) {
        const auto other = entry.actor.get();
        if (!other || other->IsDead()) continue;
        ++alive;
        const float distance = other->GetPosition().GetDistance(entry.position);
        largest = std::max(largest, distance);
        if (distance > 48.f) ++moved;
        if (other->IsInCombat()) ++fighting;
    }
    SKSE::log::info("ArrowBarrage | hostiles watched={} alive={} moved-over-48={} max-move={:.1f} in-combat={}",
        watched.size(), alive, moved, largest, fighting);
    watched.clear();
}
bool yawOwned{}, started{}, waitingDraw{}, released{}, hitSinkAdded{};
std::atomic_bool active{}, seen{}, queued{};
std::atomic<float> elapsed{};
std::atomic_uint epoch{};
std::atomic_uint activation{};

// D1988: while the run lasts, each hit on the player has dodgeChance of
// missing. The skills plugin holds a perk (Mod Incoming Damage x 0 and Mod
// Incoming Stagger x 0, no conditions); the DLL rolls before each hit and
// gives the perk only when that hit is to miss. The hit event reports the
// outcome and rolls the next one. Game thread only.
constexpr RE::FormID dodgePerkID = 0x851;
constexpr float dodgeChance = .35f;
bool dodgeNext{};
unsigned dodges{};

void SetDodge(bool on)
{
    dodgeNext = on;
    auto* player = RE::PlayerCharacter::GetSingleton();
    auto* data = RE::TESDataHandler::GetSingleton();
    auto* perk = data ? data->LookupForm<RE::BGSPerk>(dodgePerkID, AoT::Skills::kPlugin) : nullptr;
    if (!player || !perk) return;
    if (on && !player->HasPerk(perk))
        player->AddPerk(perk);
    else if (!on && player->HasPerk(perk))
        player->RemovePerk(perk);
}

void RollDodge()
{
    static std::mt19937 rng{ std::random_device{}() };
    SetDodge(std::uniform_real_distribution<float>(0.f, 1.f)(rng) < dodgeChance);
}
steady_clock::time_point requestedAt, startedAt;
std::jthread worker;
RE::NiPointer<RE::NiAVObject> sourceTree;
RE::NiPointer<RE::NiNode> sceneRoot, parentNode;
RE::NiPointer<RE::NiNode> arrowModel;
struct Pair {
    RE::NiAVObject* source;
    RE::NiAVObject* clone;
};
struct BoneMirror {
    const RE::NiTransform* source;
    RE::NiPointer<RE::NiNode> node;
};
struct Echo {
    RE::NiPointer<RE::NiAVObject> tree;
    std::vector<Pair> pairs;
    std::vector<RE::NiPointer<RE::BSShaderProperty>> shaders;
    std::vector<BoneMirror> boneMirrors;
    std::vector<RE::NiPointer<RE::NiSkinInstance>> skins;
    float offset{};
};
std::vector<Echo> echoes;
struct Shot {
    RE::NiPointer<RE::NiAVObject> visual;
    RE::NiPoint3 a, b, c, d, spread;
    RE::ProjectileHandle projectile;
    ArrowBarrage::FlightHandoff flight;
    float launchedAt{};
    float scaledDamage{};
    unsigned observations{};
    bool launched{};
    // D1977: the swept contact of each real arrow, and its closest pass by the aimed actor.
    RE::NiPoint3 last{};
    float closest{1e9f};
    bool tracked{}, resolved{}, impacted{}, swept{};
};
std::vector<Shot> shots;

using GenerateFn = void (*)(RE::hkbClipGenerator*, const RE::hkbContext&, const RE::hkbGeneratorOutput**, RE::hkbGeneratorOutput&, float);
REL::Relocation<GenerateFn> previousGenerate;

// Chained after the Arrow Spray hook; each one only touches the clips of its
// own OAR folder.
void Generate(RE::hkbClipGenerator* clip, const RE::hkbContext& context,
              const RE::hkbGeneratorOutput** children, RE::hkbGeneratorOutput& output, float offset)
{
    if (active.load(std::memory_order_acquire) && oar && clip->animationControl && clip->animationControl->binding &&
        clip->animationControl->binding->animation &&
        std::abs(clip->animationControl->binding->animation->duration - clipDuration) < .003f) {
        const auto info = oar->GetCurrentReplacementAnimationInfo(clip);
        if (std::string_view(info.modName.c_str()) == oarName) {
            const float time = std::clamp(elapsed.load(), 0.f, clipDuration - .01f);
            clip->localTime = time;
            clip->animationControl->localTime = time;
            seen.store(true, std::memory_order_release);
        }
    }
    previousGenerate(clip, context, children, output, offset);
}

void Send(const char* name, const char* detail, float value)
{
    if (auto* source = SKSE::GetModCallbackEventSource()) {
        SKSE::ModCallbackEvent event{RE::BSFixedString(name), RE::BSFixedString(detail), value, RE::PlayerCharacter::GetSingleton()};
        source->SendEvent(&event);
    }
}
void Reject(const char* reason)
{
    SKSE::log::warn("ArrowBarrage | rejected={}", reason);
    Send("AoTArrowBarrageRejected", reason, 0.f);
    AoT::Skills::Notice(skill, reason);
}
void Detach(RE::NiAVObject* object)
{
    if (object && object->parent) object->parent->DetachChild(object);
}
void ClearMovementInput()
{
    if (auto* controls = RE::PlayerControls::GetSingleton()) {
        controls->data.moveInputVec = {};
        controls->data.prevMoveVec = {};
        controls->data.autoMove = false;
    }
}
// The archer stands still for the run: only the movement, sneak and jump bits
// this run disabled are given back. Menus, console and camera stay available.
void LockMovement(RE::ControlMap* map)
{
    using Flag = RE::UserEvents::USER_EVENT_FLAG;
    constexpr auto mask = static_cast<std::uint32_t>(Flag::kMovement) | static_cast<std::uint32_t>(Flag::kSneaking) |
                          static_cast<std::uint32_t>(Flag::kJumping);
    std::uint32_t enabled{}, stored{};
    map->GetControlsState(enabled, stored);
    // D1971: the global control flags stay as they are, as in the Arrow Spray;
    // the archer stands still by the input cleared on every tick. The flags
    // the build before turned off are only logged, so the round can compare.
    ClearMovementInput();
    SKSE::log::info("ArrowBarrage | movement-lock global-flags=untouched would-own-mask={:X}", enabled & mask);
}

void StopMain(const char* reason)
{
    const bool wasActive = active.exchange(false);
    // D1988: a save written during the run keeps the perk; every stop clears it.
    SetDodge(false);
    // D1234: the arrows of the cost leave the quiver once the salvo has been loosed.
    if (wasActive && released) {
        if (auto actor = owner.get()) {
            auto* ammo = RE::TESForm::LookupByID<RE::TESAmmo>(ammoID);
            const auto cost = AoT::Skills::CostOf(skill).ammo;
            if (ammo && cost > 0) {
                actor->RemoveItem(ammo, cost, RE::ITEM_REMOVE_REASON::kRemove, nullptr, nullptr);
                SKSE::log::info("ArrowBarrage | ammo cost removed={} ammo={:08X}", cost, ammoID);
            }
        }
    }
    if (selector) selector->value = 0.f;
    if (tdm && yawOwned) {
        const auto result = tdm->ReleaseYawControl(SKSE::GetPluginHandle());
        SKSE::log::info("ArrowBarrage | yaw released result={}", static_cast<int>(result));
        yawOwned = false;
    }
    if (const auto owned = movementLease.Release(); owned)
        if (auto* map = RE::ControlMap::GetSingleton())
            map->ToggleControls(static_cast<RE::UserEvents::USER_EVENT_FLAG>(owned), true, false);
    Detach(sceneRoot.get());
    shots.clear();
    echoes.clear();
    arrowModel.reset();
    sceneRoot.reset();
    sourceTree.reset();
    parentNode.reset();
    if (wasActive) {
        SKSE::log::info("ArrowBarrage | stop reason={} elapsed={:.3f} released={} max-displacement={:.1f} incoming-hits={} bow-impacts={} selected-actor-hits={} other-actor-hits={} scenery-impacts={} flight-handoffs={} pre-handoff-collisions={} damage-rescaled={} dodges={}",
            reason, elapsed.load(), released, maxDisplacement, incomingHits, matchingHits, selectedActorHits, otherActorHits,
            sceneryImpacts, flightHandoffs, flightAborts, damageRescaled, dodges);
        Send("AoTArrowBarrageFinished", reason, 0.f);
        ReportHostiles();
        unsigned impacted{}, swept{}, open{};
        std::vector<float> closest;
        for (const auto& shot : shots) {
            if (!shot.launched) continue;
            impacted += shot.impacted;
            swept += shot.swept;
            open += !shot.resolved;
            if (shot.closest < 1e8f) closest.push_back(shot.closest);
        }
        std::ranges::sort(closest);
        SKSE::log::info("ArrowBarrage | arrows native-impact={} swept-hits={} unresolved={} closest-to-aim min={:.1f} median={:.1f}",
            impacted, swept, open, closest.empty() ? -1.f : closest.front(), closest.empty() ? -1.f : closest[closest.size() / 2]);
        const auto chosen = aimedActor.get();
        // D1977: native and swept hits can be the same arrows; the larger count stands.
        const auto nativeHits = selectedActorHits + otherActorHits;
        const auto actorHits = std::max(nativeHits, sweptHits);
        const float damage = std::max(sweptDamage, arrowDamage * static_cast<float>(nativeHits));
        AoT::Skills::LogEnd(skill, chosen ? chosen->GetFormID() : 0, actorHits, damage, reason,
            fmt::format("native-hits={} swept-hits={}", nativeHits, sweptHits));
    }
    watched.clear();
    owner.reset();
    aimedActor.reset();
    initialCell = nullptr;
    started = false;
    waitingDraw = false;
    released = false;
}

RE::TESObjectWEAP* Bow(RE::Actor* actor)
{
    for (bool left : {false, true})
        if (auto* item = actor->GetEquippedObject(left))
            if (auto* weapon = item->As<RE::TESObjectWEAP>(); weapon && weapon->IsBow() && !weapon->IsCrossbow()) return weapon;
    return nullptr;
}
float Smooth(float u)
{
    u = std::clamp(u, 0.f, 1.f);
    return u * u * (3.f - 2.f * u);
}
RE::NiPoint3 Cross(const RE::NiPoint3& a, const RE::NiPoint3& b)
{
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}
RE::NiPoint3 Unit(const RE::NiPoint3& p)
{
    const float n = std::sqrt(p.x * p.x + p.y * p.y + p.z * p.z);
    return n > .0001f ? p * (1.f / n) : RE::NiPoint3{0.f, 1.f, 0.f};
}
RE::NiMatrix3 ArrowRotation(RE::NiPoint3 forward)
{
    forward = Unit(forward);
    RE::NiPoint3 up = std::abs(forward.z) > .98f ? RE::NiPoint3{1.f, 0.f, 0.f} : RE::NiPoint3{0.f, 0.f, 1.f};
    const auto right = Unit(Cross(forward, up));
    up = Unit(Cross(right, forward));
    RE::NiMatrix3 matrix;
    matrix.entry[0][0] = right.x;
    matrix.entry[1][0] = right.y;
    matrix.entry[2][0] = right.z;
    matrix.entry[0][1] = forward.x;
    matrix.entry[1][1] = forward.y;
    matrix.entry[2][1] = forward.z;
    matrix.entry[0][2] = up.x;
    matrix.entry[1][2] = up.y;
    matrix.entry[2][2] = up.z;
    return matrix;
}

// The copies are visual graphs only: no actor, no AI, no collision. Each one
// owns its shaders, materials and bone transforms, so fading a copy never
// touches the player.
bool IsolateShader(RE::BSGeometry* source, RE::BSGeometry* clone, Echo& echo)
{
    auto* original = source->GetGeometryRuntimeData().shaderProperty.get();
    if (!original || !original->material) return true;
    RE::NiPointer<RE::BSShaderProperty> own{static_cast<RE::BSShaderProperty*>(original->Clone())};
    if (!own || own.get() == original) return false;
    auto* material = original->material->Create();
    if (!material || material == original->material) return false;
    material->CopyMembers(original->material);
    own->SetMaterial(material, true);
    if (own->material == original->material) return false;
    own->effectData.reset();
    own->flags.set(RE::BSShaderProperty::EShaderPropertyFlag::kVertexAlpha);
    own->flags.reset(RE::BSShaderProperty::EShaderPropertyFlag::kZBufferWrite);
    own->lastRenderPassState = std::numeric_limits<std::int32_t>::max();
    clone->GetGeometryRuntimeData().shaderProperty = own;
    echo.shaders.push_back(own);
    return true;
}
void Alpha(Echo& echo, float alpha)
{
    for (auto& shader : echo.shaders) shader->SetMaterialAlpha(alpha);
    echo.tree->SetAppCulled(alpha < .003f);
}
RE::NiNode* MirrorBone(Echo& echo, const RE::NiTransform* transform)
{
    if (!transform) return nullptr;
    for (auto& mirror : echo.boneMirrors)
        if (mirror.source == transform) return mirror.node.get();
    RE::NiPointer<RE::NiNode> node{RE::NiNode::Create(0)};
    if (!node) return nullptr;
    node->name = RE::BSFixedString("AoT transient bone transform");
    echo.tree->AsNode()->AttachChild(node.get(), true);
    echo.boneMirrors.push_back({transform, node});
    return node.get();
}
bool BindVisualSkin(RE::BSGeometry* original, RE::BSGeometry* copy, Echo& echo)
{
    auto* source = original->GetGeometryRuntimeData().skinInstance.get();
    auto* skin = copy->GetGeometryRuntimeData().skinInstance.get();
    if (!source) return true;
    if (!skin || skin == source || !source->skinData) return false;
    const auto count = source->skinData->GetBoneCount();
    if (count == 0) return true;
    if (count > 8192 || !source->boneWorldTransforms || !skin->boneWorldTransforms || !skin->bones ||
        skin->boneWorldTransforms == source->boneWorldTransforms || skin->bones == source->bones) {
        SKSE::log::error("ArrowBarrage | skin arrays unavailable or shared: {}", original->name.c_str());
        return false;
    }
    if (!source->rootParent) return false;
    skin->rootParent = MirrorBone(echo, &source->rootParent->world);
    if (!skin->rootParent) return false;
    for (std::uint32_t i = 0; i < count; ++i) {
        const RE::NiTransform* world = source->boneWorldTransforms[i];
        if (!world && source->bones && source->bones[i]) world = &source->bones[i]->world;
        auto* node = MirrorBone(echo, world);
        if (!node) return false;
        skin->bones[i] = node;
        skin->boneWorldTransforms[i] = &node->world;
    }
    skin->frameID = std::numeric_limits<std::uint32_t>::max();
    echo.skins.emplace_back(skin);
    return true;
}
bool BuildVisualTree(Echo& echo)
{
    RE::NiCloningProcess process{};
    process.copyType = 1;
    process.scale = {1.f, 1.f, 1.f};
    struct Owner {
        std::vector<RE::NiPointer<RE::NiAVObject>> nodes;
        ~Owner()
        {
            while (!nodes.empty()) nodes.pop_back();
        }
    } owned;
    const auto children = [](RE::NiAVObject* source, auto push) {
        if (auto* node = source->AsNode())
            for (auto& child : node->GetChildren())
                if (child) push(child.get());
    };
    const auto plain = [&](RE::NiAVObject* source) -> RE::NiAVObject* {
        RE::NiPointer<RE::NiNode> node{RE::NiNode::Create(0)};
        if (!node) return nullptr;
        node->name = source->name;
        node->local = source->local;
        node->SetAppCulled(source->GetAppCulled());
        owned.nodes.emplace_back(node);
        process.cloneMap.insert(decltype(process.cloneMap)::value_type{source, node.get()});
        return node.get();
    };
    const auto geometry = [&](RE::NiAVObject* source) -> RE::NiAVObject* {
        // Skin roots and bones can live outside the visible child hierarchy. Seed
        // their visual placeholders too, so native geometry cloning never has
        // to clone an actor-specific skeleton cache through a skin reference.
        const auto ensure = [&](RE::NiAVObject* bone) {
            return !bone || process.cloneMap.find(bone) != process.cloneMap.end() || plain(bone) != nullptr;
        };
        if (auto* skin = source->AsGeometry()->GetGeometryRuntimeData().skinInstance.get()) {
            if (!ensure(skin->rootParent)) return nullptr;
            const auto count = skin->skinData ? skin->skinData->GetBoneCount() : 0;
            if (count > 8192) return nullptr;
            if (skin->bones)
                for (std::uint32_t i = 0; i < count; ++i)
                    if (!ensure(skin->bones[i])) return nullptr;
        }
        RE::NiPointer<RE::NiAVObject> copy{static_cast<RE::NiAVObject*>(source->CreateClone(process))};
        if (!copy || copy.get() == source) return nullptr;
        source->ProcessClone(process);
        copy->collisionObject.reset();
        copy->controllers.reset();
        copy->SetUserData(nullptr);
        owned.nodes.push_back(copy);
        return copy.get();
    };
    std::vector<std::pair<RE::NiAVObject*, RE::NiAVObject*>> pairs;
    const bool built = ArrowBarrage::BuildVisualCloneGraph(sourceTree.get(), children,
        [](RE::NiAVObject* source) { return source->AsGeometry() != nullptr; }, plain, geometry,
        [](RE::NiAVObject* parent, RE::NiAVObject* child) {
            auto* node = parent->AsNode();
            if (!node) return false;
            node->AttachChild(child, true);
            return true;
        },
        pairs);
    if (!built || pairs.empty()) return false;
    echo.tree.reset(pairs.front().second);
    for (const auto& [source, copy] : pairs) {
        echo.pairs.push_back({source, copy});
        if (auto* a = source->AsGeometry()) {
            auto* b = copy->AsGeometry();
            if (!b || !IsolateShader(a, b, echo) || !BindVisualSkin(a, b, echo)) return false;
        }
    }
    return true;
}
bool CreateEchoes(RE::Actor* actor)
{
    const auto began = steady_clock::now();
    sourceTree.reset(actor->Get3D(false));
    if (!sourceTree || !sourceTree->parent) return false;
    parentNode.reset(sourceTree->parent);
    sceneRoot.reset(RE::NiNode::Create(48));
    sceneRoot->name = RE::BSFixedString("AoT Arrow Barrage transient visuals");
    parentNode->AttachChild(sceneRoot.get(), true);
    for (int index = -copiesPerSide; index <= copiesPerSide; ++index) {
        if (index == 0) continue;
        Echo echo;
        echo.offset = static_cast<float>(index) * copySpacing;
        if (!BuildVisualTree(echo)) {
            SKSE::log::error("ArrowBarrage | copy={} visual-tree-failed", index);
            return false;
        }
        if (echo.pairs.empty() || echo.shaders.empty()) return false;
        echo.tree->TintScenegraph(RE::NiColorA{.67f, .84f, .94f, .55f});
        sceneRoot->AttachChild(echo.tree.get(), true);
        Alpha(echo, 0.f);
        echoes.push_back(std::move(echo));
    }
    SKSE::log::info("ArrowBarrage | copies-created={} cost-ms={:.1f}", echoes.size(),
        duration<float, std::milli>(steady_clock::now() - began).count());
    return echoes.size() == 2 * copiesPerSide;
}
bool HoldDirection(RE::Actor* actor)
{
    if (tdm && yawOwned) return tdm->SetPlayerYaw(SKSE::GetPluginHandle(), lockedYaw) == TDM_API::APIResult::OK;
    actor->SetHeading(lockedYaw);
    return true;
}
void UpdateEchoes(float t)
{
    const float alpha = .28f * Smooth((t - .55f) / .4f) * (1.f - Smooth((t - 2.65f) / .45f));
    const auto inverse = parentNode->world.Invert();
    const RE::NiPoint3 right{std::cos(lockedYaw), -std::sin(lockedYaw), 0.f};
    for (auto& echo : echoes) {
        echo.tree->local = sourceTree->local;
        for (const auto& pair : echo.pairs) {
            pair.clone->local = pair.source->local;
            if (pair.clone != echo.tree.get()) pair.clone->SetAppCulled(pair.source->GetAppCulled());
        }
        echo.tree->local.translate += inverse.rotate * (right * echo.offset) * (1.f / parentNode->world.scale);
        const auto rootInverse = sourceTree->world.Invert();
        for (auto& mirror : echo.boneMirrors) mirror.node->local = rootInverse * (*mirror.source);
        for (auto& skin : echo.skins) skin->frameID = std::numeric_limits<std::uint32_t>::max();
        Alpha(echo, alpha);
    }
}

RE::NiPoint3 BodyCentre(RE::Actor* actor)
{
    if (auto* tree = actor->Get3D(false))
        if (auto* spine = tree->GetObjectByName(RE::BSFixedString("NPC Spine2 [Spn2]"))) return spine->world.translate;
    auto position = actor->GetPosition();
    const float height = actor->GetHeight();
    position.z += std::isfinite(height) && height > 1.f ? height * .6f : 85.f;
    return position;
}
bool ValidTarget(RE::Actor* candidate, RE::Actor* player)
{
    if (!candidate || candidate == player || !candidate->Is3DLoaded() || candidate->IsDead()) return false;
    const float distance = candidate->GetPosition().GetDistance(player->GetPosition());
    return std::isfinite(distance) && distance < 12000.f;
}
// The TDM lock first, then the actor or point under the crosshair, then an
// area ahead of the archer.
RE::NiPoint3 SelectTarget(RE::Actor* actor)
{
    aimedActor.reset();
    targetVelocity = {};
    aimSource = "forward";
    if (tdm && tdm->GetTargetLockState())
        if (auto candidate = tdm->GetCurrentTarget().get(); ValidTarget(candidate.get(), actor)) {
            aimedActor = candidate->GetHandle();
            aimSource = "TDM-lock";
            return BodyCentre(candidate.get());
        }
    if (auto* pick = RE::CrosshairPickData::GetSingleton()) {
        if (auto ref = pick->GetActiveTarget().get(); ref)
            if (auto* candidate = ref->As<RE::Actor>(); ValidTarget(candidate, actor)) {
                aimedActor = candidate->GetHandle();
                aimSource = "crosshair-actor";
                return BodyCentre(candidate);
            }
        const auto position = pick->collisionPoint;
        const auto range = position.GetDistance(actor->GetPosition());
        if (pick->targetCollider && std::isfinite(range) && range >= 20.f && range <= 12000.f) {
            aimSource = "crosshair-point";
            return position;
        }
    }
    auto position = actor->GetPosition();
    position.x += std::sin(lockedYaw) * 800.f;
    position.y += std::cos(lockedYaw) * 800.f;
    return position;
}
void UpdateTarget(RE::Actor* actor)
{
    if (auto candidate = aimedActor.get(); ValidTarget(candidate.get(), actor)) {
        const auto now = steady_clock::now();
        const auto position = candidate->GetPosition();
        targetVelocity = ArrowBarrage::SampleVelocity(previousTargetPosition, position, duration<float>(now - targetSampleAt).count());
        previousTargetPosition = position;
        targetSampleAt = now;
        target = BodyCentre(candidate.get());
    } else {
        targetVelocity = {};
        aimedActor.reset();
    }
}

void Strip(RE::NiAVObject* object)
{
    object->collisionObject.reset();
    object->controllers.reset();
    object->SetUserData(nullptr);
    if (auto* node = object->AsNode())
        for (auto& child : node->GetChildren())
            if (child) Strip(child.get());
}
// The visible salvo: 33 arrow models rise from the eleven archers. No real
// projectile exists yet.
bool Release(RE::Actor* actor, RE::TESAmmo* ammo)
{
    if (!arrowModel || !ammo->data.projectile) return false;
    auto origin = actor->GetPosition();
    origin.z += 125.f;
    if (auto* hand = sourceTree->GetObjectByName(RE::BSFixedString("NPC L Hand [LHnd]"))) origin = hand->world.translate;
    const RE::NiPoint3 right{std::cos(lockedYaw), -std::sin(lockedYaw), 0.f};
    const RE::NiPoint3 forward{std::sin(lockedYaw), std::cos(lockedYaw), 0.f};
    for (int archer = -copiesPerSide; archer <= copiesPerSide; ++archer)
        for (int j = 0; j < arrowsPerArcher; ++j) {
            Shot shot;
            shot.visual.reset(static_cast<RE::NiAVObject*>(arrowModel->Clone()));
            if (!shot.visual || shot.visual.get() == arrowModel.get()) return false;
            Strip(shot.visual.get());
            shot.spread = ArrowBarrage::RainOffset<RE::NiPoint3>(static_cast<unsigned>((archer + copiesPerSide) * arrowsPerArcher + j));
            shot.a = origin + right * (static_cast<float>(archer) * copySpacing);
            shot.d = target + shot.spread + RE::NiPoint3{0.f, 0.f, 600.f + static_cast<float>(j) * 12.f};
            shot.d.z = std::max(shot.d.z, shot.a.z + 400.f);
            shot.b = shot.a + forward * 180.f + RE::NiPoint3{0.f, 0.f, 340.f};
            shot.c = shot.d + RE::NiPoint3{0.f, 0.f, 100.f};
            sceneRoot->AttachChild(shot.visual.get(), true);
            shots.push_back(std::move(shot));
        }
    const auto candidate = aimedActor.get();
    SKSE::log::info("ArrowBarrage | release arrows={} t={:.3f} aim={} target-actor={:08X} target={:.1f},{:.1f},{:.1f}",
        shots.size(), elapsed.load(), aimSource, candidate ? candidate->GetFormID() : 0, target.x, target.y, target.z);
    AoT::SalvoSound::Release(origin);
    Send("AoTArrowBarrageRelease", "upward-salvo", static_cast<float>(shots.size()));
    return true;
}
// Native initialization can replace the launch vector with the player's aim:
// once kInited and the 3D are there, aim once from the real position and speed,
// then leave gravity and collisions to the game.
void CommitFlight(Shot& shot, float t)
{
    if (shot.flight.committed || shot.flight.aborted) return;
    if (auto projectile = shot.projectile.get()) {
        auto& data = projectile->GetProjectileRuntimeData();
        const bool impacted = data.flags.any(RE::Projectile::Flags::kProcessedImpacts, RE::Projectile::Flags::kDestroyed);
        const bool committed = shot.flight.TryCommit(data.flags.any(RE::Projectile::Flags::kInited), projectile->Get3D(false) != nullptr, impacted, [&] {
            const float speed = projectile->GetSpeed();
            if (!std::isfinite(speed) || speed <= 100.f) return false;
            const auto position = projectile->GetPosition();
            const auto aim = ArrowBarrage::PredictImpact(position, target + shot.spread, targetVelocity, speed);
            const auto direction = Unit(aim - position);
            const RE::NiPoint3 rotation{std::atan2(-direction.z, std::hypot(direction.x, direction.y)), 0.f, std::atan2(direction.x, direction.y)};
            projectile->SetAngle(rotation);
            data.linearVelocity = direction * speed;
            data.flags.reset(RE::Projectile::Flags::kAutoAim);
            // D1234: if initialization recomputed the damage, scale it again.
            if (std::abs(data.weaponDamage - shot.scaledDamage) > .001f) {
                if (!damageRescaled)
                    SKSE::log::info("ArrowBarrage | damage reset by init before={:.2f} after={:.2f}", data.weaponDamage, data.weaponDamage * projectileDamageScale);
                data.weaponDamage *= projectileDamageScale;
                ++damageRescaled;
            }
            if (&shot == &shots.front())
                SKSE::log::info("ArrowBarrage | centre-heading-committed age={:.3f} position={:.1f},{:.1f},{:.1f} aim={:.1f},{:.1f},{:.1f}",
                    t - shot.launchedAt, position.x, position.y, position.z, aim.x, aim.y, aim.z);
            return true;
        });
        if (committed)
            ++flightHandoffs;
        else if (shot.flight.aborted)
            ++flightAborts;
    }
}
float SegmentDistance(const RE::NiPoint3& a, const RE::NiPoint3& b, const RE::NiPoint3& p)
{
    const auto ab = b - a;
    const float length = ab.Dot(ab);
    const float u = length > .001f ? std::clamp((p - a).Dot(ab) / length, 0.f, 1.f) : 0.f;
    return (a + ab * u).GetDistance(p);
}
// D1977: a falling arrow that passes through a watched hostile's body volume
// hits it here, once; its own damage is then zeroed so a native impact that
// still comes adds nothing. The log says which arrows impacted natively.
void SweepShot(Shot& shot, RE::Actor* archer)
{
    if (shot.resolved) return;
    auto projectile = shot.projectile.get();
    if (!projectile) { shot.resolved = true; return; }
    auto& data = projectile->GetProjectileRuntimeData();
    const auto position = projectile->GetPosition();
    if (const auto candidate = aimedActor.get())
        shot.closest = std::min(shot.closest, position.GetDistance(candidate->GetPosition() + RE::NiPoint3{0.f, 0.f, 60.f}));
    if (data.flags.any(RE::Projectile::Flags::kProcessedImpacts, RE::Projectile::Flags::kDestroyed)) {
        shot.impacted = shot.resolved = true;
        return;
    }
    if (!shot.tracked) { shot.tracked = true; shot.last = position; return; }
    const auto from = shot.last;
    shot.last = position;
    for (const auto& entry : watched) {
        const auto other = entry.actor.get();
        if (!other || other->IsDead() || !other->Is3DLoaded()) continue;
        auto* root = other->Get3D(false);
        if (!root) continue;
        const float radius = std::clamp(.5f * root->worldBound.radius, 20.f, 60.f);
        if (SegmentDistance(from, position, root->worldBound.center) > radius) continue;
        const float amount = data.weaponDamage > 0.f ? data.weaponDamage : arrowDamage;
        data.weaponDamage = 0.f;
        auto* values = other->AsActorValueOwner();
        const float before = values->GetActorValue(RE::ActorValue::kHealth);
        if (before > 0.f && amount > 0.f) other->DoDamage(amount, archer, false);
        const float after = values->GetActorValue(RE::ActorValue::kHealth);
        const bool combat = after < before && after > 0.f && !other->IsInCombat() && other->StartCombat(archer);
        if (after < before) { ++sweptHits; sweptDamage += before - after; }
        shot.swept = shot.resolved = true;
        SKSE::log::info("ArrowBarrage | arrow-contact swept target={:08X} amount={:.1f} HP={:.1f}->{:.1f} combat={}",
            other->GetFormID(), amount, before, after, combat);
        return;
    }
}
void UpdateShots(RE::Actor* actor, RE::TESObjectWEAP* bow, RE::TESAmmo* ammo, float t)
{
    const auto inverse = parentNode->world.Invert();
    const float u = std::clamp((t - releaseTime) / flightTime, 0.f, 1.f), v = 1.f - u;
    unsigned launched{};
    const auto handoffsBefore = flightHandoffs;
    for (auto& shot : shots) {
        if (!shot.launched) {
            shot.d = target + shot.spread + RE::NiPoint3{0.f, 0.f, 600.f};
            shot.d.z = std::max(shot.d.z, shot.a.z + 400.f);
            shot.c = shot.d + RE::NiPoint3{0.f, 0.f, 100.f};
        }
        if (u >= 1.f) {
            shot.visual->SetAppCulled(true);
            if (!shot.launched) {
                shot.launched = true;
                RE::ProjectileHandle handle;
                const float baseSpeed = ammo->data.projectile->data.speed;
                const auto aim = ArrowBarrage::PredictImpact(shot.d, target + shot.spread, targetVelocity, baseSpeed);
                const auto direction = Unit(aim - shot.d);
                const RE::Projectile::ProjectileRot rotation{std::atan2(-direction.z, std::hypot(direction.x, direction.y)), std::atan2(direction.x, direction.y)};
                RE::Projectile::LaunchData launch(actor, shot.d, rotation, ammo, bow);
                const auto candidate = aimedActor.get();
                launch.desiredTarget = candidate.get();
                RE::Projectile::Launch(&handle, launch);
                if (auto projectile = handle.get()) {
                    auto& data = projectile->GetProjectileRuntimeData();
                    const auto before = data.weaponDamage;
                    data.weaponDamage = before * projectileDamageScale;
                    shot.scaledDamage = data.weaponDamage;
                    arrowDamage = data.weaponDamage;
                    // The reference exists; its physical initialization comes later,
                    // and CommitFlight gives the final direction after it.
                    shot.projectile = handle;
                    shot.launchedAt = t;
                    data.flags.reset(RE::Projectile::Flags::kAutoAim);
                    ++launched;
                    if (launched == 1)
                        SKSE::log::info("ArrowBarrage | descent aim={} actor={:08X} xyz={:.1f},{:.1f},{:.1f} speed={:.1f} damage before={:.2f} after={:.2f}",
                            aimSource, candidate ? candidate->GetFormID() : 0, target.x, target.y, target.z, projectile->GetSpeed(), before, data.weaponDamage);
                }
            }
        } else {
            const auto position = shot.a * (v * v * v) + shot.b * (3.f * v * v * u) + shot.c * (3.f * v * u * u) + shot.d * (u * u * u);
            const auto direction = (shot.b - shot.a) * (3.f * v * v) + (shot.c - shot.b) * (6.f * v * u) + (shot.d - shot.c) * (3.f * u * u);
            shot.visual->local.translate = inverse * position;
            shot.visual->local.rotate = inverse.rotate * ArrowRotation(direction);
            shot.visual->local.scale = 1.f / parentNode->world.scale;
        }
        if (shot.projectile) {
            CommitFlight(shot, t);
            SweepShot(shot, actor);
        }
        // The centre arrow is sampled after launch: a launch handle alone says
        // nothing about its later direction.
        if (&shot == &shots.front() && shot.projectile && shot.observations < 5) {
            constexpr float sampleAge[]{0.f, .02f, .06f, .12f, .25f};
            const float age = t - shot.launchedAt;
            if (age >= sampleAge[shot.observations]) {
                if (auto projectile = shot.projectile.get()) {
                    const auto& data = projectile->GetProjectileRuntimeData();
                    const auto p = projectile->GetPosition();
                    SKSE::log::info("ArrowBarrage | centre-flight sample={} age={:.3f} position={:.1f},{:.1f},{:.1f} linear={:.1f},{:.1f},{:.1f} damage={:.2f} initialized={} impacted={} committed={}",
                        shot.observations, age, p.x, p.y, p.z, data.linearVelocity.x, data.linearVelocity.y, data.linearVelocity.z, data.weaponDamage,
                        data.flags.any(RE::Projectile::Flags::kInited),
                        data.flags.any(RE::Projectile::Flags::kProcessedImpacts, RE::Projectile::Flags::kDestroyed), shot.flight.committed);
                } else {
                    SKSE::log::info("ArrowBarrage | centre-flight handle-expired age={:.3f}", age);
                }
                ++shot.observations;
            }
        }
    }
    if (flightHandoffs != handoffsBefore) SKSE::log::info("ArrowBarrage | flight-handoffs={} of={} t={:.3f}", flightHandoffs, shots.size(), t);
    if (launched) {
        // Once, over the target, when the real arrows start to fall. No impact
        // sound is faked: a miss stays silent.
        AoT::SalvoSound::Rain(target);
        SKSE::log::info("ArrowBarrage | rain real-projectiles={} t={:.3f}", launched, t);
        Send("AoTArrowBarrageRain", "descending-arrows", static_cast<float>(launched));
    }
}

void TickMain()
{
    queued.store(false);
    if (!active.load()) return;
    ClearMovementInput();
    auto actor = owner.get();
    auto* ui = RE::UI::GetSingleton();
    if (!actor || !actor->Is3DLoaded() || actor->IsDead() || actor->IsOnMount() || actor->AsActorState()->IsSwimming() ||
        actor->GetParentCell() != initialCell || (ui && ui->GameIsPaused())) {
        StopMain("actor-cell-or-menu");
        return;
    }
    auto* bow = Bow(actor.get());
    auto* ammo = actor->GetCurrentAmmo();
    if (!bow || !ammo || bow->GetFormID() != weaponID || ammo->GetFormID() != ammoID) {
        StopMain("equipment-changed");
        return;
    }
    if (!HoldDirection(actor.get())) {
        StopMain("yaw-lost");
        return;
    }
    const auto now = steady_clock::now();
    if (waitingDraw) {
        if (actor->AsActorState()->IsWeaponDrawn()) {
            waitingDraw = false;
            requestedAt = now;
            selector->value = 1.f;
            actor->NotifyAnimationGraph(RE::BSFixedString("shoutStop"));
        } else if (now - requestedAt > 2500ms) {
            StopMain("draw-timeout");
            AoT::Skills::Notice(skill, "failed");
        }
        return;
    }
    if (!actor->AsActorState()->IsWeaponDrawn()) {
        StopMain("sheathed");
        return;
    }
    if (!started) {
        if (seen.load(std::memory_order_acquire)) {
            if (!CreateEchoes(actor.get())) {
                StopMain("visual-copy-failed");
                AoT::Skills::Notice(skill, "failed");
                return;
            }
            const auto* model = ammo->data.projectile ? ammo->data.projectile->GetModel() : nullptr;
            if (model && *model) RE::BSModelDB::Demand(model, arrowModel, RE::BSModelDB::DBTraits::ArgsType{});
            if (!arrowModel) {
                StopMain("arrow-model-unavailable");
                AoT::Skills::Notice(skill, "failed");
                return;
            }
            shots.reserve((2 * copiesPerSide + 1) * arrowsPerArcher);
            started = true;
            startedAt = steady_clock::now();
            SKSE::log::info("ArrowBarrage | OAR-entered wait={:.3f}", duration<float>(startedAt - requestedAt).count());
            Send("AoTArrowBarrageStarted", "bow", static_cast<float>(2 * copiesPerSide));
        } else if (now - requestedAt > 1500ms) {
            StopMain("oar-timeout");
            AoT::Skills::Notice(skill, "failed");
        }
        return;
    }
    if (actor->Get3D(false) != sourceTree.get()) {
        StopMain("actor-3D-changed");
        return;
    }
    maxDisplacement = std::max(maxDisplacement, actor->GetPosition().GetDistance(initialPosition));
    if (maxDisplacement > 2048.f) {
        StopMain("teleported");
        return;
    }
    const float t = duration<float>(now - startedAt).count();
    elapsed.store(t);
    if (t >= endTime) {
        StopMain("complete");
        return;
    }
    UpdateTarget(actor.get());
    UpdateEchoes(t);
    ProbeHostiles(actor.get(), t);
    if (!released && t >= releaseTime) {
        released = true;
        if (t - releaseTime > .3f || !Release(actor.get(), ammo)) {
            // No arrow was loosed: the run keeps no ammo cost.
            released = false;
            StopMain("salvo-failed-or-late");
            AoT::Skills::Notice(skill, "failed");
            return;
        }
        // D1966: the loosed salvo is the effect.
        AoT::Skills::Commit(skill, actor.get());
    }
    if (released) UpdateShots(actor.get(), bow, ammo, t);
    RE::NiUpdateData update{};
    update.flags.set(RE::NiUpdateData::Flag::kDirty, RE::NiUpdateData::Flag::kDisableCollision);
    sceneRoot->Update(update);
}

void StartMain()
{
    auto* actor = RE::PlayerCharacter::GetSingleton();
    if (!actor || !actor->Is3DLoaded()) {
        Reject("failed");
        return;
    }
    if (active.load()) {
        Reject("busy");
        return;
    }
    if (!oar || !selector) {
        Reject("missing_oar");
        return;
    }
    auto* bow = Bow(actor);
    auto* ammo = actor->GetCurrentAmmo();
    if (!bow) {
        Reject("weapon_bow");
        return;
    }
    if (!ammo) {
        Reject("ammo_ten");
        return;
    }
    if (ammo->IsBolt()) {
        Reject("ammo_type");
        return;
    }
    if (!ammo->data.projectile) {
        Reject("failed");
        return;
    }
    if (actor->IsDead() || actor->AsActorState()->IsSwimming() || actor->AsActorState()->IsSneaking() || actor->IsOnMount()) {
        Reject("state");
        return;
    }
    auto* map = RE::ControlMap::GetSingleton();
    auto* ui = RE::UI::GetSingleton();
    if (!map || !map->IsMovementControlsEnabled() || (ui && ui->GameIsPaused())) {
        Reject("controls");
        return;
    }
    // D1234: one skill at a time (a running Arrow Spray included, D1235), the
    // cooldown, the stamina; and the arrows of the cost.
    if (!AoT::Skills::Afford(skill, actor)) return;
    if (actor->GetItemCount(ammo) < AoT::Skills::CostOf(skill).ammo) {
        Reject("ammo_ten");
        return;
    }
    lockedYaw = actor->GetAimHeading();
    // Capture the lock before asking TDM for the yaw.
    target = SelectTarget(actor);
    if (tdm) {
        const auto result = tdm->RequestYawControl(SKSE::GetPluginHandle(), 0.f);
        if (result != TDM_API::APIResult::OK && result != TDM_API::APIResult::AlreadyGiven) {
            aimedActor.reset();
            Reject("yaw");
            return;
        }
        yawOwned = true;
    }
    owner = actor->GetHandle();
    weaponID = bow->GetFormID();
    ammoID = ammo->GetFormID();
    initialPosition = actor->GetPosition();
    initialCell = actor->GetParentCell();
    if (auto candidate = aimedActor.get()) previousTargetPosition = candidate->GetPosition();
    targetSampleAt = steady_clock::now();
    maxDisplacement = 0.f;
    incomingHits = matchingHits = selectedActorHits = otherActorHits = sceneryImpacts = 0;
    flightHandoffs = flightAborts = damageRescaled = 0;
    arrowDamage = 0.f;
    sweptHits = 0;
    sweptDamage = 0.f;
    lastProbe = 0.f;
    WatchHostiles(actor);
    activation.fetch_add(1);
    if (auto* camera = RE::PlayerCamera::GetSingleton()) camera->ForceThirdPerson();
    elapsed.store(0.f);
    seen.store(false);
    started = false;
    released = false;
    requestedAt = steady_clock::now();
    waitingDraw = !actor->AsActorState()->IsWeaponDrawn();
    selector->value = waitingDraw ? 0.f : 1.f;
    active.store(true, std::memory_order_release);
    dodges = 0;
    RollDodge();
    // D1234: the cost is taken once the run is accepted.
    AoT::Skills::Arm(skill);
    LockMovement(map);
    actor->NotifyAnimationGraph(RE::BSFixedString("shoutStop"));
    if (waitingDraw) actor->DrawWeaponMagicHands(true);
    const auto candidate = aimedActor.get();
    SKSE::log::info("ArrowBarrage | request weapon={:08X} ammo={:08X} aim={} actor={:08X} draw-first={}",
        weaponID, ammoID, aimSource, candidate ? candidate->GetFormID() : 0, waitingDraw);
}

// Measurement only: counts what the run's arrows struck, for the log line at
// the end of the run. It never changes a hit.
class HitSink final : public RE::BSTEventSink<RE::TESHitEvent>
{
public:
    RE::BSEventNotifyControl ProcessEvent(const RE::TESHitEvent* event, RE::BSTEventSource<RE::TESHitEvent>*) override
    {
        if (!event || !active.load() || !event->target) return RE::BSEventNotifyControl::kContinue;
        const auto targetID = event->target->GetFormID();
        const auto causeID = event->cause ? event->cause->GetFormID() : 0;
        if (targetID != 0x14 && causeID != 0x14) return RE::BSEventNotifyControl::kContinue;
        const auto source = event->source, projectile = event->projectile;
        const auto run = activation.load(), request = epoch.load();
        const bool blocked = event->flags.any(RE::TESHitEvent::Flag::kHitBlocked);
        const bool actorTarget = event->target->As<RE::Actor>() != nullptr;
        SKSE::GetTaskInterface()->AddTask([targetID, causeID, source, projectile, run, request, blocked, actorTarget] {
            if (!active.load() || run != activation.load() || request != epoch.load()) return;
            if (targetID == 0x14) {
                ++incomingHits;
                // D1988: one line per hit on the player; dodged=yes is a dodge.
                const bool dodged = dodgeNext;
                dodges += dodged ? 1 : 0;
                SKSE::log::info("ArrowBarrage | incoming-hit n={} dodged={} kind={} attacker={:08X} source={:08X} blocked={} chance={:.2f} t={:.3f}",
                    incomingHits, dodged ? "yes" : "no", projectile ? "projectile" : "melee", causeID, source, blocked,
                    dodgeChance, elapsed.load());
                RollDodge();
            } else if (causeID == 0x14 && source == weaponID && projectile) {
                ++matchingHits;
                const auto candidate = aimedActor.get();
                const bool selected = actorTarget && candidate && targetID == candidate->GetFormID();
                if (selected)
                    ++selectedActorHits;
                else if (actorTarget)
                    ++otherActorHits;
                else
                    ++sceneryImpacts;
                SKSE::log::info("ArrowBarrage | arrow-impact class={} target={:08X} selected={} blocked={} t={:.3f}",
                    actorTarget ? "actor" : "scenery", targetID, selected, blocked, elapsed.load());
            }
        });
        return RE::BSEventNotifyControl::kContinue;
    }
} hitSink;

void LoadForms()
{
    auto* data = RE::TESDataHandler::GetSingleton();
    selector = data ? data->LookupForm<RE::TESGlobal>(selectorID, AoT::Skills::kPlugin) : nullptr;
    if (selector) selector->value = 0.f;
    SKSE::log::info("ArrowBarrage | forms selector={}", selector != nullptr);
}
void StartWorker()
{
    if (worker.joinable()) return;
    worker = std::jthread([](std::stop_token stop) {
        while (!stop.stop_requested()) {
            const bool running = active.load();
            if (running && !queued.exchange(true)) SKSE::GetTaskInterface()->AddTask(TickMain);
            std::this_thread::sleep_for(running ? 16ms : 100ms);
        }
    });
}
}

namespace AoT::ArrowBarrage
{
	void OnPostPostLoad()
	{
		const auto tdmModule = GetModuleHandleW(L"TrueDirectionalMovement.dll");
		const auto requestTDM = tdmModule ? reinterpret_cast<TDM_API::_RequestPluginAPI>(GetProcAddress(tdmModule, "RequestPluginAPI")) : nullptr;
		if (requestTDM) {
			tdm = static_cast<TDM_API::IVTDM2*>(requestTDM(TDM_API::InterfaceVersion::V2));
		}
		const auto module = GetModuleHandleW(L"OpenAnimationReplacer.dll");
		const auto request = module ? reinterpret_cast<OAR_API::Animations::_RequestPluginAPI_Animations>(GetProcAddress(module, "RequestPluginAPI_Animations")) : nullptr;
		if (request) {
			oar = request(OAR_API::Animations::InterfaceVersion::V1, "AdventurersOfTamriel", { 1, 6, 0, 0 });
		}
		if (oar) {
			REL::Relocation<std::uintptr_t> vtable{ RE::VTABLE_hkbClipGenerator[0] };
			previousGenerate = vtable.write_vfunc(0x17, Generate);
			SKSE::log::info("ArrowBarrage | OAR API ready; clip Generate hook chained TDM={}", tdm != nullptr);
		} else {
			SKSE::log::info("ArrowBarrage | no OAR animations API: the skill is unavailable");
		}
	}

	void OnDataLoaded()
	{
		LoadForms();
		if (!hitSinkAdded) {
			if (auto* source = RE::ScriptEventSourceHolder::GetSingleton()) {
				source->AddEventSink<RE::TESHitEvent>(&hitSink);
				hitSinkAdded = true;
			}
		}
		StartWorker();
	}

	void OnPreLoadGame()
	{
		epoch.fetch_add(1);
		StopMain("pre-load");
	}

	void OnPostLoadGame()
	{
		epoch.fetch_add(1);
		LoadForms();
		StopMain("load-reset");
	}

	void Request()
	{
		StartMain();
	}

	void Stop()
	{
		epoch.fetch_add(1);
		StopMain("stop");
		if (auto* player = RE::PlayerCharacter::GetSingleton()) {
			player->NotifyAnimationGraph(RE::BSFixedString("shoutStop"));
		}
	}

	bool Running() { return active.load(); }

	bool Supported() { return oar != nullptr && selector != nullptr; }
}
