class_name RegionWork
extends RefCounted
## All about a place in the country that can be made ready without the scene: its grids, the network of
## its roads, the paint on them. Other cores do it, while the place is being built or, with expect(),
## while the player still drives towards it in the place before.

static var early: bool = true ## without: everything is made when it is asked for
static var _next: RegionWork ## the place that is expected

var id: StringName
var place: Dictionary = {}
var info: Dictionary = {}
var size: Vector2i = Vector2i.ZERO
var heights: Image
var control: Image
var tint: Image
var posts: PackedFloat32Array = [] ## the heights, row by row
var words: PackedInt32Array = [] ## Terrain3D control words
var cover: PackedByteArray = []
var _read: Workers.Job
var _grids: Array[Workers.Job] = []
var _far: Workers.Job
var _roads: Workers.Job
var _lead: Workers.Job
var _done: int = 0 ## steps: 1 read, 2 grids


func _init(p_id: StringName) -> void:
	id = p_id
	_read = Workers.begin(func() -> Array: return [_json("place.json"), _json("map_data/map.json")])


## The player is on the way to this place. Ask again each frame, for the work goes on in steps.
static func expect(p_id: StringName) -> void:
	if _next == null or _next.id != p_id:
		forget()
		_next = RegionWork.new(p_id)
	_next._go_on(false)


## Nobody goes there after all: it goes as soon as that takes no waiting.
static func let_go() -> void:
	if _next != null and _next._is_idle():
		forget()


static func forget() -> void:
	if _next != null:
		_next.end()
	_next = null


## The work for a place, as far as it has got.
static func of(p_id: StringName) -> RegionWork:
	var work: RegionWork = _next
	_next = null
	if work != null and work.id != p_id:
		work.end()
		work = null
	return work if work != null else RegionWork.new(p_id)


## Waits for the grids, and has the roads begun.
func ground() -> void:
	_go_on(true)


func has_traffic() -> bool:
	return place.has("traffic")


## The roads for the traffic: {net, crossed by the trails, overtaking, stages, paint}. Whoever asks gets them for good: traffic writes in them.
func take_roads() -> Dictionary:
	var made: Dictionary = _roads.result() if _roads != null else _make_roads(info["roads"], _height(), _bush(), _lines())
	_roads = null
	if made["stages"] is Workers.Job:
		made["stages"] = (made["stages"] as Workers.Job).result()
	return made


## What the ground that is far off is made of (see GroundSquares.prepared).
func take_far() -> Dictionary:
	var made: Dictionary = _far.result() if _far != null else GroundSquares.prepared(posts, words, tint, size)
	_far = null
	return made


## The roads and trails as a driver is led along them.
func take_lead() -> NavNet:
	var made: NavNet = _lead.result() if _lead != null else _make_lead(info["roads"], RegionMap._curve(info["trail"]), _height())
	_lead = null
	return made


## Waits for whatever is still going on: work must not outlive what it reads.
func end() -> void:
	var left: Array[Workers.Job] = _grids.duplicate()
	left.append_array([_read, _far, _roads, _lead])
	for job: Workers.Job in left:
		if job != null:
			var made: Variant = job.result()
			if made is Dictionary and made.get("stages") is Workers.Job:
				(made["stages"] as Workers.Job).result()
	_grids.clear()
	_read = null
	_far = null
	_roads = null
	_lead = null


func _is_idle() -> bool:
	return ([_read, _far, _roads, _lead] + _grids).all(func(job: Workers.Job) -> bool: return job == null or job.is_done())


func _go_on(wait: bool) -> void:
	if _done == 0 and (wait or _read.is_done()):
		var both: Array = _read.result()
		place = both[0]
		info = both[1]
		size = Vector2i(int(info["size"][0]), int(info["size"][1]))
		_grids = [
				Workers.begin(func() -> Array:
					var image: Image = _full_grid("base.bin", "fine_height.bin", Image.INTERPOLATE_BILINEAR, true)
					return [image, image.get_data().to_float32_array()]),
				Workers.begin(func() -> Array:
					var image: Image = _full_grid("ground.bin", "fine_ground.bin", Image.INTERPOLATE_NEAREST, false)
					return [image, image.get_data().to_int32_array()]),
				Workers.begin(func() -> PackedByteArray:
					return _full_grid("cover.bin", "fine_cover.bin", Image.INTERPOLATE_BILINEAR, false).get_data()),
				Workers.begin(func() -> Image:
					var image: Image = _picture("tint.bin", false)
					image.resize(size.x, size.y, Image.INTERPOLATE_BILINEAR)
					return image)]
		if early and info.has("houses") and DisplayServer.get_name() != "headless":
			CountryTown.warm()
		_done = 1
	if _done == 1 and (wait or _grids.all(func(job: Workers.Job) -> bool: return job.is_done())):
		heights = _grids[0].result()[0]
		posts = _grids[0].result()[1]
		control = _grids[1].result()[0]
		words = _grids[1].result()[1]
		cover = _grids[2].result()
		tint = _grids[3].result()
		_grids.clear()
		_done = 2
		if not early or DisplayServer.get_name() == "headless":
			return
		var far: Array = [posts, words, tint, size]
		_far = Workers.begin(func() -> Dictionary: return GroundSquares.prepared(far[0], far[1], far[2], far[3]))
		if has_traffic():
			_roads = Workers.begin(_make_roads.bind(info["roads"], _height(), _bush(), _lines()))
		_lead = Workers.begin(_make_lead.bind(info["roads"], RegionMap._curve(info["trail"]), _height()))


func _height() -> Callable:
	var grid: PackedFloat32Array = posts
	var across: Vector2i = size
	return RegionMap.over_spans(func(at: Vector3) -> float: return RegionMap._height_in(grid, across, at.x, at.z), RoadDecks.spans(info["roads"]))


func _bush() -> Callable:
	var grid: PackedByteArray = cover
	var across: Vector2i = size
	return func(at: Vector3) -> float: return grid[RegionMap._nearest_in(across, at) * 4] / 255.0


## The trail and its shortcuts, new ones: a curve works out its points when it is first asked for them, and two
## cores must not ask the same.
func _lines() -> Array[Curve3D]:
	var lines: Array[Curve3D] = [RegionMap._curve(info["trail"])]
	for shortcut: Dictionary in info["shortcuts"]:
		lines.append(RegionMap._curve(shortcut["points"]))
	return lines


static func _make_roads(roads: Array, height: Callable, bush: Callable, lines: Array[Curve3D]) -> Dictionary:
	var net := RoadNet.new()
	net.build(roads, height)
	for line: Curve3D in lines:
		net.add_crossings(line.get_baked_points())
	var stages: Workers.Job = Workers.begin(_make_stages.bind(net, height, bush, lines))
	var judged: Dictionary = RoadMarkings.judge(roads, height)
	var overtaking := TrafficOvertaking.new()
	overtaking.setup(net, roads, height, judged)
	return {"net": net, "overtaking": overtaking, "stages": stages,
			"paint": RoadMarkings.gather(roads, height, net, judged) if DisplayServer.get_name() != "headless" else []}


static func _make_stages(net: RoadNet, height: Callable, bush: Callable, lines: Array[Curve3D]) -> Array[Dictionary]:
	var traffic := Traffic.new()
	traffic.net = net
	traffic.bush = bush
	traffic._height = height
	for line: Curve3D in lines:
		traffic.trails.append(line.get_baked_points())
	var found: Array[Dictionary] = BodaStages.places(traffic)
	traffic.free()
	return found


static func _make_lead(roads: Array, trail: Curve3D, height: Callable) -> NavNet:
	var net := NavNet.new()
	net.lead(roads, [trail] as Array[Curve3D], height)
	return net


func _json(file: String) -> Dictionary:
	var path: String = RegionMap.PLACES.path_join(id).path_join(file)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_error("RegionMap: failed to parse JSON Dictionary from %s" % path)
		return {}
	return parsed


## The baked grids are PNG pictures whose four colours are the four bytes of one post.
func _picture(file: String, as_floats: bool) -> Image:
	var image := Image.new()
	var error: Error = image.load_png_from_buffer(
			FileAccess.get_file_as_bytes(RegionMap.PLACES.path_join(id).path_join("map_data").path_join(file)))
	if error != OK:
		push_error("%s of %s is missing or damaged; is Git LFS installed?" % [file, id])
	assert(error == OK, "%s of %s is missing or damaged; is Git LFS installed?" % [file, id])
	if error != OK:
		return image
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	if as_floats:
		return Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RF, image.get_data())
	return image


## A coarse grid spread to one post a metre, with the exact blocks along the trail and roads laid over it.
func _full_grid(coarse: String, fine: String, how: Image.Interpolation, as_floats: bool) -> Image:
	var image: Image = _picture(coarse, as_floats)
	image.resize(size.x, size.y, how)
	var sheet: Image = _picture(fine, as_floats)
	var block: int = info["block"]
	var across: int = info["across"]
	@warning_ignore("integer_division")
	var columns: int = size.x / block
	var blocks: Array = info["blocks"]
	for n: int in blocks.size():
		var at: int = int(blocks[n])
		@warning_ignore("integer_division")
		image.blit_rect(sheet, Rect2i(Vector2i(n % across, n / across) * block, Vector2i(block, block)),
				Vector2i(at % columns, at / columns) * block)
	return image
