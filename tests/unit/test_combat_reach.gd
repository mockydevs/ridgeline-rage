extends TestCase
## A blow that lands is seen to land: at the moment it is decided, the boot or fist is on the other
## rider or their bike as they are drawn, wherever a hit is allowed from.

const RiderRig: GDScript = preload("res://tests/unit/rider_rig.gd")
const DT: float = 1.0 / 60.0
const GAP: float = 0.10
const PAIRS: Array[Array] = [[&"savanna_450", &"savanna_450", "man", "woman"], [&"savanna_450", &"nyati_650", "woman", "man"],
		[&"mbuzi_300", &"tsavo_1000", "woman", "woman"], [&"tsavo_1000", &"ndama_125", "man", "man"],
		[&"ndama_125", &"mbuzi_300", "man", "woman"], [&"marsabit_900", &"marsabit_900", "woman", "man"]]
const AHEAD: Array[float] = [-0.45, 0.0, 0.45] ## m the target is in front

static var _skins: Dictionary = {} ## bike id -> cells of points on everything that is drawn


func _make(id: StringName, body: String) -> RefCounted:
	var rig: RefCounted = RiderRig.new(self, id)
	# Fights are fought riding: at a standstill a foot is on the ground.
	rig.bike.linear_velocity = Vector3(0.0, 0.0, -10.0)
	rig.figure.temperament = 1
	rig.figure.set_appearance({"body": body})
	Fighter.attach(rig.bike, rig.figure).set_physics_process(false)
	rig.bike.freeze = false # held bikes neither hit nor can be hit; nothing steps the physics here
	rig.figure.set_detail(1)
	rig.visual.set_detail(0)
	return rig


## The drawn bike, as points every 3 cm, sorted into cells of 10 cm.
func _skin(rig: RefCounted, id: StringName) -> Dictionary:
	if _skins.has(id):
		return _skins[id]
	var cells: Dictionary = {}
	var down: Transform3D = rig.bike.global_transform.affine_inverse()
	for node: Node in rig.visual.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		if not mesh.is_visible_in_tree() or mesh.mesh == null:
			continue
		var to: Transform3D = down * mesh.global_transform
		var faces: PackedVector3Array = mesh.mesh.get_faces()
		for f: int in range(0, faces.size(), 3):
			var a: Vector3 = to * faces[f]
			var b: Vector3 = to * faces[f + 1]
			var c: Vector3 = to * faces[f + 2]
			var n: int = maxi(ceili(maxf(a.distance_to(b), a.distance_to(c)) / 0.04), 1)
			for u: int in n + 1:
				for v: int in n + 1 - u:
					var p: Vector3 = a + (b - a) * (float(u) / n) + (c - a) * (float(v) / n)
					cells[Vector3i((p / 0.1).floor())] = cells.get(Vector3i((p / 0.1).floor()), PackedVector3Array())
					var key := Vector3i((p / 0.1).floor())
					var held: PackedVector3Array = cells[key]
					if held.is_empty() or held[held.size() - 1].distance_to(p) > 0.02:
						held.append(p)
						cells[key] = held
	_skins[id] = cells
	return cells


## Distance from a point in the world to the drawn bike or rider, up to 0.4 m.
func _gap(point: Vector3, target: RefCounted, skin: Dictionary) -> float:
	var best: float = 0.4
	var local: Vector3 = target.bike.global_transform.affine_inverse() * point
	var at := Vector3i((local / 0.1).floor())
	for x: int in range(-3, 4):
		for y: int in range(-3, 4):
			for z: int in range(-3, 4):
				for p: Vector3 in skin.get(at + Vector3i(x, y, z), PackedVector3Array()):
					best = minf(best, p.distance_to(local))
	var pose: RiderPose = target.figure.pose
	var frame: Transform3D = target.figure.global_transform
	for part: Array in BodySurface.BODY:
		var near: Vector3 = Geometry3D.get_closest_point_to_segment(point, frame * pose.joint[part[0]],
				frame * pose.joint[part[1]]) if part[0] != part[1] else frame * pose.joint[part[0]]
		best = minf(best, maxf(point.distance_to(near) - float(part[2]) * pose.size, 0.0))
	return best


## Points on the surface of the striking boot or fist.
func _limb(rig: RefCounted, kick: bool, i: int) -> PackedVector3Array:
	var pose: RiderPose = rig.figure.pose
	var frame: Transform3D = rig.figure.global_transform
	var out: PackedVector3Array = []
	if kick:
		var sole: Vector3 = pose.sole_point(i)
		var toes: Vector3 = pose.turn[RiderPose.L_FOOT + i] * Vector3(0.0, 0.0, -0.07)
		for p: Vector3 in [sole, sole + toes, sole - toes]:
			out.append(frame * p)
	else:
		var wrist: Vector3 = rig.bone(("Left" if i == 0 else "Right") + "Hand").origin
		var knuckle: Vector3 = rig.bone(("Left" if i == 0 else "Right") + "MiddleProximal").origin
		out.append(knuckle + (knuckle - wrist).normalized() * 0.03)
		out.append(knuckle)
	return out


## The rig's joint check, except that a punching arm may hang its elbow where it likes: across the
## body or under the fist.
func _joints(rig: RefCounted, side: int, label: String) -> void:
	var found := TestCase.new()
	found.tree = tree
	var own: TestCase = rig.case
	rig.case = found
	rig.check_joints(label)
	rig.case = own
	var striking: String = "%s elbow folds" % ("Left" if side < 0 else "Right")
	checks += found.checks
	for failure: String in found.failures:
		if not failure.contains(striking):
			failures.append(failure)


## The worst gap over every place this pair can hit from, and how far out that was.
func _measure(pair: Array, kind: RiderInput.Attack) -> void:
	var rig: RefCounted = _make(pair[0], pair[2])
	var other: RefCounted = _make(pair[1], pair[3])
	var skin: Dictionary = _skin(other, pair[1])
	var fighter: Fighter = Fighter.of(rig.bike)
	var kick: bool = kind == RiderInput.Attack.KICK
	var worst: float = 0.0
	var where: String = ""
	var furthest: float = 0.0
	var hands: float = 0.0
	for side: int in [-1, 1]:
		var i: int = 0 if side < 0 else 1
		for ahead: float in AHEAD:
			var apart: float = 0.9
			var allowed: Array[float] = []
			while apart < 2.0:
				other.bike.position = rig.bike.position + Vector3(side * apart, 0.0, -ahead)
				fighter.side = side
				if fighter._find(kind) != null:
					allowed.append(apart)
				apart += 0.02
			if allowed.is_empty():
				continue
			furthest = maxf(furthest, allowed[-1])
			for d: float in [allowed[0], allowed[allowed.size() / 2], allowed[-1]]:
				other.bike.position = rig.bike.position + Vector3(side * d, 0.0, -ahead)
				rig.figure.on_respawn()
				other.figure.on_respawn()
				for n: int in 3:
					other.figure.update_pose(DT)
					rig.figure.update_pose(DT)
				fighter._stop()
				fighter._begin(kind, side, 0.0)
				# The move as played, up to the step at which the blow is decided.
				for n: int in 200:
					fighter.step(RiderInput.new(), DT * 0.5)
					if n % 2 == 1 or fighter.is_spent():
						rig.figure.update_pose(DT)
					if fighter.is_spent():
						break
				var gap: float = 1.0
				for point: Vector3 in _limb(rig, kick, i):
					gap = minf(gap, _gap(point, other, skin))
				if gap > worst:
					worst = gap
					where = "%.2f m apart, %.2f ahead, side %d" % [d, ahead, side]
				var pose: RiderPose = rig.figure.pose
				for h: int in 2:
					if kick or h != i:
						hands = maxf(hands, pose.palm_point(h).distance_to(rig.visual.grip_transform(h == 1).origin))
				_joints(rig, side, "%s %s %.2f m apart, %.2f ahead" % [pair[0], pair[2], d, ahead])
	var label: String = "%s %s at %s %s, %s" % [pair[0], pair[2], pair[1], pair[3], "kick" if kick else "punch"]
	print("  %-48s worst gap %.3f m (%s), furthest hit %.2f m, hands off %.3f" % [label, worst, where, furthest, hands])
	check(furthest > 1.1, "%s: still reaches a rider alongside, %.2f m" % [label, furthest])
	check(worst <= GAP, "%s: %.2f m short at %s" % [label, worst, where])
	check(hands < 0.03, "%s: a hand came %.3f m off the grip" % [label, hands])
	rig.free_all()
	other.free_all()


func test_a_boot_that_hits_is_seen_to_hit() -> void:
	for pair: Array in PAIRS:
		_measure(pair, RiderInput.Attack.KICK)


func test_a_fist_that_hits_is_seen_to_hit() -> void:
	for pair: Array in PAIRS:
		_measure(pair, RiderInput.Attack.PUNCH)
