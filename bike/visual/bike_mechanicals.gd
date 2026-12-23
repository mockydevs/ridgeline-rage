class_name BikeMechanicals
extends RefCounted
## Frame, engine or motor, radiators, exhaust, foot controls and guards.


static func frame(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var paint: Material = BikeMaterials.role(&"frame")
	var head_top: Vector3 = at.steer_point(at.head_top_y)
	var head_bottom: Vector3 = at.steer_point(at.head_bottom_y)
	kit.rod(paint, head_bottom, head_top, 0.038, 14)
	var p: Vector3 = at.pivot
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var low_front := Vector3(0, e.y - 0.16 * s, e.z - 0.19 * s)
	var low_back := Vector3(0, e.y - 0.155 * s, p.z - 0.05)
	var rail_y: float = at.seat_height - 0.14

	for side: float in [-1.0, 1.0]:
		var x := Vector3(side, 0, 0)
		match look.frame:
			"perimeter":
				var spar := PackedVector3Array([at.steer_point(minf(at.head_top_y - 0.05, at.seat_height + 0.06)) + x * 0.03,
					Vector3(side * 0.13, lerpf(head_top.y, p.y, 0.25) - 0.02, lerpf(head_top.z, p.z, 0.45)),
					Vector3(side * 0.12, lerpf(head_top.y, p.y, 0.62), p.z - 0.02),
					Vector3(side * 0.105, p.y - 0.01, p.z)])
				if not BikeSculpt.pick(&"tank", look).is_empty():
					# Tucked in under the sculpted shrouds, the way a real frame sits.
					var h: float = at.seat_height
					spar = PackedVector3Array([at.steer_point(minf(at.head_top_y - 0.1, h + 0.0)) + x * 0.03,
						Vector3(side * 0.1, h - 0.08, lerpf(head_top.z, p.z, 0.42)),
						Vector3(side * 0.108, h - 0.19, p.z - 0.04), Vector3(side * 0.105, p.y - 0.01, p.z)])
				_beam(kit, BikeMaterials.cast(), kit.curve(spar, 4), 0.021, 0.043, 0.026)
				kit.tube(paint, kit.curve(PackedVector3Array([head_bottom + x * 0.02, Vector3(side * 0.04, low_front.y + 0.2, low_front.z - 0.03),
					low_front + x * 0.085, low_back + x * 0.09, p + x * 0.095]), 4), PackedFloat32Array([0.019]), 8)
			"cradle":
				kit.tube(paint, kit.curve(PackedVector3Array([head_bottom + x * 0.015, Vector3(side * 0.075, low_front.y + 0.22, low_front.z - 0.05),
					low_front + x * 0.11, low_back + x * 0.115, p + x * 0.1]), 5), PackedFloat32Array([0.019]), 10)
				kit.tube(paint, kit.curve(PackedVector3Array([head_top + x * 0.02, Vector3(side * 0.085, rail_y, at.seat_front_z),
					Vector3(side * 0.09, rail_y - 0.01, p.z), Vector3(side * 0.095, p.y, p.z)]), 5), PackedFloat32Array([0.018]), 10)
			"trellis":
				var upper: Array[Vector3] = [head_top + x * 0.035, Vector3(side * 0.125, lerpf(head_top.y, rail_y, 0.55), lerpf(head_top.z, p.z, 0.36)),
					Vector3(side * 0.125, rail_y - 0.05, lerpf(head_top.z, p.z, 0.7)), Vector3(side * 0.11, p.y + 0.2, p.z - 0.01)]
				var lower: Array[Vector3] = [head_bottom + x * 0.035, Vector3(side * 0.13, head_bottom.y - 0.16, lerpf(head_top.z, p.z, 0.33)),
					Vector3(side * 0.12, p.y + 0.09, p.z - 0.09), Vector3(side * 0.11, p.y - 0.02, p.z)]
				for i: int in 3:
					kit.rod(paint, upper[i], upper[i + 1], 0.0155, 8)
					kit.rod(paint, lower[i], lower[i + 1], 0.0155, 8)
					kit.rod(paint, upper[i], lower[i + 1], 0.012, 6)
					kit.rod(paint, upper[i + 1], lower[i + 1], 0.012, 6)
			"backbone":
				kit.tube(paint, kit.curve(PackedVector3Array([p + x * 0.095, p + Vector3(side * 0.07, 0.2, 0.0),
					Vector3(side * 0.03, rail_y - 0.04, p.z - 0.06)]), 4), PackedFloat32Array([0.026]), 8)
		# Subframe under the seat.
		var tail := Vector3(side * 0.08, at.seat_height - 0.095, at.rear_axle.z - 0.06)
		kit.rod(paint, Vector3(side * 0.085, rail_y, p.z - 0.09), tail, 0.015, 8)
		kit.rod(paint, Vector3(side * 0.095, p.y + 0.07, p.z + 0.005), tail.lerp(Vector3(side * 0.085, rail_y, p.z), 0.18), 0.013, 8)
		kit.box(paint, Vector3(side * 0.098, p.y, p.z), Vector3(0.022, 0.16, 0.07))
	if look.frame == "backbone":
		kit.tube(paint, kit.curve(PackedVector3Array([head_top.lerp(head_bottom, 0.4),
			Vector3(0, rail_y + 0.02, at.seat_front_z), Vector3(0, rail_y - 0.04, p.z - 0.04)]), 6), PackedFloat32Array([0.047]), 12)
		kit.tube(paint, PackedVector3Array([head_bottom, Vector3(0, e.y + 0.1 * s, e.z - 0.13 * s)]), PackedFloat32Array([0.022]), 8)
	kit.rod(BikeMaterials.alloy(), p + Vector3(-0.125, 0, 0), p + Vector3(0.125, 0, 0), 0.015, 8)
	kit.rod(BikeMaterials.dark_metal(), at.shock_top + Vector3(-0.09, 0, -0.02), at.shock_top + Vector3(0.09, 0, -0.02), 0.014, 8)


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


static func is_air_cooled(look: BikeLook) -> bool:
	return look.frame == "cradle" or look.engine == "v_twin" or look.tank == "none" or look.tank == "teardrop"


## Where each header pipe leaves the engine.
static func exhaust_ports(look: BikeLook, at: BikeLayout) -> PackedVector3Array:
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	match look.engine:
		"parallel_twin":
			return PackedVector3Array([e + Vector3(0.02, 0.2, -0.17) * s, e + Vector3(0.1, 0.2, -0.17) * s])
		"v_twin":
			return PackedVector3Array([e + Vector3(0.07, 0.19, -0.21) * s, e + Vector3(0.09, 0.22, 0.12) * s])
		_:
			if not BikeSculpt.pick(&"engine", look).is_empty():
				return PackedVector3Array([BikeSculpt.engine_point(at, Vector3(0.04, 0.23, -0.15))])
			return PackedVector3Array([e + Vector3(0.04, 0.23, -0.15) * s])


static func engine(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var part: String = BikeSculpt.pick(&"engine", look)
	if not part.is_empty():
		BikeSculpt.add(kit, part, at)
		_radiators(kit, look, at)
		return
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var case_mat: Material = BikeMaterials.cast()
	var cover: Material = BikeMaterials.dark_metal()
	if look.engine == "electric":
		_motor(kit, at)
		return
	var wide: float = {"single": 0.115, "parallel_twin": 0.165, "v_twin": 0.13}.get(look.engine, 0.115) * s
	# Crankcase and gearbox.
	kit.body(case_mat, [
		_st(e.z - 0.2 * s, e.y - 0.07 * s, e.y + 0.06 * s, wide * 0.55, wide * 0.55, 3.0),
		_st(e.z - 0.13 * s, e.y - 0.145 * s, e.y + 0.125 * s, wide, wide * 0.9, 3.5),
		_st(e.z + 0.07 * s, e.y - 0.15 * s, e.y + 0.11 * s, wide, wide * 0.9, 3.5),
		_st(e.z + 0.2 * s, e.y - 0.08 * s, e.y + 0.08 * s, wide * 0.75, wide * 0.75, 3.0)], 18)
	if kit.detail < 2:
		# Raised joint face between the case halves, and stiffening ribs.
		kit.body(BikeMaterials.alloy(), [
			_st(e.z - 0.208 * s, e.y - 0.076 * s, e.y + 0.066 * s, 0.006, 0.006, 3.0),
			_st(e.z - 0.135 * s, e.y - 0.153 * s, e.y + 0.133 * s, 0.006, 0.006, 3.5),
			_st(e.z + 0.072 * s, e.y - 0.158 * s, e.y + 0.118 * s, 0.006, 0.006, 3.5),
			_st(e.z + 0.208 * s, e.y - 0.086 * s, e.y + 0.086 * s, 0.006, 0.006, 3.0)], 18)
		for side: float in [-1.0, 1.0]:
			for i: int in 3:
				kit.box(case_mat, e + Vector3(side * (wide * 0.93), -0.115 + 0.022 * i, -0.11) * Vector3(1, s, s), Vector3(0.016, 0.008, 0.09 * s), Basis.IDENTITY, 0.003)
			for spot: Vector2 in [Vector2(-0.15, 0.085), Vector2(-0.14, -0.105), Vector2(0.06, -0.12), Vector2(0.17, 0.035), Vector2(0.07, 0.09)]:
				kit.bolt(BikeMaterials.alloy(), e + Vector3(side * (wide * 0.9 + 0.002), spot.y * s, spot.x * s), Vector3(side, 0, 0), 0.0075)
		var sprocket: Vector3 = at.pivot + Vector3(-wide - 0.004, 0.0, -0.085)
		kit.slab(cover, PackedVector2Array([Vector2(sprocket.z - 0.075, sprocket.y + 0.02), Vector2(sprocket.z - 0.04, sprocket.y + 0.055),
			Vector2(sprocket.z + 0.035, sprocket.y + 0.048), Vector2(sprocket.z + 0.055, sprocket.y), Vector2(sprocket.z + 0.025, sprocket.y - 0.045),
			Vector2(sprocket.z - 0.055, sprocket.y - 0.04)]), wide + 0.004, -1.0, 0.014, 0.008)
	for side: float in ([] if kit.detail > 1 else [-1.0, 1.0]):
		var hub := e + Vector3(side * (wide + 0.008), -0.015 * s, -0.035 * s)
		kit.disc(cover, hub, Vector3.RIGHT, 0.128 * s, 0.032, 28)
		kit.disc(BikeMaterials.alloy(), hub + Vector3(side * 0.017, 0, 0), Vector3.RIGHT, 0.092 * s, 0.012, 24)
		kit.disc(cover, hub + Vector3(side * 0.024, 0, 0), Vector3.RIGHT, 0.045 * s, 0.012, 18)
		kit.disc(cover, e + Vector3(side * (wide + 0.002), 0.0, 0.12 * s), Vector3.RIGHT, 0.07 * s, 0.028, 18)
		if kit.detail == 0:
			for i: int in 6:
				var a: float = TAU * i / 6.0 + 0.3
				kit.disc(BikeMaterials.alloy(), hub + Vector3(side * 0.018, cos(a) * 0.11 * s, sin(a) * 0.11 * s), Vector3.RIGHT, 0.009, 0.01, 6)
	# The barrel reaches up under the tank whatever the seat height.
	var tall: float = clampf(at.seat_height - 0.14 - (e.y + 0.07), 0.2, 0.34)
	match look.engine:
		"v_twin":
			_cylinder(kit, look, e + Vector3(0, 0.07, -0.07) * s, -0.68, tall * 0.8, 0.09 * s)
			_cylinder(kit, look, e + Vector3(0, 0.07, 0.04) * s, 0.55, tall * 0.8, 0.09 * s)
			kit.disc(BikeMaterials.chrome(), e + Vector3(0.12, 0.17, -0.015) * s, Vector3.RIGHT, 0.075 * s, 0.06, 22)
		"parallel_twin":
			_cylinder(kit, look, e + Vector3(0, 0.07, -0.06) * s, -0.28, tall, 0.15 * s)
		_:
			_cylinder(kit, look, e + Vector3(0, 0.07, -0.055) * s, -0.14, tall, 0.092 * s)
	# Intake and airbox close the gap back to the shock.
	if look.engine != "v_twin":
		var top: float = at.seat_height - 0.11
		kit.body(BikeMaterials.matte(), [_st(e.z + 0.07 * s, e.y + 0.16, top - 0.02, 0.055, 0.06, 3.5),
			_st(e.z + 0.14 * s, e.y + 0.13, top, 0.085, 0.09, 4.0), _st(at.pivot.z + 0.06, e.y + 0.22, top, 0.07, 0.08, 4.0)], 16)
		kit.rod(BikeMaterials.alloy(), e + Vector3(0, 0.2, 0.01), e + Vector3(0, 0.24, 0.12), 0.035, 12)
	if not is_air_cooled(look):
		_radiators(kit, look, at)


static func _st(z: float, yb: float, yt: float, wb: float, wt: float, power: float) -> PackedFloat32Array:
	return PackedFloat32Array([z, yb, yt, wb, wt, power])


## A barrel and head leaning at tilt (negative is forward), with cooling fins when air cooled.
static func _cylinder(kit: MeshKit, look: BikeLook, base: Vector3, tilt: float, length: float, half_w: float) -> void:
	var basis := Basis(Vector3.RIGHT, tilt)
	var up: Vector3 = basis.y
	var barrel: Material = BikeMaterials.dark_metal()
	var depth: float = 0.175
	var wide: float = half_w * 2.0
	var air: bool = is_air_cooled(look)
	kit.box(barrel, base + up * length * 0.32, Vector3(wide * 0.82, length * 0.66, depth * 0.78), basis, 0.02)
	# Thick squared fins: deep ones when air cooled, shallower ribbing when not.
	var fins: int = [10, 5, 0][kit.detail]
	var pitch: float = length * 0.58 / maxi(1, fins)
	for i: int in fins:
		var extra: float = 0.05 if air else 0.022
		kit.box(BikeMaterials.cast(), base + up * (length * 0.05 + pitch * (i + 0.5)),
			Vector3(wide * 0.88 + extra, pitch * 0.55, depth * 0.84 + extra), basis, 0.004)
	# Gasket joint, separate head, rocker cover and head bolts.
	kit.box(BikeMaterials.matte(), base + up * (length * 0.655), Vector3(wide * 0.9, length * 0.03, depth * 0.88), basis, 0.003)
	kit.box(BikeMaterials.cast(), base + up * (length * 0.77), Vector3(wide, length * 0.2, depth * 1.06), basis, 0.016)
	kit.box(barrel, base + up * (length * 0.945), Vector3(wide * 0.9, length * 0.14, depth * 0.92), basis, 0.035)
	kit.box(BikeMaterials.alloy(), base + up * (length * 1.022), Vector3(wide * 0.4, length * 0.035, depth * 0.5), basis, 0.006)
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.44, 0.44]:
			var at: Vector3 = base + up * (length * 0.87) + basis * Vector3(x * wide, 0, z * depth)
			kit.bolt(BikeMaterials.alloy(), at, up, 0.008)
		kit.bolt(BikeMaterials.alloy(), base + up * (length * 0.77) + basis * Vector3(x * wide * 1.25, 0, -0.02), basis.x * signf(x), 0.008)
	kit.rod(BikeMaterials.matte(), base + up * length * 1.0, base + up * (length * 1.08) + Vector3(half_w * 0.6, 0, -0.02), 0.014, 8)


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
			Vector3(side * 0.09, at.engine_centre.y + 0.14, z + 0.02), at.engine_centre + Vector3(side * 0.06, 0.07, -0.1)]), 4),
			PackedFloat32Array([0.016]), 8)


static func _motor(kit: MeshKit, at: BikeLayout) -> void:
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var pack: Material = BikeMaterials.plastic(Color(0.07, 0.075, 0.085))
	var top: float = at.seat_height - 0.14
	var front: float = e.z - 0.2 * s
	# Battery fills the space where tank and engine would be.
	kit.body(pack, [
		_st(front, e.y + 0.05, top - 0.09, 0.075, 0.08, 5.0),
		_st(front + 0.06, e.y - 0.02, top - 0.01, 0.11, 0.115, 6.0),
		_st(e.z + 0.07 * s, e.y - 0.02, top, 0.11, 0.115, 6.0),
		_st(e.z + 0.13 * s, e.y + 0.08, top - 0.06, 0.08, 0.085, 5.0)], 20)
	for side: float in [-1.0, 1.0]:
		for i: int in 5:
			kit.box(BikeMaterials.alloy(), Vector3(side * 0.118, lerpf(e.y + 0.06, top - 0.08, i / 4.0), e.z - 0.04 * s),
				Vector3(0.014, 0.012, 0.2 * s), Basis.IDENTITY, 0.004)
	var motor := Vector3(0, e.y - 0.07 * s, at.pivot.z - 0.11)
	kit.disc(BikeMaterials.alloy(), motor, Vector3.RIGHT, 0.092 * s, 0.17, 28)
	for side: float in [-1.0, 1.0]:
		kit.disc(BikeMaterials.dark_metal(), motor + Vector3(side * 0.092, 0, 0), Vector3.RIGHT, 0.065 * s, 0.02, 24)
		kit.disc(BikeMaterials.painted_metal(Color(0.1, 0.55, 0.9)), motor + Vector3(side * 0.103, 0, 0), Vector3.RIGHT, 0.025, 0.008, 16)
	kit.tube(BikeMaterials.plastic(Color(0.95, 0.4, 0.03)), kit.curve(PackedVector3Array([Vector3(0.07, e.y + 0.03, front + 0.04),
		Vector3(0.11, e.y - 0.05, e.z - 0.06), motor + Vector3(0.08, -0.03, -0.07)]), 5), PackedFloat32Array([0.014]), 8)


static func exhaust(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if look.exhaust == "none" or look.engine == "electric":
		return
	var pipe: Material = BikeMaterials.exhaust_steel()
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var p: Vector3 = at.pivot
	var b: Vector3 = at.rear_axle
	var high: float = at.seat_height - 0.17
	var ports: PackedVector3Array = exhaust_ports(look, at)
	for i: int in ports.size():
		var port: Vector3 = ports[i]
		var rear_head: bool = look.engine == "v_twin" and i == 1
		var path := PackedVector3Array([port])
		var side: float = -1.0 if look.exhaust == "high_twin" and i == 1 else 1.0
		var x: float = 0.135 + 0.02 * i
		var low: bool = look.exhaust == "low_single"
		if look.exhaust == "expansion":
			path.append_array(PackedVector3Array([port + Vector3(0.03, -0.03, -0.09),
				Vector3(0.11, e.y - 0.05, e.z - 0.23 * s), Vector3(0.14, e.y - 0.11 * s, e.z - 0.08 * s),
				Vector3(0.16, e.y + 0.07, e.z + 0.12 * s), Vector3(0.14, high - 0.06, p.z + 0.05)]))
			var smooth: PackedVector3Array = kit.curve(path, 6)
			var radii := PackedFloat32Array()
			for k: int in smooth.size():
				var t: float = float(k) / (smooth.size() - 1)
				radii.append(0.022 + 0.05 * sin(clampf((t - 0.1) / 0.75, 0.0, 1.0) * PI))
			kit.tube(pipe, smooth, radii, 14)
			_silencer(kit, Vector3(0.14, high - 0.06, p.z + 0.05), Vector3(0.14, high + 0.01, b.z + 0.02), 0.035)
			continue
		if rear_head:
			path.append_array(PackedVector3Array([port + Vector3(0.03, -0.04, 0.07), Vector3(0.11 + 0.02 * i, p.y + 0.17, p.z - 0.02)]))
		elif low:
			path.append_array(PackedVector3Array([port + Vector3(0.05, -0.03, -0.08),
				Vector3(x, e.y - 0.02, e.z - 0.23 * s), Vector3(x, e.y - 0.15 * s, e.z - 0.13 * s), Vector3(x, e.y - 0.17 * s, e.z + 0.12 * s)]))
		else:
			# Out of the head, then straight back beside the barrel, inside the rider's legs.
			path.append_array(PackedVector3Array([port + Vector3(0.05, -0.02, -0.06), Vector3(0.115 + 0.012 * i, e.y + 0.16, e.z - 0.14 * s),
				Vector3(0.115 + 0.012 * i, e.y + 0.15 - 0.01 * i, e.z + 0.04 * s), Vector3(0.11, maxf(e.y + 0.19, p.y + 0.2), p.z - 0.02)]))
		var from: Vector3
		var to: Vector3
		if low:
			from = Vector3(x + 0.015, b.y - 0.02 + 0.075 * i, p.z + 0.14)
			to = Vector3(x + 0.035, b.y + 0.055 + 0.085 * i, b.z + 0.04)
		else:
			from = Vector3(side * 0.125, high - 0.075, p.z + 0.13)
			to = Vector3(side * 0.15, high + 0.015, b.z + 0.09)
		if side < 0.0:
			path.append(Vector3(0.0, p.y + 0.22, p.z + 0.08))
		path.append(from)
		kit.heat_origin = port
		kit.tube(pipe, kit.curve(path, 6), PackedFloat32Array([0.021]), 12)
		kit.heat_origin = Vector3.INF
		kit.disc(BikeMaterials.alloy(), port.lerp(path[1], 0.15), (path[1] - port).normalized(), 0.03, 0.01, 12)
		for flange: float in [-1.0, 1.0]:
			kit.bolt(BikeMaterials.dark_metal(), port.lerp(path[1], 0.2) + Vector3(flange * 0.027, 0, 0), path[1] - port, 0.006)
		# A second pipe on the same side joins the first silencer unless it has its own.
		if i == 0 or look.exhaust == "high_twin" or low:
			_silencer(kit, from, to, 0.038 if low else 0.05)
	if look.exhaust == "high_twin" and ports.size() == 1:
		var from := Vector3(-0.125, high - 0.075, p.z + 0.13)
		kit.tube(pipe, kit.curve(PackedVector3Array([Vector3(0.11, p.y + 0.2, p.z - 0.02), Vector3(0.0, high - 0.11, p.z + 0.07), from]), 6),
			PackedFloat32Array([0.019]), 8)
		_silencer(kit, from, Vector3(-0.15, high + 0.015, b.z + 0.09), 0.05)


static func _silencer(kit: MeshKit, from: Vector3, to: Vector3, radius: float) -> void:
	var dir: Vector3 = to - from
	var path := PackedVector3Array([from, from + dir * 0.14, from + dir * 0.9, to])
	for t: float in [0.15, 0.89]:
		for i: int in 6:
			var turn: Vector3 = dir.normalized().cross(Vector3.RIGHT).normalized().rotated(dir.normalized(), TAU * i / 6.0)
			kit.bolt(BikeMaterials.chrome(), from + dir * t + turn * radius * 0.94, turn, 0.0042)
	kit.tube(BikeMaterials.alloy(), path, PackedFloat32Array([radius * 0.45, radius, radius * 0.95, radius * 0.8]), 16)
	if kit.detail > 1:
		return
	# Heat shield standing off the outer face.
	var side: float = signf(from.x)
	var across: Vector3 = dir.normalized().cross(Vector3.RIGHT).normalized()
	var out: Vector3 = across.cross(dir).normalized()
	if out.x * side < 0.0:
		out = -out
	var rings: Array[PackedVector3Array] = []
	for t: float in [0.2, 0.3, 0.62, 0.7]:
		var c: Vector3 = from + dir * t
		var reach: float = radius * (0.75 if t < 0.25 or t > 0.65 else 1.0)
		var ring := PackedVector3Array()
		for i: int in 5:
			var a: float = lerpf(-1.0, 1.0, i / 4.0)
			ring.append(c + (out * cos(a) + across * sin(a)) * (reach + 0.012))
		for i: int in 5:
			var a: float = lerpf(1.0, -1.0, i / 4.0)
			ring.append(c + (out * cos(a) + across * sin(a)) * (reach + 0.004))
		rings.append(ring)
	kit.loft(BikeMaterials.matte(), rings)
	kit.rod(BikeMaterials.dark_metal(), to - dir * 0.02, to + dir * 0.035, radius * 0.45, 12)
	kit.rod(BikeMaterials.dark_metal(), from + dir * 0.72, from + dir * 0.78, radius * 1.05, 16)


static func controls(kit: MeshKit, at: BikeLayout) -> void:
	var metal: Material = BikeMaterials.dark_metal()
	var peg: Vector3 = at.peg
	var e: Vector3 = at.engine_centre
	for side: float in [-1.0, 1.0]:
		var c := Vector3(side * peg.x, peg.y, peg.z)
		kit.box(BikeMaterials.alloy(), c + Vector3(0, -0.012, 0), Vector3(0.095, 0.014, 0.05), Basis.IDENTITY, 0.004)
		if kit.detail == 0:
			for i: int in 6:
				for row: float in [-0.022, 0.022]:
					kit.rod(BikeMaterials.alloy(), c + Vector3(-0.04 + 0.016 * i, -0.008, row), c + Vector3(-0.04 + 0.016 * i, 0.006, row), 0.0042, 4)
		kit.rod(metal, c + Vector3(-side * 0.03, -0.02, 0), Vector3(side * 0.095, peg.y - 0.01, at.pivot.z - 0.03), 0.014, 8)
		# Shift lever on the left, brake pedal on the right.
		var tip := Vector3(side * 0.185, peg.y - 0.01, peg.z - 0.15)
		kit.rod(metal, Vector3(side * 0.14, e.y - 0.07, peg.z - 0.01), tip, 0.009, 6)
		kit.rod(BikeMaterials.alloy(), tip + Vector3(-side * 0.012, 0, 0), tip + Vector3(side * 0.028, 0, 0), 0.01, 8)
	var foot := Vector3(-0.17, e.y - 0.15, at.pivot.z + 0.2)
	kit.rod(metal, Vector3(-0.105, at.pivot.y - 0.04, at.pivot.z - 0.02), foot, 0.012, 8)
	kit.box(metal, foot, Vector3(0.05, 0.012, 0.06))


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
		for side: float in [-1.0, 1.0]:
			var x: float = side * 0.26
			kit.tube(mat, kit.curve(PackedVector3Array([Vector3(side * 0.05, at.head_bottom_y - 0.04, at.steer_point(at.head_bottom_y).z + 0.05),
				Vector3(x, e.y + 0.26, z), Vector3(x * 1.06, e.y + 0.07, z - 0.02), Vector3(x * 0.85, e.y - 0.09, z + 0.04),
				Vector3(side * 0.09, e.y - 0.1, z + 0.07)]), 5), PackedFloat32Array([0.016]), 8)
			kit.rod(mat, Vector3(x, e.y + 0.19, z), Vector3(side * 0.11, e.y + 0.17, e.z + 0.02), 0.013, 6)
