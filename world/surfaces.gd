class_name Surfaces
extends RefCounted
## The shared catalogue of ground types. Specs are cached, so treat them as read-only.

const FALLBACK: StringName = &"hardpack"

## id: [grip, sliding_grip, slip_scale, rolling_resistance, colour]
const _DATA: Dictionary = {
	&"hardpack": [0.85, 0.80, 1.0, 0.020, Color(0.56, 0.47, 0.36)],
	&"dry_rock": [0.80, 0.75, 1.0, 0.022, Color(0.50, 0.48, 0.45)],
	&"dry_murram": [0.70, 0.78, 1.3, 0.030, Color(0.66, 0.29, 0.16)],
	&"loose_dirt": [0.65, 0.82, 1.8, 0.060, Color(0.47, 0.33, 0.21)],
	&"gravel": [0.60, 0.85, 1.9, 0.055, Color(0.62, 0.59, 0.54)],
	&"grass": [0.55, 0.72, 1.5, 0.050, Color(0.33, 0.48, 0.18)],
	&"wet_rock": [0.50, 0.65, 1.0, 0.022, Color(0.28, 0.30, 0.33)],
	&"wet_murram": [0.42, 0.75, 1.8, 0.065, Color(0.42, 0.16, 0.09)],
	&"mud": [0.40, 0.80, 2.5, 0.120, Color(0.26, 0.17, 0.10)],
	&"snow": [0.30, 0.78, 2.0, 0.080, Color(0.90, 0.92, 0.96)],
}

## Made surfaces that only real maps have, same columns. Kept apart from ids(), which the test park
## lays out as strips.
const _PAVED: Dictionary = {
	&"tarmac": [0.95, 0.82, 0.8, 0.012, Color(0.22, 0.22, 0.23)],
}

static var _cache: Dictionary = {}


static func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(_DATA.keys())
	return result


static func paved_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(_PAVED.keys())
	return result


static func get_surface(id: StringName) -> SurfaceSpec:
	if not _DATA.has(id) and not _PAVED.has(id):
		push_warning("Unknown surface '%s', using %s" % [id, FALLBACK])
		id = FALLBACK
	if not _cache.has(id):
		var row: Array = _DATA[id] if _DATA.has(id) else _PAVED[id]
		var spec := SurfaceSpec.new()
		spec.id = id
		spec.grip = row[0]
		spec.sliding_grip = row[1]
		spec.slip_scale = row[2]
		spec.rolling_resistance = row[3]
		spec.color = row[4]
		_cache[id] = spec
	return _cache[id]
