class_name PatrolCar
extends Node3D
## A pickup of the police that comes to a place with its lights and siren on. It drives in the traffic,
## by the same roads and rules, only faster. Once there it stops at the side of the road and says where
## its doors are; whoever gets out there is not its business. leave() sends it off, quietly.

signal arrived(doors: Array[Vector3]) ## in the world, on the ground
signal failed ## there is no way, or it is stuck too far off

const FROM: Vector2 = Vector2(110.0, 320.0) ## m from the place it is called to
const OPEN: float = 180.0 ## m from which it may come into being in plain sight, as all traffic does
const LONGEST: float = 600.0 ## m of road
const REACH: PackedFloat32Array = [26.0, 60.0, 130.0] ## m from the place to a road; further only if there is none
const LATE: float = 60.0 ## s after which they get out wherever they are
const FAR: float = 140.0 ## m from the place at which that is still any use
const TRIES: int = 40
const BLINK: float = 0.42 ## s for both sides to have flashed
const RED := Color(1.0, 0.08, 0.05)
const BLUE := Color(0.12, 0.25, 1.0)
const RATE: int = 22050

static var _siren: AudioStreamWAV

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


## One on its way there, or null if no road leads there from out of sight.
static func send(traffic: Traffic, to: Vector3, seed_value: int = 0) -> PatrolCar:
	var car := PatrolCar.new()
	car._traffic = traffic
	car._to = to
	if not car._set_out(seed_value):
		car.free()
		return null
	traffic.add_child(car)
	return car


func _set_out(seed_value: int) -> bool:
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
		return far > FROM.x and far < FROM.y)
	var random := RandomNumberGenerator.new()
	random.seed = seed_value + 77
	var finder := RouteFinder.new(net)
	for attempt: int in TRIES:
		if starts.is_empty():
			return false
		var start: Dictionary = starts.pop_at(random.randi() % starts.size())
		if (start["at"] as Vector3).distance_to(_to) < OPEN and _traffic._in_view(start["at"], VehicleKinds.police().height):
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
			var v: TrafficVehicle = _traffic.spawn(&"pickup_new", start["lane"], start["s"], 9.0)
			if v == null:
				break
			_take(v, lanes, goal["lane"], stop)
			return true
	return false


func _take(v: TrafficVehicle, lanes: PackedInt32Array, goal: int, stop: float) -> void:
	vehicle = v
	v.kind = VehicleKinds.police()
	v.colour = 0
	v.eagerness = 1.15
	v.headway = 0.9
	for lane_id: int in v.route.slice(1):
		_traffic._occupants[lane_id].erase(v)
	v.route = lanes.slice(0, 1)
	v.errand = lanes.slice(1)
	v.goal = goal
	v.goal_s = stop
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
	var kind: VehicleKinds.Kind = VehicleKinds.police()
	var roof := Vector3(0.0, kind.height - 0.02, -0.42)
	_box(Vector3(1.24, 0.05, 0.26), roof + Vector3(0.0, 0.025, 0.0), Color(0.03, 0.03, 0.035))
	for side: int in 2:
		var lamp := _box(Vector3(0.54, 0.10, 0.22), roof + Vector3(-0.33 if side == 0 else 0.33, 0.10, 0.0), (BLUE if side == 0 else RED) * 0.35)
		lamp.emission_enabled = true
		lamp.emission = BLUE if side == 0 else RED
		lamp.emission_energy_multiplier = 0.0
		lamp.roughness = 0.15
		_lamps.append(lamp)
	for side: float in [-1.0, 1.0]:
		_write("POLICE", Vector3(side * (kind.width * 0.5 + 0.004), 1.02, 0.12), side * PI * 0.5, 0.0, 0.0030)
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
	label.modulate = Color(0.02, 0.07, 0.30)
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
	_sound.stop()
	arrived.emit(doors())


## Where one steps out: beside the front doors and behind them, on the side away from the road first.
func doors() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for at: Vector3 in [Vector3(-1.5, 0.0, -0.1), Vector3(-1.5, 0.0, 0.9), Vector3(1.5, 0.0, -0.1), Vector3(1.5, 0.0, 0.9)]:
		var place: Vector3 = vehicle.position + vehicle.basis * at
		place.y = _traffic._height.call(place)
		found.append(place)
	return found


## Off again, like anybody else.
func leave() -> void:
	_on = false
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
			_shine.light_color = BLUE if side == 0 else RED
	_shine.light_energy = (2.4 if TimeOfDay.is_dark() else 0.8) if _on else 0.0


func _follow() -> void:
	if vehicle == null:
		return
	var view: VehicleView = vehicle.view as VehicleView
	global_transform = view._sprung.global_transform if view != null and view.is_inside_tree() else Transform3D(vehicle.basis, vehicle.position)
