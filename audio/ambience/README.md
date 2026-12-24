# Sounds of the place

`world_ambience.gd` plays five quiet loops under the engine: wind by height, birds by day, insects at dusk and night (`TimeOfDay`), a distant road and a stream by distance. The loops are `assets/audio/amb_*.wav`, rendered by `audio/build_sounds.gd` like every other sound; no recordings are used. To render them again:

`godot --headless --path . --script res://audio/build_sounds.gd -- amb_`

The rush of riding fast is not here; `BikeAudio` has it.
