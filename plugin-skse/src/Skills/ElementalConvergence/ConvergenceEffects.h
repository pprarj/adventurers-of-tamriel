#pragma once

#include <RE/B/BSModelDB.h>
#include <RE/B/BSTimer.h>
#include <RE/I/ID.h>

namespace AoT::ElementalConvergence
{
	// The timing of the baked cast, in clip frames at 30 per second. The pose
	// bank holds 77 frames per rig; the pose is held still from release to the
	// impact, and the burst plays on after it.
	namespace Timing
	{
		inline constexpr unsigned frames = 77;
		inline constexpr float fps = 30.f;
		inline constexpr float gather = 6 / fps, release = 34 / fps;
		inline constexpr float contact = 51 / fps;
		inline constexpr std::array<int, 18> blastFrames{ 0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 34, 38 };
		inline constexpr int blastEnd = 41;
		inline constexpr unsigned flameFrames = 16;
	}

	// The orb, its flame, the burst and the three sounds. The models are
	// cloned and attached under the player's parent node, never under the
	// player's own skeleton.
	class Effects
	{
	public:
		enum Cue
		{
			gather,
			fly,
			impact
		};

		bool Load()
		{
			auto load = [](auto& a_model, const std::string& a_file) {
				const auto result = RE::BSModelDB::Demand(a_file.c_str(), a_model, RE::BSModelDB::DBTraits::ArgsType{});
				if (!a_model) {
					SKSE::log::error("ElementalConvergence | missing model {}: {}", a_file, static_cast<unsigned>(result));
				}
				return static_cast<bool>(a_model);
			};
			bool ok = load(orb, R"(AoT\ElementalConvergence\Orb.nif)");
			for (std::size_t i = 0; i < fire.size(); ++i) {
				ok &= load(fire[i], fmt::format(R"(AoT\ElementalConvergence\Flame{:02}.nif)", i));
			}
			for (std::size_t i = 0; i < blast.size(); ++i) {
				ok &= load(blast[i], fmt::format(R"(AoT\ElementalConvergence\Burst{:02}.nif)", Timing::blastFrames[i]));
			}
			constexpr std::array files{ R"(Sound\FX\AoT\ElementalConvergence\Gather.wav)",
				R"(Sound\FX\AoT\ElementalConvergence\Flight.wav)", R"(Sound\FX\AoT\ElementalConvergence\Impact.wav)" };
			for (std::size_t i = 0; i < files.size(); ++i) {
				const bool found = RE::BSResourceNiBinaryStream(files[i]).good();
				if (!found) {
					SKSE::log::error("ElementalConvergence | missing sound {}", files[i]);
				}
				ok &= found;
				sounds[i].GenerateFromPath(files[i]);
			}
			return ok;
		}

		bool Begin(RE::PlayerCharacter* a_player)
		{
			auto* root = a_player->Get3D(false);
			if (!root || !root->parent) {
				return false;
			}
			parent.reset(root->parent);
			return true;
		}

		bool Orb(const RE::NiPoint3& a_point, float a_scale, float a_time)
		{
			if (!effect && !Attach(effect, orb.get())) {
				return false;
			}
			Place(effect.get(), a_point, a_scale, a_time * 2.9f);
			const auto frame = static_cast<unsigned>(a_time * 24.f) % fire.size();
			if (frame != flameFrame) {
				Detach(flame);
				if (!Attach(flame, fire[frame].get())) {
					return false;
				}
				flameFrame = frame;
			}
			Place(flame.get(), a_point, a_scale, a_time * 1.05f);
			if (flightSound.IsValid()) {
				flightSound.SetPosition(a_point);
			}
			return true;
		}

		void Burst(const RE::NiPoint3& a_point, float a_scale, float a_age)
		{
			const int frame = static_cast<int>(a_age * Timing::fps);
			if (frame >= Timing::blastEnd) {
				Detach(effect);
				return;
			}
			const auto next = static_cast<std::size_t>(
				std::upper_bound(Timing::blastFrames.begin(), Timing::blastFrames.end(), frame) - Timing::blastFrames.begin() - 1);
			if (next != stage) {
				Detach(effect);
				if (Attach(effect, blast[next].get())) {
					stage = next;
					Place(effect.get(), a_point, a_scale, 0.f);
				}
			}
		}

		bool Play(Cue a_cue, const RE::NiPoint3& a_point)
		{
			auto* audio = RE::BSAudioManager::GetSingleton();
			if (!audio) {
				return false;
			}
			RE::BSSoundHandle sound;
			audio->GetSoundHandleByFile(sound, sounds[a_cue], 0x1A, 64);
			if (!sound.IsValid()) {
				return false;
			}
			sound.SetPosition(a_point);
			sound.Play();
			if (a_cue == fly) {
				flightSound = sound;
			}
			return true;
		}

		void EndFlight()
		{
			Detach(flame);
			if (flightSound.IsValid()) {
				flightSound.FadeOutAndRelease(30);
			}
			flightSound = RE::BSSoundHandle{};
		}

		void Reset()
		{
			EndFlight();
			Detach(effect);
			parent.reset();
			stage = blast.size();
			flameFrame = fire.size();
		}

	private:
		using Node = RE::NiPointer<RE::NiAVObject>;

		bool Attach(Node& a_node, RE::NiNode* a_source)
		{
			if (!a_source || !parent) {
				return false;
			}
			a_node.reset(static_cast<RE::NiAVObject*>(a_source->Clone()));
			if (!a_node || a_node.get() == a_source) {
				a_node.reset();
				return false;
			}
			parent->AttachChild(a_node.get());
			if (a_node->parent != parent.get()) {
				a_node.reset();
				return false;
			}
			return true;
		}

		void Place(RE::NiAVObject* a_node, const RE::NiPoint3& a_point, float a_scale, float a_angle)
		{
			RE::NiTransform world;
			world.translate = a_point;
			world.scale = a_scale;
			world.rotate.SetEulerAnglesXYZ(0.f, 0.f, a_angle);
			a_node->local = parent->world.Invert() * world;
			RE::NiUpdateData update{};
			update.time = static_cast<float>(RE::BSTimer::GetSingleton()->smoothedRunTimeMS) * .001f;
			a_node->Update(update);
		}

		static void Detach(Node& a_node)
		{
			if (a_node && a_node->parent) {
				a_node->parent->DetachChild(a_node.get());
			}
			a_node.reset();
		}

		RE::NiPointer<RE::NiNode> orb, parent;
		std::array<RE::NiPointer<RE::NiNode>, Timing::blastFrames.size()> blast{};
		std::array<RE::NiPointer<RE::NiNode>, Timing::flameFrames> fire{};
		std::array<RE::BSResource::ID, 3> sounds{};
		Node effect, flame;
		std::size_t stage = blast.size();
		std::size_t flameFrame = fire.size();
		RE::BSSoundHandle flightSound;
	};
}
