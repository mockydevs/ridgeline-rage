class_name ParkedRide
extends Node3D
## The player's own bike or car in a place that is explored on foot. It stands and waits until they get on;
## then a whole ride or drive goes on over the same map, and sleeps again once they have got off.

signal left(at: Vector3, face: Vector3, view: Transform3D) ## the player has got off and stands there
signal menu_requested
signal quit_requested

var profile: PlayerProfile
var map: RideMap
var session: Node3D ## RideSession or DriveSession; null in a place without the vehicle
var riding: bool = false ## from walking up to it until standing beside it again

var _layers: Dictionary = {} ## CanvasLayer -> whether it was shown when the ride went to sleep


static func of(p_profile: PlayerProfile) -> ParkedRide:
	var parked := ParkedRide.new()
	parked.name = "Parked"
	parked.profile = p_profile
	return parked


## Puts it there, on its stand or its handbrake, with nobody on it.
func stand(p_map: RideMap, pose: Transform3D, plays: String) -> void:
	away()
	map = p_map
	if profile.vehicle == PlayerProfile.MOTORBIKE:
		var ride := RideSession.new()
		ride.start_build = profile.build_for(profile.selected)
		session = ride
	else:
		var drive := DriveSession.new()
		drive.car_id = profile.vehicle
		drive.plays = plays
		session = drive
	session.set(&"profile", profile)
	session.set(&"over", map)
	session.connect(&"menu_requested", func() -> void: menu_requested.emit())
	session.connect(&"quit_requested", func() -> void: quit_requested.emit())
	add_child(session)
	# It stays solid while its ride sleeps, and the streets go on without it.
	body().disable_mode = CollisionObject3D.DISABLE_MODE_MAKE_STATIC
	if traffic() != null:
		traffic().process_mode = Node.PROCESS_MODE_PAUSABLE
	session.call(&"arrive", pose.origin, -pose.basis.z)
	if session is RideSession:
		(session as RideSession).off.leave_standing()
	else:
		var drive: DriveSession = session
		drive._leave(drive._beside(), -pose.basis.z)
	_sleep()


## Gone with the place it stood in.
func away() -> void:
	riding = false
	_layers.clear()
	if session != null:
		remove_child(session)
		session.free()
		session = null
	map = null


func body() -> RigidBody3D:
	if session == null:
		return null
	return (session as RideSession).bike if session is RideSession else (session as DriveSession).car as RigidBody3D


func traffic() -> Traffic:
	if session == null:
		return null
	return (session as RideSession)._traffic if session is RideSession else (session as DriveSession).traffic


func called() -> String:
	return "motorbike" if profile.vehicle == PlayerProfile.MOTORBIKE else "car"


## What the player rides in, or null when they drive.
func kit() -> RiderLook:
	return ((session as RideSession)._rider as RiderFigure).look if session is RideSession else null


## Whether somebody standing there can get on.
func within_reach(at: Vector3) -> bool:
	if session == null or riding:
		return false
	return (session as RideSession).off._away(at) < 2.0 if session is RideSession else (session as DriveSession)._from_car(at) < 2.5


## Somebody on foot walks up to it and gets on. from: the view until now.
func mount(at: Vector3, face: Vector3, from: Transform3D) -> void:
	_wake()
	var camera: Camera3D = _camera()
	camera.global_transform = from
	if session is RideSession:
		(session as RideSession).off.come(at, face)
		return
	var drive: DriveSession = session
	drive.foot.begin(at, face, camera)
	if drive._can_board():
		drive.walk = WalkTo.new(drive.foot, CarBoarding.beside(drive.view_car), 1.45, Vector2(drive.car.spec.width, drive.car.spec.length))
	else:
		drive.get_in()


## The player is on it at once, on the road there.
func arrive(at: Vector3, heading: Vector3) -> void:
	if not riding:
		_wake()
		if session is RideSession:
			(session as RideSession).off.back_on()
		else:
			(session as DriveSession).get_in()
	session.call(&"arrive", at, heading)


func _camera() -> Camera3D:
	return session.get(&"_camera")


func _wake() -> void:
	riding = true
	session.process_mode = Node.PROCESS_MODE_INHERIT
	if session is DriveSession:
		body().freeze = false
	for layer: CanvasLayer in _layers:
		layer.visible = _layers[layer]
	_layers.clear()
	_camera().make_current()


func _sleep() -> void:
	riding = false
	_foot().end()
	if session is DriveSession:
		body().freeze = true
		(session as DriveSession).view_car.global_transform = body().global_transform
	for layer: Node in session.get_children():
		if layer is CanvasLayer:
			_layers[layer] = (layer as CanvasLayer).visible
			(layer as CanvasLayer).visible = false
	session.process_mode = Node.PROCESS_MODE_DISABLED


func _foot() -> FootMode:
	return (session as RideSession).off.foot if session is RideSession else (session as DriveSession).foot


## On foot, and neither climbing nor on the way to it.
func _is_off() -> bool:
	if session is RideSession:
		var off: OffBike = (session as RideSession).off
		return off.active and off.boarding == null and off.walk == null
	var drive: DriveSession = session
	return drive.foot.active and drive.boarding == null and drive.walk == null


func _physics_process(_delta: float) -> void:
	if not riding or not _is_off():
		return
	var walker: Walker = _foot().walker
	var at: Vector3 = walker.global_position
	var face: Vector3 = -walker.global_basis.z
	var view: Transform3D = _camera().global_transform
	_sleep()
	left.emit(at, face, view)
