extends TestCase
## When a kick is enough to put someone on the ground.

const Rig: GDScript = preload("res://tests/unit/combat_rig.gd")
const KICK: RiderInput.Attack = RiderInput.Attack.KICK
## Target bike, surface, steering (which way and how hard), speed. All are over 30 degrees of lean
## or close to it on a loose surface.
const CORNERS: Array[Array] = [
	[&"savanna_450", &"hardpack", 0.85, 12.0], [&"savanna_450", &"hardpack", 1.0, 14.0],
	[&"savanna_450", &"hardpack", -0.9, 11.0], [&"nyati_650", &"hardpack", 1.0, 14.0],
	[&"mbuzi_300", &"hardpack", 1.0, 14.0], [&"mbuzi_300", &"hardpack", -0.9, 11.0],
	[&"tsavo_1000", &"hardpack", 1.0, 14.0], [&"ndama_125", &"hardpack", 0.85, 12.0],
	[&"savanna_450", &"loose_dirt", 1.0, 12.0], [&"nyati_650", &"gravel", -1.0, 13.0],
	[&"mbuzi_300", &"gravel", -1.0, 13.0], [&"tsavo_1000", &"loose_dirt", 1.0, 12.0],
]


## Corners, each kicked from the inside towards the outside, or not kicked at all.
## Returns [fell, lean before] per corner.
func _corners(kick: bool) -> Array[Array]:
	var rig: RefCounted = Rig.new(self)
	for i: int in CORNERS.size():
		var c: Array = CORNERS[i]
		@warning_ignore("integer_division")
		var at := Vector2((i % 4) * 200.0 - 300.0, (i / 4) * 200.0 - 200.0)
		rig.add(&"savanna_450", at.x + 40.0, at.y, c[3], c[1])
		rig.add(c[0], at.x, at.y, c[3], c[1])
		rig.inputs[2 * i].steer = c[2]
		rig.inputs[2 * i + 1].steer = c[2]
	await rig.step(300)
	var leans: PackedFloat32Array = []
	for i: int in CORNERS.size():
		leans.append(absf(rig.lean(2 * i + 1)))
		rig.alongside(2 * i, 2 * i + 1, 1.15 * signf(CORNERS[i][2]))
	await rig.step(1)
	var hits: Array[Array] = rig.record()
	if kick:
		for i: int in CORNERS.size():
			rig.attack(2 * i, KICK, -int(signf(CORNERS[i][2])))
	await rig.step(360)
	var results: Array[Array] = []
	for i: int in CORNERS.size():
		results.append([rig.bikes[2 * i + 1].is_crashed, leans[i]])
	check(hits.size() == (CORNERS.size() if kick else 0), "kicks landed: %d" % hits.size())
	await rig.free_all()
	return results


func test_a_kick_in_a_hard_corner_usually_drops_them() -> void:
	var control: Array[Array] = await _corners(false)
	var results: Array[Array] = await _corners(true)
	var down: int = 0
	for i: int in CORNERS.size():
		check(not control[i][0], "%s rides this corner when left alone" % [CORNERS[i]])
		check(control[i][1] > 25.0, "%s is a hard corner: %.0f deg" % [CORNERS[i], control[i][1]])
		down += 1 if results[i][0] else 0
		print("  %-11s %-10s steer %+.2f lean %.0f: %s" % [CORNERS[i][0], CORNERS[i][1], CORNERS[i][2],
				results[i][1], "down" if results[i][0] else "up"])
	print("  down in %d of %d corners" % [down, CORNERS.size()])
	check_between(float(down) / CORNERS.size(), 0.5, 0.9, "share knocked down")
