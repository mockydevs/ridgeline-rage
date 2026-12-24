class_name LakeWaves
extends RefCounted
## The height of a lake's surface over its level: a few long, low waves from the south-west, as the
## afternoon breeze raises on Lake Victoria. Everything that floats reads the same ones.

## Direction (x, z), length in m, share of the height.
const TRAINS: Array[Vector4] = [Vector4(0.80, -0.60, 11.0, 0.5), Vector4(0.97, -0.24, 6.3, 0.3), Vector4(0.45, -0.89, 3.9, 0.2)]

var rough: float = 0.08 ## m from the level to the highest crest


## time in seconds. Deep water: longer waves run faster.
func height_at(x: float, z: float, time: float) -> float:
	var total: float = 0.0
	for train: Vector4 in TRAINS:
		var number: float = TAU / train.z
		total += train.w * sin((x * train.x + z * train.y) * number - time * sqrt(9.81 * number))
	return total * rough
