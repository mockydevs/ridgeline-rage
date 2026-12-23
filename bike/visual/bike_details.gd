class_name BikeDetails
extends RefCounted
## The small hardware that makes a bike read as real: cables, hoses, fasteners, switches, tyre
## lettering, chain links and stitching.


static func _cable(kit: MeshKit, points: Array, radius: float = 0.0042, mat: Material = null) -> void:
	kit.tube(BikeMaterials.hose() if mat == null else mat, kit.curve(PackedVector3Array(points), 6),
		PackedFloat32Array([radius]), 6)


## Switchgear, master cylinder, fork clamp bolts and the cables that turn with the bars. Cables end
## close to the steering axis so they stay connected to the frame side ones at any steering angle.
static func cockpit(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if kit.detail > 1:
		return
	var g: Vector3 = at.grip
	var half: float = look.bar_width * 0.5
	var black: Material = BikeMaterials.matte()
	var throat: Vector3 = at.steer_point(at.head_bottom_y - 0.03) + at.ahead * 0.055
	for side: float in [-1.0, 1.0]:
		var perch := Vector3(side * (half - 0.147), g.y, g.z - 0.004)
		kit.box(black, perch + Vector3(-side * 0.026, 0, 0), Vector3(0.028, 0.042, 0.046), Basis.IDENTITY, 0.01)
		for i: int in 2:
			var button: Material = BikeMaterials.plastic(Color(0.6, 0.03, 0.02) if side > 0.0 else Color(0.85, 0.62, 0.04))
			if i == 0:
				kit.rod(button, perch + Vector3(-side * 0.026, 0.02, -0.006), perch + Vector3(-side * 0.026, 0.028, -0.004), 0.006, 8)
			else:
				kit.rod(black, perch + Vector3(-side * 0.026, -0.006, 0.022), perch + Vector3(-side * 0.026, -0.006, 0.032), 0.007, 8)
		kit.bolt(BikeMaterials.alloy(), perch + Vector3(0, 0.019, 0.012), Vector3.UP, 0.0045)
	var master := Vector3(half - 0.162, g.y + 0.028, g.z - 0.02)
	kit.body(black, [PackedFloat32Array([master.z - 0.025, master.y - 0.012, master.y + 0.012, 0.022, 0.022, 4.0]),
		PackedFloat32Array([master.z + 0.022, master.y - 0.012, master.y + 0.016, 0.026, 0.026, 4.0])], 14, master.x)
	kit.disc(BikeMaterials.alloy(), master + Vector3(0, 0.018, 0), Vector3.UP, 0.017, 0.006, 14)
	# Clutch cable, twin throttle cables and the front brake line.
	_cable(kit, [Vector3(-half + 0.13, g.y - 0.006, g.z - 0.03), Vector3(-0.17, g.y - 0.02, g.z - 0.12),
		Vector3(-0.07, at.clamp_top_y - 0.05, throat.z - 0.07), throat + Vector3(-0.025, 0, 0)])
	for i: int in 2:
		var o: float = 0.012 * i
		_cable(kit, [Vector3(half - 0.135, g.y - 0.018, g.z + 0.006), Vector3(0.19 - o, g.y - 0.05 + o, g.z - 0.075 - o),
			Vector3(0.06, at.clamp_top_y - 0.02, throat.z - 0.05), throat + Vector3(0.02 + o, 0, 0)], 0.0032)
	var split: Vector3 = at.fork_along(at.fork_split)
	_cable(kit, [master + Vector3(-0.02, 0, -0.025), Vector3(0.14, g.y - 0.03, g.z - 0.15),
		Vector3(0.0, at.clamp_top_y - 0.03, throat.z - 0.09), Vector3(-0.09, at.clamp_bottom_y - 0.06, throat.z - 0.04),
		split + Vector3(-0.127, 0.02, -0.03), split + Vector3(-0.127, -0.05, -0.012)], 0.0055)
	# Pinch bolts and the stem nut.
	for y: float in [at.clamp_top_y, at.clamp_bottom_y]:
		var mid: Vector3 = at.fork_point(y)
		for side: float in [-1.0, 1.0]:
			kit.bolt(BikeMaterials.alloy(), mid + Vector3(side * 0.13, 0.004, 0.02), Vector3(side, 0, 0))
			kit.bolt(BikeMaterials.alloy(), mid + Vector3(side * 0.13, -0.006, -0.018), Vector3(side, 0, 0))
	kit.rod(BikeMaterials.alloy(), at.steer_point(at.clamp_top_y + 0.012), at.steer_point(at.clamp_top_y + 0.032), 0.019, 6)


## Lower half of the front brake line, riding on the sliding leg.
static func fork_line(kit: MeshKit, at: BikeLayout) -> void:
	if kit.detail > 1:
		return
	var split: Vector3 = at.fork_along(at.fork_split)
	var caliper: Vector3 = at.front_axle + Vector3(-0.072, 0, 0) + at.up_axis * 0.075 - at.ahead * 0.085
	_cable(kit, [split + Vector3(-0.127, -0.05, -0.012), at.fork_along(at.fork_split * 0.5) + Vector3(-0.135, 0, -0.022),
		caliper + Vector3(-0.045, 0.085, -0.01), caliper + Vector3(-0.022, 0.035, 0.0)], 0.0055)
	for side: float in [-1.0, 1.0]:
		var x := Vector3(side * 0.102, 0, 0)
		for t: float in [-0.015, 0.045]:
			kit.bolt(BikeMaterials.alloy(), at.fork_along(t) + x + at.ahead * 0.026, at.ahead)
	kit.rod(BikeMaterials.matte(), at.fork_along(at.fork_split * 0.5) + Vector3(-0.135, -0.008, -0.022),
		at.fork_along(at.fork_split * 0.5) + Vector3(-0.135, 0.012, -0.018), 0.009, 8)


## Frame side of the cables, the rear brake line, fuel breather and the frame and engine fasteners.
static func chassis(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if kit.detail > 1:
		return
	var e: Vector3 = at.engine_centre
	var s: float = at.engine_scale
	var p: Vector3 = at.pivot
	var throat: Vector3 = at.steer_point(at.head_bottom_y - 0.03) + at.ahead * 0.055
	var metal: Material = BikeMaterials.alloy()
	if look.engine != "electric":
		_cable(kit, [throat + Vector3(-0.025, 0, 0), Vector3(-0.1, e.y + 0.3, e.z - 0.17 * s), Vector3(-0.15 * s, e.y + 0.12, e.z - 0.02),
			e + Vector3(-0.135, 0.045, 0.09) * s])
		for i: int in 2:
			_cable(kit, [throat + Vector3(0.02 + 0.012 * i, 0, 0), Vector3(0.08, at.head_bottom_y - 0.06, lerpf(throat.z, e.z, 0.6)),
				Vector3(0.05, e.y + 0.27, e.z + 0.05), Vector3(0.02 + 0.01 * i, e.y + 0.23, e.z + 0.08)], 0.0032)
		# Coolant or oil line and the plug lead.
		_cable(kit, [e + Vector3(-0.06, 0.05, -0.19) * s, e + Vector3(-0.1, 0.14, -0.17) * s, e + Vector3(-0.07, 0.24, -0.1) * s], 0.009)
	else:
		_cable(kit, [throat, Vector3(0.09, at.seat_height - 0.17, e.z - 0.17 * s), Vector3(0.1, e.y + 0.1, e.z - 0.2 * s)], 0.006)
	var master := Vector3(0.105, at.peg.y + 0.07, p.z - 0.02)
	kit.box(BikeMaterials.matte(), master, Vector3(0.028, 0.075, 0.032))
	kit.disc(metal, master + Vector3(0, 0.043, 0), Vector3.UP, 0.014, 0.01, 12)
	_cable(kit, [master + Vector3(0, -0.035, 0), p + Vector3(0.13, -0.05, -0.02), p + Vector3(0.122, 0.025, 0.06)], 0.0048)
	# Pivot, engine mounts and subframe bolts.
	for side: float in [-1.0, 1.0]:
		var out := Vector3(side, 0, 0)
		kit.bolt(metal, p + Vector3(side * 0.138, 0, 0), out, 0.016)
		kit.bolt(metal, Vector3(side * 0.11, e.y - 0.14 * s, p.z - 0.07), out, 0.01)
		kit.bolt(metal, Vector3(side * 0.107, e.y - 0.15 * s, e.z - 0.12 * s), out, 0.01)
		kit.bolt(metal, Vector3(side * 0.11, p.y + 0.07, p.z + 0.005), out, 0.009)
		kit.bolt(metal, Vector3(side * 0.102, at.seat_height - 0.14, p.z - 0.09), out, 0.008)
	if look.tank != "none":
		# Fuel cap breather, tucked down beside the head.
		var cap := Vector3(0, at.seat_height + 0.083, lerpf(at.steer_point(at.seat_height).z + 0.055, at.seat_front_z + 0.07, 0.45) - 0.05)
		if look.tank == "slim":
			_cable(kit, [cap, cap + Vector3(0.0, 0.022, -0.035), at.steer_point(at.head_top_y - 0.03) + Vector3(0.045, 0.02, 0.05),
				Vector3(0.07, at.head_bottom_y, at.steer_point(at.head_bottom_y).z + 0.07)], 0.004)


static func swingarm(kit: MeshKit, at: BikeLayout) -> void:
	if kit.detail > 1:
		return
	var p: Vector3 = at.pivot
	var b: Vector3 = at.rear_axle
	_cable(kit, [p + Vector3(0.122, 0.025, 0.06), p.lerp(b, 0.55) + Vector3(0.14, 0.045, 0),
		b + Vector3(0.11, 0.115 * at.rear_radius / 0.33, -0.09), b + Vector3(0.09, 0.09 * at.rear_radius / 0.33, -0.065)], 0.0048)
	for side: float in [-1.0, 1.0]:
		kit.bolt(BikeMaterials.alloy(), b + Vector3(side * 0.137, 0, 0), Vector3(side, 0, 0), 0.017)
		kit.bolt(BikeMaterials.alloy(), b + Vector3(side * 0.133, 0, 0.055), Vector3(side, 0, 0), 0.007)
		kit.bolt(BikeMaterials.alloy(), p.lerp(b, 0.3) + Vector3(side * 0.128, 0, 0), Vector3(side, 0, 0), 0.008)
	# Guide under the run in to the rear sprocket.
	var rr: float = 0.102 * at.rear_radius / 0.33
	kit.box(BikeMaterials.matte(), b + Vector3(-0.078, -rr - 0.016, -0.07), Vector3(0.028, 0.026, 0.09), Basis.IDENTITY, 0.008)
	kit.rod(BikeMaterials.dark_metal(), b + Vector3(-0.092, -rr - 0.01, -0.09), p.lerp(b, 0.76) + Vector3(-0.1, -0.02, 0), 0.007, 6)


## Individual plates and rollers along a closed chain path.
static func chain(kit: MeshKit, loop: PackedVector3Array) -> void:
	var total: float = 0.0
	for i: int in loop.size() - 1:
		total += loop[i].distance_to(loop[i + 1])
	var count: int = roundi(total / 0.0165)
	var pitch: float = total / count
	var segment: int = 0
	var passed: float = 0.0
	for n: int in count:
		var want: float = (n + 0.5) * pitch
		while segment < loop.size() - 2 and passed + loop[segment].distance_to(loop[segment + 1]) < want:
			passed += loop[segment].distance_to(loop[segment + 1])
			segment += 1
		var dir: Vector3 = (loop[segment + 1] - loop[segment]).normalized()
		var at: Vector3 = loop[segment] + dir * (want - passed)
		var basis := Basis(Vector3.RIGHT, atan2(-dir.y, dir.z))
		var wide: float = 0.0062 if n % 2 == 0 else 0.0048
		for side: float in [-1.0, 1.0]:
			kit.box(BikeMaterials.dark_metal(), at + Vector3(side * wide, 0, 0), Vector3(0.0022, 0.0105, pitch * 1.08), basis, 0.001)
		kit.rod(BikeMaterials.alloy(), at - dir * pitch * 0.5 + Vector3(-0.0072, 0, 0), at - dir * pitch * 0.5 + Vector3(0.0072, 0, 0), 0.0042, 5)


## Raised size lettering and moulding lines on both sidewalls. No maker's name.
static func sidewall(kit: MeshKit, centre: Vector3, rim: float, wall: float, width: float, front: bool) -> void:
	var mat: Material = BikeMaterials.lettering()
	var h: float = width * 0.5
	for side: float in [-1.0, 1.0]:
		for ring: Array in [[0.22, 0.93], [0.86, 0.95]]:
			var r: float = rim + wall * ring[0]
			var x: float = side * h * ring[1]
			kit.revolve(BikeMaterials.rubber(), centre, Vector3.RIGHT, PackedVector2Array([Vector2(x - 0.002, r - 0.002),
				Vector2(x - 0.002, r + 0.002), Vector2(x + 0.002, r + 0.002), Vector2(x + 0.002, r - 0.002)]), 48)
		var radius: float = rim + wall * 0.58
		var height: float = wall * 0.24
		for start: float in [0.35, 3.5]:
			var angle: float = start
			for number: int in ([80, 100, 21] if front else [120, 90, 18]):
				var digits: int = str(number).length()
				var up := Vector3(0, cos(angle), sin(angle))
				var out := Vector3(side, 0, 0)
				BikeBodywork.digits(kit, number, centre + up * radius + out * (h + 0.0004), Basis(up.cross(out), up, out), height, mat)
				angle -= side * (digits * height * 0.65 + 0.022) / radius


## Stitched seam down each shoulder of a seat lofted from these stations.
static func stitching(kit: MeshKit, stations: Array[PackedFloat32Array]) -> void:
	if kit.detail > 0:
		return
	for side: float in [-1.0, 1.0]:
		var line := PackedVector3Array()
		for s: PackedFloat32Array in stations:
			var e: float = 2.0 / s[5]
			var cx: float = pow(cos(0.72), e)
			var up: float = (pow(sin(0.72), e) + 1.0) * 0.5
			line.append(Vector3(side * (cx * lerpf(s[3], s[4], up) + 0.0012), lerpf(s[1], s[2], up) + 0.0008, s[0]))
		for i: int in line.size() - 1:
			var steps: int = int(line[i].distance_to(line[i + 1]) / 0.012)
			for k: int in steps:
				var a: Vector3 = line[i].lerp(line[i + 1], (k + 0.15) / steps)
				var b: Vector3 = line[i].lerp(line[i + 1], (k + 0.75) / steps)
				kit.rod(BikeMaterials.stitch(), a, b, 0.0012, 3)
