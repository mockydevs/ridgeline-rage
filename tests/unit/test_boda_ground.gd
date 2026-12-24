extends TestCase
## Boda bodas stand and ride with both tyres on the ground: none sunk into it, none in the air.

const SUNK: float = 0.015 ## m a tyre may press into the ground
const AIR: float = 0.02 ## m it may stand clear of it


## Lowest point of the front and the rear tyre in the bike's own frame.
static func _soles(variant: int, state: BodaMeshes.State) -> Array[Vector3]:
	var look: Dictionary = BodaMeshes.look(variant, state)
	var found: Array[Vector3] = []
	for n: int in 2:
		var hub: Vector3 = look["wheels"][n]
		var box: AABB = (look[["Wheel_F", "Wheel_R"][n]] as Mesh).get_aabb()
		found.append(Vector3(hub.x, hub.y + box.position.y, hub.z))
	return found


func _traffic() -> Array:
	var ride_map := RideMap.new(MapCatalog.MAI_MAHIU)
	tree.root.add_child(ride_map.node)
	var traffic: Traffic = Traffic.for_map(ride_map, 1.0, 1)
	return [ride_map, traffic]


func test_every_look_has_its_tyres_at_the_ground() -> void:
	for variant: int in BodaMeshes.VARIANTS:
		for state: BodaMeshes.State in [BodaMeshes.State.RIDING, BodaMeshes.State.WAITING, BodaMeshes.State.EMPTY]:
			for sole: Vector3 in _soles(variant, state):
				check_between(sole.y, -0.006, 0.006, "variant %d state %d: tyre bottom" % [variant, state])


func test_parked_at_every_stage_with_both_tyres_on_the_ground() -> void:
	var made: Array = _traffic()
	var ride_map: RideMap = made[0]
	var traffic: Traffic = made[1]
	tree.root.add_child(traffic)
	if traffic.parked.is_empty():
		BodaStages.fill(traffic)
	check(traffic.parked.size() > 5, "%d bodas parked" % traffic.parked.size())
	var deepest: float = 0.0
	var highest: float = 0.0
	for v: TrafficVehicle in traffic.parked:
		var state: BodaMeshes.State = BodaMeshes.State.WAITING if v.stage == 1 else BodaMeshes.State.EMPTY
		var gaps: Array[float] = []
		for sole: Vector3 in _soles(v.colour, state):
			var at: Vector3 = v.position + v.basis * sole
			# On the paving, which lies this far above the ground.
			gaps.append(at.y - ride_map.height_at(at) - BodaStages.PAVE_LIFT)
		print("     boda %d: front %+.0f mm, rear %+.0f mm, ground slope %.1f deg" % [v.id, gaps[0] * 1000.0, gaps[1] * 1000.0,
				rad_to_deg(ride_map.normal_at(v.position).angle_to(Vector3.UP))])
		for gap: float in gaps:
			deepest = minf(deepest, gap)
			highest = maxf(highest, gap)
	check(deepest >= -SUNK, "a tyre is %.0f mm in the ground" % (-deepest * 1000.0))
	check(highest <= AIR, "a tyre hangs %.0f mm in the air" % (highest * 1000.0))
	traffic.free()
	ride_map.node.free()


func test_riding_with_both_tyres_on_the_road() -> void:
	var made: Array = _traffic()
	var ride_map: RideMap = made[0]
	var traffic: Traffic = made[1]
	tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	var worst: float = 0.0
	var looks: int = 0
	# Placed all over the roads, and looked at before the traffic takes away what nobody can see.
	for lane: RoadNet.Lane in traffic.net.lanes:
		if lane.length < 12.0:
			continue
		for part: float in [0.2, 0.5, 0.8]:
			var v: TrafficVehicle = traffic.spawn(&"boda", lane.id, lane.length * part, 8.0)
			if v == null:
				continue
			# As it stands when a bike is near enough to see and touch it.
			var near := AnimatableBody3D.new()
			v.body = near
			traffic._pose(v)
			v.body = null
			near.free()
			for sole: Vector3 in _soles(v.colour, BodaMeshes.State.RIDING):
				var at: Vector3 = v.position + v.basis * sole
				worst = maxf(worst, absf(at.y - ride_map.height_at(at)))
				looks += 1
			traffic.remove(v)
	print("     riding: %d looks, worst %.0f mm off the road" % [looks, worst * 1000.0])
	check(looks > 100, "only %d looks" % looks)
	check(worst <= 0.05, "a riding boda's tyre is %.0f mm off the road" % (worst * 1000.0))
	traffic.free()
	ride_map.node.free()
