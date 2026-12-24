# Graphics and frame pacing

Open **Graphics** on the start screen. Changes take effect on **Apply**. Cancel or Escape
returns without saving. Defaults selects High with the cap, adaptive resolution and
readout off. The cap respects display sync. Options are stored in `user://graphics.json`,
separately from rider progress.

| Preset | 3D resolution per axis | Directional shadow distance | Mesh LOD threshold | Edge smoothing |
| --- | ---: | ---: | ---: | --- |
| Low | 70% | 35% of map distance | 3 px | FXAA |
| Medium | 85% | 65% | 1.75 px | FXAA |
| High | 100% | 100% | 1 px | FXAA |
| Ultra | 100% | 100% | 0.65 px | 2x MSAA |

Lower presets use two shadow cascades. The LOD threshold affects meshes with detail
levels available. The 2D interface stays at display resolution. None of these options
changes the physics tick rate, the race clock, plant collisions or traffic.

## Adaptive resolution

The optional controller targets the selected cap, or 60 FPS when uncapped.
During a ride it samples viewport GPU time four times per second. After a two-second
warmup, six consecutive readings above 98% of the budget reduce the scale by five
percentage points. Sixteen consecutive readings below 72% restore five points.
Each change starts another warmup. The range is 60% through the selected preset.
Unavailable or invalid GPU readings leave the scale unchanged. A CPU-bound race can
still miss its target. Returning to the garage restores the preset scale.

## Checking performance

The optional readout reports frames per second and the 95th percentile of wall-clock
frame durations over the last two-second interval. GPU time is the most recent viewport
sample. It does not include the whole simulation. Sampling can affect timing, especially
with a separate rendering thread. Disable the readout for final benchmark runs.

For a repeatable comparison, use the same 1080p window, power mode, map, weather,
rivals, traffic and input playback. Warm the shaders first. Compare three passes per
preset with adaptive resolution off, then compare adaptive on and off. Keep the
driver, sync mode and frame limit fixed. Record median, P95, P99, frames above
33 ms, memory use and GPU clocks. Check a long race, trips to the garage, and a
second map. Look for reallocations during scale changes and validate that the
picture stays sharp during isolated CPU stalls.
