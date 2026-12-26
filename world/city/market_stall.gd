class_name MarketStall

## A table under a cloth roof with something to sell on it. The customers' side is -Z; whoever
## sells stands at SELLER. The frame is one mesh, the goods another that is not drawn from afar.
## Both are built beforehand by the scripts in assets/market/source/, at a few levels of detail.

enum { TOMATOES, FRUIT, GREENS, FISH, CLOTHES }
const KINDS: int = 5
const SIZE := Vector2(2.6, 2.0) ## m of ground it takes, along the table and across
const SELLER := Vector3(0.0, 0.0, 0.76)
const BUYER := Vector3(0.75, 0.0, -0.93)
const COUNTER := Vector3(-0.12, 0.0, -0.85) ## where one stands to be served
const TOP: float = 0.82 ## m, of the table
const POLES := Vector2(1.15, 0.6) ## where its four poles stand, along the table and across
const CLOTHS: Array[Array] = [[Color(0.75, 0.16, 0.13), Color(0.90, 0.87, 0.80)], [Color(0.13, 0.33, 0.62), Color(0.90, 0.88, 0.82)],
	[Color(0.10, 0.45, 0.30), Color(0.88, 0.80, 0.40)], [Color(0.90, 0.58, 0.14), Color(0.85, 0.82, 0.75)]]
const SEEN: float = 220.0
const GOODS_SEEN: float = 55.0
## m up to which each level of detail is drawn.
const FRAME_LEVELS: Array[float] = [28.0, SEEN]
const GOODS_LEVELS: Array[float] = [8.0, 26.0, GOODS_SEEN]

static var _frames: Dictionary = {} # variant -> its levels
static var _goods: Dictionary = {} # kind -> its levels


## Begins to read everything a market needs, while the town round it is still being built.
static func warm() -> void:
	MarketAtlas.ask_for_pictures()
	for variant: int in CLOTHS.size():
		if not _frames.has(variant):
			for level: int in FRAME_LEVELS.size():
				MarketAtlas.ask(MarketAtlas.DIR + "frame_%d_%d" % [variant, level] + ".res")
	for kind: int in KINDS:
		if not _goods.has(kind):
			for level: int in GOODS_LEVELS.size():
				MarketAtlas.ask(MarketAtlas.DIR + "goods_%d_%d" % [kind, level] + ".res")


## What the n-th stall of a town sells.
static func sells(n: int) -> int:
	return (n * 7 + n / 5) % KINDS


## cloth picks what stands there: striped canvas, another one, a patched tarpaulin or iron sheets.
static func make(kind: int, cloth: int) -> StaticBody3D:
	var variant: int = posmod(cloth, CLOTHS.size())
	var stall := StaticBody3D.new()
	var near: float = 0.0
	var frames: Array = _levels(_frames, "frame_%d_%d", variant, FRAME_LEVELS.size())
	for level: int in frames.size():
		var shown: MeshInstance3D = _shown(stall, frames[level], near, FRAME_LEVELS[level])
		shown.set_surface_override_material(0, MarketAtlas.frame_material())
		shown.set_surface_override_material(1, MarketAtlas.cloth_material())
		near = FRAME_LEVELS[level]
	near = 0.0
	var goods: Array = _levels(_goods, "goods_%d_%d", kind, GOODS_LEVELS.size())
	for level: int in goods.size():
		_shown(stall, goods[level], near, GOODS_LEVELS[level]).material_override = MarketAtlas.goods_material()
		near = GOODS_LEVELS[level]
	var box := BoxShape3D.new()
	box.size = Vector3(2.3, 1.1, 1.0)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = 0.5
	stall.add_child(shape)
	return stall


static func _levels(kept: Dictionary, name: String, which: int, count: int) -> Array:
	if not kept.has(which):
		var levels: Array[Mesh] = []
		for level: int in count:
			levels.append(MarketAtlas.fetch(MarketAtlas.DIR + name % [which, level] + ".res"))
		kept[which] = levels
	return kept[which]


static func _shown(stall: Node3D, mesh: Mesh, from: float, to: float) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.visibility_range_begin = from
	shown.visibility_range_end = to
	stall.add_child(shown)
	return shown
