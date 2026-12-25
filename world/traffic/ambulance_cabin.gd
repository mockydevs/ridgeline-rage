class_name AmbulanceCabin
extends Node3D
## The back of an ambulance, seen through its open doors: the stretcher's place on the left, a bench for
## whoever looks after the patient on the right, cupboards, oxygen, a monitor, a drip. In the car's own
## space: the ground is y = 0 and the front -Z.

const FLOOR: float = 0.80
const ROOF: float = 2.24
const WIDE: float = 0.80 ## m, half
const FRONT: float = -0.72
const BACK: float = 2.655
const BED: float = -0.33 ## m across, the middle of the stretcher
const BENCH := Vector2(0.63, 0.44) ## m across and over the floor, where somebody sits
const SITS: float = 1.18 ## m along, more or less by where the head lies

static var _made: Array[ArrayMesh] = []


func _init() -> void:
	if _made.is_empty():
		_build()
	for mesh: ArrayMesh in _made:
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.visibility_range_end = 70.0
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	for one: Array in [["OXYGEN", Vector3(-0.735, 1.545, 1.02), PI * 0.5, 0.00045, Color(0.05, 0.2, 0.45)], ["AIRWAY", Vector3(-0.478, 1.70, 0.95), PI * 0.5, 0.00050, Color(0.1, 0.25, 0.2)],
			["DRESSINGS", Vector3(-0.478, 1.70, 0.25), PI * 0.5, 0.00050, Color(0.1, 0.25, 0.2)], ["SHARPS", Vector3(0.60, 1.02, -0.345), 0.0, 0.00042, Color(0.1, 0.1, 0.1)]]:
		var label := Label3D.new()
		label.text = one[0]
		label.position = one[1]
		label.rotation.y = one[2]
		label.pixel_size = one[3]
		label.modulate = one[4]
		label.font_size = 72
		label.outline_size = 0
		label.shaded = true
		label.double_sided = false
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.visibility_range_end = 12.0
		add_child(label)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, ROOF - 0.22, 1.1)
	lamp.omni_range = 2.6
	lamp.light_energy = 0.85
	lamp.light_color = Color(0.95, 0.98, 1.0)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 45.0
	add_child(lamp)


static func _build() -> void:
	var kit := KitShapes.new()
	var glow := KitShapes.new()
	var clear := KitShapes.new()
	var wall := Color(0.86, 0.88, 0.88)
	var grey := Color(0.60, 0.63, 0.65)
	var steel := Color(0.72, 0.74, 0.76)
	var dark := Color(0.13, 0.14, 0.16)
	var blue := Color(0.15, 0.27, 0.44)
	var orange := Color(0.90, 0.40, 0.07)
	var long: float = BACK - FRONT
	var half: float = (BACK + FRONT) * 0.5
	# The shell: floor, sides, roof and the wall to the cab.
	kit.soft(Vector3(WIDE * 2.0, 0.03, long), Vector3(0.0, FLOOR - 0.015, half), Color(0.38, 0.41, 0.43), 0.002)
	kit.soft(Vector3(WIDE * 2.0, 0.03, long), Vector3(0.0, ROOF + 0.015, half), wall, 0.002)
	kit.soft(Vector3(WIDE * 2.0, ROOF - FLOOR, 0.03), Vector3(0.0, (ROOF + FLOOR) * 0.5, FRONT), wall, 0.002)
	for side: float in [-1.0, 1.0]:
		kit.soft(Vector3(0.03, ROOF - FLOOR, long), Vector3(side * WIDE, (ROOF + FLOOR) * 0.5, half), wall, 0.002)
		kit.soft(Vector3(0.012, 0.10, long), Vector3(side * (WIDE - 0.02), FLOOR + 0.05, half), grey, 0.003)
		kit.soft(Vector3(0.008, 0.09, long), Vector3(side * (WIDE - 0.018), 1.50, half), Color(0.10, 0.44, 0.27), 0.002)
		# A rail to hold on to under the roof.
		kit.tube(PackedVector3Array([Vector3(side * 0.20, ROOF - 0.075, -0.2), Vector3(side * 0.20, ROOF - 0.075, 2.35)]), 0.013, Color(0.93, 0.78, 0.10), 10)
		for z: float in [-0.15, 1.1, 2.3]:
			kit.cylinder(Vector3(side * 0.20, ROOF, z), Vector3(side * 0.20, ROOF - 0.075, z), 0.010, steel, 8)
		glow.soft(Vector3(0.12, 0.012, 2.3), Vector3(side * 0.42, ROOF - 0.008, 1.0), Color(0.95, 0.98, 1.0), 0.004)
		# The frame of the doors.
		kit.soft(Vector3(WIDE - 0.66, ROOF - FLOOR, 0.05), Vector3(side * (WIDE + 0.66) * 0.5, (ROOF + FLOOR) * 0.5, BACK - 0.03), grey, 0.004)
		# Rails on the floor that the wheels of the stretcher run in.
		kit.soft(Vector3(0.055, 0.010, 2.25), Vector3(BED + side * 0.23, FLOOR + 0.005, 1.42), steel, 0.003)
	kit.soft(Vector3(0.62, 0.05, 0.10), Vector3(BED, FLOOR + 0.03, 0.30), orange, 0.012)
	# Cupboards over the stretcher, with doors one can see through and things behind them.
	kit.soft(Vector3(0.30, 0.46, 2.05), Vector3(-0.645, 1.965, 0.42), Color(0.79, 0.82, 0.83), 0.010)
	for n: int in 3:
		var z: float = -0.26 + n * 0.68
		kit.soft(Vector3(0.012, 0.40, 0.63), Vector3(-0.490, 1.985, z), Color(0.30, 0.40, 0.45), 0.004)
		for k: int in 9:
			var tall: float = 0.07 + 0.05 * absf(sin(k * 2.7 + n))
			kit.soft(Vector3(0.010, tall, 0.052), Vector3(-0.482, (1.80 if k < 5 else 1.99) + tall * 0.5, z - 0.24 + (k % 5) * 0.115), [Color(0.90, 0.92, 0.92), Color(0.30, 0.56, 0.78), Color(0.88, 0.80, 0.58), Color(0.52, 0.72, 0.60)][(k * 3 + n) % 4], 0.003)
		clear.soft(Vector3(0.006, 0.39, 0.62), Vector3(-0.470, 1.985, z), Color(0.75, 0.88, 0.92), 0.002)
		kit.soft(Vector3(0.016, 0.07, 0.014), Vector3(-0.464, 1.985, z + 0.27), dark, 0.004)
	# On the wall over the stretcher: oxygen with its dial, suction, gloves in three sizes.
	kit.soft(Vector3(0.045, 0.17, 0.42), Vector3(-0.765, 1.60, 1.02), Color(0.93, 0.94, 0.94), 0.010)
	for n: int in 2:
		kit.cylinder(Vector3(-0.745, 1.61, 0.90 + n * 0.22), Vector3(-0.700, 1.61, 0.90 + n * 0.22), 0.024, steel, 14)
		clear.cylinder(Vector3(-0.700, 1.53, 0.90 + n * 0.22), Vector3(-0.700, 1.66, 0.90 + n * 0.22), 0.014, Color(0.80, 0.95, 0.90), 10)
	kit.tube(KitShapes.smooth(PackedVector3Array([Vector3(-0.700, 1.53, 0.90), Vector3(-0.690, 1.40, 0.86), Vector3(-0.680, 1.30, 0.98), Vector3(-0.700, 1.42, 1.08), Vector3(-0.735, 1.47, 1.10)]), 8), 0.0055, Color(0.52, 0.80, 0.66), 6)
	for n: int in 3:
		kit.soft(Vector3(0.09, 0.085, 0.20), Vector3(-0.735, 1.42 + 0.0 * n, 1.44 + n * 0.215), [Color(0.24, 0.40, 0.72), Color(0.36, 0.58, 0.80), Color(0.52, 0.44, 0.74)][n], 0.006)
		kit.soft(Vector3(0.006, 0.030, 0.09), Vector3(-0.690, 1.42, 1.44 + n * 0.215), Color(0.12, 0.18, 0.42), 0.002)
	# The monitor on its bracket, towards the bench.
	var turned := Transform3D(Basis(Vector3.UP, 0.35), Vector3(-0.60, 1.36, 0.22))
	kit.soft(Vector3(0.17, 0.26, 0.32), turned, Color(0.24, 0.27, 0.31), 0.022, 2)
	kit.soft(Vector3(0.05, 0.05, 0.22), turned * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.155, 0.0)), dark, 0.018, 2)
	glow.soft(Vector3(0.004, 0.155, 0.215), turned * Transform3D(Basis.IDENTITY, Vector3(0.0865, 0.030, 0.020)), Color(0.015, 0.03, 0.05), 0.001)
	for row: int in 3:
		var line := PackedVector3Array()
		for n: int in 49:
			var x: float = fposmod(n / 12.0, 1.0)
			var beat: float = [1.0 * exp(-pow((x - 0.42) / 0.035, 2.0)) - 0.25 * exp(-pow((x - 0.50) / 0.03, 2.0)) + 0.20 * exp(-pow((x - 0.72) / 0.07, 2.0)), 0.7 * exp(-pow((x - 0.40) / 0.16, 2.0)), 0.6 * sin(n / 48.0 * TAU * 2.0)][row]
			line.append(turned * Vector3(0.0895, 0.082 - row * 0.048 + beat * 0.026, 0.115 - n * 0.0036))
		glow.tube(line, 0.0011, [Color(0.25, 1.0, 0.40), Color(0.35, 0.80, 1.0), Color(1.0, 0.85, 0.25)][row], 4)
	for n: int in 5:
		kit.soft(Vector3(0.008, 0.018, 0.026), turned * Transform3D(Basis.IDENTITY, Vector3(0.086, -0.085, -0.10 + n * 0.05)), [Color(0.80, 0.16, 0.10), Color(0.85, 0.70, 0.12), grey, grey, Color(0.2, 0.6, 0.3)][n], 0.004)
	kit.tube(KitShapes.smooth(PackedVector3Array([turned * Vector3(0.0, -0.12, 0.13), Vector3(-0.58, 1.20, 0.42), Vector3(-0.62, 1.16, 0.60), Vector3(-0.66, 1.26, 0.72)]), 8), 0.005, dark, 6)
	kit.soft(Vector3(0.22, 0.03, 0.36), Vector3(-0.68, 1.215, 0.22), steel, 0.008)
	# A drip on its hook over the head of the stretcher.
	kit.cylinder(Vector3(-0.30, ROOF, 0.55), Vector3(-0.30, ROOF - 0.10, 0.55), 0.005, steel, 6)
	clear.soft(Vector3(0.10, 0.17, 0.035), Vector3(-0.30, ROOF - 0.19, 0.55), Color(0.86, 0.94, 0.98), 0.014, 2)
	kit.soft(Vector3(0.062, 0.070, 0.037), Vector3(-0.30, ROOF - 0.20, 0.55), Color(0.93, 0.95, 0.96), 0.002)
	clear.tube(KitShapes.smooth(PackedVector3Array([Vector3(-0.30, ROOF - 0.275, 0.55), Vector3(-0.30, 1.72, 0.56), Vector3(-0.38, 1.50, 0.62), Vector3(-0.50, 1.42, 0.70), Vector3(-0.60, 1.48, 0.76)]), 8), 0.0035, Color(0.85, 0.93, 0.96), 6)
	# At the wall to the cab: two bottles of oxygen in their rack, drawers with a worktop, a window.
	for n: int in 2:
		var foot := Vector3(-0.66 + n * 0.20, FLOOR + 0.02, FRONT + 0.14)
		kit.cylinder(foot, foot + Vector3.UP * 0.78, 0.082, dark, 20)
		kit.soft(Vector3(0.155, 0.13, 0.155), foot + Vector3.UP * 0.80, Color(0.95, 0.95, 0.95), 0.070, 4)
		kit.cylinder(foot + Vector3.UP * 0.86, foot + Vector3.UP * 0.93, 0.018, Color(0.75, 0.62, 0.28), 10)
		kit.soft(Vector3(0.055, 0.045, 0.060), foot + Vector3(0.0, 0.94, 0.02), steel, 0.010, 2)
		kit.cylinder(foot + Vector3(0.0, 0.945, 0.05), foot + Vector3(0.0, 0.945, 0.07), 0.024, Color(0.95, 0.95, 0.93), 14)
	for high: float in [0.22, 0.62]:
		kit.soft(Vector3(0.42, 0.035, 0.19), Vector3(-0.56, FLOOR + high, FRONT + 0.145), orange, 0.006)
	kit.soft(Vector3(0.94, 0.86, 0.34), Vector3(0.31, FLOOR + 0.43, FRONT + 0.19), Color(0.78, 0.81, 0.83), 0.010)
	kit.soft(Vector3(0.96, 0.035, 0.37), Vector3(0.31, FLOOR + 0.875, FRONT + 0.20), grey, 0.010)
	for n: int in 8:
		var at := Vector3(0.08 + (n % 2) * 0.46, FLOOR + 0.13 + (n / 2) * 0.205, FRONT + 0.365)
		if n == 7:
			kit.soft(Vector3(0.15, 0.13, 0.05), at + Vector3(0.04, -0.06, 0.02), Color(0.94, 0.80, 0.10), 0.010)
			continue
		kit.soft(Vector3(0.43, 0.185, 0.018), at, [Color(0.86, 0.88, 0.89), Color(0.86, 0.88, 0.89), Color(0.62, 0.74, 0.82)][n % 3], 0.006)
		kit.soft(Vector3(0.13, 0.018, 0.020), at + Vector3(0.0, 0.045, 0.012), dark, 0.006)
	kit.soft(Vector3(0.62, 0.36, 0.02), Vector3(0.22, 1.93, FRONT + 0.022), dark, 0.010)
	clear.soft(Vector3(0.56, 0.30, 0.006), Vector3(0.22, 1.93, FRONT + 0.036), Color(0.45, 0.58, 0.64), 0.002)
	kit.soft(Vector3(0.20, 0.14, 0.14), Vector3(0.02, FLOOR + 0.96, FRONT + 0.20), Color(0.90, 0.92, 0.92), 0.012)
	kit.soft(Vector3(0.13, 0.19, 0.11), Vector3(0.24, FLOOR + 0.985, FRONT + 0.18), Color(0.30, 0.60, 0.78), 0.020, 2)
	# The bench: a box with a lid, cushions, belts.
	kit.soft(Vector3(0.42, 0.34, 1.66), Vector3(0.575, FLOOR + 0.17, 1.02), Color(0.78, 0.81, 0.83), 0.010)
	for n: int in 3:
		var z: float = 0.47 + n * 0.55
		kit.soft(Vector3(0.44, 0.095, 0.53), Vector3(0.570, FLOOR + 0.385, z), blue, 0.030, 3)
		kit.soft(Vector3(0.075, 0.44, 0.50), Vector3(0.748, FLOOR + 0.70, z), blue, 0.028, 3)
		kit.soft(Vector3(0.20, 0.008, 0.045), Vector3(0.62, FLOOR + 0.437, z + 0.19), orange, 0.003)
		kit.soft(Vector3(0.045, 0.022, 0.055), Vector3(0.51, FLOOR + 0.442, z + 0.19), dark, 0.006)
	kit.soft(Vector3(0.24, 0.32, 1.60), Vector3(0.672, 2.055, 1.00), Color(0.79, 0.82, 0.83), 0.012)
	for n: int in 3:
		kit.soft(Vector3(0.012, 0.27, 0.50), Vector3(0.548, 2.055, 0.47 + n * 0.53), Color(0.88, 0.90, 0.91), 0.005)
		kit.soft(Vector3(0.018, 0.018, 0.12), Vector3(0.538, 1.955, 0.47 + n * 0.53), dark, 0.005)
	# By the doors: a fire extinguisher and the long orange board.
	kit.cylinder(Vector3(0.715, FLOOR + 0.06, 2.10), Vector3(0.715, FLOOR + 0.42, 2.10), 0.062, Color(0.78, 0.08, 0.05), 18)
	kit.soft(Vector3(0.05, 0.07, 0.10), Vector3(0.715, FLOOR + 0.46, 2.10), dark, 0.012)
	kit.tube(KitShapes.smooth(PackedVector3Array([Vector3(0.715, FLOOR + 0.45, 2.06), Vector3(0.68, FLOOR + 0.40, 2.00), Vector3(0.665, FLOOR + 0.22, 2.02)]), 6), 0.010, dark, 6)
	kit.soft(Vector3(0.045, 1.22, 0.36), Vector3(0.755, FLOOR + 0.66, 2.38), orange, 0.020, 2)
	for n: int in 5:
		kit.soft(Vector3(0.050, 0.035, 0.11), Vector3(0.752, FLOOR + 0.20 + n * 0.22, 2.51), dark, 0.010)
	_made = [kit.mesh(KitShapes.look(0.48)), glow.mesh(KitShapes.look(0.5, 0.0, 1.5)), clear.mesh(_glass())]


static func _glass() -> StandardMaterial3D:
	var it: StandardMaterial3D = KitShapes.look(0.08)
	it.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	it.albedo_color = Color(1.0, 1.0, 1.0, 0.28)
	return it


## One of the two doors at the back, hinged at x = 0; side: -1 left, 1 right.
static func door(side: float, wide: float, high: float, band: Color) -> MeshInstance3D:
	var kit := KitShapes.new()
	var white := Color(0.93, 0.94, 0.94)
	var middle: float = -side * wide * 0.5
	var rubber := Color(0.07, 0.07, 0.08)
	kit.soft(Vector3(wide - 0.008, high, 0.045), Vector3(middle, high * 0.5, 0.0), white, 0.012, 2)
	kit.soft(Vector3(wide - 0.13, 0.50, 0.050), Vector3(middle, high - 0.36, 0.0), rubber, 0.018, 2)
	kit.soft(Vector3(wide - 0.18, 0.45, 0.054), Vector3(middle, high - 0.36, 0.0), Color(0.55, 0.61, 0.64), 0.016, 2)
	kit.soft(Vector3(wide - 0.010, 0.23, 0.047), Vector3(middle, 0.24, 0.0), band, 0.003)
	# Outside: a handle. Inside: a lined panel with a net, a grip and tape that shines.
	kit.soft(Vector3(0.115, 0.034, 0.026), Vector3(-side * (wide - 0.10), high * 0.46, 0.034), rubber, 0.010, 2)
	kit.soft(Vector3(wide - 0.10, 0.44, 0.012), Vector3(middle, 0.34, -0.027), Color(0.66, 0.69, 0.71), 0.005)
	kit.soft(Vector3(wide - 0.18, 0.20, 0.030), Vector3(middle, 0.25, -0.044), Color(0.22, 0.25, 0.28), 0.010, 2)
	kit.tube(KitShapes.smooth(PackedVector3Array([Vector3(-side * (wide - 0.09), 0.62, -0.024), Vector3(-side * (wide - 0.09), 0.65, -0.062), Vector3(-side * (wide - 0.09), 0.83, -0.062), Vector3(-side * (wide - 0.09), 0.86, -0.024)]), 5), 0.010, rubber, 8)
	kit.soft(Vector3(wide - 0.06, 0.045, 0.004), Vector3(middle, 0.62, -0.024), Color(0.86, 0.16, 0.08), 0.001)
	for n: int in 3:
		kit.soft(Vector3(0.09, 0.046, 0.005), Vector3(-side * (0.14 + n * 0.19), 0.62, -0.0245), Color(0.93, 0.94, 0.90), 0.001)
	for y: float in [0.16, high - 0.16]:
		kit.cylinder(Vector3(0.0, y - 0.05, 0.012), Vector3(0.0, y + 0.05, 0.012), 0.014, rubber, 10)
	return kit.part(KitShapes.look(0.38))
