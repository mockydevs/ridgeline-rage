# First two missions (`missions/`)

Milestone 3D / plan §7B foundation: missions as data, plain rules runner, bike comfort sampling, hardened separate save file and dynamic world markers.

## Modules
- `mission_def.gd`: `Resource` schema (start/goal positions and radii, `trail_length_m`, `fair_speed_mps`, `time_limit_s`, `give_up_time_factor`, `late_min_pay_share`, physical load kg, crate count, base reward, penalties, failure threshold, passenger comfort thresholds).
- `mission_catalog.gd`: Loads `res://missions/data/*.tres`.
- `data/farm_delivery.tres`: Fragile crates of sukuma wiki and tomatoes (`2367.0 m` along Mai Mahiu trail, `s=0.0 -> 2367.0`). Hard landings and falls cost money. Time limit `370 s` (`fair_speed_mps = 6.5`, give-up `666 s`).
- `data/boda_ride.tres`: Passenger ride (`2359.5 m` along Mai Mahiu trail, `s=2367.0 -> 4726.4`). Harsh braking, vertical bumps, steep lean and falls reduce comfort and payout. Time limit `340 s` (`fair_speed_mps = 7.0`, give-up `612 s`).
- `bike_comfort_meter.gd`: Extracts `vertical_jolt_mps2`, `brake_decel_mps2`, slope-relative `lean_rad`, `hard_landing`, `speed_mps` and `crashed` from a live `Bike` (or plain kinematics in unit tests).
- `mission_runner.gd`: Scene-free `RefCounted` runner handling cooldown-gated falls/hard landings, comfort scoring, late payout decay down to 30% (failing only after `give_up_time_s()`), and delivery requiring `speed < 2.0 m/s`, upright, inside `goal_radius` for `0.5 s`.
- `mission_save.gd`: Hardened atomic JSON persistence to `user://missions_save.json` (type-checked like `PlayerProfile`, caps file size/entries/text, preserves unreadable files as `<path>.bad` without overwriting an existing `.bad`). Leaves `core/player_profile.gd` untouched.
- `mission_markers.gd`: Simple beacon cylinders and `Label3D` tags whose active goal mesh radius scales dynamically from `def.goal_radius`.

## Mai Mahiu calibration (3 bikes × calm vs hard, 120 Hz headless)
- `farm_delivery` (2367.0 m): calm `307.2–321.7 s` (`7.36–7.70 m/s`, 0 falls, 0 hard landings, `p95_jolt = 3.1–4.9`); hard `231.3–246.8 s` (`9.59–10.23 m/s`, 0 falls, `p95_jolt = 5.1–6.3`, `max_jolt = 22.3–73.3`).
- `boda_ride` (2359.5 m): calm `284.3–293.9 s` (`8.03–8.30 m/s`, 0 falls, `p95_jolt = 4.0–6.3`); hard `204.3–217.5 s` (`10.85–11.55 m/s`, 0 falls, `p95_jolt = 7.2–8.6`, `max_jolt = 44.6–80.0`).
- Thresholds (`comfort_brake_threshold = 6.0`, `comfort_bump_threshold = 6.8`, `comfort_lean_deg = 28.0`) and rates (`BRAKE 0.045`, `BUMP 0.022`, `LEAN 0.035`) let calm rides finish `"smooth"` with near-full pay while hard rides end `"rough"` without instant failure.

## Physical cargo proposal (for lead approval; `bike/` not edited)
`MissionDef.load_kg` is ready but not yet applied to `Bike`. Proposed minimal hook in `bike/`:
1. Add optional `@export var cargo_mass: float = 0.0` and `@export var cargo_offset: Vector3 = Vector3(0.0, 0.25, 0.55)` (bike-local: rear rack/pillion) to `BikeSpec` (or keep a `set_cargo(mass_kg, local_pos)` method on `Bike` so stock `.tres` specs stay immutable).
2. Update mass & CoM in `Bike`:
   - `effective_mass = spec.bike_mass + spec.rider_mass + cargo_mass`
   - Shift `center_of_mass` by mass-weighted average of `(spec_com * (bike_mass + rider_mass) + cargo_offset * cargo_mass) / effective_mass`, which naturally increases rear static sag, adds wheelie tendency, and lengthens braking distance.
   - Scale `inertia` proportionally by `effective_mass / REFERENCE_MASS` (with a small extra yaw/roll term `cargo_mass * offset_sq` for top-heavy crates vs low passenger).
3. Rear suspension sag: `_static_sag(false)` already derives from static wheel load and `spec.spring_rate`; with increased rear weight fraction it naturally squats the rear wheel, and callers can optionally add preload or bump `spring_rate` slightly when carrying a passenger (`boda_ride`).
4. On mission end/cancel, call `bike.set_cargo(0.0, Vector3.ZERO)` to restore baseline handling cleanly.
