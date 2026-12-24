extends SceneTree
## Drive a car on the Mai Mahiu map, outside the game's menus:
##   godot --path . --script res://car/try_car.gd
## W A S D drive, Space handbrake, C change car, R set it back on its wheels.
## With -- --shots <folder> it drives itself along the highway and the dirt road, saves pictures
## and quits.

const DT: float = 1.0 / 120.0
## Camera places for the pictures, in the car's own space.
const VIEWS: Dictionary = {
	"front": Vector3(-4.6, 2.0, -6.4),
	"rear": Vector3(1.8, 2.4, 7.6),
	## From the middle of the road: the car keeps left, so the bush is on its other side.
	"side": Vector3(6.0, 1.3, 0.0),
}

var _map: RideMap
var _car: Car
var _camera: Camera3D
var _label: Label
var _keys := CarKeyboard.new()
var _follower: CarFollower
var _spec: int = 0
var _was: Dictionary = {}
var _fixed_view: Variant = null


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	_map = RideMap.new(MapCatalog.MAI_MAHIU)
	root.add_child(_map.node)
	(_map.node as MaiMahiu).finish_collision()
	_camera = Camera3D.new()
	_camera.fov = 68.0
	_camera.far = 9000.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_camera)
	_camera.make_current()
	var layer := CanvasLayer.new()
	root.add_child(layer)
	_label = Label.new()
	_label.position = Vector2(24, 20)
	_label.add_theme_font_size_override(&"font_size", 26)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 6)
	layer.add_child(_label)

	var highway: PackedVector3Array = _highway()
	_make_car(_on_path(highway, 0))
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var at: int = args.find("--shots")
	physics_frame.connect(_step)
	process_frame.connect(_look)
	if at >= 0 and at + 1 < args.size():
		await _shots(args[at + 1], highway)
		quit()


## The lane that keeps left along the trunk road.
func _highway() -> PackedVector3Array:
	var map := _map.node as MaiMahiu
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MaiMahiu.DATA_DIR.path_join("map.json")))
	for road: Dictionary in info["roads"]:
		if road["kind"] == "trunk":
			var net := RoadNet.new()
			net.build([road], map.height_at)
			return net.lanes[0].points.slice(150)
	return PackedVector3Array()


func _on_path(path: PackedVector3Array, i: int) -> Transform3D:
	var way: Vector3 = (path[i + 3] - path[i]) * Vector3(1.0, 0.0, 1.0)
	return Transform3D(Basis.looking_at(way.normalized()), path[i] + Vector3.UP * 0.02)


func _make_car(at: Transform3D) -> void:
	if _car != null:
		_car.free()
	_car = Car.new()
	_car.setup(CarSpec.of(CarSpec.IDS[_spec]))
	_car.ground = _map
	root.add_child(_car)
	var view := CarView.new()
	_car.add_child(view)
	view.build(_car)
	_car.place(at)
	# What the keys hold now, from the first step: a pedal still down must not look newly pressed.
	_car.input = _keys.sample(0.0)
	_camera.global_position = at * Vector3(0.0, 2.6, 8.0)


func _step() -> void:
	if _follower != null:
		_car.input = _follower.drive(_car)
		return
	_car.input = _keys.sample(DT)
	if _pressed(KEY_R):
		var here: Vector3 = _car.global_position
		here.y = _map.height_at(here) + 0.05
		var way: Vector3 = -_car.global_basis.z * Vector3(1.0, 0.0, 1.0)
		var up: Basis = Basis.looking_at(way.normalized()) if way.length() > 0.1 else Basis.IDENTITY
		_car.place(Transform3D(up, here))
	if _pressed(KEY_C):
		_spec = (_spec + 1) % CarSpec.IDS.size()
		var old: Transform3D = _car.global_transform
		old.origin.y += 0.1
		_make_car(old)


func _pressed(key: Key) -> bool:
	var down: bool = Input.is_physical_key_pressed(key)
	var fresh: bool = down and not _was.get(key, false)
	_was[key] = down
	return fresh


func _look() -> void:
	if _car == null:
		return
	var at: Transform3D = _car.get_global_transform_interpolated()
	var flat: Vector3 = at.basis.z * Vector3(1.0, 0.0, 1.0)
	flat = flat.normalized() if flat.length() > 0.1 else Vector3.BACK
	if _fixed_view != null:
		var place: Vector3 = at.origin + Basis(Vector3.UP, atan2(flat.x, flat.z)) * (_fixed_view as Vector3)
		place.y = maxf(place.y, _map.height_at(place) + 0.9)
		_camera.global_position = place
	else:
		var wanted: Vector3 = at.origin + flat * 7.0 + Vector3.UP * 2.7
		_camera.global_position = _camera.global_position.lerp(wanted, 0.12)
		_camera.global_position = Vector3(_camera.global_position.x,
				maxf(_camera.global_position.y, _map.height_at(_camera.global_position) + 0.8),
				_camera.global_position.z)
	_camera.look_at(at.origin + Vector3.UP * 0.8)
	_label.text = "" if _follower != null else "%s   %d km/h   %s\nWASD drive   Space handbrake   C car   R reset" % [
			_car.spec.display_name, roundi(absf(_car.forward_speed()) * 3.6),
			"R" if _car.drivetrain.gear < 0 else "gear %d" % _car.drivetrain.gear]


func _shots(folder: String, highway: PackedVector3Array) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var trail: PackedVector3Array = _map.trail().get_baked_points()
	for id: int in CarSpec.IDS.size():
		_spec = id
		for place: Array in [["tarmac", highway, 16.0], ["dirt", trail, 8.0]]:
			var path: PackedVector3Array = place[1]
			_follower = null
			_make_car(_on_path(path, 10))
			_follower = CarFollower.new(path, place[2])
			_follower.index = 10
			_follower.bend_accel = 3.0
			await _wait(7.0)
			for view: String in VIEWS:
				# The dirt road is narrow and its grass tall: look over it from nearer.
				_fixed_view = Vector3(3.6, 3.4, 0.0) if view == "side" and place[0] == "dirt" else VIEWS[view]
				await _wait(0.8)
				await RenderingServer.frame_post_draw
				var name: String = "%s_%s_%s.png" % [CarSpec.IDS[id], place[0], view]
				root.get_texture().get_image().save_png(folder.path_join(name))
				var gaps: PackedFloat32Array = []
				for wheel: WheelProbe in _car.wheels:
					var hub: Vector3 = _car.global_transform * (wheel.hub + Vector3.UP * minf(wheel.compression, wheel.travel))
					gaps.append(snappedf(hub.y - wheel.radius - _map.height_at(hub), 0.01))
				print("saved %s at %.0f km/h on %s, %d wheels down, tyres above ground %s" % [name,
						_car.forward_speed() * 3.6, _car.wheels[Car.RL].surface_id, _car.wheels_on_ground(), gaps])
			_fixed_view = null


func _wait(seconds: float) -> void:
	for n: int in roundi(seconds / DT):
		await physics_frame
