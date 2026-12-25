class_name GunHits
extends RefCounted
## Whom a bullet meets. The people of the towns have no bodies in the physics; here each is a head, a
## chest and two legs.

const HEAD: float = 0.13 ## m
const CHEST: float = 0.24
const LEGS: float = 0.17


## The first of them on the way, as {who, at, zone, far}, or nothing. far: m to the next wall.
static func first(people: Array[Person], from: Vector3, way: Vector3, far: float) -> Dictionary:
	var best: Dictionary = {}
	var to: Vector3 = from + way * far
	for who: Person in people:
		if not is_instance_valid(who) or not who.visible:
			continue
		var feet: Vector3 = who.global_position
		var past: float = clampf((feet + Vector3.UP - from).dot(way), 0.0, far)
		if (from + way * past).distance_to(feet + Vector3.UP) > 1.7:
			continue
		var head: Vector3 = who.global_transform * who.joint("Head") + Vector3.UP * 0.08
		var hip: Vector3 = who.global_transform * who.joint("Hips")
		for part: Array in [[head, head + Vector3.UP * 0.04, HEAD, WeaponDef.HitZone.HEAD], [hip, head - Vector3.UP * 0.26, CHEST, WeaponDef.HitZone.TORSO], [feet, hip, LEGS, WeaponDef.HitZone.LEG]]:
			var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(from, to, part[0], part[1])
			var away: float = from.distance_to(near[0])
			if near[0].distance_to(near[1]) < float(part[2]) and (best.is_empty() or away < float(best["far"])):
				best = {"who": who, "at": near[0], "zone": part[3], "far": away}
	return best
