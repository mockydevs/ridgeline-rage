extends RaceFixture
## A rival and a lorry on a crossing: waits for one going across, never rides into one standing.

const SIZE: Vector3 = Vector3(2.5, 3.2, 8.0)
const FROM: float = 330.0 ## m down the trail the rider sets off from
const AT: float = 385.0 ## where the lorry is


## A lorry lying across the trail at AT, `aside` metres right of its middle, moving right at `speed`.
func _lorry(aside: float, speed: float) -> TrafficVehicle:
	var line: RacingLine = _race().line
	var way: Vector3 = line.direction_at(AT)
	var right := Vector3(-way.z, 0.0, way.x)
	var lorry := TrafficVehicle.new()
	lorry.size = SIZE
	lorry.basis = Basis(right.cross(Vector3.UP), Vector3.UP, -right)
	lorry.position = line.point_at(AT) + right * aside
	lorry.velocity = right * speed
	return lorry


## m from the rival's bike to the lorry's footprint, negative inside it.
func _clearance(one: Rival, lorry: TrafficVehicle) -> float:
	var local: Vector3 = lorry.basis.inverse() * (one.bike.global_position - lorry.position)
	var out := Vector2(absf(local.x) - SIZE.x * 0.5, absf(local.z) - SIZE.z * 0.5)
	return out.max(Vector2.ZERO).length() + minf(maxf(out.x, out.y), 0.0)


## Rides one rival at the lorry. Returns [closest it came, furthest it got].
func _ride_at(lorry: TrafficVehicle, seconds: float) -> Array[float]:
	await _go(FROM)
	var race: RivalRace = _race()
	_hold_all()
	_put_player(FROM - 40.0)
	var one: Rival = race.rivals[0]
	var roads := Traffic.new()
	roads.vehicles.append(lorry)
	var real: Traffic = race.traffic
	race.traffic = roads
	one.place(one.route.route_at(FROM))
	one.held = false
	one.bike.freeze = false
	var closest: float = INF
	for n: int in int(seconds * 120.0):
		lorry.position += lorry.velocity / 120.0
		await tree.physics_frame
		closest = minf(closest, _clearance(one, lorry))
	var got: float = one.main_progress()
	check(one.placed_back == 0 and one.crashes == 0, "fell %d, put back %d" % [one.crashes, one.placed_back])
	race.traffic = real
	roads.free()
	return [closest, got]


func test_waits_for_a_lorry_crossing_and_then_goes_on() -> void:
	await _ride()
	# Starts 14 m to the left and is across the middle of the trail about as the rider gets there.
	var result: Array[float] = await _ride_at(_lorry(-14.0, 3.0), 14.0)
	check(result[0] > 0.3, "came within %.2f m of it" % result[0])
	check(result[1] > AT + 10.0, "rode on once it had gone: %.0f m" % result[1])


func test_stops_short_of_a_lorry_standing_across_the_trail() -> void:
	await _ride()
	var result: Array[float] = await _ride_at(_lorry(0.0, 0.0), 12.0)
	check(result[0] > 0.3, "rode into it: %.2f m" % result[0])
	check(result[1] > AT - 20.0, "got up to it: %.0f m" % result[1])
	await _leave()
