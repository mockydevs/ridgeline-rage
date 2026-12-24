class_name LakeLife
extends Node3D
## The hippos and crocodiles of a landing's waters, and where they keep. The piers' boat side and the
## way out are clear of them; the rest is not safe to swim in.

## Kind, middle, radius in m, how many.
const GROUNDS: Dictionary = {
	&"kisumu": [[&"hippo", Vector3(-868, 0, 335), 30.0, 3], [&"crocodile", Vector3(-872, 0, 405), 24.0, 2], [&"crocodile", Vector3(-880, 0, 560), 30.0, 1]],
	&"homa_bay": [[&"hippo", Vector3(75, 0, -400), 32.0, 3], [&"crocodile", Vector3(-85, 0, -345), 28.0, 2]],
	&"mbita": [[&"hippo", Vector3(255, 0, -300), 32.0, 3], [&"crocodile", Vector3(205, 0, -235), 26.0, 2]],
}

var beasts: Array[Beast] = []


func setup(place: StringName, map: CityMap) -> void:
	for ground: Array in GROUNDS[place]:
		for n: int in ground[3]:
			var beast := Beast.new()
			beast.depth_at = map.water_depth
			add_child(beast)
			beast.setup(ground[0], ground[1], ground[2], hash(place) % 1000 + beasts.size() * 17)
			beasts.append(beast)


## Tells them who is in the water and which boat is about; either may be null.
func watch(swimmer: Node3D, boat: Boat) -> void:
	for beast: Beast in beasts:
		beast.swimmer = swimmer
		beast.boat = boat


## The kind that hunts now, or empty.
func hunting() -> StringName:
	for beast: Beast in beasts:
		if beast.hunting():
			return beast.kind
	return &""


## The kind whose ground lies within `near` m of a place, or empty.
static func ground_at(place: StringName, at: Vector3, near: float) -> StringName:
	for ground: Array in GROUNDS[place]:
		if Vector2(at.x - ground[1].x, at.z - ground[1].z).length() < float(ground[2]) + near:
			return ground[0]
	return &""
