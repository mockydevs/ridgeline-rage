class_name BikeRunningGear
extends RefCounted
## Wheels, tyres, brakes, fork, handlebars, swingarm, chain and shock.

## Per tread: knob height, knobs around, rows as [centre across -1..1, width, length as a share of
## pitch, phase as a share of pitch].
const TREADS: Dictionary[String, Array] = {
	# Dual purpose road tyre: a continuous centre rib with shallow shoulder blocks.
	"standard": [0.0035, 52, [[0.0, 0.3, 1.0, 0.0], [-0.52, 0.42, 0.66, 0.0], [0.52, 0.42, 0.66, 0.5]]],
	"knobby": [0.013, 24, [[0.0, 0.5, 0.4, 0.0], [-0.66, 0.34, 0.5, 0.5], [0.66, 0.34, 0.5, 0.5]]],
	"rally": [0.009, 34, [[0.0, 0.86, 0.6, 0.0], [-0.7, 0.3, 0.7, 0.4], [0.7, 0.3, 0.7, 0.6]]],
	"road": [0.0025, 44, [[-0.27, 0.5, 0.82, 0.0], [0.27, 0.5, 0.82, 0.5]]],
	"trials": [0.008, 46, [[0.0, 0.26, 0.55, 0.0], [-0.36, 0.26, 0.55, 0.5], [0.36, 0.26, 0.55, 0.5],
		[-0.74, 0.26, 0.6, 0.0], [0.74, 0.26, 0.6, 0.0]]],
}


## m the chain and its sprockets stand further out than usual, to pass beside a wide rear tyre.
static func chain_out(look: BikeLook) -> float:
	return maxf(look.rear_tyre_width * 0.5 + 0.013 - 0.075, 0.0)


## Brake calipers are colour keyed to the chassis family.
static func caliper_paint(look: BikeLook) -> Material:
	var colours: Dictionary[String, Color] = {"perimeter": Color(0.7, 0.45, 0.06), "trellis": Color(0.55, 0.04, 0.03),
		"cradle": Color(0.03, 0.03, 0.035), "backbone": Color(0.4, 0.41, 0.43)}
	return BikeMaterials.painted_metal(colours.get(look.frame, Color(0.03, 0.03, 0.035)))


static func wheel(kit: MeshKit, look: BikeLook, centre: Vector3, radius: float, width: float,
		front: bool) -> void:
	var tread: Array = TREADS.get(look.tyre_tread, TREADS["knobby"])
	var knob: float = tread[0]
	var wall: float = minf(width * (0.78 if front else 0.72), radius * 0.3)
	if look.tyre_tread == "road" or look.tyre_tread == "standard":
		wall *= 0.82
	var rim: float = radius - wall
	# Distant bikes drop the blocks, so the carcass takes the full radius.
	var carcass: float = radius if kit.detail == 2 else radius - knob
	var h: float = width * 0.5
	var tyre := PackedVector2Array([Vector2(-h * 0.62, rim), Vector2(-h * 0.98, rim + wall * 0.35),
		Vector2(-h, rim + wall * 0.6), Vector2(-h * 0.8, carcass - wall * 0.1), Vector2(-h * 0.42, carcass - 0.002),
		Vector2(0, carcass), Vector2(h * 0.42, carcass - 0.002), Vector2(h * 0.8, carcass - wall * 0.1),
		Vector2(h, rim + wall * 0.6), Vector2(h * 0.98, rim + wall * 0.35), Vector2(h * 0.62, rim)])
	if kit.detail == 2:
		tyre = PackedVector2Array([tyre[0], tyre[2], tyre[5], tyre[8], tyre[10]])
	kit.revolve(BikeMaterials.rubber(), centre, Vector3.RIGHT, tyre, 56)
	if kit.detail < 2:
		_knobs(kit, tread, centre, carcass, knob, width)
	if kit.detail == 0:
		BikeDetails.sidewall(kit, centre, rim, wall, width, front)

	var rim_mat: Material = BikeMaterials.role(&"rim")
	var rh: float = h * 0.66
	kit.revolve(rim_mat, centre, Vector3.RIGHT, PackedVector2Array([Vector2(-rh, rim + 0.006),
		Vector2(-rh, rim - 0.014), Vector2(-rh * 0.5, rim - 0.03), Vector2(rh * 0.5, rim - 0.03),
		Vector2(rh, rim - 0.014), Vector2(rh, rim + 0.006)]), 40)
	# Machined lips make the rim read against the black tyre whatever its colour.
	if kit.detail < 2:
		for edge: float in [-1.0, 1.0]:
			kit.revolve(BikeMaterials.alloy(), centre, Vector3.RIGHT, PackedVector2Array([Vector2(edge * rh - 0.003, rim - 0.006),
				Vector2(edge * rh - 0.003, rim + 0.007), Vector2(edge * rh + 0.003, rim + 0.007), Vector2(edge * rh + 0.003, rim - 0.006)]), 40)
	var hub: float = 0.045 if front else 0.055
	if look.wheels == "cast":
		_cast(kit, rim_mat, centre, hub, rim - 0.022)
	else:
		_spokes(kit, centre, hub, rim - 0.024)
	kit.disc(BikeMaterials.alloy(), centre, Vector3.RIGHT, hub * 0.75, 0.13 if front else 0.15, 16)
	if kit.detail < 2:
		kit.disc(BikeMaterials.dark_metal(), centre, Vector3.RIGHT, 0.014, 0.24 if front else 0.27, 8)
	# Brake disc: left at the front, right at the rear, where the chain is not.
	var side: float = -1.0 if front else 1.0
	var disc_r: float = (0.135 if front else 0.11) * radius / 0.34
	var x: Vector3 = centre + Vector3(side * 0.07, 0, 0)
	kit.revolve(BikeMaterials.dark_metal(), x, Vector3.RIGHT, PackedVector2Array([Vector2(-0.004, hub * 0.55),
		Vector2(-0.004, hub * 1.15), Vector2(0.004, hub * 1.15), Vector2(0.004, hub * 0.55)]), 20)
	kit.revolve(BikeMaterials.brake_disc(), x, Vector3.RIGHT, PackedVector2Array([Vector2(-0.003, disc_r * 0.68),
		Vector2(-0.003, disc_r), Vector2(0.003, disc_r), Vector2(0.003, disc_r * 0.68)]), 32)
	if kit.detail == 0:
		for i: int in 6:
			var a: float = TAU * i / 6.0
			var out := Vector3(0, cos(a), sin(a))
			kit.tube(BikeMaterials.dark_metal(), PackedVector3Array([x + out * hub * 0.55, x + out * disc_r * 0.72]),
				PackedFloat32Array([0.016, 0.008]), 6)
			kit.bolt(BikeMaterials.alloy(), x + out * hub * 0.75, Vector3(side, 0, 0), 0.006)
		# Only the outward faces of the drill marks are visible.
		var axis := Vector3.RIGHT * side
		for i in 18:
			var theta := TAU*i/18.0
			var centre_hole := x + Vector3(0,cos(theta),sin(theta))*disc_r*(.813+.042*(i%2))
			var points := PackedVector3Array()
			for j in 5:
				var a := side*TAU*j/5.0
				points.append(centre_hole+axis*.0035+Vector3(0,cos(a),sin(a))*.0035)
			kit.raw(BikeMaterials.dark_metal(),points,PackedInt32Array([0,1,2, 0,2,3, 0,3,4]))
		# Valve stem.
		kit.rod(BikeMaterials.alloy(), centre + Vector3(0, -rim + 0.028, 0), centre + Vector3(0, -rim + 0.062, 0), 0.004, 6)
	if not front:
		var sprocket: float = 0.105 * radius / 0.33
		var teeth: int = 44 if kit.detail == 0 else 12
		var ring: Array[PackedVector3Array] = []
		for sx: float in [-0.079, -0.071]:
			var out_: float = sx - chain_out(look)
			var loop := PackedVector3Array()
			for i: int in teeth * 2:
				var a: float = TAU * i / (teeth * 2)
				var r: float = sprocket if i % 2 == 0 else sprocket - 0.009
				loop.append(centre + Vector3(out_, cos(a) * r, sin(a) * r))
			ring.append(loop)
		kit.loft(BikeMaterials.alloy(), ring)


static func _knobs(kit: MeshKit, tread: Array, centre: Vector3, carcass: float, knob: float,
		width: float) -> void:
	var count: int = tread[1] if kit.detail == 0 else int(tread[1] * 0.6)
	var half: float = width * 0.5
	var pitch: float = TAU / count
	var verts := PackedVector3Array()
	var tris := PackedInt32Array()
	var tags := PackedFloat32Array()
	for row: Array in tread[2]:
		var across: float = row[0] * half
		# Shoulder blocks sit lower, following the rounded cross section.
		var drop: float = pow(absf(row[0]), 2.6) * width * 0.16
		var seat: float = carcass - drop - 0.006
		var top: float = carcass + knob - drop
		for i: int in count:
			var mid: float = (i + row[3]) * pitch
			var corners := PackedVector3Array()
			for level: int in 2:
				var r: float = seat if level == 0 else top
				var shrink: float = 1.0 if level == 0 else 0.82
				var dx: float = row[1] * half * 0.5 * shrink
				var da: float = row[2] * pitch * 0.5 * shrink
				for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					var a: float = mid + corner.y * da
					# A flat block face would dip inside the circle between its ends; this keeps its middle on it.
					var rr: float = r / cos(da)
					corners.append(centre + Vector3(across + corner.x * dx, cos(a) * rr, sin(a) * rr))
			# Corners are repeated per face so blocks keep crisp edges. The hidden base is left open.
			for face: Array in [[7, 6, 5, 4], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]]:
				var first: int = verts.size()
				for k: int in face:
					verts.append(corners[k])
					tags.append(1.0 if k >= 4 else 0.0)
				tris.append_array(PackedInt32Array([first, first + 1, first + 2, first, first + 2, first + 3]))
	kit.raw(BikeMaterials.rubber(), verts, tris, tags)


static func _spokes(kit: MeshKit, centre: Vector3, hub: float, rim: float) -> void:
	var count: int = [32, 24, 8][kit.detail]
	for i: int in count:
		var a: float = TAU * i / count
		var side: float = 1.0 if i % 2 == 0 else -1.0
		# Crossed lacing: each spoke leaves the hub flange at a tangent.
		var lead: float = (1.0 if (i / 2) % 2 == 0 else -1.0) * 0.55
		var from := centre + Vector3(side * 0.045, cos(a + lead) * hub, sin(a + lead) * hub)
		var to := centre + Vector3(side * 0.008, cos(a) * rim, sin(a) * rim)
		kit.rod(BikeMaterials.chrome(), from, to, 0.0024 if kit.detail < 2 else 0.005, 3)
		if kit.detail == 0:
			kit.rod(BikeMaterials.alloy(), to.lerp(from, 0.11), to, 0.0045, 4)
	for side: float in [-1.0, 1.0]:
		kit.disc(BikeMaterials.alloy(), centre + Vector3(side * 0.045, 0, 0), Vector3.RIGHT, hub, 0.012, 16)


static func _cast(kit: MeshKit, mat: Material, centre: Vector3, hub: float, rim: float) -> void:
	for i: int in 6:
		var a: float = TAU * i / 6.0
		for fork: float in ([0.0] if kit.detail == 2 else [-1.0, 1.0]):
			var path := PackedVector3Array()
			for step: Vector2 in [Vector2(hub * 0.7, 0.0), Vector2(rim * 0.55, 0.05), Vector2(rim + 0.006, 0.17)]:
				var b: float = a + step.y * fork
				path.append(centre + Vector3(0, cos(b) * step.x, sin(b) * step.x))
			kit.tube(mat, path, PackedFloat32Array([0.022, 0.013, 0.012]), 6)
	kit.disc(mat, centre, Vector3.RIGHT, hub * 1.25, 0.07, 18)


## Handlebars, triple clamps, outer fork tubes and controls: everything that steers but does not slide.
static func steering(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var clamp_mat: Material = BikeMaterials.dark_metal()
	var tilt := Basis(Vector3.RIGHT, at.rake)
	for y: float in [at.clamp_top_y, at.clamp_bottom_y]:
		var mid: Vector3 = at.fork_point(y).lerp(at.steer_point(y), 0.5)
		kit.box(clamp_mat, mid, Vector3(0.26, 0.032, 0.085), tilt, 0.012)
	var bottom: float = at.fork_split
	var top: float = at.fork_distance(at.clamp_top_y) + 0.028
	var leg: Material = BikeMaterials.painted_metal(Color(0.09, 0.09, 0.1)) if look.wheels == "spoke" else BikeMaterials.alloy()
	for side: float in [-1.0, 1.0]:
		var x := Vector3(side * 0.102, 0, 0)
		kit.rod(leg, at.fork_along(bottom) + x, at.fork_along(top) + x, 0.029, 14)
		if kit.detail == 2:
			continue
		kit.rod(BikeMaterials.alloy(), at.fork_along(bottom - 0.012) + x, at.fork_along(bottom + 0.012) + x, 0.033, 14)
		kit.rod(BikeMaterials.chrome(), at.fork_along(top) + x, at.fork_along(top + 0.012) + x, 0.019, 8)

	BikeDetails.cockpit(kit, look, at)
	var g: Vector3 = at.grip
	var centre_y: float = at.clamp_top_y + 0.048 + maxf(0.0, look.bar_rise - 0.1) * 1.5
	var bar_z: float = at.fork_point(at.clamp_top_y).z + 0.012
	var half: float = look.bar_width * 0.5
	var bar := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		var pts: Array[Vector3] = [Vector3(side * (half - 0.004), g.y, g.z), Vector3(side * (half - 0.14), g.y, g.z - 0.002),
			Vector3(side * 0.17, g.y - look.bar_rise * 0.45, bar_z + 0.01), Vector3(side * 0.09, centre_y, bar_z)]
		if side > 0.0:
			pts.reverse()
		bar.append_array(PackedVector3Array(pts))
		kit.rod(clamp_mat, Vector3(side * 0.055, at.clamp_top_y, bar_z + 0.005), Vector3(side * 0.055, centre_y + 0.012, bar_z), 0.019, 8)
	kit.tube(BikeMaterials.alloy() if look.frame != "cradle" else BikeMaterials.chrome(), kit.curve(bar, 3), PackedFloat32Array([0.0125]), 10)
	for side: float in [-1.0, 1.0]:
		var outer := Vector3(side * half, g.y, g.z)
		var inner := Vector3(side * (half - 0.122), g.y, g.z)
		kit.rod(BikeMaterials.hose(), inner, outer, 0.0175, 12)
		if kit.detail == 0:
			for i: int in 7:
				kit.disc(BikeMaterials.hose(), inner.lerp(outer, 0.14 + 0.12 * i), Vector3.RIGHT, 0.0188, 0.006, 12)
		kit.disc(BikeMaterials.hose(), inner, Vector3.RIGHT, 0.025, 0.008, 12)
		if kit.detail < 2:
			# The perch; the lever is a part of its own.
			kit.box(clamp_mat, inner + Vector3(-side * 0.025, 0, -0.005), Vector3(0.04, 0.036, 0.04))
	var guards: String = BikeSculpt.pick(&"guards", look)
	if not guards.is_empty():
		BikeSculpt.add(kit, guards, at)
	elif look.wind == "hand_guards" or look.wind == "rally_screen" or look.protection == "full":
		var mat: Material = BikeMaterials.role(&"primary")
		for side: float in [-1.0, 1.0]:
			var rings: Array[PackedVector3Array] = []
			for s: Array in [[0.15, 0.014, 0.094], [0.11, 0.03, 0.106], [0.05, 0.04, 0.11], [0.0, 0.037, 0.104], [-0.022, 0.018, 0.08]]:
				var x: float = side * (half - s[0])
				var ring := PackedVector3Array()
				for i: int in 5:
					var t: float = i / 2.0 - 1.0
					ring.append(Vector3(x, g.y + t * s[1], g.z - s[2] + 0.022 * t * t))
				ring.append(ring[4])
				ring.append(ring[4] + Vector3(0, 0, 0.004))
				for i: int in 5:
					var t: float = 1.0 - i / 2.0
					ring.append(Vector3(x, g.y + t * s[1], g.z - s[2] + 0.022 * t * t + 0.004))
				ring.append(ring[ring.size() - 1])
				ring.append(ring[0])
				rings.append(ring)
			kit.loft(mat, rings)
			kit.tube(BikeMaterials.alloy(), kit.curve(PackedVector3Array([Vector3(side * (half - 0.16), g.y, g.z),
				Vector3(side * (half - 0.12), g.y, g.z - 0.092), Vector3(side * (half + 0.012), g.y, g.z - 0.07),
				Vector3(side * (half + 0.004), g.y, g.z)]), 4), PackedFloat32Array([0.0085]), 8)


## Where a lever turns, on the left (side -1) or the right.
static func lever_pivot(look: BikeLook, at: BikeLayout, side: float) -> Vector3:
	return Vector3(side * (look.bar_width * 0.5 - 0.142), at.grip.y - 0.004, at.grip.z - 0.03)


## Clutch on the left, front brake on the right.
static func lever(kit: MeshKit, look: BikeLook, at: BikeLayout, side: float) -> void:
	if kit.detail >= 2:
		return
	var outer := Vector3(side * look.bar_width * 0.5, at.grip.y, at.grip.z)
	var inner: Vector3 = outer - Vector3(side * 0.122, 0.0, 0.0)
	kit.tube(BikeMaterials.alloy(), kit.curve(PackedVector3Array([lever_pivot(look, at, side),
		inner + Vector3(side * 0.03, -0.012, -0.068), outer + Vector3(-side * 0.012, -0.018, -0.058)]), 3),
		PackedFloat32Array([0.0065]), 6)


## The sliding half of the fork: chrome tubes, axle clamps, guards and front caliper.
static func fork_lowers(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	BikeDetails.fork_line(kit, at)
	for side: float in [-1.0, 1.0]:
		var x := Vector3(side * 0.102, 0, 0)
		kit.rod(BikeMaterials.chrome(), at.fork_along(0.0) + x, at.fork_along(at.fork_split + 0.14) + x, 0.02, 12)
		kit.rod(BikeMaterials.alloy(), at.fork_along(-0.035) + x, at.fork_along(0.075) + x, 0.027, 10)
		if look.tyre_tread != "road":
			var guard := Vector3(side * 0.12, 0, 0) + at.ahead * 0.02
			kit.tube(BikeMaterials.role(&"secondary"), PackedVector3Array([at.fork_along(0.02) + guard,
				at.fork_along(0.09) + guard, at.fork_along(at.fork_split - 0.09) + guard,
				at.fork_along(at.fork_split - 0.03) + guard]), PackedFloat32Array([0.012, 0.027, 0.027, 0.018]), 8)
	var caliper: Vector3 = at.front_axle + Vector3(-0.072, 0, 0) + at.up_axis * 0.075 - at.ahead * 0.085
	kit.box(caliper_paint(look), caliper, Vector3(0.05, 0.11, 0.055), Basis(Vector3.RIGHT, at.rake + 0.7))
	kit.rod(BikeMaterials.alloy(), at.front_axle + Vector3(-0.098, 0, 0), caliper + Vector3(-0.02, 0, 0), 0.015, 6)
	if look.protection == "full":
		kit.disc(BikeMaterials.dark_metal(), at.front_axle + Vector3(-0.098, 0, 0), Vector3.RIGHT, 0.085, 0.006, 16)


static func swingarm(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var mat: Material = BikeMaterials.alloy() if look.frame == "perimeter" or look.frame == "backbone" \
		else BikeMaterials.role(&"frame")
	var p: Vector3 = at.pivot
	var b: Vector3 = at.rear_axle
	for side: float in [-1.0, 1.0]:
		var rings: Array[PackedVector3Array] = []
		for s: Array in [[0.0, 0.092, 0.045], [0.35, 0.11, 0.038], [1.06, 0.11, 0.024]]:
			var c: Vector3 = p.lerp(b, s[0]) + Vector3(side * s[1], 0, 0)
			var h: float = s[2]
			rings.append(PackedVector3Array([c + Vector3(-0.016, h, 0), c + Vector3(0.016, h, 0),
				c + Vector3(0.021, h - 0.008, 0), c + Vector3(0.021, -h + 0.008, 0), c + Vector3(0.016, -h, 0),
				c + Vector3(-0.016, -h, 0), c + Vector3(-0.021, -h + 0.008, 0), c + Vector3(-0.021, h - 0.008, 0)]))
		kit.loft(mat, rings)
		kit.disc(BikeMaterials.dark_metal(), b + Vector3(side * 0.13, 0, 0), Vector3.RIGHT, 0.022, 0.014, 8)
	kit.rod(mat, p + Vector3(-0.11, 0, 0.0), p + Vector3(0.11, 0, 0.0), 0.03, 10)
	kit.rod(mat, p.lerp(b, 0.3) + Vector3(-0.11, 0, 0), p.lerp(b, 0.3) + Vector3(0.11, 0, 0), 0.026, 8)
	var caliper: Vector3 = b + Vector3(0.072, 0.082 * at.rear_radius / 0.33, -0.03)
	kit.box(caliper_paint(look), caliper, Vector3(0.045, 0.05, 0.09), Basis(Vector3.RIGHT, 0.3))

	# Chain: two runs and a half wrap round each sprocket, on the left.
	var out_: float = 0.075 + chain_out(look)
	var front: Vector3 = p + Vector3(-out_, 0.0, -0.075)
	var rear: Vector3 = b + Vector3(-out_, 0, 0)
	var rr: float = 0.102 * at.rear_radius / 0.33
	var fr: float = 0.038
	var loop := PackedVector3Array()
	for i: int in 7:
		var a: float = PI * i / 6.0
		loop.append(rear + Vector3(0, cos(a) * rr, sin(a) * rr))
	for i: int in 7:
		var a: float = PI + PI * i / 6.0
		loop.append(front + Vector3(0, cos(a) * fr, sin(a) * fr))
	loop.append(loop[0])
	if kit.detail == 0:
		BikeDetails.chain(kit, loop)
	else:
		kit.tube(BikeMaterials.dark_metal(), loop, PackedFloat32Array([0.0085]), 5)
	BikeDetails.swingarm(kit, at, chain_out(look))
	kit.disc(BikeMaterials.alloy(), front, Vector3.RIGHT, fr - 0.005, 0.012, 12)
	if kit.detail < 2:
		kit.box(BikeMaterials.plastic(Color(0.05, 0.05, 0.05)), p.lerp(b, 0.72) + Vector3(-0.092 - chain_out(look), 0.068, 0),
			Vector3(0.022, 0.014, 0.16), Basis(Vector3.RIGHT, atan2(p.y - b.y, b.z - p.z)), 0.004)


## Built at rest length; BikeVisual aims and stretches it to follow the swingarm.
static func shock(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var a: Vector3 = at.shock_top
	var b: Vector3 = at.shock_bottom
	kit.rod(BikeMaterials.chrome(), a, b, 0.012, 8)
	kit.rod(BikeMaterials.dark_metal(), a, a.lerp(b, 0.28), 0.028, 10)
	var dir: Vector3 = (b - a).normalized()
	var u: Vector3 = dir.cross(Vector3.RIGHT).normalized()
	var v: Vector3 = dir.cross(u)
	var spring := PackedVector3Array()
	var turns: float = 8.0
	var steps: int = [90, 44, 4][kit.detail]
	for i: int in steps + 1:
		var t: float = float(i) / steps
		var angle: float = t * turns * TAU
		var coil: Vector3 = (u * cos(angle) + v * sin(angle)) * 0.038 if kit.detail < 2 else Vector3.ZERO
		spring.append(a.lerp(b, lerpf(0.2, 0.9, t)) + coil)
	kit.tube(BikeMaterials.role(&"spring"), spring,
		PackedFloat32Array([0.0065 if kit.detail < 2 else 0.035]), 5)
