class_name DriveSession
extends Node3D
## One drive: a map, one car, and the camera, input, HUD, traffic and pause menu that go with it.
## The car's counterpart of RideSession. Input is sampled once per physics step and handed to the car
## before it integrates.

signal quit_requested ## unheard when the session runs alone, which then quits by itself
signal menu_requested ## back to the start screen; the pause menu offers it only when heard

enum View { CHASE, FAR, BONNET, INSIDE }

const VIEW_NAMES: PackedStringArray = ["Chase view", "Far view", "Bonnet view", "Inside view"]
## Distance and height of the chase views, m, for a saloon; a taller car is seen from higher up.
const CHASE: Array[Vector2] = [Vector2(6.2, 2.35), Vector2(9.5, 3.4)]
const LOOK_HEIGHT: float = 1.1
## The driver's eye in the bonnet view and the one that looks back, by model.
const BONNET: Dictionary = {&"saloon_new": Vector3(0.0, 1.27, -0.85), &"pickup_new": Vector3(0.0, 1.68, -1.2)}
const BOOT: Dictionary = {&"saloon_new": Vector3(0.0, 1.2, 2.45), &"pickup_new": Vector3(0.0, 1.7, 2.8)}
const BEND_LOOK: float = 0.25 ## rad of view per rad/s of turning
const BEND_MOST: float = 0.2 ## rad
const SWING_S: float = 0.8 ## s for the view to swing round to look back
const BUMP_RATE: float = 7.0 ## per second: how quickly the view follows the car up and down
const EYES_SHAKE: float = 0.8 ## share of the body's small shaking that reaches the driver's eyes
const BUMP_MOST: float = 0.5 ## m it may lag behind
const EDGE: float = 12.0 ## m inside the map's edge at which the car is brought back
const FALLEN: float = 6.0 ## m under the ground
const ROLLED_AFTER: float = 1.0 ## s on its side before the way back is offered
const STUCK_AFTER: float = 3.0 ## s of trying to move and not moving
const STUCK_SPEED: float = 0.6 ## m/s
const CRASH_DV: float = 2.2 ## m/s lost or gained within CRASH_STEPS against something
const CRASH_STEPS: int = 4
const START_STRAIGHT: float = 250.0 ## m: the least radius of the bend the drive starts on
const START_OFF_TRAIL: float = 40.0 ## m
const CLEAR_AHEAD: float = 12.0 ## m of room wanted round a place the car is put back to
const MESSAGE_SECONDS: float = 3.0
const HINT: String = "Backspace to get back on the road"
const LEAVES: float = 1.0 ## m/s over which nobody gets out
const REACH: float = 4.0 ## m from the side of the car at which one can get in
const CONTROLS: String = "F1: all controls   V: view   M / D-pad right: map   F / LB: get out   L: lights   H: horn   Esc / Start: pause"
const FOOT_CONTROLS: String = "W A S D: walk   Shift / A: run   Mouse / right stick: look round   M / D-pad right: map   F / LB: get in   Backspace / Back: back to the car   Esc / Start: pause"
const LION: float = 17.0 ## m/s of a vehicle that would do as much harm as a lion's pounce
const SHORTER: float = 300.0 ## m less to drive for which a car that sets off is turned round first
const EDGE_WARNING_S: float = 6.0 ## s before the map's edge at which it is announced
const EDGE_HINT: String = "The map ends ahead: turn round"
const TURNED_ROUND: String = "The map ends here: you have been turned round"

var profile: PlayerProfile ## may be null
var car_id: StringName = &"saloon" ## set before adding to the tree
var start_map: StringName = MapCatalog.MAI_MAHIU
var start_time: StringName = TimeOfDay.DAY
var traffic_share: float = 1.0

var over: RideMap ## a map that stands in the world already, set before adding to the tree; null, it makes its own
var map: RideMap
var car: Car
var view_car: CarView
var lamps: CarLamps
var audio: CarAudio
var traffic: Traffic ## null on a map without roads
var points: RoadPoints ## for driving well through traffic; null on a map without roads
var town: CountryTown ## null where nobody lives beside the road
var park: ParkDress ## null where no wild animals live
var player_input: DriveInput
var view: View = View.CHASE
var respawns: int = 0
var guidance: RouteGuidance ## null on a map without roads
var guidance_hud: GuidanceHud
var map_screen: MapScreen
var foot: FootMode
var boarding: CarBoarding ## while the player gets in or out
var walk: WalkTo ## while the player walks to the door by themself
var plays: String = "man" ## or "woman": who gets out

var _camera: ChaseCamera
var _focus: Node3D ## what the chase camera follows
var _hud: DriveHud
var _overlay: CanvasLayer
var _rear: Label
var _rear_in := 0.0
var _pause_menu: RideSession.PauseMenu
var _by_lion: bool = false
var _drive_time: float = 0.0
var _title: Label
var _hint: Label
var _controls: Label
var _swing: float = 0.0 ## rad the view has swung round to look back
var _bend: float = 0.0
var _height: float = 0.0
var _went: Vector3 = Vector3.FORWARD ## the way it last drove
var _put := Transform3D.IDENTITY ## where the car was last put down
var way_ahead: bool = false ## the road leads on to another place: no warning of the map's edge
var _stuck: float = 0.0
var _rolled: float = 0.0
var _velocities: PackedVector3Array = PackedVector3Array()
var _crash_wait: float = 0.0
var _shake: float = 0.0
var _shake_time: float = 0.0
var _message_left: float = 0.0
var _parked: bool = true ## the handbrake stays on from being put down until a pedal is touched


func _ready() -> void:
	map = over if over != null else RideMap.new(start_map)
	_camera = ChaseCamera.new()
	add_child(_camera)
	_camera.make_current()
	if over == null:
		add_child(map.node)
		if map.node is CityMap and (map.node as CityMap).is_big():
			(map.node as CityMap).show_blocks()
		TimeOfDay.apply(map.node, start_time)
		park = ParkDress.put_on(map)
		if park != null:
			park.watch(_seen_by_animals)
			park.life.strikes.connect(_mauled)
	player_input = DriveInput.new()
	add_child(player_input)

	car = Car.new()
	car.name = "Car"
	var selected := CarSpec.of(car_id)
	if profile != null and profile.fleet.has(car_id):
		selected = selected.duplicate() as CarSpec
		selected.cab_finish = profile.fleet[car_id]
		selected.equipment = profile.equipment.get(car_id, [0, 0, 0, 0, 0]).duplicate()
		if selected.equipment[4] != 0:
			selected.paint = CarSpec.PAINTS[selected.equipment[4]]
	car.setup(selected)
	car.ground = map
	car.input = player_input.car_input
	# Traffic and the plants know a bike by this: they see, brake for and make room for the car too.
	car.add_to_group(&"bikes")
	add_child(car)
	view_car = CarView.new()
	view_car.name = "View"
	car.add_child(view_car)
	view_car.build(car)
	CarExterior.attach(view_car, car)
	lamps = CarLamps.new()
	lamps.name = "Lamps"
	car.add_child(lamps)
	lamps.setup(car, view_car)
	if profile != null and profile.rider.get("body") is String and profile.rider["body"] == "woman":
		plays = "woman"
	view_car.seat(lamps, plays)
	audio = TruckAudio.new() if car_id in CarSpec.TRUCKS else CarAudio.new()
	audio.name = "Audio"
	add_child(audio)
	audio.setup(car)

	traffic = Traffic.for_map(map, traffic_share)
	if traffic != null:
		add_child(traffic)
		traffic.wildlife = park.life if park != null else null
		points = RoadPoints.new(traffic)
		points.name = "Points"
		add_child(points)
		if profile != null:
			points.best = profile.best_run
			points.banked.connect(_keep_best)

	_focus = Node3D.new()
	_focus.name = "Focus"
	_focus.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_focus)
	_hud = DriveHud.new()
	add_child(_hud)
	_hud.set_car(car.spec)
	_build_overlay()
	foot = FootMode.new()
	foot.name = "Foot"
	add_child(foot)
	foot.setup(map, traffic, plays)
	foot.vitals.down.connect(_knocked_down)
	if over == null:
		town = CountryTown.put_on(map, traffic)
	if town != null:
		town.life.vehicles = func() -> Array: return [traffic, car, not foot.active]
	_setup_navigation()
	_place(start_pose())
	if profile != null:
		view = profile.car_view as View
	_set_view(view)
	_warm_inside()
	if guidance_hud != null:
		guidance_hud.update_view(car.global_position, _car_forward(), guidance, _drive_time)


## On the tarmac in the left lane, facing along it, clear of the race trail, with as much road ahead
## as the map has. Where there are no roads, the map's own spawn point.
func start_pose() -> Transform3D:
	var spawn: Transform3D = map.spawn_transform()
	if traffic == null:
		return ground_pose(spawn.origin, -spawn.basis.z)
	var lines: Array[Curve3D] = []
	if map.has_trail():
		lines.append(map.trail())
		lines.append_array(map.shortcuts())
	var best: Transform3D = spawn
	var most: float = 0.0
	for lane: RoadNet.Lane in traffic.net.lanes:
		if lane.node >= 0 or lane.kind != &"trunk":
			continue
		var s: float = 40.0
		while s < lane.length - 120.0 and lane.length - s > most:
			var at: Vector3 = lane.point(s)
			if map.inside(at, 80.0) and lane.radius_at(s) > START_STRAIGHT \
					and lane.radius_at(s + 40.0) > START_STRAIGHT and absf(lane.grade_at(s)) < 0.02 \
					and map.surface_at(at).id == &"tarmac" and lines.all(func(line: Curve3D) -> bool:
							return line.get_closest_point(at).distance_to(at) > START_OFF_TRAIL):
				most = lane.length - s
				best = ground_pose(at, lane.heading(s))
				break
			s += 10.0
	return best


## Upright on the ground at the xz of at, with the nose along forward.
func ground_pose(at: Vector3, forward: Vector3) -> Transform3D:
	var point := Vector3(at.x, 0.0, at.z)
	point.y = map.height_at(point)
	var up: Vector3 = map.normal_at(point)
	var nose: Vector3 = (forward - up * forward.dot(up)).normalized()
	if nose.length_squared() < 0.5:
		nose = Vector3.FORWARD
	return Transform3D(Basis(nose.cross(up), up, -nose), point)


## Puts the car back on the nearest lane, upright, facing the way it went, never into a vehicle.
func respawn() -> void:
	respawns += 1
	var at: Vector3 = car.global_position
	if traffic == null:
		var here: Vector3 = at if map.inside(at, EDGE * 2.0) else map.spawn_transform().origin
		_place(ground_pose(here, _went))
		return
	# At the map's edge the way it went leads off it: then it is turned round.
	var way: Vector3 = _went
	if not map.inside(at + way * 60.0, EDGE):
		way = -way
	var places: Array = [] # of [rank, lane, s]
	for lane: RoadNet.Lane in traffic.net.lanes:
		if lane.node >= 0:
			continue
		var near: int = -1
		var near_d: float = INF
		for i: int in lane.points.size():
			var p: Vector3 = lane.points[i]
			var d: float = Vector2(p.x - at.x, p.z - at.z).length()
			if d < near_d and map.inside(p, EDGE * 3.0):
				near_d = d
				near = i
		if near < 0:
			continue
		var s: float = near * lane.step
		# A lane the wrong way is only for where no other is near.
		places.append([near_d + (0.0 if lane.heading(s).dot(way) >= 0.0 else 12.0), lane.id, s])
	places.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for place: Array in places.slice(0, 6):
		var lane: RoadNet.Lane = traffic.net.lanes[place[1]]
		for back: float in [0.0, -10.0, -20.0, -35.0, -50.0, 10.0, 25.0, 45.0, -75.0]:
			var s: float = clampf(float(place[2]) + back, minf(4.0, lane.length * 0.5), maxf(lane.length - 4.0, lane.length * 0.5))
			if _free(lane.point(s), lane.heading(s)):
				_place(ground_pose(lane.point(s), lane.heading(s)))
				return
	_place(start_pose())


## Room for the car here: no vehicle standing near, and none about to arrive.
func _free(at: Vector3, heading: Vector3) -> bool:
	for v: TrafficVehicle in traffic.vehicles + traffic.parked:
		var to: Vector3 = at - v.position
		if to.length() < CLEAR_AHEAD * 0.5 + v.back:
			return false
		# Coming up on it.
		var coming: float = v.velocity.dot(to.normalized())
		if coming > 1.0 and to.length() < CLEAR_AHEAD + v.back + coming * 3.0 and absf(to.cross(heading).y) < 3.0:
			return false
		if v.trailer != null and at.distance_to(v.trailer_position) < CLEAR_AHEAD * 0.5 + v.trailer.length * 0.5:
			return false
	return true


## Puts the car at a place, upright on the ground, as one that comes in from elsewhere.
func arrive(at: Vector3, heading: Vector3) -> void:
	_place(ground_pose(at, heading))
	if town != null:
		town.gather(at)


## Whoever sets off from where the car was put waits there facing the way they go: the car changes to the
## other side of the road when the route is much shorter from there. Not once it has been driven.
func face_shorter(guided: RouteGuidance) -> bool:
	if traffic == null or not guided.has_route() or car.linear_velocity.length() > 1.0 \
			or car.global_position.distance_to(_put.origin) > 3.0:
		return false
	var way: Vector3 = _car_forward()
	for found: Dictionary in traffic.net.near(car.global_position, 9.0):
		var lane: RoadNet.Lane = traffic.net.lanes[found["lane"]]
		if lane.node >= 0 or lane.heading(found["s"]).dot(way) > -0.8:
			continue
		# Beside where it stands, or a little up or down the road when somebody comes just there.
		for along: float in [0.0, 12.0, -12.0, 25.0, -25.0, 40.0, -40.0, 60.0, -60.0]:
			var s: float = float(found["s"]) + along
			if s < 4.0 or s > lane.length - 4.0 or not _free(lane.point(s), lane.heading(s)):
				continue
			var other: Route = guided.finder.find_route(lane.point(s), lane.heading(s), guided.destination, Vector3.ZERO, guided.mode)
			if not other.valid or other.length + SHORTER > guided.route.length:
				break
			arrive(lane.point(s), lane.heading(s))
			return true
	return false


func _keep_best(_gained: int) -> void:
	profile.best_run = maxi(profile.best_run, points.best)


func _place(pose: Transform3D) -> void:
	_put = pose
	if points != null:
		points.forget()
	car.place(pose)
	_went = Vector3(-pose.basis.z.x, 0.0, -pose.basis.z.z).normalized()
	_parked = true
	_stuck = 0.0
	_rolled = 0.0
	_swing = 0.0
	_bend = 0.0
	_velocities.clear()
	_height = pose.origin.y
	_pose_focus(0.0)
	_camera.snap()


func set_paused(value: bool) -> void:
	if value and map_screen != null and map_screen.is_open:
		map_screen.close()
	get_tree().paused = value
	_hold_mouse()
	if value:
		_pause_menu.garage_button.visible = false
		_pause_menu.menu_button.visible = not menu_requested.get_connections().is_empty()
		_pause_menu.open()
		if guidance_hud != null:
			guidance_hud.visible = false
	else:
		_pause_menu.visible = false
		if guidance_hud != null:
			guidance_hud.visible = true


func open_map() -> void:
	if map_screen == null or _pause_menu.visible:
		return
	get_tree().paused = true
	if guidance_hud != null:
		guidance_hud.visible = false
	if _hud != null:
		_hud.visible = false
	if _overlay != null:
		_overlay.visible = false
	map_screen.open(_player_at(), _player_forward())
	_hold_mouse()


func _on_map_closed() -> void:
	if not _pause_menu.visible:
		get_tree().paused = false
		if _hud != null:
			_hud.visible = not foot.active
		if _overlay != null:
			_overlay.visible = true
		if guidance_hud != null:
			guidance_hud.visible = true
			guidance_hud.update_view(_player_at(), _player_forward(), guidance, _drive_time)
	_hold_mouse()


func _player_at() -> Vector3:
	return foot.walker.global_position if foot.active else car.global_position


func _player_forward() -> Vector3:
	return -foot.walker.global_basis.z if foot.active else _car_forward()


## The way on the small map. Somebody on foot is not led: lanes and turns are for vehicles.
func _guide(delta: float) -> void:
	if guidance == null or get_tree().paused:
		return
	_drive_time += delta
	if not foot.active:
		guidance.update(car.global_position, _car_forward(), _drive_time)
	guidance_hud.update_view(_player_at(), _player_forward(), guidance, _drive_time)


func _car_forward() -> Vector3:
	var forward := Vector3(-car.global_basis.z.x, 0.0, -car.global_basis.z.z)
	if forward.length_squared() < 0.01 or car.is_rolled_over():
		return _went
	return forward.normalized()


func _setup_navigation() -> void:
	var net: RoadNet = NavNet.for_map(map, traffic)
	if net == null:
		return
	guidance = RouteGuidance.new(net)
	if map.node is RegionMap:
		guidance.sights = (map.node as RegionMap).sights()
	MapText.recall()
	guidance_hud = GuidanceHud.new()
	guidance_hud.name = "GuidanceHud"
	guidance_hud.setup(map.info.half_extent, map.node is CityMap, guidance)
	add_child(guidance_hud)
	map_screen = MapScreen.new()
	map_screen.name = "MapScreen"
	map_screen.clock_fn = func() -> float: return _drive_time
	map_screen.setup(map, guidance)
	map_screen.picture_ready.connect(guidance_hud.set_map_texture)
	map_screen.closed.connect(_on_map_closed)
	map_screen.language_changed.connect(guidance_hud.retell)
	add_child(map_screen)


func _physics_process(delta: float) -> void:
	if boarding != null:
		_board(delta)
		return
	if points != null:
		points.visible = not foot.active
	if foot.active:
		_on_foot(delta)
		return
	var asked: CarInput = player_input.sample_car(delta, car.forward_speed())
	# Or it would roll away down any slope before anybody had touched it.
	_parked = _parked and asked.throttle < 0.1 and asked.brake < 0.1
	asked.handbrake = asked.handbrake or _parked
	if player_input.flash:
		lamps.flash()
	if player_input.high_beam:
		lamps.high_beam = not lamps.high_beam
	if player_input.indicator != 0:
		lamps.press(player_input.indicator)
	if player_input.hazards:
		lamps.toggle_hazards()
	audio.horn = player_input.horn
	if player_input.view:
		_set_view(((int(view) + 1) % View.size()) as View)
		_flash(VIEW_NAMES[view])

	if player_input.leave:
		if not step_out():
			get_out()
		return

	var velocity: Vector3 = car.linear_velocity
	if car.forward_speed() > 2.0 and not car.is_rolled_over():
		_went = Vector3(velocity.x, 0.0, velocity.z).normalized()
	if points != null:
		points.step(delta, car.global_transform, velocity, Vector2(car.spec.width, car.spec.length) * 0.5,
				car.body_contacts > 0, car.wheels_on_ground() > 2 and not car.is_rolled_over())
	_feel_crash(delta)
	_watch_stuck(delta)
	var at: Vector3 = car.global_position
	var left_map: bool = not map.inside(at, EDGE)
	if player_input.reset or left_map or at.y < map.height_at(at) - FALLEN:
		respawn()
		if left_map:
			_flash(TURNED_ROUND)


## The car stands where it was left while the player walks.
func _on_foot(delta: float) -> void:
	_hold_car()
	foot.step(delta)
	var near: bool = _from_car(foot.walker.global_position) < REACH
	_hint.text = "F: get in"
	_hint.visible = near and walk == null
	if walk != null:
		match walk.step(delta, car.global_transform):
			WalkTo.State.THERE:
				_begin_boarding(true)
			WalkTo.State.STOPPED:
				walk = null
			WalkTo.State.LATE:
				get_in()
	elif foot.input.act and near:
		if _can_board():
			walk = WalkTo.new(foot, CarBoarding.beside(view_car), 1.45, Vector2(car.spec.width, car.spec.length))
		else:
			get_in()
	elif foot.input.reset:
		var door: Vector3 = _door()
		foot.walker.place(door if door != Vector3.INF else car.global_position + Vector3.UP * (car.spec.height + 0.3), -car.global_basis.z)


func _hold_car() -> void:
	car.input.throttle = 0.0
	car.input.brake = 0.0
	car.input.steer = 0.0
	car.input.handbrake = true


## Out by the driver's door, on the right, or by another side when something is in the way. False when
## the car is moving or there is no room anywhere.
func get_out() -> bool:
	if foot.active:
		return false
	if car.linear_velocity.length() > LEAVES:
		_flash("Stop first")
		return false
	var at: Vector3 = _door()
	if at == Vector3.INF:
		_flash("No room to get out here")
		return false
	_leave(at, -car.global_basis.z)
	return true


## The player is somebody on foot, standing there.
func _leave(at: Vector3, face: Vector3) -> void:
	_hold_car()
	audio.horn = false
	audio.running = false
	_hud.visible = false
	_hint.visible = false
	_controls.text = FOOT_CONTROLS
	_camera.target = null
	_camera.look_yaw = 0.0
	_camera.fov = 68.0
	_camera.h_offset = 0.0
	_camera.v_offset = 0.0
	_shake = 0.0
	# From the street: the whole car, with nobody at the wheel.
	view_car.set_inside(false)
	view_car.set_people(false)
	foot.begin(at, face, _camera)
	_hold_mouse()


## Whether the driver's door can be opened and used: the car stands level, with room beside it.
func _can_board() -> bool:
	if not view_car.has_door() or view_car.driver == null or car.global_basis.y.y < 0.96:
		return false
	var spot: Vector3 = _beside()
	var tip: Vector3 = car.global_transform * (CarBoarding.beside(view_car) + Vector3(0.05, 0.0, -0.55))
	tip.y = map.height_at(tip)
	var walker: Array[RID] = [foot.walker.get_rid()]
	return absf(spot.y - car.global_position.y) < 0.45 and foot.room_at(spot, car.global_position.y, walker) and foot.room_at(tip, car.global_position.y, walker)


## Where somebody stands to open the driver's door.
func _beside() -> Vector3:
	var at: Vector3 = car.global_transform * CarBoarding.beside(view_car)
	at.y = map.height_at(at)
	return at


## Out by the driver's door, as people do it. False when the car moves or there is no room for it.
func step_out() -> bool:
	if foot.active or car.linear_velocity.length() > LEAVES or not _can_board():
		return false
	_leave(_beside(), car.global_basis * (Basis(Vector3.UP, 1.45) * Vector3.FORWARD))
	_begin_boarding(false)
	return true


func _begin_boarding(inwards: bool) -> void:
	walk = null
	_hint.visible = false
	foot.safe = true
	foot.walker.held = true
	foot.walker.visible = false
	view_car.set_people(true)
	boarding = CarBoarding.new()
	boarding.begin(view_car, inwards, (car.global_transform.affine_inverse() * _beside()).y, foot.walker.person)


## One step of getting in or out; pressing the key again skips the rest.
func _board(delta: float) -> void:
	_hold_car()
	foot.step(delta)
	if boarding.bump():
		# Somebody's weight comes on the springs, or off them.
		car.apply_impulse(Vector3.DOWN * (90.0 if boarding.inwards else -60.0), car.global_basis.x * 0.4)
	if not boarding.step(delta) and not foot.input.act:
		return
	var inwards: bool = boarding.inwards
	boarding.end()
	boarding = null
	foot.safe = false
	foot.walker.held = false
	foot.input.act = false
	if inwards:
		get_in()
	else:
		view_car.set_people(false)
		foot.walker.visible = true


func get_in() -> void:
	foot.end()
	walk = null
	view_car.set_people(true)
	player_input.forget_presses()
	audio.running = true
	_hud.visible = true
	_hint.visible = false
	_controls.text = CONTROLS + ("   T trailer   B sleeper" if car.spec.id in CarSpec.HAULERS else "")
	_parked = true
	_stuck = 0.0
	_rolled = 0.0
	_velocities.clear()
	_pose_focus(0.0)
	var from: Transform3D = _camera.global_transform
	_set_view(view)
	if _camera.target != null:
		_camera.glide(from)
	_hold_mouse()


## Metres from the nearest side of the car.
func _from_car(at: Vector3) -> float:
	var local: Vector3 = car.global_transform.affine_inverse() * at
	if absf(at.y - car.global_position.y) > 1.6:
		return INF
	return Vector2(maxf(absf(local.x) - car.spec.width * 0.5, 0.0), maxf(absf(local.z) - car.spec.length * 0.5, 0.0)).length()


## Where somebody getting out would stand, or INF.
func _door() -> Vector3:
	var side: float = car.spec.width * 0.5 + 0.5
	var end: float = car.spec.length * 0.5 + 0.6
	var right: Vector3 = car.global_basis.x.slide(Vector3.UP).normalized()
	var back: Vector3 = car.global_basis.z.slide(Vector3.UP).normalized()
	if right.length_squared() < 0.5 or back.length_squared() < 0.5: # on its side or its end
		right = Vector3.RIGHT
		back = Vector3.BACK
	for place: Vector2 in [Vector2(side, 0.1), Vector2(side, 1.2), Vector2(-side, 0.1), Vector2(-side, 1.2),
			Vector2(0.0, end), Vector2(0.0, -end), Vector2(side + 1.0, 0.1), Vector2(-side - 1.0, 0.1)]:
		var at: Vector3 = car.global_position + right * place.x + back * place.y
		at.y = map.height_at(at)
		if foot.room_at(at, car.global_position.y):
			return at + Vector3.UP * 0.03
	return Vector3.INF


## What the park's animals notice: the car, and the player when out of it.
func _seen_by_animals() -> Array:
	var there: Array = [{"at": car.global_position, "speed": car.linear_velocity.length(), "on_foot": false}]
	if foot.active and not foot.safe:
		there.append({"at": foot.walker.global_position, "speed": foot.walker.velocity.length(), "on_foot": true})
	return there


## A lion has reached the player on foot.
func _mauled(at: Vector3, from: Vector3) -> void:
	if not foot.active or foot.safe:
		return
	_by_lion = true
	foot.struck(LION, at - from, null)
	_by_lion = false


func _knocked_down() -> void:
	foot.vitals.restore()
	foot.input.reset = false
	var door: Vector3 = _door()
	foot.walker.place(door if door != Vector3.INF else car.global_position + Vector3.UP * (car.spec.height + 0.3), -car.global_basis.z)
	if _by_lion:
		_flash("A lion got you. In the park everybody stays in the car")
		return
	_flash("You were knocked down. Look right, left and right again")


## The mouse turns the view on foot only, and never while a menu is open.
func _hold_mouse() -> void:
	if DisplayServer.get_name() == "headless" or not foot.sampling:
		return
	var held: bool = foot.active and not get_tree().paused
	if held != (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if held else Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## A sharp change of speed while the body touches something is a knock: a dull bang and a shake.
func _feel_crash(delta: float) -> void:
	_crash_wait -= delta
	_velocities.append(car.linear_velocity)
	if _velocities.size() <= CRASH_STEPS:
		return
	_velocities.remove_at(0)
	var change: float = (car.linear_velocity - _velocities[0]).length()
	if car.body_contacts > 0 and change > CRASH_DV and _crash_wait <= 0.0:
		_crash_wait = 0.6
		var strength: float = clampf(change / 10.0, 0.2, 1.0)
		audio.crash(strength)
		_shake = strength
		_shake_time = 0.0


func _watch_stuck(delta: float) -> void:
	var slow: bool = car.linear_velocity.length() < STUCK_SPEED
	_rolled = _rolled + delta if car.is_rolled_over() and car.linear_velocity.length() < 3.0 else 0.0
	var trying: bool = (car.input.throttle > 0.5 or (car.drivetrain.gear < 0 and car.input.brake > 0.5)
			or car.wheels_on_ground() < 2) and not car.input.handbrake
	if not slow:
		_stuck = 0.0
	elif trying:
		_stuck += delta
	var helpless: bool = _rolled >= ROLLED_AFTER or _stuck >= STUCK_AFTER
	_hint.text = HINT if helpless else EDGE_HINT
	_hint.visible = helpless or warns_of_edge()


## Not to somebody who follows their route: it bends away in time, or leads on to the next place.
func warns_of_edge() -> bool:
	var led: bool = guidance != null and guidance.has_route() and guidance.progress != null and not guidance.progress.off_route
	return nearing_edge() and not way_ahead and not led


## Whether the car leaves the map within a few seconds if it goes on as it does.
func nearing_edge() -> bool:
	var velocity := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	return velocity.length() > 5.0 and not map.inside(car.global_position + velocity * EDGE_WARNING_S, EDGE)


func _process(delta: float) -> void:
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_title.visible = false
	_guide(delta)
	if foot.active:
		foot.follow(delta)
		return
	_pose_focus(delta)
	if view == View.BONNET:
		_pose_bonnet()
	elif view == View.INSIDE:
		view_car.cabin.turn_head(player_input.look, delta)
		_pose_inside()
	_shake = move_toward(_shake, 0.0, delta * 2.5)
	_shake_time += delta
	# From inside the same jolt would throw the whole cabin about.
	var jolt: float = 0.02 if view == View.INSIDE else 0.12
	var felt: Vector2 = _camera.feel_car(car, delta, view == View.INSIDE)
	_camera.h_offset = felt.x + sin(_shake_time * 61.0) * jolt * _shake
	_camera.v_offset = felt.y + sin(_shake_time * 47.0) * jolt * 0.75 * _shake
	_update_rear(delta)
	_hud.show_car(car, car.drivetrain.drive_pedal, car.drivetrain.brake_pedal, lamps)


## Traffic only. Silence says nothing about rocks, walls or the edge of the road.
func _update_rear(delta: float) -> void:
	if car.drivetrain.gear >= 0 or traffic == null:
		_rear.visible = false
		_rear_in = 0.0
		return
	_rear_in -= delta
	if _rear_in > 0.0:
		return
	_rear_in = 0.1
	var local := car.global_transform.affine_inverse()
	var half := Vector2(car.spec.width, car.spec.length) * 0.5
	var semi := car.trailer
	if semi != null and semi.coupled:
		# Trailer origin is over the middle axle, 2.6 m ahead of the rear doors.
		local = semi.global_transform.translated_local(Vector3(0, 0, -3.6)).affine_inverse()
		half = Vector2(1.25, 6.2)
	var gap := INF
	for group in [traffic.vehicles, traffic.parked]:
		for v: TrafficVehicle in group:
			if car.global_position.distance_squared_to(v.position) > 1600.0:
				continue
			gap = minf(gap, rear_gap(local * Transform3D(v.basis, v.position),
					Vector2(v.size.x, v.size.z) * 0.5, half))
			if v.trailer != null:
				var middle := v.hitch.z - 1.2 + v.trailer.length * 0.5
				var center := v.trailer_position + v.trailer_basis.z * middle
				gap = minf(gap, rear_gap(local * Transform3D(v.trailer_basis, center),
						Vector2(v.trailer.width, v.trailer.length) * 0.5, half))
	_rear.visible = gap <= 6.0
	if _rear.visible:
		_rear.text = "STOP   Vehicle behind" if gap <= 0.8 else "Vehicle behind   %.1f m" % gap
		_rear.modulate = Color("#ff7763") if gap <= 0.8 else Color("#ffda54")
	elif semi != null and not semi.coupled:
		var offset := car.to_local(semi.global_transform * semi.pin) - semi.fifth
		if offset.length() < 14:
			_rear.visible = true
			_rear.modulate = Color("#8ae7e1")
			_rear.text = semi.alignment_hint(offset)
			if _rear.text.is_empty():
				_rear.text = "Stop and press T to couple"


## Clip each footprint edge to the reversing corridor in car space (+Z behind).
static func rear_gap(pose: Transform3D, half: Vector2, car_half: Vector2) -> float:
	if absf(pose.origin.y) > 3.0:
		return INF
	var x := pose.basis.x * half.x
	var z := pose.basis.z * half.y
	var p := pose.origin + x + z
	var nearest := INF
	var farthest := -INF
	for edge: Vector3 in [-2.0 * x, -2.0 * z, 2.0 * x, 2.0 * z]:
		var lo := 0.0
		var hi := 1.0
		if absf(edge.x) > 0.00001:
			var a := (-car_half.x - p.x) / edge.x
			var b := (car_half.x - p.x) / edge.x
			lo = maxf(lo, minf(a, b))
			hi = minf(hi, maxf(a, b))
		elif absf(p.x) > car_half.x:
			lo = 2.0
		if lo <= hi:
			var first := p.z + edge.z * lo
			var last := p.z + edge.z * hi
			nearest = minf(nearest, minf(first, last))
			farthest = maxf(farthest, maxf(first, last))
		p += edge
	return maxf(0.0, nearest - car_half.y) if farthest >= car_half.y else INF


func _show_inside(on: bool) -> void:
	view_car.set_inside(on, lamps, _skin(),
			str(profile.rider.get("body", "man")) if profile != null else "man")


## Builds the cabin and lets the graphics card see it while the screen is still dark, so that the
## first look inside does not stall the drive.
func _warm_inside() -> void:
	if not CarCabin.has(car.spec.model) or view == View.INSIDE or DisplayServer.get_name() == "headless":
		return
	_show_inside(true)
	for i: int in 3:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if view != View.INSIDE or foot.active:
		view_car.set_inside(false)


func _set_view(to: View) -> void:
	view = View.CHASE if to == View.INSIDE and not CarCabin.has(car.spec.model) else to
	if profile != null:
		profile.car_view = view
	_show_inside(view == View.INSIDE)
	_hud.set_compact(view == View.INSIDE)
	if "inside" in audio:
		audio.set("inside", 1.0 if view == View.INSIDE else 0.0)
	if view == View.INSIDE:
		_camera.target = null
		_camera.look_yaw = 0.0
		_camera.fov = CarCabin.FOV
		_pose_inside()
		return
	if view == View.BONNET:
		_camera.target = null
		_camera.look_yaw = 0.0
		_camera.fov = 72.0
		_pose_bonnet()
		return
	var taller: float = maxf(car.spec.height - 1.45, 0.0)
	_camera.base_distance = CHASE[view].x + taller * 1.5
	_camera.height = CHASE[view].y + taller
	_camera.look_height = LOOK_HEIGHT + taller * 0.5
	if car.trailer != null and car.trailer.coupled:
		_camera.base_distance += 14.0
		_camera.height += 5.0
		_camera.look_height += 1.4
	_camera.target = _focus
	_camera.snap()


## The point the chase views follow: the car's place and heading, without its pitch and roll, calmed
## over bumps, and turned round to look back when it reverses.
func _pose_focus(delta: float) -> void:
	var xform: Transform3D = car.global_transform if delta <= 0.0 else car.get_global_transform_interpolated()
	var forward := Vector3(-xform.basis.z.x, 0.0, -xform.basis.z.z)
	if forward.length_squared() < 0.01 or car.is_rolled_over():
		forward = _went
	var back: bool = car.drivetrain.gear < 0 and car.forward_speed() < -0.8
	if back:
		_swing = move_toward(_swing, PI, delta * PI / SWING_S)
	elif car.drivetrain.gear > 0:
		_swing = move_toward(_swing, 0.0, delta * PI / SWING_S)
	var yaw: float = atan2(-forward.x, -forward.z) + _swing
	var origin: Vector3 = xform.origin
	_height = origin.y if delta <= 0.0 else lerpf(_height, origin.y, 1.0 - exp(-BUMP_RATE * delta))
	_height = clampf(_height, origin.y - BUMP_MOST, origin.y + BUMP_MOST)
	_focus.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(origin.x, _height, origin.z))
	var wanted: float = 0.0
	if _swing < 0.1 and car.forward_speed() > 2.0:
		wanted = clampf(car.angular_velocity.y * BEND_LOOK, -BEND_MOST, BEND_MOST)
	_bend = lerpf(_bend, wanted, 1.0 - exp(-3.0 * delta))
	if view == View.CHASE or view == View.FAR:
		_camera.look_yaw = _bend


func _pose_bonnet() -> void:
	var xform: Transform3D = car.get_global_transform_interpolated()
	var back: bool = _swing > PI * 0.5
	var offset: float = car.spec.length * 0.5 + 0.12
	var eye: Vector3 = BOOT.get(car.spec.model, Vector3(0.0, 2.6, offset)) if back else (
			BONNET.get(car.spec.model, Vector3(0.0, 2.32, -offset)))
	var basis: Basis = xform.basis * Basis(Vector3.UP, PI if back else 0.0) * Basis(Vector3.RIGHT, -0.07)
	_camera.global_transform = Transform3D(basis.orthonormalized(), xform * eye)


## The driver's eye: it moves with the car's body and with the head.
func _pose_inside() -> void:
	var body: Transform3D = car.get_global_transform_interpolated()
	# A neck lets part of the shaking go by: the dashboard trembles a little more than the road ahead.
	body *= Transform3D.IDENTITY.interpolate_with(view_car.feel(), EYES_SHAKE)
	var eye: Transform3D = view_car.cabin.eye_transform()
	_camera.global_transform = Transform3D((body.basis * eye.basis).orthonormalized(), body * eye.origin)


## The player's own skin, for the hands on the wheel.
func _skin() -> Color:
	var saved: Dictionary = profile.rider if profile != null else {}
	var own: Color = RiderLook.for_body(str(saved.get("body", "man"))).skin
	return Color.from_string(str(saved.get("skin", "")), own)


func _unhandled_input(event: InputEvent) -> void:
	if map_screen != null and map_screen.is_open:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and not foot.active and car.trailer != null:
		if key.keycode == KEY_T:
			var before := car.trailer.coupled
			_flash(car.trailer.toggle_hitch())
			if before != car.trailer.coupled:
				_set_view(view)
			get_viewport().set_input_as_handled()
			return
		if key.keycode == KEY_B:
			if car.linear_velocity.length() > .25:
				_flash("Stop to inspect the sleeper")
			else:
				if view != View.INSIDE:
					_set_view(View.INSIDE)
				view_car.cabin.bunk_view = not view_car.cabin.bunk_view
			get_viewport().set_input_as_handled()
			return
	var pad: InputEventJoypadButton = event as InputEventJoypadButton
	if (key != null and key.pressed and not key.echo and key.keycode == KEY_M) \
			or (pad != null and pad.pressed and pad.button_index == MapScreen.TOGGLE_PAD_BUTTON):
		open_map()
		get_viewport().set_input_as_handled()
		return
	if (key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE) \
			or (pad != null and pad.pressed and pad.button_index == JOY_BUTTON_START):
		set_paused(true)
		get_viewport().set_input_as_handled()


func _flash(text: String) -> void:
	_title.text = text
	_title.visible = true
	_message_left = MESSAGE_SECONDS


func _build_overlay() -> void:
	var overlay := CanvasLayer.new()
	overlay.name = "Overlay"
	overlay.layer = 11
	_overlay = overlay
	add_child(overlay)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(root)
	_rear = _label(30)
	_rear.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_rear.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_rear.offset_top = 112.0
	_rear.visible = false
	root.add_child(_rear)
	_title = _label(28)
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	# The place on foot under this ride has the first line for its own messages.
	_title.offset_top = 70.0 if over != null else 16.0
	_title.visible = false
	root.add_child(_title)
	_hint = _label(28)
	_hint.text = HINT
	_hint.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.offset_top = 64.0
	_hint.visible = false
	root.add_child(_hint)
	var controls: Label = _label(20)
	controls.text = CONTROLS + ("   T trailer   B sleeper" if car.spec.id in CarSpec.HAULERS else "")
	_controls = controls
	controls.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	controls.grow_vertical = Control.GROW_DIRECTION_BEGIN
	controls.offset_left = 16.0
	controls.offset_bottom = -16.0
	root.add_child(controls)
	KeysFade.on(controls)

	_pause_menu = RideSession.PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	_pause_menu.resume_requested.connect(set_paused.bind(false))
	_pause_menu.quit_requested.connect(func() -> void:
		if quit_requested.get_connections().is_empty():
			Game.end_program(get_tree(), 0)
		else:
			quit_requested.emit())
	_pause_menu.menu_requested.connect(func() -> void: menu_requested.emit())


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
