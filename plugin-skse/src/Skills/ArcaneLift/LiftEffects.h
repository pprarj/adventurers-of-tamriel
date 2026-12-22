#pragma once

// The orb, its fracture and the ground burst: 215 baked sprite meshes under
// meshes\AoT\ArcaneLift\, their textures under textures\AoT\AL20\ (the folder
// the meshes name), and two sounds (D1236).
#include "Skills/ArcaneLift/LiftTiming.h"

#include <RE/B/BSModelDB.h>
#include <RE/B/BSTimer.h>
#include <RE/I/ID.h>

#include <format>

namespace AoT::ArcaneLift
{
	class LiftEffects
	{
		using Point = RE::NiPoint3;
		using Node = RE::NiPointer<RE::NiAVObject>;
		struct Sprite
		{
			Node node;
			unsigned id{ 999 };
		};
		static constexpr auto castPath = R"(Sound\FX\AoT\ArcaneLift\Cast.wav)";
		static constexpr auto hitPath = R"(Sound\FX\AoT\ArcaneLift\Hit.wav)";
		std::array<RE::NiPointer<RE::NiNode>, 215> library{};
		RE::NiPointer<RE::NiNode> parent;
		RE::BSResource::ID wind, impact;
		RE::BSSoundHandle loop;
		Sprite core, hit;
		std::array<Sprite, 2> glow, link;
		std::array<Sprite, 3> stars;
		Point fracture{};
		bool breaking{};

		static void Drop(Sprite& s)
		{
			if (s.node && s.node->parent) {
				s.node->parent->DetachChild(s.node.get());
			}
			s.node.reset();
			s.id = 999;
		}

		static RE::NiMatrix3 Facing()
		{
			auto* cam = RE::PlayerCamera::GetSingleton();
			return cam && cam->cameraRoot ? cam->cameraRoot->world.rotate : RE::NiMatrix3{};
		}

		bool Place(Sprite& s, unsigned id, Point at, float size, const RE::NiMatrix3& axes)
		{
			if (!parent || id >= library.size() || !library[id]) {
				return false;
			}
			if (s.id != id || !s.node || s.node->parent != parent.get()) {
				Drop(s);
				auto* source = library[id].get();
				s.node.reset(static_cast<RE::NiAVObject*>(source->Clone()));
				if (!s.node || s.node.get() == source) {
					s.node.reset();
					return false;
				}
				parent->AttachChild(s.node.get());
				if (s.node->parent != parent.get()) {
					s.node.reset();
					return false;
				}
				s.id = id;
			}
			RE::NiTransform t;
			t.translate = at;
			t.rotate = axes;
			t.scale = size;
			s.node->local = parent->world.Invert() * t;
			RE::NiUpdateData data{};
			data.time = static_cast<float>(RE::BSTimer::GetSingleton()->smoothedRunTimeMS) * .001f;
			s.node->Update(data);
			return true;
		}

		void EndCharge()
		{
			for (auto& s : glow) {
				Drop(s);
			}
			for (auto& s : link) {
				Drop(s);
			}
			for (auto& s : stars) {
				Drop(s);
			}
		}

		static bool Play(RE::BSResource::ID& cue, Point p, RE::BSSoundHandle& sound)
		{
			auto* mgr = RE::BSAudioManager::GetSingleton();
			if (!mgr) {
				return false;
			}
			mgr->GetSoundHandleByFile(sound, cue, 0x1A, 64);
			if (!sound.IsValid()) {
				return false;
			}
			sound.SetPosition(p);
			return sound.Play();
		}

		void Connect(unsigned i, Point a, Point b, unsigned phase, const RE::NiMatrix3& camera)
		{
			auto z = b - a;
			const auto len = z.Unitize();
			const auto forward = camera * Point{ 0, 1, 0 };
			auto x = forward.Cross(z);
			if (len < 6.f || x.Unitize() < .05f) {
				Drop(link[i]);
				return;
			}
			const auto y = z.Cross(x);
			RE::NiMatrix3 basis;
			for (int j = 0; j < 3; ++j) {
				basis.entry[j][0] = x[j];
				basis.entry[j][1] = y[j];
				basis.entry[j][2] = z[j];
			}
			Place(link[i], 204 + phase % 8, (a + b) * .5f, len * .58f, basis);
		}

	public:
		bool Load()
		{
			for (unsigned i = 0; i < library.size(); ++i) {
				const auto path = std::format(R"(AoT\ArcaneLift\FX{:03}.nif)", i);
				RE::BSModelDB::Demand(path.c_str(), library[i], RE::BSModelDB::DBTraits::ArgsType{});
				if (!library[i]) {
					SKSE::log::error("ArcaneLift | missing effect mesh meshes\\{}", path);
					return false;
				}
			}
			wind.GenerateFromPath(castPath);
			impact.GenerateFromPath(hitPath);
			const bool sounds = RE::BSResourceNiBinaryStream(castPath).good() && RE::BSResourceNiBinaryStream(hitPath).good();
			SKSE::log::info("ArcaneLift | {} effect meshes loaded, sounds={}", library.size(), sounds);
			return sounds;
		}

		bool Begin(RE::PlayerCharacter* p)
		{
			auto* root = p->Get3D(false);
			if (!root || !root->parent) {
				return false;
			}
			parent.reset(root->parent);
			return true;
		}

		void StartSound(Point p)
		{
			loop = RE::BSSoundHandle{};
			Play(wind, p, loop);
		}

		bool Sound(Point p)
		{
			if (loop.IsValid() && loop.IsPlaying()) {
				loop.FadeOutAndRelease(35);
			}
			RE::BSSoundHandle h;
			return Play(impact, p, h);
		}

		bool ShowOrb(Point center, float scale, float time, bool first)
		{
			const auto axes = Facing();
			const auto frame = static_cast<unsigned>(std::clamp(time * 30.f - 22.f, 0.f, 151.f));
			const float r = scale * LiftTiming::orbRadius;
			if (time < LiftTiming::release) {
				auto* p = RE::PlayerCharacter::GetSingleton();
				const auto s = p->GetScale();
				auto* root = p->Get3D(first);
				static const std::array<RE::BSFixedString, 2> names{ "NPC L Hand [LHnd]", "NPC R Hand [RHnd]" };
				for (unsigned i = 0; i < 2; ++i) {
					if (auto* h = root ? root->GetObjectByName(names[i]) : nullptr) {
						const Point pos = h->world.translate;
						if (first && pos.GetDistance(RE::PlayerCamera::GetActiveCameraPosition()) < 15.f * s) {
							Drop(glow[i]);
							continue;
						}
						Place(glow[i], 213, pos, (first ? 9.f : 22.f) * s, axes);
						if (!first && time > 1.30f) {
							const Point edge = center + axes * Point{ (i ? 1.f : -1.f) * r * .32f, -r * .24f, -.81f * r };
							Connect(i, pos, edge, frame / 2 + 3 * i, axes);
						}
					} else {
						Drop(glow[i]);
						Drop(link[i]);
					}
				}
				if (!first) {
					for (unsigned i = 0; i < 3; ++i) {
						const float a = time * 3.25f + float(i) * 2.094395f;
						const auto pos = p->GetPosition() + Point{ 59.f * std::cos(a), 9.f + 59.f * std::sin(a),
																 103.f + 42.f * std::sin(a * 1.4f + i) + 19.f * std::sin(3.f * time + i) } *
						                                        s;
						Place(stars[i], 212, pos, s * 19.f, axes);
					}
				}
			} else {
				EndCharge();
			}
			return Place(core, frame, center, r * 1.90f, axes);
		}

		bool ShowFall(Point center, float scale, float time)
		{
			if (!breaking) {
				EndCharge();
				fracture = center;
				breaking = true;
			}
			const auto axes = Facing();
			const auto phase = std::min(6u, static_cast<unsigned>(time * 30.f));
			return Place(core, 152 + phase, center, 1.9f * LiftTiming::orbRadius * scale, axes) &&
			       Place(hit, 160 + phase, fracture, 185.f * scale, axes);
		}

		void Burst(Point ground, float scale, float age)
		{
			Drop(core);
			const auto phase = std::min(36u, static_cast<unsigned>(age * 30.f));
			Place(hit, 167 + phase, ground + Point{ 0, 0, 43.f * scale }, 320.f * scale, Facing());
		}

		void Reset()
		{
			EndCharge();
			Drop(core);
			Drop(hit);
			if (loop.IsValid() && loop.IsPlaying()) {
				loop.FadeOutAndRelease(55);
			}
			parent.reset();
			breaking = false;
		}
	};
}
