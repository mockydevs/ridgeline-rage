# First two missions (`missions/`)

Milestone 3D / plan §7B foundation: missions as data, plain rules runner, separate save file and simple world markers.

## Modules
- `mission_def.gd`: `Resource` schema (start/goal positions and radii, time limit, physical load kg, crate count, base reward, penalties, failure threshold, passenger comfort thresholds).
- `mission_catalog.gd`: Loads `res://missions/data/*.tres`.
- `data/farm_delivery.tres`: Fragile crates of sukuma wiki and tomatoes from the upper escarpment rim (`[1452, 690.4, -1216]`) to the middle shelf (`[339.1, 432.4, -310.5]`) in Mai Mahiu. Hard landings and falls cost money.
- `data/boda_ride.tres`: Passenger ride from the middle shelf (`[339.1, 432.4, -310.5]`) to the valley road (`[-1464, 269, 192]`) in Mai Mahiu. Harsh braking, vertical bumps, steep lean and falls reduce comfort and payout.
- `mission_runner.gd`: Scene-free `RefCounted` runner handling cooldown-gated falls/hard landings, comfort scoring, time limits, payout computation and failure states.
- `mission_save.gd`: Atomic JSON persistence to `user://missions_save.json` (leaves `core/player_profile.gd` untouched).
- `mission_markers.gd`: Simple translucent beacon cylinders and `Label3D` tags (placeholder until models and people land from Claude's agents).
