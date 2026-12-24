extends RaceFixture
## A rival and a lorry on a crossing: waits for one going across, never rides into one standing,
## trailer included.

const SIZE: Vector3 = Vector3(2.5, 3.2, 8.0)
const FROM: float = 330.0 ## m down the trail the rider sets off from
const AT: float = 385.0 ## where the lorry is
const NOSE: float = 0.8 ## m a bike's middle keeps off something for its front wheel to be clear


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


## A tractor well off the trail whose trailer lies across it.
func _trailer_across() -> TrafficVehicle:
	var lorry: TrafficVehicle = _lorry(16.0, 0.0)
	lorry.trailer = VehicleKinds.of(&"trailer_box")
	lorry.trailer_basis = lorry.basis
	var middle: Vector3 = lorry.position + lorry.basis.z * 16.0
	lorry.trailer_position = middle - lorry.basis.z * Traffic.trailer_middle(lorry.trailer)
	return lorry


static func _clear_of(at: Vector3, centre: Vector3, basis: Basis, width: float, length: float) -> float:
	var local: Vector3 = basis.inverse() * (at - centre)
	var out := Vector2(absf(local.x) - width * 0.5, absf(local.z) - length * 0.5)
	return out.max(Vector2.ZERO).length() + minf(maxf(out.x, out.y), 0.0)


## m from the rival's bike to the lorry's footprint, negative inside it.
func _clearance(one: Rival, lorry: TrafficVehicle) -> float:
	var at: Vector3 = one.bike.global_position
	var near: float = _clear_of(at, lorry.position, lorry.basis, SIZE.x, SIZE.z)
	if lorry.trailer != null:
		var middle: Vector3 = lorry.trailer_position + lorry.trailer_basis.z * Traffic.trailer_middle(lorry.trailer)
		near = minf(near, _clear_of(at, middle, lorry.trailer_basis, lorry.trailer.width, lorry.trailer.length))
	return near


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
	print("  closest %.2f m, got to %.0f m" % [closest, got])
	check(one.placed_back == 0 and one.crashes == 0, "fell %d, put back %d" % [one.crashes, one.placed_back])
	race.traffic = real
	roads.free()
	return [closest, got]


func test_waits_for_a_lorry_crossing_and_then_goes_on() -> void:
	await _ride()
	# Starts 14 m to the left and is across the middle of the trail about as the rider gets there.
	var result: Array[float] = await _ride_at(_lorry(-14.0, 3.0), 14.0)
	check(result[0] > NOSE, "came within %.2f m of it" % result[0])
	check(result[1] > AT + 10.0, "rode on once it had gone: %.0f m" % result[1])


func test_stops_short_of_a_lorry_standing_across_the_trail() -> void:
	await _ride()
	var result: Array[float] = await _ride_at(_lorry(0.0, 0.0), 12.0)
	check(result[0] > NOSE, "rode into it: %.2f m" % result[0])
	check(result[1] > AT - 20.0, "got up to it: %.0f m" % result[1])


func test_stops_short_of_a_trailer_standing_across_the_trail() -> void:
	await _ride()
	var result: Array[float] = await _ride_at(_trailer_across(), 12.0)
	check(result[0] > NOSE, "rode into the trailer: %.2f m" % result[0])
	check(result[1] > AT - 20.0, "got up to it: %.0f m" % result[1])
	await _leave()
