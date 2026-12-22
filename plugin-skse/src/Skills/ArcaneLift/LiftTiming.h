#pragma once

// Timing of the baked clip (D1236). The bank holds `samples` frames per view
// and sex: `timeline` frames of the clip at `fps`, then the left and right
// lean poses. The release, fall and burst frames are those of the approved
// build (2.0.4).
namespace AoT::ArcaneLift::LiftTiming
{
	inline constexpr unsigned samples = 439, timeline = 437;
	inline constexpr float fps = 60.f, charge = 44 / fps, release = 316 / fps;
	inline constexpr float fall = 14 / fps, burst = 74 / fps;
	inline constexpr unsigned burstFrames = 37;
	inline constexpr float orbRadius = 67.05767f;
}
