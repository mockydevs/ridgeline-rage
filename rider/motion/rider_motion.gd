class_name RiderMotion
extends Resource
## One movement, independent of any rig.
##
## Everything is in a canonical T-pose model space: facing -Z, +X right, +Y up. A bone rotation is the
## rotation that takes the bone from the canonical T-pose to the frame's pose, in model space, with the
## clip's heading already removed. Distances are fractions of leg length (thigh + shin), heights are
## measured from the floor.

const FPS: float = 60.0
const BONES: Array[StringName] = [
	&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck", &"Head",
	&"LeftShoulder", &"LeftUpperArm", &"LeftLowerArm", &"LeftHand",
	&"RightShoulder", &"RightUpperArm", &"RightLowerArm", &"RightHand",
	&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"LeftToes",
	&"RightUpperLeg", &"RightLowerLeg", &"RightFoot", &"RightToes",
]
const PARENTS: Array[int] = [-1, 0, 1, 2, 3, 4, 3, 6, 7, 8, 3, 10, 11, 12, 0, 14, 15, 16, 0, 18, 19, 20]
## Index of each bone's opposite-side bone.
const MIRROR: Array[int] = [0, 1, 2, 3, 4, 5, 10, 11, 12, 13, 6, 7, 8, 9, 18, 19, 20, 21, 14, 15, 16, 17]
const QUAT_BYTES: int = 8
const SCALE: float = 32767.0

@export var loop: bool = false
@export var frame_count: int = 0
## Four signed 16-bit numbers per bone per frame.
@export var rotations: PackedByteArray = PackedByteArray()
## Midpoint of the two hip joints, relative to the root.
@export var hips: PackedVector3Array = PackedVector3Array()
## Root per frame: x, z, heading (radians). A loop has one extra entry for the end of the cycle.
@export var root: PackedVector3Array = PackedVector3Array()
## Ball of each foot (left, right per frame) in clip space, held still while planted.
@export var toes: PackedVector3Array = PackedVector3Array()
## Bit 0 left foot planted, bit 1 right foot planted.
@export var contacts: PackedByteArray = PackedByteArray()
## How strongly to pull each foot to its stored position (left, right per frame), 0..255.
@export var weights: PackedByteArray = PackedByteArray()
## Standing height of the hip joint midpoint of the recorded actor, in leg lengths.
@export var source_hips: float = 1.0
## Average travel speed in leg lengths per second.
@export var speed: float = 0.0
## &"relaxed", &"fist" or &"grip".
@export var hands: StringName = &"relaxed"

var _decoded: Array[Quaternion] = []


func duration() -> float:
	return float(frame_count if loop else maxi(frame_count - 1, 0)) / FPS


## All bone rotations, frame after frame. Decoded once and shared by every rider.
func quats() -> Array[Quaternion]:
	if _decoded.is_empty():
		@warning_ignore("integer_division")
		var count: int = rotations.size() / QUAT_BYTES
		_decoded.resize(count)
		for i: int in count:
			var at: int = i * QUAT_BYTES
			_decoded[i] = Quaternion(rotations.decode_s16(at) / SCALE, rotations.decode_s16(at + 2) / SCALE,
				rotations.decode_s16(at + 4) / SCALE, rotations.decode_s16(at + 6) / SCALE).normalized()
	return _decoded


func rotation_of(frame: int, bone: int) -> Quaternion:
	return quats()[frame * BONES.size() + bone]


static func encode(all: Array[Quaternion]) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(all.size() * QUAT_BYTES)
	for i: int in all.size():
		var q: Quaternion = all[i]
		for c: int in 4:
			bytes.encode_s16(i * QUAT_BYTES + c * 2, clampi(roundi([q.x, q.y, q.z, q.w][c] * SCALE), -32767, 32767))
	return bytes


func planted(frame: int, side: int) -> bool:
	return contacts[frame] & (1 << side) != 0


## Left-right reflection of the movement. Mirroring twice gives the original data back.
func mirrored() -> RiderMotion:
	var out: RiderMotion = RiderMotion.new()
	out.loop = loop
	out.frame_count = frame_count
	out.source_hips = source_hips
	out.speed = speed
	out.hands = hands
	var n: int = BONES.size()
	out.rotations.resize(rotations.size())
	for f: int in frame_count:
		for b: int in n:
			var from: int = (f * n + MIRROR[b]) * QUAT_BYTES
			var to: int = (f * n + b) * QUAT_BYTES
			out.rotations.encode_s16(to, rotations.decode_s16(from))
			out.rotations.encode_s16(to + 2, -rotations.decode_s16(from + 2))
			out.rotations.encode_s16(to + 4, -rotations.decode_s16(from + 4))
			out.rotations.encode_s16(to + 6, rotations.decode_s16(from + 6))
	for p: Vector3 in hips:
		out.hips.append(Vector3(-p.x, p.y, p.z))
	for r: Vector3 in root:
		out.root.append(Vector3(-r.x, r.y, -r.z))
	for f: int in frame_count:
		for side: int in [1, 0]:
			var p: Vector3 = toes[f * 2 + side]
			out.toes.append(Vector3(-p.x, p.y, p.z))
			out.weights.append(weights[f * 2 + side])
		out.contacts.append(((contacts[f] & 1) << 1) | ((contacts[f] >> 1) & 1))
	return out
