class_name EmergencyCar
extends Node3D
## A pickup of the police, an ambulance or a fire engine that comes to a place with its lights and siren
## on. It drives in the traffic,
## by the same roads and rules, only faster. Once there it stops at the side of the road and says where
## its doors are; whoever gets out there is not its business. leave() sends it off, quietly.

signal arrived(doors: Array[Vector3]) ## in the world, on the ground
signal failed ## there is no way, or it is stuck too far off

const FROM: Vector2 = Vector2(110.0, 320.0) ## m from the place it is called to
const OPEN: float = 180.0 ## m from which it may come into being in plain sight, as all traffic does
const LONGEST: float = 600.0 ## m of road
const REACH: PackedFloat32Array = [26.0, 60.0, 130.0] ## m from the place to a road; further only if there is none
const CHASES: float = 2.0 ## times as fast as they come to a place, behind somebody who flees
const LATE: float = 60.0 ## s after which they get out wherever they are
const FAR: float = 140.0 ## m from the place at which that is still any use
const TRIES: int = 40
const LOOKS_AT: int = 10 ## ways compared for a chase
const STRAYS: float = 5.0 ## m from the vehicle at which its view cannot be believed
const BLINK: float = 0.42 ## s for both sides to have flashed
const RED := Color(1.0, 0.08, 0.05)
const BLUE := Color(0.12, 0.25, 1.0)
## Who comes in what: the model, how much faster than the traffic, the lamps on the left and the right, how
## far behind the middle they stand, what is written on the sides and where (z, y), and the paint: the body
## and a band round it. The model's own colours are kept where there is none.
const SERVICES: Dictionary = {
	&"police": {"model": &"pickup_new", "faster": 1.48, "lamps": [BLUE, RED], "bar": -0.42, "text": "POLICE", "at": Vector2(0.12, 1.02), "letters": 0.0030, "ink": Color(0.02, 0.07, 0.30)},
	&"ambulance": {"model": &"matatu_new", "faster": 1.3, "lamps": [RED, BLUE], "bar": -0.75, "text": "AMBULANCE", "at": Vector2(0.35, 1.02), "letters": 0.0033, "ink": Color.WHITE,
			"paint": Color(0.90, 0.91, 0.91), "band": Color(0.05, 0.36, 0.17)},
	&"private_ambulance": {"model": &"matatu_new", "faster": 1.3, "lamps": [RED, BLUE], "bar": -0.75, "text": "AMBULANCE", "at": Vector2(0.35, 1.02), "letters": 0.0033, "ink": Color.WHITE,
			"paint": Color(0.90, 0.91, 0.91), "band": Color(0.62, 0.06, 0.05)},
	&"fire": {"model": &"box_truck", "faster": 1.25, "lamps": [BLUE, BLUE], "bar": -2.35, "roof": 2.62, "text": "FIRE & RESCUE", "at": Vector2(0.9, 2.72), "letters": 0.0036, "ink": Color(0.97, 0.90, 0.35),
			"paint": Color(0.58, 0.04, 0.03), "band": Color(0.90, 0.88, 0.80)},
}
## The paint by where on the body it is. What is dark there, as tyres, window frames and bumpers, stays, and
## so do the number plates; stripes and words of the model's first owner go.
const LIVERY: String = "
shader_type spatial;
uniform sampler2D own : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color;
uniform vec3 band : source_color;
uniform vec2 high = vec2(0.86, 1.17);
instance uniform float opened = 0.0; // the doors at the back, and one sees the cabin
uniform bool boxed = false; // a box behind the cab, with shutters over the hoses
varying vec3 at;
void vertex() {
	at = VERTEX;
}
void fragment() {
	if (opened > 0.5) {
		bool hole = at.z > 2.2 && abs(at.x) < 0.68 && at.y > 0.80 && at.y < 2.16;
		if (hole || abs(at.x) < 0.80 && at.y > 0.60 && at.y < 2.24 && at.z > -0.74 && at.z < 2.60) {
			discard;
		}
	}
	vec3 was = texture(own, UV).rgb;
	float most = max(was.r, max(was.g, was.b));
	bool box = boxed && at.z > -1.75 && at.y > 1.12;
	bool plate = abs(at.x) < 0.34 && abs(at.z) > 2.3 && at.y < 0.80;
	bool body = at.y > 0.44 && (box || most > 0.16 || !boxed && at.y > 2.0) && (!plate || was.r > 0.4 && was.g < 0.25);
	vec3 colour = was;
	ROUGHNESS = texture(orm, UV).g;
	METALLIC = texture(orm, UV).b;
	if (body) {
		float soft = max(fwidth(at.y), 0.004);
		float on = smoothstep(high.x - soft, high.x + soft, at.y) * (1.0 - smoothstep(high.y - soft, high.y + soft, at.y));
		colour = mix(paint, band, on);
		ROUGHNESS = 0.32;
		METALLIC = 0.0;
		if (box && at.y > 1.42 && at.y < 2.36 && at.z > -1.35 && at.z < 3.15 && abs(at.x) > 1.0) {
			// Three shutters, with a post between them.
			float along = fract((at.z + 1.35) / 1.5);
			if (along > 0.05 && along < 0.95) {
				colour = vec3(0.50, 0.52, 0.54) * (0.80 + 0.20 * smoothstep(0.1, 0.5, abs(fract(at.y * 13.0) - 0.5) * 2.0));
				ROUGHNESS = 0.42;
				METALLIC = 0.5;
			}
		}
	}
	ALBEDO = colour;
}"
## The windows behind the driver are frosted.
const FROST: String = "
shader_type spatial;
render_mode blend_mix;
instance uniform float opened = 0.0;
varying float along;
varying vec3 at;
void vertex() {
	along = VERTEX.z;
	at = VERTEX;
}
void fragment() {
	if (opened > 0.5 && at.z > 2.2 && abs(at.x) < 0.68 && at.y > 0.80 && at.y < 2.16) {
		discard;
	}
	bool behind = along > -0.95;
	ALBEDO = behind ? vec3(0.42, 0.47, 0.49) : vec3(0.02);
	ALPHA = behind ? 1.0 : 0.28;
	ROUGHNESS = behind ? 0.45 : 0.05;
}"
const RATE: int = 22050
const ROOM: float = 5.5 ## m behind an ambulance
const CLEAR: float = 0.45 ## m between the side of the car and the middle of who walks by
const REAR: float = 2.675 ## m, the back of the van itself
const SWINGS: float = 1.95 ## rad that they open
const SILL: float = 0.80 ## m, the lower edge of those doors
const OPENS := Vector2(0.68, 1.36) ## m, half the width and the height of the doors at the back
const OWNER: StringName = &"emergency_car" ## on a view: whose paint it has

static var _siren: AudioStreamWAV
static var _liveries: Dictionary = {}

var service: StringName = &"police"
var vehicle: TrafficVehicle
var there: bool = false
var _traffic: Traffic
var _to: Vector3
var _time: float = 0.0
var _driven: float = 0.0
var _lamps: Array[StandardMaterial3D] = []
var _shine: OmniLight3D
var _sound: AudioStreamPlayer3D
var _on: bool = true
var _doors: Array[Node3D] = []
var _opened: Array[float] = [0.0, 0.0]
var _row: Dictionary
var _kind: VehicleKinds.Kind
var _painted: VehicleView # whose body has our paint now
var _covered: Array = [] # [mesh, surface, what was there]


## One on its way there, or null if no road leads there from out of sight.
static func send(traffic: Traffic, to: Vector3, for_: StringName = &"police", seed_value: int = 0, most: float = FROM.y) -> EmergencyCar:
	var car := EmergencyCar.new()
	car.service = for_
	car._row = SERVICES[for_]
	car._kind = VehicleKinds.hurried(car._row["model"], car._row["faster"])
	car._traffic = traffic
	car._to = to
	if not car._set_out(seed_value, most):
		car.free()
		return null
	traffic.add_child(car)
	return car


func _set_out(seed_value: int, most: float) -> bool:
	var net: RoadNet = _traffic.net
	_to.y = _traffic._height.call(_to)
	var goals: Array[Dictionary] = []
	for reach: float in REACH:
		if goals.is_empty():
			goals = net.near(_to, reach).filter(func(one: Dictionary) -> bool:
				var lane: RoadNet.Lane = net.lanes[one["lane"]]
				return lane.node < 0 and not lane.closed and lane.length > 14.0)
	if goals.is_empty():
		return false
	goals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["distance"] < b["distance"])
	var starts: Array = _traffic._places.filter(func(place: Dictionary) -> bool:
		var far: float = (place["at"] as Vector3).distance_to(_to)
		return far > FROM.x and far < most)
	var random := RandomNumberGenerator.new()
	random.seed = seed_value + 77
	var finder := RouteFinder.new(net)
	var hurries: bool = most < FROM.y
	var best: Array = [] # start, lanes, goal lane, where to stop, m of way
	var looked: int = 0
	for attempt: int in TRIES:
		if starts.is_empty() or looked >= LOOKS_AT:
			break
		var start: Dictionary = starts.pop_at(random.randi() % starts.size())
		if (start["at"] as Vector3).distance_to(_to) < OPEN and _traffic._in_view(start["at"], _kind.height):
			continue
		for goal: Dictionary in goals.slice(0, 3):
			var lane: RoadNet.Lane = net.lanes[goal["lane"]]
			var stop: float = clampf(goal["s"], 8.0, lane.length - 6.0)
			var route: Route = finder.find_route_lanes(start["lane"], start["s"], goal["lane"], stop)
			if not route.valid or route.length > LONGEST:
				continue
			var lanes := PackedInt32Array()
			var turns: bool = false
			for piece: Route.Segment in route.segments:
				turns = turns or piece.is_mid_u_turn
				if lanes.is_empty() or lanes[-1] != piece.lane_id:
					lanes.append(piece.lane_id)
			if turns or lanes.is_empty() or lanes[0] != start["lane"] or lanes[-1] != goal["lane"]:
				continue
			if hurries:
				# Behind somebody who flees the one with the shortest way comes, not just any.
				looked += 1
				if best.is_empty() or route.length < best[4]:
					best = [start, lanes, goal["lane"], stop, route.length]
				break
			var v: TrafficVehicle = _traffic.spawn(_kind.id, start["lane"], start["s"], 9.0)
			if v == null:
				break
			_take(v, lanes, goal["lane"], stop)
			return true
	if best.is_empty():
		return false
	var one: TrafficVehicle = _traffic.spawn(_kind.id, best[0]["lane"], best[0]["s"], 13.0)
	if one == null:
		return false
	_take(one, best[1], best[2], best[3])
	return true


func _take(v: TrafficVehicle, lanes: PackedInt32Array, goal: int, stop: float) -> void:
	vehicle = v
	v.kind = _kind
	v.colour = 0
	v.eagerness = 1.15
	v.headway = 0.9
	_traffic.set_siren(v, true)
	for lane_id: int in v.route.slice(1):
		_traffic._occupants[lane_id].erase(v)
	v.route = lanes.slice(0, 1)
	v.errand = lanes.slice(1)
	v.goal = goal
	v.goal_s = stop
	if _has_doors():
		v.back += ROOM # whoever comes behind leaves the doors at the back free
	_traffic._extend(v)
	if v.view != null:
		(v.view as VehicleView).reuse(v)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	_dress()
	_follow()


## The bar on the roof, and what is written on it.
func _dress() -> void:
	var kind: VehicleKinds.Kind = _kind
	var roof := Vector3(0.0, float(_row.get("roof", kind.height)) - 0.02, _row["bar"])
	var colours: Array = _row["lamps"]
	_box(Vector3(1.24, 0.05, 0.26), roof + Vector3(0.0, 0.025, 0.0), Color(0.03, 0.03, 0.035))
	for side: int in 2:
		var lamp := _box(Vector3(0.54, 0.10, 0.22), roof + Vector3(-0.33 if side == 0 else 0.33, 0.10, 0.0), (colours[side] as Color) * 0.35)
		lamp.emission_enabled = true
		lamp.emission = colours[side]
		lamp.emission_energy_multiplier = 0.0
		lamp.roughness = 0.15
		_lamps.append(lamp)
	for side: float in [-1.0, 1.0]:
		var on_side: Vector2 = _row["at"]
		_write(_row["text"], Vector3(side * (kind.width * 0.5 + 0.004), on_side.y, on_side.x), side * PI * 0.5, 0.0, _row["letters"])
	if service == &"fire":
		_ladder(Vector3(0.35, kind.height, -1.3), 4.4)
	_shine = OmniLight3D.new()
	_shine.omni_range = 16.0
	_shine.light_energy = 0.0
	_shine.position = roof + Vector3(0.0, 0.6, 0.0)
	_shine.distance_fade_enabled = true
	_shine.distance_fade_begin = 90.0
	add_child(_shine)
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = _wail()
	_sound.unit_size = 13.0
	_sound.max_distance = 320.0
	_sound.bus = &"Impacts" if AudioServer.get_bus_index(&"Impacts") >= 0 else &"Master"
	_sound.position = roof
	add_child(_sound)
	_sound.play()


func _box(size: Vector3, at: Vector3, colour: Color) -> StandardMaterial3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = 0.5
	mesh.material = look
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.visibility_range_end = 260.0
	add_child(part)
	return look


func _write(text: String, at: Vector3, turn: float, tilt: float, size: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.outline_size = 0
	label.pixel_size = size
	label.modulate = _row["ink"]
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.position = at
	label.rotation = Vector3(tilt, turn, 0.0)
	label.visibility_range_end = 90.0
	add_child(label)


## Up and down in two seconds.
static func _wail() -> AudioStreamWAV:
	if _siren != null:
		return _siren
	var count: int = RATE * 2
	var data := PackedByteArray()
	data.resize(count * 2)
	# A whole number of turns in the two seconds, so that it loops.
	var turns: float = 0.0
	for n: int in count:
		turns += lerpf(620.0, 1240.0, 0.5 - 0.5 * cos(TAU * n / count)) / RATE
	var stretch: float = roundf(turns) / turns
	var at: float = 0.0
	for n: int in count:
		at += lerpf(620.0, 1240.0, 0.5 - 0.5 * cos(TAU * n / count)) / RATE * stretch
		var wave: float = 0.0
		for k: int in [1, 3, 5]:
			wave += sin(TAU * at * k) / k
		data.encode_s16(n * 2, int(wave * 11000.0))
	_siren = AudioStreamWAV.new()
	_siren.format = AudioStreamWAV.FORMAT_16_BITS
	_siren.mix_rate = RATE
	_siren.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_siren.loop_end = count
	_siren.data = data
	return _siren


func _physics_process(delta: float) -> void:
	if not _traffic.vehicles.has(vehicle):
		if not there:
			failed.emit()
		queue_free()
		return
	if there or not _on:
		return
	_driven += delta
	if vehicle.goal >= 0 and vehicle.route[0] == vehicle.goal and vehicle.speed < 0.4 and absf(vehicle.goal_s - vehicle.s) < 3.5:
		_stop()
	elif _driven > LATE:
		if vehicle.position.distance_to(_to) < FAR:
			vehicle.goal = vehicle.route[0]
			vehicle.goal_s = vehicle.s
			_stop()
		else:
			failed.emit()
			leave()


func _stop() -> void:
	there = true
	_traffic.set_siren(vehicle, false)
	_sound.stop()
	arrived.emit(doors())


## Where one steps out: beside the front doors and behind them, on the side away from the road first.
func doors() -> Array[Vector3]:
	var found: Array[Vector3] = []
	var off: float = _kind.width * 0.5 + 0.6
	var front: float = -0.1 if service == &"police" else -0.9
	for at: Vector3 in [Vector3(-off, 0.0, front), Vector3(-off, 0.0, front + 1.0), Vector3(off, 0.0, front), Vector3(off, 0.0, front + 1.0)]:
		var place: Vector3 = vehicle.position + vehicle.basis * at
		place.y = _traffic._height.call(place)
		found.append(place)
	return found


## Its middle to its back in m.
func back() -> float:
	return _kind.length * 0.5


func _has_doors() -> bool:
	return _row["model"] == &"matatu_new"


## Whether that is in the car, or less than `clear` m from it.
func is_inside(at: Vector3, clear: float = 0.0) -> bool:
	var here: Vector3 = (at - vehicle.position) * vehicle.basis
	return absf(here.x) < _kind.width * 0.5 + clear and absf(here.z) < _kind.length * 0.5 + clear


## Where to go first on the way from here to there: there, or a corner of the car to go round.
func past(from: Vector3, to: Vector3, clear: float = CLEAR) -> Vector3:
	var a: Vector3 = (from - vehicle.position) * vehicle.basis
	var b: Vector3 = (to - vehicle.position) * vehicle.basis
	var half := Vector2(_kind.width, _kind.length) * 0.5 + Vector2.ONE * clear
	var here := Vector2(a.x, a.z)
	var there := Vector2(b.x, b.z)
	var body := Rect2(-half, half * 2.0)
	if body.has_point(here):
		# Too near already: straight away from it.
		var out: Vector2 = half - here.abs()
		var way := Vector2(signf(here.x) if here.x != 0.0 else 1.0, 0.0) if out.x < out.y else Vector2(0.0, signf(here.y) if here.y != 0.0 else 1.0)
		if not body.has_point(there) and not _crosses(body.grow(-0.3), here, there):
			return to
		return _back_in_world(here + way * (minf(out.x, out.y) + 0.25), from.y)
	if not _crosses(body, here, there):
		return to
	var corners: Array[Vector2] = []
	for side: Vector2 in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]:
		corners.append(side * (half + Vector2.ONE * 0.12))
	var best := Vector2.INF
	var least: float = INF
	for n: int in 4:
		if _crosses(body, here, corners[n]):
			continue
		for other: int in [n, (n + 1) % 4, (n + 3) % 4]:
			# Who ends beside the car gets as near as may be.
			var far: float = here.distance_to(corners[n]) + corners[n].distance_to(corners[other]) + corners[other].distance_to(there)
			if _crosses(body.grow(-0.2), corners[other], there):
				far += 20.0
			if far < least:
				least = far
				best = corners[n]
	return _back_in_world(best, from.y) if best != Vector2.INF else to


func _back_in_world(at: Vector2, height: float) -> Vector3:
	var place: Vector3 = vehicle.position + vehicle.basis * Vector3(at.x, 0.0, at.y)
	place.y = height
	return place


static func _crosses(body: Rect2, a: Vector2, b: Vector2) -> bool:
	if body.has_point(a) or body.has_point(b):
		return true
	var corners: Array[Vector2] = [body.position, Vector2(body.end.x, body.position.y), body.end, Vector2(body.position.x, body.end.y)]
	for n: int in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[n], corners[(n + 1) % 4]) != null:
			return true
	return false


## The edge of a door at the back that a hand takes hold of, in the world. side: -1 left, 1 right.
func door_edge(side: float) -> Vector3:
	var turn: float = side * smoothstep(0.0, 1.0, _opened[int(side > 0.0)]) * SWINGS
	return global_transform * (Vector3(side * OPENS.x, 1.36, REAR + 0.03) + Basis(Vector3.UP, turn) * Vector3(-side * (OPENS.x - 0.05), 0.0, 0.035))


## The two doors at the back, left and right: 0 shut to 1 wide open.
func open_back(left: float, right: float) -> void:
	_opened = [clampf(left, 0.0, 1.0), clampf(right, 0.0, 1.0)]
	if not _has_doors():
		return
	if _doors.is_empty():
		var cabin := AmbulanceCabin.new()
		add_child(cabin)
		_doors.append(cabin)
		_part(cabin, Vector3(OPENS.x * 2.0 + 0.04, 0.05, 0.09), Vector3(0.0, SILL - 0.025, REAR), Color(0.35, 0.36, 0.37))
		for side: float in [-1.0, 1.0]:
			var hinge := Node3D.new()
			hinge.position = Vector3(side * OPENS.x, SILL, REAR + 0.03)
			hinge.set_meta(&"side", side)
			add_child(hinge)
			_doors.append(hinge)
			hinge.add_child(AmbulanceCabin.door(side, OPENS.x, OPENS.y, _row["band"]))
	_open_body()
	for door: Node3D in _doors:
		door.visible = _opened[0] + _opened[1] > 0.0
		if door.has_meta(&"side"):
			door.rotation.y = float(door.get_meta(&"side")) * smoothstep(0.0, 1.0, _opened[int(float(door.get_meta(&"side")) > 0.0)]) * SWINGS


## Lets one look in where the doors are, instead of at the back of the model.
func _open_body() -> void:
	for one: Array in _covered:
		(one[0] as MeshInstance3D).set_instance_shader_parameter(&"opened", float(_opened[0] + _opened[1] > 0.0))


func _part(on: Node3D, size: Vector3, at: Vector3, colour: Color) -> StandardMaterial3D:
	var look: StandardMaterial3D = _box(size, at, colour)
	var part: Node = get_child(get_child_count() - 1)
	remove_child(part)
	on.add_child(part)
	look.emission = colour
	return look


## Off again, like anybody else.
## Goes on to where that is by now, by the best way from the end of what it has already chosen.
func follow(to: Vector3) -> bool:
	to.y = _traffic._height.call(to)
	var net: RoadNet = _traffic.net
	if not _on or not _traffic.vehicles.has(vehicle) or vehicle.route.is_empty():
		return false
	# What it is already committed to: this lane, and through the junction if it stands before one.
	var kept: int = 1
	while kept < vehicle.route.size() and (net.lanes[vehicle.route[kept - 1]].node >= 0 or net.lanes[vehicle.route[kept - 1]].length - (vehicle.s if kept == 1 else 0.0) < 32.0):
		kept += 1
	var last: int = vehicle.route[kept - 1]
	var from: float = vehicle.s + 6.0 if kept == 1 else 1.0
	var goals: Array[Dictionary] = net.near(to, REACH[1]).filter(func(one: Dictionary) -> bool:
		var lane: RoadNet.Lane = net.lanes[one["lane"]]
		return lane.node < 0 and not lane.closed and lane.length > 14.0)
	goals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["distance"] < b["distance"])
	var finder := RouteFinder.new(net)
	for goal: Dictionary in goals.slice(0, 3):
		var stop: float = clampf(goal["s"], 8.0, net.lanes[goal["lane"]].length - 6.0)
		if goal["lane"] == last and stop < from:
			continue # behind it already: another lane, or round the block
		var way: Route = finder.find_route_lanes(last, from, goal["lane"], stop)
		if not way.valid or way.length > LONGEST * 1.5:
			continue
		var lanes := PackedInt32Array()
		var turns: bool = false
		for piece: Route.Segment in way.segments:
			turns = turns or piece.is_mid_u_turn
			if lanes.is_empty() or lanes[-1] != piece.lane_id:
				lanes.append(piece.lane_id)
		if turns or lanes.is_empty() or lanes[0] != last or lanes[-1] != goal["lane"]:
			continue
		for lane_id: int in vehicle.route.slice(kept):
			_traffic._occupants[lane_id].erase(vehicle)
			_traffic._release(vehicle, lane_id)
		_traffic._leave_queues(vehicle)
		vehicle.route = vehicle.route.slice(0, kept)
		vehicle.errand = lanes.slice(1)
		vehicle.goal = goal["lane"]
		vehicle.goal_s = stop
		_to = to
		_driven = 0.0
		vehicle.eagerness = CHASES
		vehicle.headway = 0.6
		_traffic.set_siren(vehicle, true)
		if there:
			there = false
			vehicle.halt = 0.0
			_sound.play()
		_traffic._extend(vehicle)
		return true
	return false


func leave() -> void:
	_on = false
	_traffic.set_siren(vehicle, false)
	if _has_doors():
		vehicle.back = _kind.length * 0.5
		open_back(0.0, 0.0)
	vehicle.goal = -1
	vehicle.errand = PackedInt32Array()
	vehicle.eagerness = 0.8
	vehicle.lateral_target = vehicle.home
	vehicle.halt = 0.0
	if _sound != null:
		_sound.stop()


func _process(delta: float) -> void:
	_time += delta
	_follow()
	# Two short flashes on one side, then on the other.
	var turn: float = fposmod(_time / BLINK, 1.0)
	for side: int in 2:
		var own: float = turn * 2.0 - side
		var lit: bool = _on and own > 0.0 and own < 1.0 and fposmod(own * 2.0, 1.0) < 0.62
		_lamps[side].emission_energy_multiplier = 7.0 if lit else 0.0
		if lit:
			_shine.light_color = _row["lamps"][side]
	_shine.light_energy = (2.4 if TimeOfDay.is_dark() else 0.8) if _on else 0.0


func _follow() -> void:
	if vehicle == null:
		return
	var view: VehicleView = vehicle.view as VehicleView
	if view != _painted:
		_paint(view)
	# Without a camera nobody moves the view along: then it is still where it was made.
	var drawn: bool = view != null and view.is_inside_tree() and view._sprung.global_position.distance_to(vehicle.position) < STRAYS
	global_transform = view._sprung.global_transform if drawn else Transform3D(vehicle.basis, vehicle.position)


## Our paint on the body that is ours now, and its own again on the one that was: views go from hand to hand.
func _paint(view: VehicleView) -> void:
	if is_instance_valid(_painted) and _painted.has_meta(OWNER) and _painted.get_meta(OWNER) == self:
		_cover(_painted, false)
		_painted.remove_meta(OWNER)
	_covered.clear()
	_painted = view
	if view == null:
		return
	# Another one may have had this body a moment ago and not know yet that it is gone.
	var last: Variant = view.get_meta(OWNER) if view.has_meta(OWNER) else null
	if is_instance_valid(last):
		(last as EmergencyCar)._paint(null)
	view.set_meta(OWNER, self)
	_cover(view, true)


func _cover(view: VehicleView, ours: bool) -> void:
	if not ours:
		for one: Array in _covered:
			(one[0] as MeshInstance3D).set_surface_override_material(one[1], one[2])
			(one[0] as MeshInstance3D).set_instance_shader_parameter(&"opened", 0.0)
		return
	if not _row.has("paint") or view._sprung == null:
		return
	for mesh: MeshInstance3D in VehicleView._meshes(view._sprung):
		if mesh.mesh == null or mesh in view._people:
			continue
		for n: int in mesh.mesh.get_surface_count():
			var own := mesh.mesh.surface_get_material(n) as BaseMaterial3D
			var label: String = own.resource_name if own != null else ""
			if label in ["art", "paint", "trim"] or label == "glass" and _row["model"] == &"matatu_new":
				_covered.append([mesh, n, mesh.get_surface_override_material(n)])
				mesh.set_surface_override_material(n, _livery(own))
	if _opened[0] + _opened[1] > 0.0:
		_open_body()


func _livery(own: BaseMaterial3D) -> ShaderMaterial:
	var key: String = "%s %s" % [service, own.resource_name]
	if not _liveries.has(key):
		var look := ShaderMaterial.new()
		look.shader = Shader.new()
		look.shader.code = FROST if own.resource_name == "glass" else LIVERY
		if own.resource_name != "glass":
			if own.resource_name != "paint":
				look.set_shader_parameter(&"own", own.albedo_texture)
			look.set_shader_parameter(&"orm", own.roughness_texture)
			look.set_shader_parameter(&"paint", _row["paint"])
			look.set_shader_parameter(&"band", _row["band"])
			look.set_shader_parameter(&"boxed", service == &"fire")
			if service == &"fire":
				look.set_shader_parameter(&"high", Vector2(1.18, 1.36))
		_liveries[key] = look
	return _liveries[key]


## Two rails and the rungs between them, on the roof.
func _ladder(foot: Vector3, long: float) -> void:
	var metal := Color(0.62, 0.64, 0.66)
	for side: float in [-0.24, 0.24]:
		_box(Vector3(0.05, 0.09, long), foot + Vector3(side, 0.14, long * 0.5), metal)
	for n: int in int(long / 0.34):
		_box(Vector3(0.46, 0.035, 0.035), foot + Vector3(0.0, 0.14, 0.2 + n * 0.34), metal)


func _exit_tree() -> void:
	_paint(null)
