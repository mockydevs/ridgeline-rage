class_name BikeMechanicals
extends RefCounted
## Frame, engine or motor, radiators, exhaust, foot controls and guards.

const SINGLES: PackedStringArray = ["liquid_450", "small_air", "trail_air", "trials", "big_air", "two_stroke"]
const TWINS: PackedStringArray = ["twin_retro", "twin_modern"]
const AIR_COOLED: PackedStringArray = ["small_air", "trail_air", "trials", "big_air", "twin_retro", "v_twin"]
const LUGS: PackedStringArray = ["lug_front", "lug_low", "lug_rear", "lug_head"]
## How far out from the middle a high pipe runs to clear each engine's barrel and head.
const PIPE_SIDE: Dictionary = {"liquid_450": 0.120, "small_air": 0.108, "trail_air": 0.126, "trials": 0.104,
	"big_air": 0.146, "two_stroke": 0.112, "twin_retro": 0.146, "twin_modern": 0.140, "v_twin": 0.152}


## The engine drawn for this look. A chosen form that does not belong to the engine falls back to
## the automatic choice.
static func engine_form(look: BikeLook) -> String:
	if look.engine == "electric" or look.engine == "v_twin":
		return look.engine
	var twin: bool = look.engine == "parallel_twin"
	if (TWINS if twin else SINGLES).has(look.engine_form):
		return look.engine_form
	if twin:
		return "twin_retro" if look.exhaust == "high_twin" or look.tank == "teardrop" else "twin_modern"
	match look.exhaust:
		"expansion":
			return "two_stroke"
		"low_single":
			return "trials" if look.tank == "none" else "small_air"
		"high_twin":
			return "big_air"
	if look.frame == "backbone":
		return "small_air"
	if look.tank == "none":
		return "trials"
	if look.tank == "teardrop":
		return "big_air"
	return "trail_air" if look.frame == "cradle" else "liquid_450"


static func engine_part(look: BikeLook) -> String:
	var form: String = engine_form(look)
	return "engine_single" if form == "liquid_450" else "engine_" + form


static func is_air_cooled(look: BikeLook) -> bool:
	return AIR_COOLED.has(engine_form(look))


static func _mount(look: BikeLook, at: BikeLayout, name: String) -> Vector3:
	return BikeSculpt.mount(engine_part(look), name, at)


# --- frame -----------------------------------------------------------------------------------

## Catmull-Rom through the points, finely, whatever the detail level: what the tubes follow and
## what mounts and brackets reach for.
static func _dense(points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	var last: int = points.size() - 1
	for i: int in last:
		for k: int in 8:
			out.append(points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)], points[mini(i + 2, last)], k / 8.0))
	out.append(points[last])
	return out


static func _nearest(samples: PackedVector3Array, to: Vector3, side: float) -> Vector3:
	var best: Vector3 = to
	var found: float = INF
	for p: Vector3 in samples:
		if p.x * side < -0.01:
			continue
		var d: float = p.distance_squared_to(to)
		if d < found:
			found = d
			best = p
	return best


## One frame tube; its line is remembered in samples so that other things can bolt to it.
static func _run(kit: MeshKit, mat: Material, samples: PackedVector3Array, points: PackedVector3Array,
		radius: float, steps: int = 5) -> void:
	var path: PackedVector3Array = kit.curve(points, steps - 1) if points.size() > 2 else points
	kit.tube(mat, path, PackedFloat32Array([radius]), 9)
	samples.append_array(_dense(points))


## A weld bead round a tube end.
static func _weld(kit: MeshKit, mat: Material, at: Vector3, along: Vector3, radius: float) -> void:
	if kit.detail > 0:
		return
	var n: Vector3 = along.normalized()
	var u: Vector3 = n.cross(Vector3.RIGHT if absf(n.x) < 0.9 else Vector3.UP).normalized()
	var v: Vector3 = n.cross(u)
	var ring := PackedVector3Array()
	for i: int in 10:
		var a: float = TAU * i / 9.0
		ring.append(at + (u * cos(a) + v * sin(a)) * radius)
	kit.tube(mat, ring, PackedFloat32Array([0.0038]), 4)


## A flat strap between two points, thin across the bike, as engine hangers and brackets are cut.
static func _strap(kit: MeshKit, mat: Material, a: Vector3, b: Vector3, half_a: float, half_b: float,
		thick: float = 0.007) -> void:
	var d: Vector3 = b - a
	var w: Vector3 = Vector3(0, d.z, -d.y).normalized()
	if w.is_zero_approx():
		w = Vector3.UP
	var x := Vector3(thick * 0.5, 0, 0)
	var rings: Array[PackedVector3Array] = []
	for end: Array in [[a - d.normalized() * half_a * 0.8, half_a * 0.6], [a, half_a], [b, half_b], [b + d.normalized() * half_b * 0.6, half_b * 0.6]]:
		var c: Vector3 = end[0]
		var h: float = end[1]
		rings.append(PackedVector3Array([c + w * h + x, c - w * h + x, c - w * h - x, c + w * h - x]))
	kit.loft(mat, rings)


## A side view outline of (z, y) points cut from plate, centred at x.
static func _plate(kit: MeshKit, mat: Material, outline: PackedVector2Array, x: float, thick: float) -> void:
	kit.prism(mat, outline, Vector3(x - thick * 0.5, 0, 0), Basis(Vector3.BACK, Vector3.UP, Vector3.RIGHT), thick)


static func frame(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var paint: Material = BikeMaterials.role(&"frame")
	var head_top: Vector3 = at.steer_point(at.head_top_y)
	var head_bottom: Vector3 = at.steer_point(at.head_bottom_y)
	var p: Vector3 = at.pivot
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var h: float = at.seat_height
	var b: Vector3 = at.rear_axle
	var rail_y: float = h - 0.14
	var lug_front: Vector3 = _mount(look, at, "lug_front")
	var lug_low: Vector3 = _mount(look, at, "lug_low")
	var engine_top: float = _mount(look, at, "top").y
	var samples := PackedVector3Array()
	var up_tube: Vector3 = (head_top - head_bottom).normalized()

	# Steering head with its bearing seats.
	kit.rod(paint, head_bottom - up_tube * 0.004, head_top + up_tube * 0.004, 0.034, 18)
	for end: Array in [[head_bottom, up_tube], [head_top, -up_tube]]:
		var seat: Vector3 = end[0] + (end[1] as Vector3) * 0.008
		if kit.detail < 2:
			kit.disc(paint, seat, up_tube, 0.041, 0.016, 18)

	var split := Vector3(0, minf(lug_front.y - 0.03, e.y + 0.05), minf(lug_front.z - 0.062, e.z - 0.235 * s))
	var down_from: Vector3 = head_bottom + up_tube * 0.03
	var low_y: float = lug_low.y - 0.050
	var x_low: float = 0.074 * s
	var has_downtube: bool = look.frame != "trellis" or look.engine != "parallel_twin"

	if has_downtube:
		var single: bool = look.frame == "backbone" or look.frame == "trellis"
		var radius: float = 0.022 if single else 0.025
		var foot: Vector3 = lug_front + Vector3(-lug_front.x, -0.01, -0.045) if single else split
		var mid: Vector3 = down_from.lerp(foot, 0.5) + Vector3(0, 0, -0.012)
		_run(kit, paint, samples, PackedVector3Array([down_from, mid, foot]), radius)
		_weld(kit, paint, down_from.lerp(mid, 0.12), mid - down_from, radius + 0.001)
		# Folded gusset between head and downtube.
		var g0: Vector3 = head_bottom + up_tube * 0.075
		var g1: Vector3 = down_from.lerp(mid, 0.42)
		var g2: Vector3 = down_from + Vector3(0, -0.01, 0)
		_plate(kit, paint, PackedVector2Array([Vector2(g0.z + 0.02, g0.y), Vector2(g1.z + 0.012, g1.y), Vector2(g2.z, g2.y)]), 0.0, 0.012)

	# The downtube splits into a pair of rails that pass under the engine.
	if look.frame == "perimeter" or look.frame == "cradle":
		for side: float in [-1.0, 1.0]:
			var x := Vector3(side, 0, 0)
			var front := Vector3(side * x_low, low_y + 0.005, e.z - 0.15 * s)
			_run(kit, paint, samples, PackedVector3Array([split + x * 0.014 + Vector3(0, 0.03, -0.004),
				split + x * (x_low * 0.72) + Vector3(0, -0.055, 0.012), front,
				Vector3(side * x_low, low_y, e.z + 0.10 * s), Vector3(side * 0.10, p.y - 0.110, p.z - 0.062),
				p + Vector3(side * 0.126, -0.090, -0.035)]), 0.0175)
			_weld(kit, paint, split + x * 0.012 + Vector3(0, 0.022, -0.004), Vector3(side * 0.3, -1, 0.1), 0.019)
		kit.rod(paint, Vector3(-x_low, low_y, e.z + 0.02 * s), Vector3(x_low, low_y, e.z + 0.02 * s), 0.011, 8)

	var head_neck: Vector3 = head_top - up_tube * 0.035
	# A trials bike has no tank to hide a wide frame: its spars are slim and run behind the side
	# covers, low over the little engine, with only a light subframe for the seat and fender.
	var trials: bool = look.frame == "perimeter" and look.tank == "none"
	match look.frame:
		"perimeter" when trials:
			var cast: Material = BikeMaterials.cast()
			var start: Vector3 = at.steer_point(at.head_bottom_y + 0.012)
			# The top of the side cover: the spar drops to it close behind the head and follows it.
			var cover_y: float = h - 0.052
			var cover_z: float = e.z - 0.19 * s
			for side: float in [-1.0, 1.0]:
				var spar := PackedVector3Array([start + Vector3(side * 0.024, 0, 0.012),
					Vector3(side * 0.050, lerpf(start.y, cover_y, 0.62), lerpf(start.z, cover_z, 0.55)),
					Vector3(side * 0.072, cover_y + 0.012, cover_z), Vector3(side * 0.076, cover_y - 0.008, lerpf(cover_z, p.z, 0.5)),
					Vector3(side * 0.082, cover_y - 0.050, p.z - 0.075), Vector3(side * 0.100, p.y + 0.085, p.z - 0.030),
					Vector3(side * 0.128, p.y + 0.035, p.z - 0.012)])
				_beam(kit, cast, kit.curve(spar, 5), 0.012, 0.026, 0.020)
				samples.append_array(_dense(spar))
				_weld(kit, cast, spar[0] + Vector3(side * 0.008, -0.004, 0.012), spar[1] - spar[0], 0.018)
			kit.rod(cast, Vector3(-0.080, cover_y - 0.046, p.z - 0.080), Vector3(0.080, cover_y - 0.046, p.z - 0.080), 0.012, 10)
			# A web ties head, spars and downtube into one triangle.
			_plate(kit, cast, PackedVector2Array([Vector2(start.z + 0.012, start.y + 0.030), Vector2(lerpf(start.z, cover_z, 0.45), lerpf(start.y, cover_y, 0.52)),
				Vector2(lerpf(start.z, split.z, 0.30) + 0.008, lerpf(start.y, split.y, 0.30))]), 0.0, 0.030)
		"perimeter":
			var cast: Material = BikeMaterials.cast()
			var start: Vector3 = at.steer_point(minf(at.head_top_y - 0.055, h + 0.015))
			for side: float in [-1.0, 1.0]:
				# Out round the head, back past the barrel and down into the pivot casting.
				var spar := PackedVector3Array([start + Vector3(side * 0.028, 0, 0.012),
					Vector3(side * 0.098, h - 0.060, lerpf(start.z, p.z, 0.24)),
					Vector3(side * 0.120, h - 0.115, lerpf(start.z, p.z, 0.52)),
					Vector3(side * 0.126, h - 0.220, p.z - 0.085),
					Vector3(side * 0.128, p.y + 0.150, p.z - 0.028), Vector3(side * 0.128, p.y + 0.095, p.z - 0.012)])
				_beam(kit, cast, kit.curve(spar, 5), 0.017, 0.038, 0.026)
				samples.append_array(_dense(spar))
				_weld(kit, cast, spar[0] + Vector3(side * 0.012, -0.004, 0.012), spar[1] - spar[0], 0.026)
			kit.rod(cast, Vector3(-0.118, h - 0.205, p.z - 0.092), Vector3(0.118, h - 0.205, p.z - 0.092), 0.017, 10)
		"cradle":
			var over := Vector3(0, clampf(engine_top + 0.055, h - 0.12, h - 0.045), at.seat_front_z - 0.07)
			var back := Vector3(0, rail_y - 0.005, p.z - 0.07)
			_run(kit, paint, samples, PackedVector3Array([head_neck, over, back]), 0.027, 7)
			_weld(kit, paint, head_neck.lerp(over, 0.12), over - head_neck, 0.028)
			_strap(kit, paint, head_neck.lerp(over, 0.3), down_from.lerp(split, 0.12), 0.026, 0.022, 0.010)
			for side: float in [-1.0, 1.0]:
				_run(kit, paint, samples, PackedVector3Array([back + Vector3(side * 0.018, 0.0, -0.02), Vector3(side * 0.082, rail_y - 0.07, p.z - 0.040),
					Vector3(side * 0.118, p.y + 0.165, p.z - 0.030), p + Vector3(side * 0.128, 0.11, -0.014)]), 0.0185)
				_weld(kit, paint, back + Vector3(side * 0.03, -0.012, -0.012), Vector3(side, -1, 0.3), 0.020)
		"trellis":
			var cross_z: float = lerpf(head_top.z, p.z, 0.70)
			for side: float in [-1.0, 1.0]:
				var x := Vector3(side, 0, 0)
				var upper := PackedVector3Array([head_neck + x * 0.032, Vector3(side * 0.098, lerpf(head_neck.y, rail_y, 0.45), lerpf(head_top.z, p.z, 0.34)),
					Vector3(side * 0.118, rail_y - 0.035, cross_z), Vector3(side * 0.128, p.y + 0.165, p.z - 0.026)])
				var lower := PackedVector3Array([head_bottom + up_tube * 0.02 + x * 0.032, Vector3(side * 0.128, maxf(e.y + 0.31 * s, head_bottom.y - 0.19), lerpf(head_top.z, p.z, 0.30)),
					Vector3(side * 0.136, maxf(e.y + 0.20 * s, p.y + 0.14), lerpf(head_top.z, p.z, 0.68)), Vector3(side * 0.128, p.y + 0.095, p.z - 0.030)])
				for i: int in 3:
					for tube: Array in [[upper[i], upper[i + 1], 0.0160], [lower[i], lower[i + 1], 0.0160], [upper[i], lower[i + 1], 0.0125], [upper[i + 1], lower[i + 1], 0.0125]]:
						var a: Vector3 = tube[0]
						var z: Vector3 = tube[1]
						if kit.detail < 2 or tube[2] > 0.015:
							kit.rod(paint, a, z, tube[2], 10)
						samples.append_array(PackedVector3Array([a, a.lerp(z, 0.25), a.lerp(z, 0.5), a.lerp(z, 0.75), z]))
					_weld(kit, paint, upper[i + 1].lerp(upper[i], 0.1), upper[i] - upper[i + 1], 0.0165)
					_weld(kit, paint, lower[i + 1].lerp(lower[i], 0.1), lower[i] - lower[i + 1], 0.0165)
			kit.rod(paint, Vector3(-0.118, rail_y - 0.035, cross_z), Vector3(0.118, rail_y - 0.035, cross_z), 0.014, 8)
		"backbone":
			var over := Vector3(0, clampf(engine_top + 0.065, h - 0.14, h - 0.07), at.seat_front_z - 0.06)
			var back := Vector3(0, over.y - 0.035, p.z - 0.035)
			var spine := PackedVector3Array([head_top.lerp(head_bottom, 0.42), over, back])
			_beam(kit, paint, kit.curve(spine, 8), 0.028, 0.050, 0.038)
			samples.append_array(_dense(spine))
			for side: float in [-1.0, 1.0]:
				# Pressed steel side plates round the swingarm pivot, and the tubes down to them.
				_plate(kit, paint, PackedVector2Array([Vector2(p.z - 0.055, p.y + 0.09), Vector2(p.z + 0.01, p.y + 0.13),
					Vector2(p.z + 0.045, p.y + 0.05), Vector2(p.z + 0.040, p.y - 0.05), Vector2(p.z - 0.035, p.y - 0.085),
					Vector2(p.z - 0.075, p.y - 0.045)]), side * 0.117, 0.008)
				_run(kit, paint, samples, PackedVector3Array([back + Vector3(side * 0.016, -0.01, -0.03), Vector3(side * 0.085, back.y - 0.055, p.z - 0.02),
					Vector3(side * 0.114, p.y + 0.17, p.z - 0.022), p + Vector3(side * 0.117, 0.03, -0.01)]), 0.019)
				for spot: Vector2 in [Vector2(-0.045, -0.055), Vector2(-0.03, 0.09)]:
					kit.bolt(BikeMaterials.alloy(), p + Vector3(side * 0.1215, spot.y, spot.x), Vector3(side, 0, 0), 0.008)
				samples.append(p + Vector3(side * 0.115, -0.05, -0.05))

	if trials:
		for side: float in [-1.0, 1.0]:
			_plate(kit, BikeMaterials.cast(), PackedVector2Array([Vector2(p.z - 0.035, p.y + 0.062), Vector2(p.z + 0.018, p.y + 0.052),
				Vector2(p.z + 0.038, p.y), Vector2(p.z + 0.010, p.y - 0.060), Vector2(p.z - 0.048, p.y - 0.108),
				Vector2(p.z - 0.082, p.y - 0.092), Vector2(p.z - 0.040, p.y - 0.020)]), side * 0.132, 0.010)
			for spot: Vector2 in [Vector2(0.0, 0.0), Vector2(-0.058, -0.088), Vector2(-0.015, 0.042)]:
				kit.bolt(BikeMaterials.alloy(), p + Vector3(side * 0.137, spot.y, spot.x), Vector3(side, 0, 0), 0.009 if spot == Vector2.ZERO else 0.007)
				samples.append(p + Vector3(side * 0.128, spot.y, spot.x))
	elif look.frame != "backbone":
		if kit.detail < 2:
			BikeSculpt.add(kit, "frame_pivot", at, {"frame_cast": "cast" if look.frame == "perimeter" else "frame"})
		for side: float in [-1.0, 1.0]:
			for spot: Vector2 in [Vector2(-0.012, 0.165), Vector2(-0.058, -0.095), Vector2(-0.035, -0.04), Vector2(-0.02, 0.06)]:
				samples.append(p + Vector3(side * 0.126, spot.y, spot.x))

	# The engine hangs from the frame: a pair of plates from every mounting boss to the nearest tube.
	for name: String in ([] if kit.detail > 1 else Array(LUGS)):
		var lug: Vector3 = _mount(look, at, name)
		for side: float in [-1.0, 1.0]:
			var boss := Vector3(side * (lug.x + 0.005), lug.y, lug.z)
			var on_frame: Vector3 = _nearest(samples, boss, side)
			on_frame.x = side * maxf(absf(on_frame.x), 0.020)
			_strap(kit, paint, boss, on_frame, 0.022, 0.018)
			if kit.detail < 2:
				kit.disc(paint, boss, Vector3.RIGHT, 0.021, 0.009, 14)
				kit.disc(paint, on_frame, Vector3.RIGHT, 0.017, 0.009, 12)
			kit.bolt(BikeMaterials.alloy(), boss + Vector3(side * 0.0045, 0, 0), Vector3(side, 0, 0), 0.0085)
		if kit.detail == 0:
			kit.rod(BikeMaterials.dark_metal(), Vector3(-lug.x - 0.004, lug.y, lug.z), Vector3(lug.x + 0.004, lug.y, lug.z), 0.0055, 6)

	# Shock mount ears, carried from the frame sides.
	var top_mount: Vector3 = at.shock_top + Vector3(0, 0, -0.02)
	kit.rod(BikeMaterials.dark_metal(), top_mount + Vector3(-0.055, 0, 0), top_mount + Vector3(0.055, 0, 0), 0.014, 10)
	for side: float in ([] if kit.detail > 1 else [-1.0, 1.0]):
		var ear: Vector3 = top_mount + Vector3(side * 0.050, 0, 0)
		_strap(kit, paint, ear, _nearest(samples, ear + Vector3(side * 0.06, 0.02, -0.03), side), 0.022, 0.020, 0.010)

	if trials:
		for side: float in [-1.0, 1.0]:
			var from: Vector3 = _nearest(samples, Vector3(side * 0.07, h - 0.15, p.z - 0.10), side)
			var back := Vector3(side * 0.042, h - 0.072, b.z - 0.08)
			kit.tube(paint, kit.curve(PackedVector3Array([from, Vector3(side * 0.052, h - 0.072, p.z + 0.09), back,
				Vector3(side * 0.034, h - 0.094, b.z + 0.03)]), 5), PackedFloat32Array([0.0095]), 8)
			var foot: Vector3 = _nearest(samples, p + Vector3(side * 0.11, 0.05, 0.0), side)
			var meet: Vector3 = Vector3(side * 0.046, h - 0.074, lerpf(p.z, back.z, 0.62))
			kit.tube(paint, PackedVector3Array([foot, foot.lerp(meet, 0.3) + Vector3(side * 0.006, 0, 0), meet]), PackedFloat32Array([0.0085]), 8)
			_weld(kit, paint, meet.lerp(foot, 0.04), meet - foot, 0.0095)
		for z: float in [p.z + 0.10, b.z - 0.09]:
			kit.rod(paint, Vector3(-0.052, h - 0.074, z), Vector3(0.052, h - 0.074, z), 0.008, 8)
	# Subframe: two rails under the seat, two stays, cross braces.
	for side: float in ([] if trials else [-1.0, 1.0]):
		var x := Vector3(side, 0, 0)
		var from: Vector3 = _nearest(samples, Vector3(side * 0.09, rail_y, p.z - 0.085), side)
		var rear := Vector3(side * 0.092, h - 0.098, b.z - 0.11)
		var tail := Vector3(side * 0.072, h - 0.092, b.z + 0.03)
		kit.tube(paint, kit.curve(PackedVector3Array([from, Vector3(side * 0.098, h - 0.112, p.z + 0.07), rear, tail]), 5), PackedFloat32Array([0.0145]), 10)
		var foot: Vector3 = _nearest(samples, p + Vector3(side * 0.12, 0.12, -0.01), side)
		var meet := Vector3(side * 0.093, h - 0.104, lerpf(p.z, rear.z, 0.82))
		kit.tube(paint, PackedVector3Array([foot, foot.lerp(meet, 0.12) + x * 0.002, meet]), PackedFloat32Array([0.0130]), 10)
		_weld(kit, paint, foot.lerp(meet, 0.05), meet - foot, 0.0140)
		_weld(kit, paint, meet.lerp(foot, 0.05), meet - foot, 0.0140)
		if kit.detail < 2:
			_strap(kit, paint, meet.lerp(foot, 0.14), Vector3(side * 0.094, h - 0.106, meet.z - 0.09), 0.012, 0.016, 0.005)
	for z: float in ([] if trials or kit.detail > 1 else [p.z + 0.09, b.z - 0.11]):
		kit.rod(paint, Vector3(-0.096, h - 0.108, z), Vector3(0.096, h - 0.108, z), 0.011, 8)
	kit.rod(BikeMaterials.alloy(), p + Vector3(-0.134, 0, 0), p + Vector3(0.134, 0, 0), 0.0145, 10)


# --- engine ----------------------------------------------------------------------------------

## Where each header pipe leaves the engine: the first is the one on the right.
static func exhaust_ports(look: BikeLook, at: BikeLayout) -> PackedVector3Array:
	if look.engine == "electric":
		return PackedVector3Array()
	var ports := PackedVector3Array([_mount(look, at, "port")])
	if look.engine != "single":
		ports.append(_mount(look, at, "port2"))
	return ports


static func engine(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var form: String = engine_form(look)
	var swap: Dictionary = {}
	if form == "liquid_450" and look.engine_finish == "bronze":
		swap = {"magnesium": "bronze"}
	BikeSculpt.add(kit, engine_part(look), at, swap)
	if form == "liquid_450" or form == "two_stroke" or form == "twin_modern":
		_radiators(kit, look, at)
	elif form == "big_air":
		_oil_cooler(kit, look, at)


static func _radiators(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var y: float = at.head_bottom_y - 0.1
	var fins: Material = BikeMaterials.alloy()
	# Behind sculpted shrouds they sit low enough to stay covered.
	if not BikeSculpt.pick(&"tank", look).is_empty():
		y = at.seat_height - 0.12
		fins = BikeMaterials.dark_metal()
	var z: float = at.steer_point(y).z + 0.12
	for side: float in [-1.0, 1.0]:
		var c := Vector3(side * 0.099, y, z)
		var basis := Basis(Vector3.RIGHT, at.rake * 0.6)
		kit.box(BikeMaterials.dark_metal(), c, Vector3(0.095, 0.21, 0.045), basis, 0.008)
		if kit.detail == 0:
			for i: int in 7:
				kit.box(fins, c + basis * Vector3(0, -0.075 + 0.025 * i, -0.0215), Vector3(0.082, 0.006, 0.006), basis, 0.002)
		kit.tube(BikeMaterials.hose(), kit.curve(PackedVector3Array([c + Vector3(-side * 0.02, -0.11, 0.0),
			Vector3(side * 0.09, at.engine_centre.y + 0.19, z + 0.03), at.engine_centre + Vector3(side * 0.07, 0.13, -0.13)]), 4),
			PackedFloat32Array([0.016]), 8)


## The finned cooler of the big single, bracketed to the downtube low beside its oil outlets.
static func _oil_cooler(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var e: Vector3 = at.engine_centre
	var y: float = e.y + 0.17 * at.engine_scale
	# Where the downtube is at this height: the line from its foot to the head.
	var head: Vector3 = at.steer_point(at.head_bottom_y)
	var foot := Vector3(0, e.y + 0.04, e.z - 0.235 * at.engine_scale)
	var along: Vector3 = (head - foot).normalized()
	var tube: Vector3 = foot + along * ((y - foot.y) / along.y)
	tube.z -= 0.010
	var basis := Basis(Vector3.RIGHT, at.rake * 0.7)
	var c: Vector3 = tube + Vector3(0, 0, -0.048)
	kit.box(BikeMaterials.dark_metal(), c, Vector3(0.136, 0.085, 0.030), basis, 0.008)
	for side: float in [-1.0, 1.0]:
		kit.box(BikeMaterials.alloy(), c + basis * Vector3(side * 0.075, 0, 0), Vector3(0.020, 0.094, 0.038), basis, 0.007)
		# A bracket each side from the end tank to a clamp round the tube.
		for dy: float in [-0.028, 0.028]:
			_strap(kit, BikeMaterials.dark_metal(), c + basis * Vector3(side * 0.055, dy, 0.016), tube + along * dy + Vector3(side * 0.024, 0, -0.008), 0.009, 0.009, 0.010)
	for dy: float in [-0.028, 0.028]:
		kit.disc(BikeMaterials.dark_metal(), tube + along * dy, along, 0.031, 0.016, 16)
		for side: float in [-1.0, 1.0]:
			kit.bolt(BikeMaterials.alloy(), c + basis * Vector3(side * 0.075, dy, -0.019), basis * Vector3.FORWARD, 0.006)
	if kit.detail == 0:
		for i: int in 8:
			kit.box(BikeMaterials.alloy(), c + basis * Vector3(0, -0.034 + 0.0097 * i, -0.017), Vector3(0.126, 0.0032, 0.006), basis, 0.0)
	for line: Array in [["oil_a", -0.028], ["oil_b", 0.022]]:
		var from: Vector3 = _mount(look, at, line[0])
		var to: Vector3 = c + basis * Vector3(0.085, line[1], 0.0)
		var path := PackedVector3Array([from, from + Vector3(0.022, 0.004, -0.035), to + Vector3(0.020, -0.004, 0.012), to])
		kit.tube(BikeMaterials.painted_metal(Color(0.3, 0.31, 0.33)), kit.curve(path, 6), PackedFloat32Array([0.0085]), 8)
		for end: int in [0, 3]:
			var dir: Vector3 = (path[1 if end == 0 else 2] - path[end]).normalized()
			kit.rod(BikeMaterials.alloy(), path[end], path[end] + dir * 0.022, 0.0115, 8)


# --- exhaust ---------------------------------------------------------------------------------

static func exhaust(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if look.exhaust == "none" or look.engine == "electric":
		return
	var form: String = engine_form(look)
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var p: Vector3 = at.pivot
	var b: Vector3 = at.rear_axle
	var high: float = at.seat_height - 0.17
	var xr: float = PIPE_SIDE[form]
	var port: Vector3 = _mount(look, at, "port")
	var aim: Vector3 = (_mount(look, at, "port_out") - port).normalized()
	var two: bool = look.engine != "single"
	var port2 := Vector3.INF
	var aim2 := Vector3.ZERO
	if two:
		port2 = _mount(look, at, "port2")
		aim2 = (_mount(look, at, "port2_out") - port2).normalized()

	# Scramblers and travel bikes wear a drilled metal shield; dirt bikes a plain black one.
	var leg_plate: bool = look.exhaust == "high_twin" or look.tank == "adventure" or look.tank == "rally"
	match look.exhaust:
		"high_single":
			var path: PackedVector3Array = _high_path(at, port, aim, xr)
			# Under the deep sides of an adventure tank rather than into them.
			if look.tank == "adventure":
				for i: int in [3, 4]:
					path[i] += Vector3(0, -0.045, 0)
			_header(kit, path, 0.021, port)
			_heat_guard(kit, path, 1.0, 0.021, leg_plate)
			_can(kit, at, "exhaust_enduro", path[path.size() - 1], Vector3(0.150, high + 0.015, b.z + 0.07), 0.050, 1.0)
			if two:
				_join(kit, look, at, port2, aim2, path)
		"high_twin":
			var path: PackedVector3Array = _high_path(at, port, aim, xr)
			_header(kit, path, 0.020, port)
			_heat_guard(kit, path, 1.0, 0.020, leg_plate)
			_can(kit, at, "exhaust_road", path[path.size() - 1], Vector3(0.158, high + 0.01, b.z + 0.10), 0.042, 1.0)
			var left: PackedVector3Array
			if look.engine == "parallel_twin":
				left = _high_path(at, port2, aim2, -xr)
				_header(kit, left, 0.020, port2)
			else:
				# One head, or a V: the second pipe crosses behind the engine to the left can.
				var start: Vector3 = port2 if two else path[path.size() - 3]
				left = PackedVector3Array([start])
				if two:
					left.append_array(PackedVector3Array([port2 + aim2 * 0.055, Vector3(0.11, p.y + 0.21, p.z - 0.05)]))
				left.append_array(PackedVector3Array([Vector3(0.0, p.y + 0.235, p.z + 0.02), Vector3(-0.11, high - 0.085, p.z + 0.08),
					Vector3(-0.135, high - 0.07, p.z + 0.14)]))
				_header(kit, left, 0.019, port2 if two else Vector3.INF)
			_heat_guard(kit, left, -1.0, 0.020, leg_plate)
			_can(kit, at, "exhaust_road", left[left.size() - 1], Vector3(-0.158, high + 0.01, b.z + 0.10), 0.042, -1.0)
		"low_single":
			# Inside the trials bike's side covers until it is below them.
			var path: PackedVector3Array = _low_path(at, port, aim, look.tank == "none")
			_header(kit, path, 0.0195, port)
			_can(kit, at, "exhaust_road", path[path.size() - 1], Vector3(0.190, b.y + 0.085, b.z + 0.05), 0.040, 1.0)
			if two:
				_join(kit, look, at, port2, aim2, path)
		"expansion":
			var xe: float = xr + 0.012
			var path := PackedVector3Array([port, port + aim * 0.055,
				Vector3(0.082, minf(port.y - 0.04, e.y + 0.105), minf(port.z - 0.085, e.z - 0.245 * s)),
				Vector3(xe + 0.006, e.y + 0.125, e.z - 0.200 * s), Vector3(xe, e.y + 0.180, e.z - 0.090 * s),
				Vector3(xe - 0.018, maxf(e.y + 0.230, p.y + 0.20), e.z + 0.05 * s),
				Vector3(xe - 0.022, maxf(e.y + 0.265, p.y + 0.24), p.z - 0.015), Vector3(0.115, high - 0.050, p.z + 0.11)])
			_chamber(kit, path, port)
			_heat_guard(kit, path, 1.0, 0.023, leg_plate, 0.60, 0.80)
			_can(kit, at, "exhaust_enduro", path[path.size() - 1], Vector3(0.138, high + 0.012, b.z + 0.08), 0.036, 1.0)
			if two:
				_join(kit, look, at, port2, aim2, path)


## From a port, forward and down, then back beside the barrel, inside the rider's legs. x is how
## far out it runs, negative for the left side.
static func _high_path(at: BikeLayout, port: Vector3, aim: Vector3, x: float) -> PackedVector3Array:
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var p: Vector3 = at.pivot
	var high: float = at.seat_height - 0.17
	var side: float = signf(x)
	var w: float = absf(x)
	var turn: float = maxf(port.y - 0.035, e.y + 0.14 * s)
	return PackedVector3Array([port, port + aim * 0.055,
		Vector3(side * maxf(w - 0.022, 0.092), turn, minf(port.z - 0.06, e.z - 0.205 * s)),
		Vector3(side * w, e.y + 0.165 * s, e.z - 0.095 * s),
		Vector3(side * (w - 0.006), e.y + 0.190 * s, e.z + 0.05 * s),
		Vector3(side * minf(w, 0.122), maxf(e.y + 0.21 * s, p.y + 0.215), p.z - 0.035),
		Vector3(side * 0.130, high - 0.085, p.z + 0.085), Vector3(side * 0.138, high - 0.065, p.z + 0.14)])


## Down beside the front of the engine, along under it and back below the pegs.
static func _low_path(at: BikeLayout, port: Vector3, aim: Vector3, tucked: bool) -> PackedVector3Array:
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var p: Vector3 = at.pivot
	var low: float = maxf(e.y - 0.145 * s, 0.205)
	return PackedVector3Array([port, port + aim * 0.05,
		Vector3(0.062 if tucked else 0.096, e.y + 0.022, minf(port.z - 0.02, e.z - 0.178 * s) - (0.015 if tucked else 0.0)),
		Vector3(0.162 if tucked else 0.158, e.y - (0.060 if tucked else 0.095) * s, e.z - 0.150 * s),
		Vector3(0.180, low, e.z - 0.05 * s), Vector3(0.182, low + 0.008, e.z + 0.12 * s),
		Vector3(0.176, maxf(low + 0.03, at.rear_radius - 0.03), p.z + 0.05), Vector3(0.175, at.rear_radius + 0.005, p.z + 0.15)])


static func _header(kit: MeshKit, path: PackedVector3Array, radius: float, port: Vector3) -> void:
	var pipe: Material = BikeMaterials.exhaust_steel()
	kit.heat_origin = port
	var smooth: PackedVector3Array = kit.curve(path, 5)
	kit.tube(pipe, smooth, PackedFloat32Array([radius]), 10)
	if kit.detail == 0:
		# Weld beads where the bent sections are joined.
		for k: int in ([2] if path.size() < 6 else [2, 4]):
			var i: int = k * (smooth.size() - 1) / (path.size() - 1)
			var d: Vector3 = (smooth[i + 1] - smooth[i - 1]).normalized()
			kit.rod(pipe, smooth[i] - d * 0.0035, smooth[i] + d * 0.0035, radius * 1.09, 14)
	kit.heat_origin = Vector3.INF
	if port != Vector3.INF and kit.detail < 2:
		var d: Vector3 = (path[1] - path[0]).normalized()
		kit.disc(BikeMaterials.chrome(), path[0] + d * 0.012, d, radius + 0.007, 0.016, 18)


## The second port of a twin, or a V's rear head, piped down and into the first pipe.
static func _join(kit: MeshKit, look: BikeLook, at: BikeLayout, port2: Vector3, aim2: Vector3,
		first: PackedVector3Array) -> void:
	var e: Vector3 = at.engine_centre
	var meet: Vector3 = first[3]
	var path := PackedVector3Array([port2, port2 + aim2 * 0.05])
	if look.engine == "v_twin":
		meet = first[5]
		path.append_array(PackedVector3Array([Vector3(meet.x, at.pivot.y + 0.245, port2.z + 0.05), meet]))
	else:
		# Across the front of the frame, clear of the downtube.
		var z: float = minf(port2.z - 0.075, e.z - 0.285 * at.engine_scale)
		path.append_array(PackedVector3Array([Vector3(-0.045, e.y + 0.075, z + 0.01), Vector3(0.055, e.y + 0.055, z), meet]))
	_header(kit, path, 0.019, port2)


## A two stroke expansion chamber: header, swelling cone, belly, rear cone and stinger, welded up
## from short sections.
static func _chamber(kit: MeshKit, path: PackedVector3Array, port: Vector3) -> void:
	var steel: Material = BikeMaterials.exhaust_steel()
	var smooth: PackedVector3Array = kit.curve(path, 6)
	var lengths := PackedFloat32Array([0.0])
	for i: int in range(1, smooth.size()):
		lengths.append(lengths[i - 1] + smooth[i].distance_to(smooth[i - 1]))
	var total: float = lengths[lengths.size() - 1]
	var profile: Array[Vector2] = [Vector2(0.0, 0.022), Vector2(0.10, 0.026), Vector2(0.25, 0.048), Vector2(0.37, 0.051),
		Vector2(0.46, 0.043), Vector2(0.66, 0.019), Vector2(1.0, 0.014)]
	var radii := PackedFloat32Array()
	for i: int in smooth.size():
		radii.append(_along(profile, lengths[i] / total))
	kit.heat_origin = port
	kit.tube(steel, smooth, radii, 14)
	if kit.detail == 0:
		for t: float in [0.10, 0.18, 0.25, 0.37, 0.46, 0.56, 0.66, 0.84]:
			var i: int = 1
			while i < smooth.size() - 2 and lengths[i] < t * total:
				i += 1
			_weld(kit, BikeMaterials.dark_metal(), smooth[i], smooth[i + 1] - smooth[i - 1], radii[i] - 0.0019)
	kit.heat_origin = Vector3.INF
	kit.disc(BikeMaterials.chrome(), path[0] + (path[1] - path[0]).normalized() * 0.012, path[1] - path[0], 0.029, 0.016, 18)


static func _along(profile: Array[Vector2], t: float) -> float:
	for i: int in range(1, profile.size()):
		if t <= profile[i].x:
			return lerpf(profile[i - 1].y, profile[i].y, (t - profile[i - 1].x) / (profile[i].x - profile[i - 1].x))
	return profile[profile.size() - 1].y


## A curved shield standing off the outer face of a pipe where a leg can touch it, held on by two
## bolted tabs. Perforated ones show rows of slots.
static func _heat_guard(kit: MeshKit, path: PackedVector3Array, side: float, radius: float,
		perforated: bool = false, from_t: float = 0.52, to_t: float = 0.80) -> void:
	if kit.detail > 1:
		return
	var smooth: PackedVector3Array = _dense(path)
	var first: int = int(from_t * (smooth.size() - 1))
	var last: int = int(to_t * (smooth.size() - 1))
	var rings: Array[PackedVector3Array] = []
	var centres := PackedVector3Array()
	var outs := PackedVector3Array()
	var steps: int = 8
	for k: int in steps + 1:
		var i: int = first + (last - first) * k / steps
		var dir: Vector3 = (smooth[mini(i + 1, smooth.size() - 1)] - smooth[maxi(i - 1, 0)]).normalized()
		var out := Vector3(side, 0.25, 0)
		out = (out - dir * out.dot(dir)).normalized()
		var across: Vector3 = dir.cross(out).normalized()
		var wide: float = minf(1.05, 0.034 / radius) * (1.0 if k > 0 and k < steps else 0.72)
		var ring := PackedVector3Array()
		for j: int in 7:
			var a: float = lerpf(-wide, wide, j / 6.0)
			ring.append(smooth[i] + (out * cos(a) + across * sin(a)) * (radius + 0.0125))
		for j: int in 7:
			var a: float = lerpf(wide, -wide, j / 6.0)
			ring.append(smooth[i] + (out * cos(a) + across * sin(a)) * (radius + 0.0085))
		rings.append(ring)
		centres.append(smooth[i])
		outs.append(out)
	kit.loft(BikeMaterials.alloy() if perforated else BikeMaterials.matte(), rings)
	for k: int in [1, steps - 1]:
		kit.rod(BikeMaterials.dark_metal(), centres[k] + outs[k] * radius * 0.9, centres[k] + outs[k] * (radius + 0.012), 0.008, 8)
		kit.bolt(BikeMaterials.chrome(), centres[k] + outs[k] * (radius + 0.013), outs[k], 0.0062)
	if kit.detail > 0:
		return
	for k: int in range(2, steps - 1):
		var dir: Vector3 = (centres[k + 1] - centres[k - 1]).normalized()
		var across: Vector3 = dir.cross(outs[k]).normalized()
		for a: float in ([-0.55, 0.0, 0.55] if perforated else [0.0]):
			var n: Vector3 = outs[k] * cos(a) + across * sin(a)
			kit.box(BikeMaterials.hose(), centres[k] + n * (radius + 0.0127),
				Vector3(0.0062, 0.0012, 0.016) if perforated else Vector3(0.008, 0.0012, 0.013),
				Basis(n.cross(dir).normalized(), n, dir).orthonormalized(), 0.0)


## A silencer laid from the end of its pipe, with a strap hanger to the subframe.
static func _can(kit: MeshKit, at: BikeLayout, part: String, from: Vector3, to: Vector3, radius: float,
		side: float) -> void:
	BikeSculpt.add_along(kit, part, from, to, radius)
	var on_can: Vector3 = from.lerp(to, 0.52) + Vector3(-side * radius * 0.55, radius * 1.05, 0)
	var on_frame := Vector3(side * 0.096, at.seat_height - 0.108, on_can.z - 0.02)
	if kit.detail > 1:
		return
	_strap(kit, BikeMaterials.dark_metal(), on_can, on_frame, 0.014, 0.014, 0.006)
	kit.bolt(BikeMaterials.alloy(), on_frame + Vector3(side * 0.004, 0, 0), Vector3(side, 0, 0), 0.008)


# --- controls --------------------------------------------------------------------------------

static func controls(kit: MeshKit, at: BikeLayout) -> void:
	var metal: Material = BikeMaterials.dark_metal()
	var peg: Vector3 = at.peg
	var e: Vector3 = at.engine_centre
	var p: Vector3 = at.pivot
	for side: float in [-1.0, 1.0]:
		var c := Vector3(side * peg.x, peg.y, peg.z)
		# Serrated peg on a hinge, carried by a plate bolted to the frame.
		for rail: float in [-0.021, 0.021]:
			kit.box(BikeMaterials.alloy(), c + Vector3(0, -0.008, rail), Vector3(0.094, 0.016, 0.009), Basis.IDENTITY, 0.003)
		for x: float in [-0.044, -0.015, 0.015, 0.044]:
			kit.box(BikeMaterials.alloy(), c + Vector3(x, -0.012, 0), Vector3(0.008, 0.010, 0.042), Basis.IDENTITY, 0.002)
		if kit.detail == 0:
			for i: int in 6:
				for row: float in [-0.021, 0.021]:
					kit.rod(BikeMaterials.alloy(), c + Vector3(-0.040 + 0.016 * i, -0.002, row), c + Vector3(-0.040 + 0.016 * i, 0.007, row), 0.0040, 4)
		var hinge := Vector3(side * (peg.x - 0.056), peg.y - 0.016, peg.z)
		kit.box(metal, hinge, Vector3(0.022, 0.030, 0.036), Basis.IDENTITY, 0.004)
		kit.rod(BikeMaterials.alloy(), hinge + Vector3(0, 0, -0.026), hinge + Vector3(0, 0, 0.026), 0.0065, 8)
		_strap(kit, metal, Vector3(side * 0.140, p.y - 0.045, p.z - 0.036), hinge + Vector3(-side * 0.004, -0.004, 0), 0.026, 0.015, 0.012)
		for spot: Vector2 in [Vector2(-0.030, -0.028), Vector2(-0.052, -0.072)]:
			kit.bolt(BikeMaterials.alloy(), Vector3(side * 0.146, p.y + spot.y, p.z + spot.x), Vector3(side, 0, 0), 0.0085)
		# Shift lever on the left, brake pedal on the right, each pivoting just ahead of the peg.
		var tip := Vector3(side * 0.192, peg.y - 0.012, peg.z - 0.155)
		var root := Vector3(side * 0.152, maxf(peg.y - 0.055, e.y - 0.070), peg.z - 0.012)
		var knee: Vector3 = root.lerp(tip, 0.7) + Vector3(side * 0.012, 0, 0)
		kit.rod(metal, root, knee, 0.0085, 8)
		kit.rod(metal, knee, tip, 0.0085, 8)
		kit.disc(metal, root, Vector3.RIGHT, 0.014, 0.016, 12)
		kit.rod(BikeMaterials.alloy(), tip + Vector3(-side * 0.012, 0, 0), tip + Vector3(side * 0.026, 0, 0), 0.0095, 8)
	# The side stand, folded up along the swingarm.
	var foot := Vector3(-0.168, p.y - 0.062, p.z + 0.235)
	kit.rod(metal, Vector3(-0.136, p.y - 0.075, p.z - 0.03), foot, 0.012, 8)
	kit.box(metal, foot, Vector3(0.05, 0.012, 0.06))


## Flat sided frame spar.
static func _beam(kit: MeshKit, mat: Material, path: PackedVector3Array, half_w: float, top_h: float,
		bottom_h: float) -> void:
	var rings: Array[PackedVector3Array] = []
	for i: int in path.size():
		var dir: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var up: Vector3 = dir.cross(Vector3.RIGHT).normalized()
		var across: Vector3 = up.cross(dir).normalized()
		var half_h: float = lerpf(top_h, bottom_h, smoothstep(0.1, 0.75, float(i) / (path.size() - 1)))
		var ring := PackedVector3Array()
		for c: Vector2 in [Vector2(1, 0.7), Vector2(0.6, 1), Vector2(-0.6, 1), Vector2(-1, 0.7),
				Vector2(-1, -0.7), Vector2(-0.6, -1), Vector2(0.6, -1), Vector2(1, -0.7)]:
			ring.append(path[i] + across * c.x * half_w + up * c.y * half_h)
		rings.append(ring)
	kit.loft(mat, rings)


## Folded aluminium sheet under the engine: flat floor, bent sides, slots and bolts.
static func _bash_plate(kit: MeshKit, at: BikeLayout) -> void:
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var y: float = e.y - 0.19 * s
	var rings: Array[PackedVector3Array] = []
	# Each station: along, floor height, width scale, height of the folded sides.
	for station: Array in [[-0.265, 0.17, 0.62, 0.02], [-0.215, 0.045, 0.85, 0.075], [-0.14, 0.0, 1.0, 0.095],
			[0.11, 0.0, 1.0, 0.095], [0.215, 0.045, 0.9, 0.05]]:
		var w: float = station[2]
		var up: float = station[3]
		var section: Array[Vector2] = [Vector2(-0.152 * w, up), Vector2(-0.142 * w, up * 0.42), Vector2(-0.09 * w, 0.0),
			Vector2(0.09 * w, 0.0), Vector2(0.142 * w, up * 0.42), Vector2(0.152 * w, up)]
		var ring := PackedVector3Array()
		for face: int in 2:
			for i: int in section.size():
				var p: Vector2 = section[i if face == 0 else section.size() - 1 - i]
				var spot := Vector3(p.x * (1.0 if face == 0 else 0.95), y + station[1] + p.y + 0.006 * face, e.z + station[0] * s)
				# Repeated so each fold shades as a crease.
				ring.append(spot)
				ring.append(spot)
		rings.append(ring)
		rings.append(ring)
	kit.loft(BikeMaterials.alloy(), rings)
	if kit.detail > 1:
		return
	# A lip folded over along each side, so the edge is not a bare blade.
	for side: float in [-1.0, 1.0]:
		var edge := PackedVector3Array()
		for ring: int in range(0, rings.size(), 2):
			var at_side: int = 0 if side < 0.0 else 10
			edge.append(rings[ring][at_side] + Vector3(-side * 0.002, 0.001, 0))
		kit.tube(BikeMaterials.painted_metal(Color(0.55, 0.56, 0.58)), edge, PackedFloat32Array([0.0055]), 8)
	for x: float in [-0.05, 0.0, 0.05]:
		for z: float in [-0.08, 0.04]:
			kit.box(BikeMaterials.matte(), Vector3(x, y - 0.0015, e.z + z * s), Vector3(0.018, 0.004, 0.07 * s))
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.11, 0.08]:
			kit.bolt(BikeMaterials.dark_metal(), Vector3(side * 0.15, y + 0.072, e.z + z * s), Vector3(side, 0, 0), 0.011)
		for z: float in [-0.13, 0.11]:
			kit.bolt(BikeMaterials.dark_metal(), Vector3(side * 0.072, y - 0.001, e.z + z * s), Vector3.DOWN, 0.009)


static func protection(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	if look.protection == "bash_plate" or look.protection == "full":
		_bash_plate(kit, at)
	if look.protection == "crash_bars" or look.protection == "full":
		var mat: Material = BikeMaterials.painted_metal(Color(0.08, 0.08, 0.09))
		var z: float = e.z - 0.2 * s
		# A low exhaust runs where the lower leg would, so there the bars turn back early and bolt to
		# the engine's lower mount, behind the header.
		var low_pipe: bool = look.exhaust == "low_single"
		for side: float in [-1.0, 1.0]:
			var x: float = side * 0.26
			var path := PackedVector3Array([Vector3(side * 0.05, at.head_bottom_y - 0.04, at.steer_point(at.head_bottom_y).z + 0.05),
				Vector3(x, e.y + 0.26, z), Vector3(x * 1.06, e.y + 0.07, z - 0.02)])
			if low_pipe:
				var lug: Vector3 = _mount(look, at, "lug_low")
				path.append_array(PackedVector3Array([Vector3(x * 0.82, e.y - 0.01, lug.z - 0.01), Vector3(side * (lug.x + 0.014), lug.y, lug.z)]))
			else:
				path.append_array(PackedVector3Array([Vector3(x * 0.85, e.y - 0.09, z + 0.04), Vector3(side * 0.09, e.y - 0.1, z + 0.07)]))
			kit.tube(mat, kit.curve(path, 5), PackedFloat32Array([0.016]), 8)
			# A brace back to the downtube, over the top of the header.
			kit.rod(mat, Vector3(x, e.y + 0.26, z), Vector3(side * 0.02, e.y + 0.31, e.z - 0.27 * s), 0.013, 6)
