#pragma once

// One lateral glide step and the proof of support that lets a held pose stay
// "midair" for a moment after a step (D1236).
#include <algorithm>
#include <cmath>

namespace AoT::ArcaneLift::Glide
{
	enum class Result
	{
		idle,
		moved,
		floor,
		edge,
		wall
	};

	// SetPosition can leave the controller without a contact for a physics tick.
	// A held key is not evidence of support. Require an actual recent step and
	// re-check the floor under the current controller, even after key release.
	template <typename P>
	struct Support
	{
		float movedAt{ -1.f };
		P destination{};
		void record(float now, P target)
		{
			movedAt = now;
			destination = target;
		}
		template <typename Probe>
		bool valid(float now, P current, float scale, Probe ray) const
		{
			const float age = now - movedAt;
			if (movedAt < 0.f || !(age >= 0.f && age <= .16f) || !(scale > 0.f)) {
				return false;
			}
			const auto drift = current - destination;
			if (drift.x * drift.x + drift.y * drift.y > 36.f * scale * scale || std::abs(drift.z) > 6.f * scale) {
				return false;
			}
			const P up{ 0.f, 0.f, 1.f };
			const auto ground = ray(current + up * (26.f * scale), current - up * (28.f * scale));
			return ground && !ground->actor && ground->normalZ >= .62f &&
			       std::abs(ground->point.z - current.z) <= 14.f * scale;
		}
	};

	// Integrate only this tick. Never repay time spent blocked or paused.
	template <typename P, typename Probe, typename Commit>
	Result step(P origin, float yaw, float scale, float axis, float dt, Probe ray, Commit move)
	{
		const float ds = 105.f * std::clamp(dt, 0.f, .05f) * std::abs(axis) * scale;
		if (!(ds > .001f)) {
			return Result::idle;
		}
		const float c = std::cos(yaw), s = std::sin(yaw);
		const auto lateral = P{ c, -s, 0.f } * (axis < 0.f ? -1.f : 1.f);
		const P forward{ s, c, 0.f }, up{ 0.f, 0.f, 1.f };
		auto target = origin + lateral * ds;
		const auto ground = [&](P p) { return ray(p + up * (26.f * scale), p - up * (28.f * scale)); };
		const auto base = ground(origin), next = ground(target);
		if (!base || !next || base->actor || next->actor || base->normalZ < .62f || next->normalZ < .62f ||
			std::abs(base->point.z - origin.z) > 14.f * scale) {
			return Result::floor;
		}
		const float dz = next->point.z - base->point.z;
		if (std::abs(dz) > 6.f * scale) {
			return Result::edge;
		}
		const auto ahead = ground(target + lateral * (14.f * scale));
		if (!ahead || ahead->actor || ahead->normalZ < .62f ||
			std::abs(ahead->point.z - next->point.z) > 16.f * scale) {
			return Result::edge;
		}
		// Keep the current controller's clearance rather than snapping its pivot to a triangle.
		target.z += dz;
		for (float height : { 22.f, 66.f, 112.f }) {
			for (float side : { 0.f, -14.f, 14.f }) {
				const auto offset = (up * height + forward * side) * scale;
				const auto end = target + offset + lateral * ((side == 0.f ? 23.f : 18.f) * scale);
				if (ray(origin + offset, end)) {
					return Result::wall;
				}
			}
		}
		move(target);
		return Result::moved;
	}
}
