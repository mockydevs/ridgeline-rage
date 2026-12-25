# Mid-air tricks (`tricks/`)

Milestone 3C part 1 (plain rules engine, trick data, prepared rider key poses, standalone readout, and `TestPark` big jump + flip ramp).

## Modules
- `trick_def.gd`: `Resource` schema for one trick (tier, input direction, min air time, out/back phase timings, scoring, bike weight bonus, prepared `key_poses` for `rider/`).
- `trick_catalog.gd`: Loads `res://tricks/data/*.tres` and maps normalized stick direction to a trick.
- `data/*.tres`: 3 easy tricks (`one_hander`, `one_footer`, `no_footer`) and 4 medium tricks (`no_hander`, `can_can`, `heel_clicker`, `whip`).
- `trick_engine.gd`: Scene-free `RefCounted` state machine (`IDLE`, `OUT`, `HOLD`, `BACK`) handling landing quality from bike-to-ground angles, normal impact speed (into the ground along the surface normal) and release timing. Jumps without a trick never affect the bike. Base points ramp over the first 0.25 s of hold, repeats decay within the same jump and across jumps, landed points are held for 1.0 s (lost if the bike crashes in that window), and `Tricks` assist refuses starts below `min_air_time` and auto-releases before touchdown. `score_lost` marks lost trick points; `TrickEngine` never forces crashes — `apply_landing_to_balance(balance, outcome)` only raises `Balance.shaken`, and `Bike` physics decides whether the rider goes down.
- `trick_readout.gd`: Standalone `CanvasLayer` UI showing active trick, phase progress, live points, matching combo multiplier, pending/banked score, short-air warning and landing toast. Does not modify `ui/ride_hud.gd`.

## Deferred to part 2 (pending lead hook approval)
- Binding `G` / `Y` (`trick: bool`, `trick_direction: Vector2`) into `core/rider_input.gd` after `feat/bike-lights` is on `main`.
- Blending `TrickEngine.active_pose()` into `rider/` once Claude's rider work is merged.

No `Bike.apply_trick_fault` helper is needed: `Bike` physics alone decides crashes.
