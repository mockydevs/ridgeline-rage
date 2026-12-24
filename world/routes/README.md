# world/routes

Route planning on top of `RoadNet` (`world/traffic/road_net.gd`), with no UI or scene nodes.

## Files

- `place.gd` (`Place`): point-of-interest `Resource` with `id`, `name`, `kind` (`VIEW`, `FOOD`, `FUEL`, `STORY`, `ANIMALS`), `position`, `minutes`, `note`, `discovered`, plus dictionary round-trip helpers.
- `route.gd` (`Route`): computed route result containing `segments`, `points` polyline, cumulative `point_distances`/`point_times`, `turns` (`DEPART`, `STRAIGHT`, `SLIGHT_*`, `*`, `SHARP_*`, `U_TURN`, `ARRIVE`), `stops`/`stop_order`/`stop_minutes`, and `progress()` lookup (distance, remaining time, next turn, wrong-way and off-route detection).
- `route_finder.gd` (`RouteFinder`): lane-level binary-heap A* search over `RoadNet` with:
  - Modes: `Route.Mode.FASTEST`, `Route.Mode.SCENIC`, `Route.Mode.TARMAC_ONLY`.
  - One-way and U-turn rules: `set_oneway_lane()`, `set_oneway_at()`, `set_lane_blocked()`, `allow_dead_end_turnbacks`, `allow_junction_u_turns`, `allow_mid_road_u_turn`, plus configurable penalties.
  - Multi-stop planning (`find_route_with_stops`, `insert_stop_optimal`) using exact Held-Karp DP up to 6 stops (cheapest insertion beyond that).
  - Vehicle tracking and rerouting (`progress_on`, `reroute`, `reroute_if_needed`) and detour evaluation (`evaluate_detour`).
  - Height-independent 2D XZ snapping so callers do not need exact ground Y.

## Usage

```gdscript
var finder := RouteFinder.new(road_net)
var route: Route = finder.find_route(start_pos, start_heading, goal_pos)
var prog: Route.Progress = finder.progress_on(route, vehicle_pos, vehicle_heading)
if prog.off_route or prog.wrong_way:
	route = finder.reroute(vehicle_pos, vehicle_heading, goal_pos)
```

## Gaps in `RoadNet` (left unchanged)

1. `RoadNet.OFFSETS` only builds lanes for `trunk`, `tertiary`, and `unclassified` (skips `residential`, `track`, `secondary`, `living_street`, `service`). In Mai Mahiu's `map.json`, skipping the 99 `residential` roads leaves 6 disconnected components of driven roads inside the 4 x 4 km square.
2. `RoadNet._split_at_ends()` only splits a road where the *end* of another road meets it; two roads that cross mid-way without sharing an endpoint do not form a junction.
3. `RoadNet` always creates both directions for every road; there is no `oneway` flag on `Lane` or in `map.json`. `RouteFinder` handles one-way rules via `blocked_lanes`/`oneway_lanes`.
4. `RoadNet` omits U-turn connectors at nodes with degree > 1 and has no `is_divided` / `no_u_turn` flags. `RouteFinder` models dead-end turnbacks, optional junction U-turns, and per-kind mid-road U-turns itself.
5. `RoadNet.Lane` carries no surface tag, speed limit, road name, or scenic rating. `RouteFinder` derives these from `kind`, `radius`, `grade`, and elevation, with override dictionaries.
6. `RoadNet.near()` drops candidates with `absf(rise) >= 4.0` m. `RouteFinder` builds a lightweight XZ cell index for height-independent snapping.
