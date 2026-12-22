#pragma once

// When the glide listens to the player, and how far the body leans (D1236).
// Frames are clip frames at 60 Hz.
#include <algorithm>
#include <cmath>

namespace AoT::ArcaneLift::SlideCurve
{
	inline float command(float frame, bool left, bool right, float analog)
	{
		if (frame < 115.f || frame >= 316.f) {
			return 0.f;
		}
		if (left || right) {
			return float(right) - float(left);
		}
		const float amount = std::clamp((std::abs(analog) - .23f) / .77f, 0.f, 1.f);
		return std::copysign(amount, analog);
	}

	inline float lean(float previous, float intent, float frame, float dt)
	{
		// Blend back before the throw, even when a direction stays held.
		const float target = .85f * intent * std::clamp((304.f - frame) / 9.f, 0.f, 1.f);
		const float step = std::clamp(dt, 0.f, .06f) * 5.8f;
		return frame >= 315.f ? 0.f : previous + std::clamp(target - previous, -step, step);
	}
}
