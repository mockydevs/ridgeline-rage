class_name BikeBodywork
extends RefCounted
## Tank and shrouds, seat, fenders, lights, screens, luggage and the race number.


static func _st(z: float, yb: float, yt: float, wb: float, wt: float, power: float = 2.6) -> PackedFloat32Array:
	return PackedFloat32Array([z, yb, yt, wb, wt, power])


static func _poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in points:
		out.append(Vector2(p[0], p[1]))
	return out


static func tank(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var paint: Material = BikeMaterials.body_paint(look)
	var trim: Material = BikeMaterials.plastic(look.secondary)
	var h: float = at.seat_height
	var z0: float = at.steer_point(h).z + 0.055 ## just behind the steering head
	var z1: float = at.seat_front_z + 0.07
	var zm: float = lerpf(z0, z1, 0.45)
	var p: Vector3 = at.pivot
	match look.tank:
		"teardrop":
			kit.body(paint, [_st(z0, h - 0.04, h + 0.025, 0.05, 0.04, 2.0), _st(z0 + 0.07, h - 0.09, h + 0.09, 0.14, 0.1, 2.2),
				_st(zm + 0.02, h - 0.095, h + 0.095, 0.155, 0.095, 2.2), _st(z1, h - 0.07, h + 0.03, 0.095, 0.06, 2.2),
				_st(z1 + 0.09, h - 0.055, h - 0.02, 0.035, 0.025, 2.0)], 24)
			kit.disc(BikeMaterials.chrome(), Vector3(0, h + 0.098, zm - 0.03), Vector3.UP, 0.035, 0.02, 16)
		"slim":
			kit.body(paint, [_st(z0, h - 0.09, h + 0.025, 0.07, 0.065, 3.0), _st(z0 + 0.07, h - 0.14, h + 0.07, 0.125, 0.135, 4.0),
				_st(zm, h - 0.13, h + 0.06, 0.14, 0.135, 4.0), _st(z1 + 0.02, h - 0.1, h + 0.018, 0.115, 0.105, 3.5),
				_st(z1 + 0.11, h - 0.08, h - 0.025, 0.085, 0.065, 3.0)], 24)
			kit.disc(BikeMaterials.matte(), Vector3(0, h + 0.07, zm - 0.05), Vector3.UP, 0.04, 0.012, 20)
			kit.disc(BikeMaterials.alloy(), Vector3(0, h + 0.08, zm - 0.05), Vector3.UP, 0.029, 0.016, 20)
			if kit.detail == 0:
				for i: int in 10:
					var a: float = TAU * i / 10.0
					kit.rod(BikeMaterials.alloy(), Vector3(cos(a) * 0.029, h + 0.074, zm - 0.05 + sin(a) * 0.029),
						Vector3(cos(a) * 0.029, h + 0.087, zm - 0.05 + sin(a) * 0.029), 0.004, 5)
		"rally":
			kit.body(paint, [_st(z0 - 0.01, h - 0.1, h + 0.06, 0.075, 0.06, 3.0), _st(z0 + 0.08, h - 0.23, h + 0.105, 0.175, 0.095, 3.0),
				_st(zm + 0.03, h - 0.24, h + 0.075, 0.17, 0.085, 3.0), _st(z1 + 0.02, h - 0.15, h - 0.015, 0.095, 0.06, 2.8),
				_st(z1 + 0.08, h - 0.11, h - 0.04, 0.06, 0.045, 2.5)], 24)
			kit.disc(BikeMaterials.alloy(), Vector3(0, h + 0.11, z0 + 0.1), Vector3.UP, 0.035, 0.02, 14)
		"adventure":
			kit.body(paint, [_st(z0 - 0.04, h - 0.08, h + 0.085, 0.1, 0.08, 3.0), _st(z0 + 0.06, h - 0.17, h + 0.155, 0.2, 0.13, 3.0),
				_st(zm + 0.03, h - 0.18, h + 0.125, 0.195, 0.115, 3.0), _st(z1 + 0.01, h - 0.13, h + 0.01, 0.115, 0.08, 2.8),
				_st(z1 + 0.09, h - 0.1, h - 0.035, 0.07, 0.05, 2.5)], 24)
			kit.disc(BikeMaterials.dark_metal(), Vector3(0, h + 0.155, zm - 0.04), Vector3.UP, 0.05, 0.018, 18)
		"none":
			# Just a small airbox cover; the fuel sits low.
			kit.body(BikeMaterials.plastic(look.primary), [_st(z0 + 0.03, h - 0.1, h - 0.03, 0.04, 0.03),
				_st(zm, h - 0.15, h - 0.02, 0.075, 0.05), _st(z1, h - 0.14, h - 0.06, 0.055, 0.04)], 14)

	for side: float in [-1.0, 1.0]:
		# Radiator shrouds on the dirt style tanks, knee trim on the big ones. Their top and rear
		# edges run on into the seat and side covers so the bodywork reads as one line.
		if look.tank == "slim" or look.tank == "rally":
			var out: float = 0.148 if look.tank == "slim" else 0.172
			var low: float = h - (0.31 if look.tank == "slim" else 0.36)
			var shroud: PackedVector3Array = kit.slab(paint, _poly([[z0 - 0.085, h - 0.015], [z0 + 0.02, h + 0.06], [zm + 0.03, h + 0.035], [z1 + 0.07, h - 0.025],
				[p.z - 0.04, h - 0.07], [z1 + 0.1, h - 0.11], [zm + 0.04, h - 0.155], [z0 + 0.09, low], [z0 + 0.0, low + 0.02],
				[z0 - 0.05, h - 0.18]]), out - 0.008, side, 0.012, 0.022)
			for corner: int in [1, 3, 7]:
				kit.bolt(BikeMaterials.dark_metal(), shroud[corner] + Vector3(-side * 0.001, 0, 0), Vector3(side, 0, 0))
			# Black vent and lower trim.
			kit.slab(BikeMaterials.matte(), _poly([[z0 + 0.0, h - 0.11], [z0 + 0.13, h - 0.14], [z0 + 0.07, low + 0.07], [z0 + 0.005, low + 0.09]]),
				out + 0.025, side, 0.004, 0.002)
		elif look.tank == "adventure":
			kit.slab(trim, _poly([[z0 - 0.07, h + 0.04], [z0 + 0.1, h - 0.03], [z0 + 0.12, h - 0.22], [z0 + 0.04, h - 0.28], [z0 - 0.04, h - 0.17]]),
				0.175, side, 0.012, 0.022)
		if look.tank != "none":
			var cover: PackedVector3Array = kit.slab(paint, _cover_outline(look, at), 0.108, side, 0.01, 0.02)
			for corner: int in [0, 5]:
				kit.bolt(BikeMaterials.dark_metal(), cover[corner] + Vector3(-side * 0.001, 0, 0), Vector3(side, 0, 0))
			# Number panel under the seat.
			kit.slab(trim, _poly([[p.z - 0.035, h - 0.092], [p.z + 0.19, h - 0.085], [p.z + 0.14, h - 0.2], [p.z + 0.005, h - 0.215]]),
				0.136, side, 0.005, 0.003)
	if look.number > 0:
		for side: float in [-1.0, 1.0]:
			var centre := Vector3(side * 0.147, h - 0.148, p.z + 0.072)
			var basis := Basis(Vector3(0, 0, -side), Vector3.UP, Vector3(side, 0, 0))
			if look.tank == "none":
				kit.box(trim, centre - Vector3(side * 0.006, 0, 0), Vector3(0.14, 0.095, 0.01), basis, 0.004)
			digits(kit, look.number, centre, basis, 0.072, _ink(look.secondary if look.tank != "none" else look.secondary))


## Side cover below the seat, running back to the tip of the tail.
static func _cover_outline(look: BikeLook, at: BikeLayout) -> PackedVector2Array:
	var h: float = at.seat_height
	var z: float = at.pivot.z
	var b: float = at.rear_axle.z
	var tip: Array = [b + 0.14, h - 0.035] if look.front_fender == "high" or look.front_fender == "beak" else [b - 0.02, h - 0.07]
	return _poly([[z - 0.12, h - 0.06], [z + 0.1, h - 0.06], [b - 0.1, h - 0.055], tip,
		[b - 0.06, h - 0.115], [z + 0.17, h - 0.215], [z + 0.03, h - 0.255], [z - 0.06, h - 0.19]])


## Black or white, whichever reads on the plate.
static func _ink(plate: Color) -> Material:
	return BikeMaterials.plastic(Color(0.02, 0.02, 0.02) if plate.get_luminance() > 0.3 else Color(0.93, 0.93, 0.9))


## Block digits on a plate. basis.x reads left to right, basis.z faces the viewer.
static func digits(kit: MeshKit, number: int, centre: Vector3, basis: Basis, height: float,
		mat: Material = null) -> void:
	if kit.detail > 1:
		return
	# Seven segments as bits: top, upper right, lower right, bottom, lower left, upper left, middle.
	const SEGMENTS: PackedInt32Array = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]
	# x and y place the segment, z is 1 for the upright ones.
	const PLACE: Array[Vector3] = [Vector3(0, 1, 0), Vector3(1, 0.5, 1), Vector3(1, -0.5, 1), Vector3(0, -1, 0),
		Vector3(-1, -0.5, 1), Vector3(-1, 0.5, 1), Vector3(0, 0, 0)]
	var text: String = str(number)
	var w: float = height * 0.52
	var stroke: float = height * 0.15
	var advance: float = w + stroke * 0.8
	for i: int in text.length():
		var origin: Vector3 = centre + basis.x * ((i - (text.length() - 1) * 0.5) * advance)
		var bits: int = SEGMENTS[text.unicode_at(i) - 48]
		for k: int in 7:
			if bits & (1 << k) == 0:
				continue
			var spot: Vector3 = PLACE[k]
			var pos: Vector3 = origin + basis.x * (spot.x * (w - stroke) * 0.5) + basis.y * (spot.y * (height - stroke) * 0.5)
			var size := Vector3(stroke, height * 0.5, 0.004) if spot.z > 0.5 else Vector3(w, stroke, 0.004)
			kit.box(BikeMaterials.plastic(Color(0.02, 0.02, 0.02)) if mat == null else mat, pos, size, basis, 0.001)


static func seat(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var h: float = at.seat_height
	var zf: float = at.seat_front_z
	var zs: float = at.seat_point.z
	var zr: float = at.rear_axle.z - 0.03
	var stations: Array[PackedFloat32Array] = []
	match look.seat:
		"flat":
			# Long narrow motocross saddle that climbs up onto the tank.
			var front: float = lerpf(zf, at.head_z, 0.4)
			stations = [_st(front, h - 0.0, h + 0.035, 0.035, 0.025), _st(zf, h - 0.07, h + 0.012, 0.075, 0.055, 3.0),
				_st(zs, h - 0.075, h, 0.095, 0.075, 3.0), _st(zr - 0.1, h - 0.06, h + 0.012, 0.09, 0.07, 3.0),
				_st(zr + 0.03, h - 0.035, h + 0.022, 0.06, 0.045, 2.6)]
		"bench":
			# Long and flat: room for a rider and a passenger.
			stations = [_st(zf, h - 0.085, h - 0.015, 0.07, 0.06), _st(zf + 0.08, h - 0.1, h + 0.002, 0.125, 0.115, 3.4),
				_st(zs, h - 0.1, h, 0.138, 0.125, 3.4), _st(zr + 0.09, h - 0.095, h + 0.002, 0.135, 0.122, 3.4),
				_st(zr + 0.145, h - 0.075, h - 0.012, 0.09, 0.08, 3.0)]
		"stepped":
			stations = [_st(zf, h - 0.08, h - 0.01, 0.065, 0.05), _st(zs - 0.04, h - 0.09, h - 0.005, 0.135, 0.12, 3.0),
				_st(zs + 0.08, h - 0.08, h + 0.012, 0.135, 0.12, 3.0), _st(zs + 0.15, h - 0.07, h + 0.088, 0.11, 0.09, 3.0),
				_st(zr, h - 0.05, h + 0.092, 0.095, 0.08, 3.0), _st(zr + 0.07, h - 0.02, h + 0.07, 0.05, 0.04)]
		"trials":
			stations = [_st(zs - 0.09, h - 0.035, h - 0.01, 0.035, 0.03), _st(zs, h - 0.035, h, 0.065, 0.05),
				_st(zs + 0.13, h - 0.03, h - 0.004, 0.055, 0.04), _st(zs + 0.2, h - 0.025, h - 0.008, 0.02, 0.015)]
	kit.body(BikeMaterials.vinyl(look.seat_color), stations, 24)
	BikeDetails.stitching(kit, stations)


## Rear fender, tail light and plate.
static func tail(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var paint: Material = BikeMaterials.plastic(look.primary)
	var h: float = maxf(at.seat_height, at.rear_radius * 2.0 + 0.14)
	var zs: float = at.seat_point.z
	var b: Vector3 = at.rear_axle
	var lamp_at: Vector3
	match look.front_fender:
		"low":
			# Road style guard following the wheel, set high enough to clear full travel.
			var path := PackedVector3Array()
			var r: float = at.rear_radius + 0.14
			for i: int in 8:
				var a: float = lerpf(-0.75, 1.15, i / 7.0)
				path.append(Vector3(0, b.y + cos(a) * r, b.z + sin(a) * r))
			kit.shell(paint, path, PackedFloat32Array([0.14, 0.17, 0.17, 0.17, 0.16, 0.15, 0.13, 0.09]), 0.06)
			lamp_at = path[6] + Vector3(0, 0.015, 0.02)
		"minimal":
			var path := PackedVector3Array([Vector3(0, h - 0.09, zs + 0.1), Vector3(0, h - 0.07, b.z - 0.04), Vector3(0, h - 0.035, b.z + 0.1)])
			kit.shell(paint, kit.curve(path, 4), PackedFloat32Array([0.15, 0.13, 0.12, 0.11, 0.1, 0.09, 0.08, 0.06, 0.03]), 0.035)
			lamp_at = Vector3(0, h - 0.06, b.z + 0.09)
		_:
			var path := PackedVector3Array([Vector3(0, h - 0.075, zs + 0.12), Vector3(0, h - 0.035, b.z - 0.12),
				Vector3(0, h - 0.008, b.z + 0.07), Vector3(0, h - 0.012, b.z + 0.19), Vector3(0, h - 0.048, b.z + 0.28)])
			kit.shell(paint, kit.curve(path, 3), PackedFloat32Array([0.2, 0.22, 0.23, 0.23, 0.22, 0.22, 0.21, 0.19, 0.17, 0.15, 0.12, 0.09, 0.05]), 0.075)
			# Black mudflap underneath carries the light and plate.
			kit.shell(BikeMaterials.matte(), PackedVector3Array([Vector3(0, h - 0.13, b.z - 0.04), Vector3(0, h - 0.08, b.z + 0.13)]),
				PackedFloat32Array([0.14, 0.09]), 0.03)
			lamp_at = Vector3(0, h - 0.08, b.z + 0.14)
	kit.box(BikeMaterials.tail_lamp(), lamp_at, Vector3(0.07, 0.032, 0.035))
	if look.headlight != "plate":
		# Plate and lamp on one black bracket.
		var basis := Basis(Vector3.RIGHT, -0.22)
		var plate_at: Vector3 = lamp_at + Vector3(0, -0.085, 0.04)
		kit.box(BikeMaterials.matte(), plate_at - basis.z * 0.008, Vector3(0.125, 0.105, 0.008), basis, 0.003)
		kit.box(BikeMaterials.plastic(Color(0.9, 0.9, 0.86)), plate_at, Vector3(0.108, 0.088, 0.006), basis, 0.002)
		for side: float in [-1.0, 1.0]:
			kit.rod(BikeMaterials.matte(), lamp_at + Vector3(side * 0.035, -0.008, -0.01), plate_at + Vector3(side * 0.035, 0.035, -0.012), 0.008, 6)
			kit.bolt(BikeMaterials.alloy(), plate_at + basis * Vector3(side * 0.044, 0.032, 0.003), basis.z, 0.004)
		# Indicators.
		for side: float in ([] if kit.detail > 1 else [-1.0, 1.0]):
			var stalk: Vector3 = lamp_at + Vector3(side * 0.035, -0.025, -0.005)
			kit.rod(BikeMaterials.matte(), stalk, stalk + Vector3(side * 0.055, 0, 0.005), 0.006, 6)
			kit.rod(BikeMaterials.plastic(Color(0.9, 0.4, 0.01)), stalk + Vector3(side * 0.055, 0, 0.005), stalk + Vector3(side * 0.088, 0, 0.007), 0.012, 10)


## Front fender parts that steer with the clamps.
static func front_fender_fixed(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var paint: Material = BikeMaterials.plastic(look.primary)
	var y: float = at.clamp_bottom_y - 0.035
	var z: float = at.fork_point(y).z
	match look.front_fender:
		"high":
			var path := PackedVector3Array([Vector3(0, y - 0.085, z - 0.45), Vector3(0, y - 0.022, z - 0.29), Vector3(0, y + 0.004, z - 0.11),
				Vector3(0, y - 0.01, z + 0.07), Vector3(0, y - 0.085, z + 0.2)])
			kit.shell(paint, kit.curve(path, 3), PackedFloat32Array([0.025, 0.065, 0.095, 0.11, 0.12, 0.13, 0.14, 0.145, 0.145, 0.14, 0.13, 0.11, 0.07]), 0.042)
		"beak":
			var path := PackedVector3Array([Vector3(0, y + 0.02, z - 0.36), Vector3(0, y + 0.065, z - 0.24), Vector3(0, y + 0.1, z - 0.14), Vector3(0, y + 0.12, z - 0.07)])
			kit.shell(paint, kit.curve(path, 3), PackedFloat32Array([0.025, 0.07, 0.11, 0.14, 0.16, 0.175, 0.19, 0.2, 0.21, 0.21]), 0.06, 0.016)


## Fender parts carried by the sliding fork legs, so they follow the wheel.
static func front_fender_sliding(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if look.front_fender == "high":
		return
	var low: bool = look.front_fender == "low"
	var paint: Material = BikeMaterials.plastic(look.secondary if look.front_fender == "beak" else look.primary)
	var r: float = at.front_radius + (0.03 if low else 0.04)
	var from: float = -0.95 if low else -0.35
	var to: float = 0.75 if low else 0.45
	var path := PackedVector3Array()
	for i: int in 8:
		var a: float = lerpf(from, to, i / 7.0)
		path.append(at.front_axle + Vector3(0, cos(a) * r, sin(a) * r))
	kit.shell(paint, path, PackedFloat32Array([0.09, 0.13, 0.14, 0.14, 0.14, 0.135, 0.12, 0.09]), 0.045)
	for side: float in [-1.0, 1.0]:
		kit.rod(BikeMaterials.dark_metal(), at.fork_along(0.2) + Vector3(side * 0.09, 0, 0), path[4] + Vector3(side * 0.055, -0.035, 0), 0.007, 6)


## Lights mounted on the fork.
static func headlight_steering(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var y: float = at.head_top_y - 0.075
	var z: float = at.fork_point(y).z - 0.085
	var lamp: Material = BikeMaterials.lamp()
	var number_at := Vector3.ZERO
	match look.headlight:
		"plate":
			var plate: Material = BikeMaterials.plastic(look.secondary)
			kit.body(plate, [_st(z - 0.022, y - 0.085, y + 0.105, 0.075, 0.115, 5.0), _st(z + 0.0, y - 0.095, y + 0.115, 0.09, 0.125, 5.0),
				_st(z + 0.018, y - 0.09, y + 0.11, 0.08, 0.115, 5.0)], 20)
			number_at = Vector3(0, y + 0.01, z - 0.026)
		"mask":
			# Flat faced, shield shaped mask: number panel above, lamp below.
			var paint: Material = BikeMaterials.plastic(look.primary)
			kit.body(paint, [_st(z - 0.035, y - 0.125, y + 0.12, 0.042, 0.092, 7.0), _st(z - 0.012, y - 0.15, y + 0.14, 0.06, 0.12, 7.0),
				_st(z + 0.025, y - 0.12, y + 0.105, 0.05, 0.095, 5.0)], 24)
			kit.box(BikeMaterials.matte(), Vector3(0, y - 0.048, z - 0.036), Vector3(0.11, 0.092, 0.008))
			kit.body(lamp, [_st(z - 0.048, y - 0.082, y - 0.016, 0.03, 0.046, 5.0), _st(z - 0.038, y - 0.085, y - 0.013, 0.033, 0.05, 5.0)], 16)
			number_at = Vector3(0, y + 0.055, z - 0.047)
		"round":
			var c := Vector3(0, y - 0.015, z - 0.015)
			var shell_mat: Material = BikeMaterials.painted_metal(look.primary)
			kit.revolve(shell_mat, c, Vector3.BACK, PackedVector2Array([Vector2(-0.045, 0), Vector2(-0.045, 0.092), Vector2(0.02, 0.085),
				Vector2(0.065, 0.055), Vector2(0.085, 0)]), 28)
			kit.revolve(BikeMaterials.chrome(), c, Vector3.BACK, PackedVector2Array([Vector2(-0.062, 0.077), Vector2(-0.06, 0.098),
				Vector2(-0.04, 0.098), Vector2(-0.04, 0.077)]), 28)
			kit.revolve(lamp, c, Vector3.BACK, PackedVector2Array([Vector2(-0.064, 0), Vector2(-0.056, 0.05), Vector2(-0.045, 0.078), Vector2(-0.03, 0)]), 28)
			for side: float in [-1.0, 1.0]:
				kit.rod(BikeMaterials.dark_metal(), c + Vector3(side * 0.08, 0, 0.01), at.fork_point(y) + Vector3(side * 0.1, 0, 0), 0.009, 6)
			# Instrument pod above the lamp.
			kit.disc(BikeMaterials.chrome(), Vector3(0, at.clamp_top_y + 0.065, at.fork_point(at.clamp_top_y).z - 0.04), Vector3(0, 1, 0.5), 0.042, 0.04, 18)
	if look.number > 0 and number_at != Vector3.ZERO:
		var basis := Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
		if look.headlight == "mask":
			kit.box(BikeMaterials.plastic(Color(0.94, 0.94, 0.91)), number_at + Vector3(0, 0, 0.008), Vector3(0.13, 0.078, 0.01), basis, 0.003)
		digits(kit, look.number, number_at, basis, 0.1 if look.headlight == "plate" else 0.06,
			_ink(look.secondary if look.headlight == "plate" else Color.WHITE))


## Fairing mounted lights that stay with the frame while the bars turn.
static func headlight_frame(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if look.headlight != "tower" and look.headlight != "twin":
		return
	var paint: Material = BikeMaterials.body_paint(look)
	var y: float = at.head_top_y - 0.04
	var z: float = at.fork_point(y).z - 0.135
	var dark: Material = BikeMaterials.plastic(look.seat_color)
	var zb: float = at.steer_point(at.head_bottom_y).z + 0.08
	for side: float in [-1.0, 1.0]:
		kit.rod(BikeMaterials.dark_metal(), at.steer_point(at.head_bottom_y) + Vector3(side * 0.03, 0.03, -0.02), Vector3(side * 0.13, y - 0.04, z + 0.06), 0.012, 6)
	if look.headlight == "tower":
		# Tall narrow rally tower with stacked lamps and side cheeks.
		for side: float in [-1.0, 1.0]:
			kit.slab(paint, _poly([[z - 0.05, y + 0.04], [z + 0.05, y + 0.14], [zb + 0.02, y - 0.05], [zb + 0.03, y - 0.22], [z + 0.06, y - 0.2], [z - 0.05, y - 0.08]]),
				0.135, side, 0.01, 0.026)
		kit.body(paint, [_st(z - 0.045, y - 0.12, y + 0.075, 0.08, 0.09, 4.0), _st(z + 0.02, y - 0.14, y + 0.11, 0.11, 0.12, 4.0),
			_st(z + 0.055, y - 0.12, y + 0.09, 0.09, 0.1, 4.0)], 20)
		for i: int in 2:
			kit.disc(BikeMaterials.chrome(), Vector3(0, y + 0.03 - 0.085 * i, z - 0.045), Vector3.BACK, 0.043, 0.012, 20)
			kit.disc(BikeMaterials.lamp(), Vector3(0, y + 0.03 - 0.085 * i, z - 0.052), Vector3.BACK, 0.033, 0.01, 20)
		kit.box(dark, Vector3(0, y + 0.125, z + 0.045), Vector3(0.15, 0.05, 0.02), Basis(Vector3.RIGHT, -0.5))
	else:
		# Wide adventure nose with a pair of round lamps.
		kit.body(paint, [_st(z - 0.04, y - 0.09, y + 0.05, 0.12, 0.13, 3.5), _st(z + 0.02, y - 0.14, y + 0.08, 0.15, 0.17, 3.5),
			_st(z + 0.09, y - 0.13, y + 0.06, 0.14, 0.15, 3.0)], 22)
		for side: float in [-1.0, 1.0]:
			var c := Vector3(side * 0.062, y - 0.02, z - 0.045)
			kit.disc(BikeMaterials.chrome(), c, Vector3.BACK, 0.055, 0.022, 22)
			kit.disc(BikeMaterials.lamp(), c + Vector3(0, 0, -0.012), Vector3.BACK, 0.043, 0.01, 22)
			kit.slab(paint, _poly([[z + 0.04, y + 0.05], [zb + 0.08, y - 0.04], [zb + 0.1, y - 0.2], [zb - 0.01, y - 0.24], [z + 0.05, y - 0.12]]),
				0.17, side, 0.01, 0.022)


static func windscreen(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if look.wind != "rally_screen" and look.wind != "full_screen":
		return
	var tower: bool = look.headlight == "tower"
	var y: float = at.head_top_y + (0.09 if tower else 0.04)
	var z: float = at.fork_point(at.head_top_y).z - (0.11 if tower else 0.13)
	var tall: float = 0.19 if look.wind == "rally_screen" else 0.31
	var wide: float = 0.21 if look.wind == "rally_screen" else 0.32
	var drop: float = 0.065
	# Curved sheet with a semicircular top edge.
	var path := PackedVector3Array()
	var widths := PackedFloat32Array()
	var steps: int = [12, 8, 4][kit.detail]
	for i: int in steps + 1:
		var t: float = float(i) / steps
		path.append(Vector3(0, y + tall * t, z + tall * (0.3 * t + 0.25 * t * t)))
		var round_off: float = 1.0 if t < 0.6 else sqrt(maxf(0.04, 1.0 - pow((t - 0.6) / 0.4, 2.0)))
		widths.append(wide * (1.0 - 0.12 * t) * round_off)
	kit.shell(BikeMaterials.screen(), path, widths, drop, 0.004, 10, false)
	# Rubber edge trim all the way round, and two stays to the fairing.
	var edge := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		for i: int in steps + 1:
			var k: int = i if side < 0.0 else steps - i
			var up: Vector3 = (path[mini(k + 1, steps)] - path[maxi(k - 1, 0)]).normalized().cross(Vector3.RIGHT).normalized()
			if up.y < 0.0 or (absf(up.y) < 0.001 and up.z > 0.0):
				up = -up
			edge.append(path[k] + Vector3(side * widths[k] * 0.5, 0, 0) - up * drop)
	if kit.detail < 2:
		kit.tube(BikeMaterials.hose(), edge, PackedFloat32Array([0.0055]), 6)
	for side: float in [-1.0, 1.0]:
		var hold: Vector3 = edge[2] if side < 0.0 else edge[edge.size() - 3]
		kit.rod(BikeMaterials.dark_metal(), hold, Vector3(side * 0.09, y - 0.05, z + 0.09), 0.009, 8)
		kit.bolt(BikeMaterials.alloy(), hold + Vector3(side * 0.006, 0, 0), Vector3(side, 0, 0))
	var paint: Material = BikeMaterials.body_paint(look)
	if not tower and look.headlight != "twin":
		kit.body(paint, [_st(z - 0.01, y - 0.055, y - 0.005, wide * 0.4, wide * 0.48), _st(z + 0.07, y - 0.09, y + 0.012, wide * 0.42, wide * 0.5)], 14)
	if look.wind == "full_screen":
		var z0: float = at.steer_point(at.seat_height).z
		var h: float = at.seat_height
		for side: float in [-1.0, 1.0]:
			kit.slab(paint, _poly([[z + 0.02, y - 0.02], [z0 + 0.09, h + 0.01], [z0 + 0.14, h - 0.2], [z0 + 0.08, h - 0.33], [z0 - 0.04, h - 0.2], [z - 0.02, y - 0.13]]),
				0.19, side, 0.01, 0.035)


static func luggage(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	if look.luggage == "none":
		return
	var tube: Material = BikeMaterials.painted_metal(Color(0.07, 0.07, 0.08))
	var h: float = at.seat_height
	var b: Vector3 = at.rear_axle
	var y: float = h + 0.035 + (0.055 if look.seat == "stepped" else 0.0)
	var front: float = b.z + (0.12 if look.seat == "bench" else -0.02)
	var back: float = front + (0.19 if look.seat == "bench" else 0.25)
	var w: float = 0.11
	kit.tube(tube, PackedVector3Array([Vector3(-w, y, front), Vector3(-w, y, back - 0.03), Vector3(-w + 0.03, y, back),
		Vector3(w - 0.03, y, back), Vector3(w, y, back - 0.03), Vector3(w, y, front)]), PackedFloat32Array([0.011]), 8)
	for i: int in (0 if kit.detail == 2 else 3 if look.seat == "bench" else 4):
		kit.rod(tube, Vector3(-w, y, front + 0.06 + 0.055 * i), Vector3(w, y, front + 0.06 + 0.055 * i), 0.007, 6)
	for side: float in [-1.0, 1.0]:
		kit.rod(tube, Vector3(side * w, y, front), Vector3(side * 0.085, h - 0.1, b.z - 0.12), 0.01, 6)
		kit.rod(tube, Vector3(side * w, y, back - 0.05), Vector3(side * 0.085, h - 0.11, b.z - 0.04), 0.01, 6)
	if look.luggage == "passenger_rack":
		# Grab rail looping round the back of the seat, and passenger pegs.
		kit.tube(BikeMaterials.chrome(), kit.curve(PackedVector3Array([Vector3(-0.15, h - 0.07, b.z - 0.17), Vector3(-0.165, h + 0.045, b.z - 0.02),
			Vector3(-0.15, h + 0.06, front - 0.01), Vector3(0, h + 0.065, front + 0.035), Vector3(0.15, h + 0.06, front - 0.01),
			Vector3(0.165, h + 0.045, b.z - 0.02), Vector3(0.15, h - 0.07, b.z - 0.17)]), 6), PackedFloat32Array([0.014]), 10)
		for side: float in [-1.0, 1.0]:
			kit.rod(tube, Vector3(side * 0.152, h + 0.058, front - 0.01), Vector3(side * w, y, front), 0.01, 6)
			var peg := Vector3(side * 0.19, at.peg.y + 0.1, at.pivot.z + 0.12)
			kit.rod(tube, peg, Vector3(side * 0.09, h - 0.17, at.pivot.z + 0.16), 0.01, 6)
			kit.rod(BikeMaterials.hose(), peg + Vector3(-side * 0.04, 0, 0), peg + Vector3(side * 0.05, 0, 0), 0.016, 8)
	if look.luggage == "panniers":
		var shell_mat: Material = BikeMaterials.alloy()
		var trim: Material = BikeMaterials.plastic(Color(0.04, 0.04, 0.045))
		for side: float in [-1.0, 1.0]:
			var c := Vector3(side * 0.305, h - 0.25, b.z - 0.015)
			kit.box(shell_mat, c, Vector3(0.17, 0.29, 0.37), Basis.IDENTITY, 0.03)
			kit.box(trim, c + Vector3(0, 0.155, 0), Vector3(0.182, 0.035, 0.38), Basis.IDENTITY, 0.012)
			kit.box(trim, c + Vector3(side * 0.088, 0.095, 0), Vector3(0.012, 0.05, 0.07))
			kit.box(BikeMaterials.plastic(look.primary), c + Vector3(side * 0.087, -0.04, 0), Vector3(0.006, 0.05, 0.29))
			# Tube frame the case hangs on, stayed to the rack and the pivot.
			var inner: float = side * 0.212
			kit.tube(tube, PackedVector3Array([Vector3(inner, c.y + 0.12, c.z - 0.2), Vector3(inner, c.y + 0.12, c.z + 0.2),
				Vector3(inner, c.y - 0.13, c.z + 0.17), Vector3(inner, c.y - 0.13, c.z - 0.19), Vector3(inner, c.y + 0.12, c.z - 0.2)]),
				PackedFloat32Array([0.012]), 8)
			kit.rod(tube, Vector3(inner, c.y + 0.12, c.z + 0.1), Vector3(side * w, y - 0.01, back - 0.06), 0.011, 6)
			kit.rod(tube, Vector3(inner, c.y + 0.12, c.z - 0.2), Vector3(side * 0.09, h - 0.11, b.z - 0.2), 0.011, 6)
			kit.rod(tube, Vector3(inner, c.y - 0.13, c.z - 0.19), Vector3(side * 0.1, at.pivot.y + 0.1, at.pivot.z + 0.05), 0.012, 6)
