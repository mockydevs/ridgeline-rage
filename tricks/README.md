# Mid-air tricks (`tricks/`)

Milestone 3C part 1 (plain rules engine, trick data, prepared rider key poses, standalone readout, and `TestPark` big jump + flip ramp).

## Modules
- `trick_def.gd`: `Resource` schema for one trick (tier, input direction, min air time, out/back phase timings, scoring, bike weight bonus, prepared `key_poses` for `rider/`).
- `trick_catalog.gd`: Loads `res://tricks/data/*.tres` and maps normalized stick direction to a trick.
- `data/*.tres`: 3 easy tricks (`one_hander`, `one_footer`, `no_footer`) and 4 medium tricks (`no_hander`, `can_can`, `heel_clicker`, `whip`).
- `trick_engine.gd`: Scene-free `RefCounted` state machine (`IDLE`, `OUT`, `HOLD`, `BACK`) handling landing quality from angle/speed/release timing, combo multiplier, repeat/jump decay, heavy-bike bonus, Tricks assist auto-release, crash score loss, and `apply_landing_to_balance(balance, outcome)` via the existing `Balance.shaken` interface.
- `trick_readout.gd`: Standalone `CanvasLayer` UI showing active trick, phase progress, live points, combo multiplier, banked score and landing toast. Does not modify `ui/ride_hud.gd`.

## Deferred to part 2 (pending lead hook approval)
- Binding `G` / `Y` + direction into `core/rider_input.gd`.
- Optional deterministic `Bike.apply_trick_fault(shaken, force_crash)` helper in `bike/bike.gd`.
- Blending `TrickEngine.active_pose()` into `rider/` once Claude's rider work is merged.
