extends SceneTree
## Rebuilds assets/rider/motions from the Carnegie Mellon BVH files (see ASSET_LICENSES.md):
##   godot --headless --path . --script res://rider/motion/convert_bvh.gd -- <folder with .bvh files> [only this clip]
## The raw files are not part of the project. The first frame of each file is a T-pose.

const OUT_DIR: String = "res://assets/rider/motions"
const SOURCE_FPS: float = 120.0
## Height of the ball-of-foot joint above the floor, in leg lengths.
const SOLE: float = 0.035
## The source bone that drives each entry of RiderMotion.BONES.
const SOURCE: Array[String] = [
	"Hips", "LowerBack", "Spine", "Spine1", "Neck1", "Head",
	"LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand",
	"RightShoulder", "RightArm", "RightForeArm", "RightHand",
	"LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase",
	"RightUpLeg", "RightLeg", "RightFoot", "RightToeBase",
]


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass the folder that holds the .bvh files")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var cache: Dictionary = {}
	var total: int = 0
	cache["111_28"] = retarget(parse_bvh(FileAccess.get_file_as_string(args[0].path_join("111_28.bvh"))))
	var stand: Array[Quaternion] = pose_at(cache["111_28"], 7.0)
	for spec: Dictionary in clips():
		if args.size() > 1 and spec["name"] != StringName(args[1]):
			continue
		var file: String = spec["file"]
		if not cache.has(file):
			var text: String = FileAccess.get_file_as_string(args[0].path_join(file + ".bvh"))
			if text.is_empty():
				push_error("Missing " + file)
				quit(1)
				return
			cache[file] = retarget(parse_bvh(text))
		var motion: RiderMotion = build(cache[file], spec, stand)
		var path: String = OUT_DIR.path_join(str(spec["name"]) + ".res")
		ResourceSaver.save(motion, path, ResourceSaver.FLAG_COMPRESS)
		var bytes: int = FileAccess.get_file_as_bytes(path).size()
		total += bytes
		print("%-16s %s  %5.2f s  %6d bytes  %.2f leg/s" % [spec["name"], file, motion.duration(), bytes, motion.speed])
	print("total %d bytes" % total)
	quit()


## Which part of which recording makes each clip. Times are seconds after the T-pose frame. "rate"
## speeds up the slow, careful recordings.
static func clips() -> Array[Dictionary]:
	return [
		{"name": &"getup_front_a", "file": "77_16", "from": 0.6, "to": 5.4, "ends_upright": true},
		{"name": &"getup_front_b", "file": "77_17", "from": 0.5, "to": 5.98, "ends_upright": true},
		{"name": &"getup_back_a", "file": "111_07", "from": 3.5, "to": 15.1, "rate": 1.7, "ends_upright": true},
		{"name": &"getup_back_b", "file": "111_08", "from": 0.5, "to": 12.6, "rate": 1.7, "ends_upright": true},
		{"name": &"getup_side_a", "file": "77_18", "from": 0.5, "to": 6.0, "ends_upright": true},
		{"name": &"roll_to_front", "file": "111_08", "from": 1.0, "to": 4.25, "rate": 1.5},
		{"name": &"crawl", "file": "111_03", "from": 6.2, "to": 10.0, "loop": Vector2(2.2, 3.4), "contacts": false},
		{"name": &"stand_idle", "file": "111_28", "from": 0.0, "to": 3.2, "loop": Vector2(2.0, 3.0)},
		{"name": &"walk", "file": "02_01", "from": 0.0, "to": 2.85, "loop": Vector2(0.9, 1.4), "head_down": 18.0},
		{"name": &"run_loop_a", "file": "09_01", "from": 0.0, "to": 1.22, "loop": Vector2(0.6, 0.85), "head_down": 14.0},
		{"name": &"run_loop_b", "file": "16_35", "from": 0.0, "to": 1.34, "loop": Vector2(0.6, 0.9)},
		{"name": &"run_stop_a", "file": "104_56", "from": 0.0, "to": 2.6},
		{"name": &"run_stop_b", "file": "104_57", "from": 0.0, "to": 2.6},
		{"name": &"stumble_a", "file": "104_13", "from": 0.3, "to": 2.5},
		{"name": &"stumble_b", "file": "104_13", "from": 2.3, "to": 4.55},
		{"name": &"stumble_c", "file": "91_59", "from": 0.2, "to": 2.4},
		{"name": &"fall_forward", "file": "90_16", "from": 2.0, "to": 4.8},
		{"name": &"fall_rug_pull", "file": "90_18", "from": 0.35, "to": 2.2},
		{"name": &"limp_loop", "file": "77_20", "from": 2.0, "to": 11.0, "loop": Vector2(1.0, 2.0)},
		{"name": &"bend_pick_up_a", "file": "111_17", "from": 0.2, "to": 3.7},
		{"name": &"bend_pick_up_b", "file": "26_09", "from": 0.5, "to": 4.6},
		{"name": &"moto_sit", "file": "85_09", "from": 0.1, "to": 2.05, "loop": Vector2(1.0, 1.8), "hands": &"grip", "head_down": 4.0},
		{"name": &"punch_a", "file": "111_19", "from": 0.4, "to": 3.9, "hands": &"fist"},
		{"name": &"kick_a", "file": "111_19", "from": 5.25, "to": 7.6, "hands": &"fist"},
		{"name": &"walk_slow", "file": "07_04", "from": 0.0, "to": 4.0, "loop": Vector2(1.0, 1.7), "head_down": 12.0},
		# Somebody else's walk, at their ease: half of all people have it for their slow one, see PersonMotion.
		{"name": &"walk_easy", "file": "82_08", "from": 10.0, "to": 13.2, "loop": Vector2(0.9, 1.6), "head_down": 8.0},
		# The swimmers lay on a bench with the head low: "pitch" lifts the whole body to lie in water.
		{"name": &"swim_crawl", "file": "126_12", "from": 3.0, "to": 14.0, "loop": Vector2(1.8, 2.8), "contacts": false, "pitch": 22.0},
		{"name": &"swim_breast", "file": "126_05", "from": 1.0, "to": 11.5, "loop": Vector2(3.1, 3.9), "contacts": false, "pitch": 8.0},
		# Somebody waiting for a bus, and a stretch: only the body above the hips is used, see Pastime.
		{"name": &"wait_road", "file": "40_10", "from": 11.0, "to": 26.4, "contacts": false},
		{"name": &"wait_watch", "file": "40_10", "from": 30.2, "to": 35.0, "contacts": false},
		{"name": &"wait_late", "file": "40_11", "from": 15.4, "to": 24.6, "contacts": false},
		{"name": &"wait_scratch", "file": "40_11", "from": 25.0, "to": 30.4, "contacts": false},
		{"name": &"wait_stretch", "file": "56_02", "from": 20.1, "to": 22.9, "contacts": false},
		# Two who explain something to each other, with their hands: above the hips only, see Pastime.
		{"name": &"talk_a", "file": "19_08", "from": 0.6, "to": 5.4, "contacts": false},
		{"name": &"talk_b", "file": "19_08", "from": 8.6, "to": 11.6, "contacts": false},
		{"name": &"talk_c", "file": "19_08", "from": 13.2, "to": 17.2, "contacts": false},
		{"name": &"talk_d", "file": "18_08", "from": 11.6, "to": 15.4, "contacts": false},
		# Boxers: "hit" is when the fist is out, and that way is then straight ahead. "side": 0 left, 1 right.
		{"name": &"fight_stand", "file": "13_17", "from": 22.4, "to": 28.0, "loop": Vector2(3.2, 5.0), "hands": &"fist", "turned": 22.0},
		{"name": &"fight_jab", "file": "13_17", "from": 36.53, "to": 37.78, "hit": 37.03, "side": 0, "hands": &"fist"},
		{"name": &"fight_jab_b", "file": "13_17", "from": 9.57, "to": 10.82, "hit": 10.07, "side": 0, "hands": &"fist"},
		{"name": &"fight_cross", "file": "13_17", "from": 1.50, "to": 2.75, "hit": 2.0, "side": 1, "hands": &"fist"},
		{"name": &"fight_cross_b", "file": "13_17", "from": 21.34, "to": 22.59, "hit": 21.84, "side": 1, "hands": &"fist"},
		{"name": &"fight_hook_left", "file": "14_01", "from": 19.29, "to": 20.30, "hit": 19.79, "side": 0, "hands": &"fist"},
		{"name": &"fight_hook", "file": "13_17", "from": 10.48, "to": 11.73, "hit": 10.98, "side": 1, "hands": &"fist"},
		{"name": &"fight_body_left", "file": "13_17", "from": 19.96, "to": 21.21, "hit": 20.46, "side": 0, "hands": &"fist"},
		{"name": &"fight_body", "file": "13_17", "from": 19.51, "to": 20.76, "hit": 20.01, "side": 1, "hands": &"fist"},
		{"name": &"fight_chop", "file": "80_71", "from": 5.58, "to": 6.38, "hit": 6.08, "side": 1, "hands": &"fist"},
		{"name": &"fight_duck", "file": "13_17", "from": 11.50, "to": 12.60, "still": true, "hands": &"fist", "turned": 22.0},
		{"name": &"fight_lean", "file": "13_17", "from": 3.85, "to": 4.95, "still": true, "hands": &"fist", "turned": 22.0},
	]


static func parse_bvh(text: String) -> Dictionary:
	var names: Array[String] = []
	var parents: Array[int] = []
	var offsets: Array[Vector3] = []
	var channels: Array[PackedStringArray] = []
	var stack: Array[int] = []
	var pending: int = -1
	var in_end: bool = false
	var lines: PackedStringArray = text.replace("\r", "").split("\n", false)
	var i: int = 0
	while i < lines.size():
		var words: PackedStringArray = lines[i].replace("\t", " ").split(" ", false)
		i += 1
		if words.is_empty():
			continue
		match words[0]:
			"ROOT", "JOINT":
				names.append(words[1])
				parents.append(-1 if stack.is_empty() else stack.back())
				offsets.append(Vector3.ZERO)
				channels.append(PackedStringArray())
				pending = names.size() - 1
			"End":
				in_end = true
			"{":
				if not in_end:
					stack.append(pending)
			"}":
				if in_end:
					in_end = false
				else:
					stack.pop_back()
			"OFFSET":
				if not in_end:
					offsets[stack.back()] = Vector3(words[1].to_float(), words[2].to_float(), words[3].to_float())
			"CHANNELS":
				channels[stack.back()] = words.slice(2)
			"MOTION":
				break
	var count: int = 0
	var step: float = 1.0 / SOURCE_FPS
	var values: PackedFloat64Array = PackedFloat64Array()
	while i < lines.size():
		var line: String = lines[i].strip_edges()
		i += 1
		if line.begins_with("Frames:"):
			continue
		if line.begins_with("Frame Time:"):
			step = line.get_slice(":", 1).to_float()
			continue
		if line.is_empty():
			continue
		values.append_array(line.split_floats(" ", false))
		count += 1
	return {"names": names, "parents": parents, "offsets": offsets, "channels": channels,
		"values": values, "frames": count, "step": step}


## Converts a parsed file into canonical model space. Frame 0 (the T-pose) is the reference and is not
## part of the result. Returns per frame: rotations (per RiderMotion bone), joint positions, and the
## rest joint positions, all positions in leg lengths.
static func retarget(bvh: Dictionary) -> Dictionary:
	var names: Array = bvh["names"]
	var parents: Array = bvh["parents"]
	var offsets: Array = bvh["offsets"]
	var channels: Array = bvh["channels"]
	var values: PackedFloat64Array = bvh["values"]
	var frames: int = bvh["frames"]
	var joints: int = names.size()
	@warning_ignore("integer_division")
	var stride: int = values.size() / frames
	var index: Array[int] = []
	for source: String in SOURCE:
		index.append(names.find(source))
	var leg: float = offsets[index[15]].length() + offsets[index[16]].length()
	var rest_inverse: Array[Quaternion] = []
	var rest_positions: PackedVector3Array = PackedVector3Array()
	var out_rot: Array[Quaternion] = []
	var out_pos: PackedVector3Array = PackedVector3Array()
	var global_rot: Array[Quaternion] = []
	var global_pos: Array[Vector3] = []
	global_rot.resize(joints)
	global_pos.resize(joints)
	var n: int = RiderMotion.BONES.size()
	for f: int in frames:
		var at: int = f * stride
		for j: int in joints:
			var translation: Vector3 = offsets[j]
			var q: Quaternion = Quaternion.IDENTITY
			for channel: String in channels[j]:
				var v: float = values[at]
				at += 1
				match channel:
					"Xposition": translation.x = v
					"Yposition": translation.y = v
					"Zposition": translation.z = v
					"Xrotation": q *= Quaternion(Vector3.RIGHT, deg_to_rad(v))
					"Yrotation": q *= Quaternion(Vector3.UP, deg_to_rad(v))
					"Zrotation": q *= Quaternion(Vector3.BACK, deg_to_rad(v))
			var p: int = parents[j]
			if p < 0:
				global_rot[j] = q
				global_pos[j] = translation
			else:
				global_rot[j] = global_rot[p] * q
				global_pos[j] = global_pos[p] + global_rot[p] * translation
		for b: int in n:
			# The files face +Z; a half turn about Y makes them face -Z with left at -X.
			var position: Vector3 = global_pos[index[b]] / leg
			position = Vector3(-position.x, position.y, -position.z)
			if f == 0:
				rest_inverse.append(global_rot[index[b]].inverse())
				rest_positions.append(position)
			else:
				var d: Quaternion = (global_rot[index[b]] * rest_inverse[b]).normalized()
				out_rot.append(Quaternion(-d.x, d.y, -d.z, d.w))
				out_pos.append(position)
	out_rot = clean(out_rot, n)
	_stop_backward_joints(out_rot)
	_continuous(out_rot, n)
	var pos: PackedVector3Array = PackedVector3Array()
	pos.resize(out_pos.size())
	for f: int in frames - 1:
		var prev: int = maxi(f - 1, 0) * n
		var next: int = mini(f + 1, frames - 2) * n
		pos[f * n] = (out_pos[prev] + out_pos[f * n] * 2.0 + out_pos[next]) * 0.25
		for b: int in range(1, n):
			var p: int = RiderMotion.PARENTS[b]
			pos[f * n + b] = pos[f * n + p] + out_rot[f * n + p] * (rest_positions[b] - rest_positions[p])
	var source: Dictionary = {"rotations": out_rot, "positions": pos, "rest": rest_positions, "frames": frames - 1}
	_analyse(source)
	return source


## Removes single-frame spikes, then a short binomial filter that leaves impacts sharp.
static func clean(source: Array[Quaternion], bones: int) -> Array[Quaternion]:
	@warning_ignore("integer_division")
	var frames: int = source.size() / bones
	var fixed: Array[Quaternion] = source.duplicate()
	for b: int in bones:
		for f: int in range(1, frames - 1):
			var a: Quaternion = fixed[(f - 1) * bones + b]
			var q: Quaternion = fixed[f * bones + b]
			var c: Quaternion = fixed[(f + 1) * bones + b]
			# A spike: far from both neighbours while the neighbours agree with each other.
			if a.angle_to(c) < 0.15 and q.angle_to(a) > 0.25 and q.angle_to(c) > 0.25:
				fixed[f * bones + b] = a.slerp(c, 0.5)
	var out: Array[Quaternion] = fixed.duplicate()
	for b: int in bones:
		for f: int in range(1, frames - 1):
			var q: Quaternion = fixed[f * bones + b]
			var side: Quaternion = fixed[(f - 1) * bones + b].slerp(fixed[(f + 1) * bones + b], 0.5)
			# Half weight on the frame itself; less smoothing the faster it really is moving.
			var sharp: float = clampf(q.angle_to(side) / 0.12, 0.0, 1.0)
			out[f * bones + b] = q.slerp(side, 0.5 * (1.0 - sharp))
	return out


## Some recordings have knees or elbows folding the wrong way; open them back to nearly straight.
static func _stop_backward_joints(rotations: Array[Quaternion]) -> void:
	var n: int = RiderMotion.BONES.size()
	@warning_ignore("integer_division")
	for f: int in rotations.size() / n:
		var at: int = f * n
		# upper bone, lower bone, rest direction, bones carried along, sign of z that is natural
		for joint: Array in [[14, 15, Vector3.DOWN, [15, 16, 17], 1.0], [18, 19, Vector3.DOWN, [19, 20, 21], 1.0],
				[7, 8, Vector3.LEFT, [8, 9], -1.0], [11, 12, Vector3.RIGHT, [12, 13], -1.0]]:
			var upper: Quaternion = rotations[at + joint[0]]
			var d: Vector3 = (upper.inverse() * rotations[at + joint[1]]) * (joint[2] as Vector3)
			var natural: float = joint[4]
			if d.z * natural >= -0.08:
				continue
			var z: float = -0.08 * natural
			var rest: float = sqrt(maxf(1.0 - z * z, 0.0))
			var side: Vector3 = Vector3(d.x, d.y, 0.0).normalized() * rest
			var fix: Quaternion = upper * Quaternion(d.normalized(), Vector3(side.x, side.y, z)) * upper.inverse()
			for b: int in joint[3]:
				rotations[at + b] = (fix * rotations[at + b]).normalized()


static func _continuous(rotations: Array[Quaternion], bones: int) -> void:
	for i: int in range(bones, rotations.size()):
		if rotations[i].dot(rotations[i - bones]) < 0.0:
			rotations[i] = -rotations[i]


## Adds the floor height and a smoothed heading (yaw that turns -Z to where the body faces).
static func _analyse(source: Dictionary) -> void:
	var n: int = RiderMotion.BONES.size()
	var frames: int = source["frames"]
	var rotations: Array[Quaternion] = source["rotations"]
	var positions: PackedVector3Array = source["positions"]
	var low: Array[float] = []
	var heading: PackedFloat64Array = PackedFloat64Array()
	var last: float = 0.0
	for f: int in frames:
		low.append(minf(positions[f * n + 17].y, positions[f * n + 21].y))
		# The hips' right axis stays level whether the body stands, lies on its back or on its front.
		var right: Vector3 = rotations[f * n] * Vector3.RIGHT
		if Vector2(right.x, right.z).length() > 0.6 or f == 0:
			var yaw: float = atan2(-right.z, right.x)
			last = yaw if f == 0 else last + angle_difference(last, yaw)
		heading.append(last)
	low.sort()
	@warning_ignore("integer_division")
	source["ground"] = low[frames / 20]
	source["heading"] = _blur(heading, 30)


static func _blur(values: PackedFloat64Array, radius: int) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array()
	out.resize(values.size())
	for i: int in values.size():
		var sum: float = 0.0
		var total: float = 0.0
		for k: int in range(-radius, radius + 1):
			var weight: float = radius + 1 - absi(k)
			sum += values[clampi(i + k, 0, values.size() - 1)] * weight
			total += weight
		out[i] = sum / total
	return out


## Finds the pair of source frames that match best, one stride or more apart.
static func find_cycle(source: Dictionary, from: int, to: int, period: Vector2) -> Vector2i:
	var n: int = RiderMotion.BONES.size()
	var rotations: Array[Quaternion] = source["rotations"]
	var positions: PackedVector3Array = source["positions"]
	var heading: PackedFloat64Array = source["heading"]
	var frames: int = source["frames"]
	var local: Array[Quaternion] = []
	local.resize(frames * n)
	for f: int in range(from, mini(to, frames)):
		var back: Quaternion = Quaternion(Vector3.UP, -heading[f])
		for b: int in n:
			local[f * n + b] = back * rotations[f * n + b]
	var shortest: int = roundi(period.x * SOURCE_FPS)
	var longest: int = roundi(period.y * SOURCE_FPS)
	var best: float = INF
	var found: Vector2i = Vector2i(from, mini(from + shortest, to - 1))
	var ahead: int = 8
	for s: int in range(from, to - shortest - ahead, 2):
		for e: int in range(s + shortest, mini(s + longest + 1, to - ahead)):
			var cost: float = 8.0 * absf(positions[s * n].y - positions[e * n].y)
			for b: int in n:
				cost += (local[s * n + b].angle_to(local[e * n + b])
					+ local[(s + ahead) * n + b].angle_to(local[(e + ahead) * n + b])) / n
				if cost >= best:
					break
			if cost < best:
				best = cost
				found = Vector2i(s, e)
	return found


## Some recordings come out looking at the sky (the BVH release tips every head up by about 15 degrees):
## lower the neck by half the angle and the head by all of it.
static func _nod(q: Array[Quaternion], heading: PackedFloat64Array, angle: float, total: int) -> void:
	var n: int = RiderMotion.BONES.size()
	for i: int in total:
		var right: Vector3 = Quaternion(Vector3.UP, heading[i]) * Vector3.RIGHT
		q[i * n + 4] = Quaternion(right, -angle * 0.5) * q[i * n + 4]
		q[i * n + 5] = Quaternion(right, -angle) * q[i * n + 5]


## Turns the upper body into the standing pose over the last part of a get-up, legs untouched.
static func _straighten(q: Array[Quaternion], heading: PackedFloat64Array, stand: Array[Quaternion], total: int) -> void:
	var n: int = RiderMotion.BONES.size()
	var length: int = mini(48, total - 1)
	for i: int in range(total - length, total):
		var w: float = smoothstep(0.0, 1.0, float(i - (total - 1 - length)) / length)
		var turn: Quaternion = Quaternion(Vector3.UP, heading[i])
		for b: int in range(1, 14):
			q[i * n + b] = q[i * n + b].slerp(turn * stand[b], w)


## One frame of a recording with its heading removed.
static func pose_at(source: Dictionary, time: float) -> Array[Quaternion]:
	var n: int = RiderMotion.BONES.size()
	var f: int = int(time * SOURCE_FPS)
	var back: Quaternion = Quaternion(Vector3.UP, -source["heading"][f])
	var out: Array[Quaternion] = []
	for b: int in n:
		out.append(back * source["rotations"][f * n + b])
	return out


static func build(source: Dictionary, spec: Dictionary, stand: Array[Quaternion] = []) -> RiderMotion:
	var n: int = RiderMotion.BONES.size()
	var rotations: Array[Quaternion] = source["rotations"]
	var positions: PackedVector3Array = source["positions"]
	var rest: PackedVector3Array = source["rest"]
	var ground: float = source["ground"]
	var frames: int = source["frames"]
	var loop: bool = spec.has("loop")
	var rate: float = spec.get("rate", 1.0)
	var start: float = float(spec["from"]) * SOURCE_FPS
	var end: float = minf(float(spec["to"]) * SOURCE_FPS, frames - 1)
	if loop:
		var cycle: Vector2i = find_cycle(source, int(start), int(end), spec["loop"])
		start = cycle.x
		end = cycle.y
	var step: float = rate * SOURCE_FPS / RiderMotion.FPS
	var count: int = maxi(roundi((end - start) / step), 2)
	if loop:
		step = (end - start) / count
	else:
		count = floori((end - start) / step) + 1

	# Sample at 60 fps. A loop takes one extra frame, used to close it and then dropped.
	var total: int = count + (1 if loop else 0)
	var q: Array[Quaternion] = []
	var joints: PackedVector3Array = PackedVector3Array()
	var heading: PackedFloat64Array = PackedFloat64Array()
	for i: int in total:
		var at: float = start + i * step
		var a: int = mini(int(at), frames - 1)
		var c: int = mini(a + 1, frames - 1)
		var w: float = at - a
		for b: int in n:
			q.append(rotations[a * n + b].slerp(rotations[c * n + b], w))
		for b: int in n:
			joints.append(positions[a * n + b].lerp(positions[c * n + b], w))
		heading.append(lerpf(source["heading"][a], source["heading"][c], w))

	if spec.get("ends_upright", false) and not stand.is_empty():
		_straighten(q, heading, stand, total)
		for i: int in total:
			for b: int in range(1, 14):
				var p: int = RiderMotion.PARENTS[b]
				joints[i * n + b] = joints[i * n + p] + q[i * n + p] * (rest[b] - rest[p])

	_nod(q, heading, deg_to_rad(spec.get("head_down", 0.0)), total)
	if spec.has("pitch"):
		for i: int in total:
			var tilt := Quaternion(Quaternion(Vector3.UP, heading[i]) * Vector3.RIGHT, deg_to_rad(spec["pitch"]))
			for b: int in n:
				q[i * n + b] = tilt * q[i * n + b]
	_keep_above_floor(joints, ground, total)

	# Root: where the body is on the floor and which way it faces.
	var path_x: PackedFloat64Array = PackedFloat64Array()
	var path_z: PackedFloat64Array = PackedFloat64Array()
	for i: int in total:
		var middle: Vector3 = (joints[i * n + 14] + joints[i * n + 18]) * 0.5
		path_x.append(middle.x)
		path_z.append(middle.z)
	var root_x: PackedFloat64Array = _blur(path_x, 6)
	var root_z: PackedFloat64Array = _blur(path_z, 6)
	if spec.has("hit") or spec.has("still"):
		_face_ahead(joints, heading, root_x, root_z, spec, step, total)
	if loop:
		# Loops travel dead straight along their mean heading at a steady speed.
		var mean: float = 0.0
		for i: int in count:
			mean += (heading[i] - heading[0]) / count
		mean += heading[0]
		var turned: float = mean + deg_to_rad(spec.get("turned", 0.0))
		var forward: Vector2 = Vector2(-sin(mean), -cos(mean))
		var advance: float = forward.dot(Vector2(path_x[count] - path_x[0], path_z[count] - path_z[0]))
		var centre: Vector2 = Vector2.ZERO
		for i: int in count:
			centre += Vector2(path_x[i], path_z[i]) / count
		for i: int in total:
			# Sideways drift is taken out of the whole body, not left to build up.
			var drift: Vector2 = Vector2(path_x[count] - path_x[0], path_z[count] - path_z[0]) - forward * advance
			var shift: Vector2 = drift * (float(i) / count)
			for b: int in n:
				joints[i * n + b] -= Vector3(shift.x, 0.0, shift.y)
			var along: Vector2 = centre + forward * advance * (float(i) / count - 0.5)
			root_x[i] = along.x
			root_z[i] = along.y
			heading[i] = turned
		if absf(advance) / (count / RiderMotion.FPS) < 0.1:
			# Standing loops stay exactly where they are.
			for i: int in total:
				root_x[i] = centre.x
				root_z[i] = centre.y

	var motion: RiderMotion = RiderMotion.new()
	motion.loop = loop
	motion.frame_count = count
	motion.hands = spec.get("hands", &"relaxed")
	var origin: Vector3 = Vector3(root_x[0], 0.0, root_z[0])
	var turn: Quaternion = Quaternion(Vector3.UP, -heading[0])
	var local: Array[Quaternion] = []
	var hips: PackedVector3Array = PackedVector3Array()
	var travelled: float = 0.0
	for i: int in total:
		var back: Quaternion = Quaternion(Vector3.UP, -heading[i])
		for b: int in n:
			local.append((back * q[i * n + b]).normalized())
		var middle: Vector3 = (joints[i * n + 14] + joints[i * n + 18]) * 0.5
		var offset: Vector3 = back * (middle - Vector3(root_x[i], 0.0, root_z[i]))
		hips.append(Vector3(offset.x, middle.y - ground + SOLE, offset.z))
		var place: Vector3 = turn * (Vector3(root_x[i], 0.0, root_z[i]) - origin)
		motion.root.append(Vector3(place.x, place.z, angle_difference(0.0, heading[i] - heading[0])
			if loop or i == 0 else motion.root[i - 1].z + angle_difference(motion.root[i - 1].z, heading[i] - heading[0])))
		if i > 0:
			travelled += Vector2(root_x[i] - root_x[i - 1], root_z[i] - root_z[i - 1]).length()
	motion.speed = travelled / (maxi(total - 1, 1) / RiderMotion.FPS)

	if loop:
		# Spread what is left of the mismatch over the whole cycle so the seam disappears.
		for b: int in n:
			var error: Quaternion = local[count * n + b].inverse() * local[b]
			if error.w < 0.0:
				error = -error
			for i: int in count:
				local[i * n + b] = (local[i * n + b] * Quaternion.IDENTITY.slerp(error, float(i) / count)).normalized()
		var gap: Vector3 = hips[0] - hips[count]
		for i: int in total:
			hips[i] += gap * (float(i) / count)

	if loop:
		# The closing blend moved the limbs; feet are pinned from the pose as it will be played.
		for i: int in count:
			var face: Quaternion = Quaternion(Vector3.UP, heading[i])
			var middle: Vector3 = Vector3(root_x[i], ground - SOLE, root_z[i]) + face * hips[i]
			var shift: Vector3 = middle - (joints[i * n + 14] + joints[i * n + 18]) * 0.5
			joints[i * n] += shift
			for b: int in range(1, n):
				var p: int = RiderMotion.PARENTS[b]
				joints[i * n + b] = joints[i * n + p] + face * local[i * n + p] * (rest[b] - rest[p])
			var slip: Vector3 = middle - (joints[i * n + 14] + joints[i * n + 18]) * 0.5
			for b: int in n:
				joints[i * n + b] += slip
	_plant_feet(motion, joints, root_x, root_z, turn, origin, ground, count, total, spec.get("contacts", true))
	local.resize(count * n)
	_continuous(local, n)
	hips.resize(count)
	motion.hips = hips
	motion.rotations = RiderMotion.encode(local)
	motion.source_hips = (rest[14].y + rest[18].y) * 0.5 - rest[17].y + SOLE
	return motion


## Somebody who boxes stands side on: straight ahead is where the blow goes, all through the clip, and
## what they move over the ground is spread evenly, so that all else stays in the pose.
static func _face_ahead(joints: PackedVector3Array, heading: PackedFloat64Array, root_x: PackedFloat64Array,
		root_z: PackedFloat64Array, spec: Dictionary, step: float, total: int) -> void:
	var n: int = RiderMotion.BONES.size()
	var ahead: float = 0.0
	if spec.has("hit"):
		var at: int = roundi((float(spec["hit"]) - float(spec["from"])) * SOURCE_FPS / step)
		var way: Vector3 = joints[at * n + (9 if spec["side"] == 0 else 13)] - joints[at * n + 4]
		ahead = atan2(-way.x, -way.z)
	else:
		for i: int in total:
			ahead += heading[i] / total
		ahead += deg_to_rad(spec.get("turned", 0.0))
	var a := Vector2(root_x[0], root_z[0])
	var b := Vector2(root_x[total - 1], root_z[total - 1])
	for i: int in total:
		var place: Vector2 = a.lerp(b, float(i) / (total - 1))
		root_x[i] = place.x
		root_z[i] = place.y
		heading[i] = ahead


## Lifts frames where the body would sink into the floor (lying down, falling, crawling).
static func _keep_above_floor(joints: PackedVector3Array, ground: float, total: int) -> void:
	var n: int = RiderMotion.BONES.size()
	# Distance each joint keeps from the floor: roughly the thickness of the body around it.
	var radius: Dictionary = {0: 0.11, 2: 0.12, 3: 0.12, 5: 0.1, 8: 0.045, 12: 0.045, 9: 0.03, 13: 0.03,
		15: 0.06, 19: 0.06, 16: 0.05, 20: 0.05, 17: 0.035, 21: 0.035}
	var need: PackedFloat64Array = PackedFloat64Array()
	for i: int in total:
		var lift: float = 0.0
		for b: int in radius:
			lift = maxf(lift, radius[b] - (joints[i * n + b].y - ground + SOLE))
		need.append(lift)
	var held: PackedFloat64Array = PackedFloat64Array()
	for i: int in total:
		var most: float = 0.0
		for k: int in range(maxi(i - 6, 0), mini(i + 7, total)):
			most = maxf(most, need[k])
		held.append(most)
	var smooth: PackedFloat64Array = _blur(held, 6)
	for i: int in total:
		for b: int in n:
			joints[i * n + b] += Vector3.UP * smooth[i]


## Marks when each foot is on the ground and pins the ball of the foot there.
static func _plant_feet(motion: RiderMotion, joints: PackedVector3Array, root_x: PackedFloat64Array,
		root_z: PackedFloat64Array, turn: Quaternion, origin: Vector3, ground: float, count: int, total: int,
		pinned: bool) -> void:
	var n: int = RiderMotion.BONES.size()
	var loop: bool = motion.loop
	var advance: Vector3 = Vector3.ZERO
	if loop:
		advance = turn * Vector3(root_x[count] - root_x[0], 0.0, root_z[count] - root_z[0])
	motion.toes.resize(count * 2)
	motion.weights.resize(count * 2)
	motion.contacts.resize(count)
	for side: int in 2:
		var bone: int = 17 if side == 0 else 21
		var path: PackedVector3Array = PackedVector3Array()
		# A loop is laid out three times so that a footfall across the seam is handled whole.
		var rounds: int = 3 if loop else 1
		for r: int in rounds:
			for i: int in count:
				var p: Vector3 = joints[i * n + bone]
				var place: Vector3 = turn * (p - origin)
				path.append(Vector3(place.x, p.y - ground + SOLE, place.z) + advance * (r - (1 if loop else 0)))
		var size: int = path.size()
		var down: Array[bool] = []
		var on: bool = false
		var anchor: Vector3 = Vector3.ZERO
		var rest_for: int = 0
		for i: int in size:
			var a: Vector3 = path[maxi(i - 1, 0)]
			var c: Vector3 = path[mini(i + 1, size - 1)]
			var speed: float = Vector2(c.x - a.x, c.z - a.z).length() * RiderMotion.FPS / (mini(i + 1, size - 1) - maxi(i - 1, 0))
			if on:
				on = speed < 0.6 and path[i].y < SOLE + 0.09 and joints[(i % count) * n].y - ground > 0.4
				# A foot creeping along is dragged, not planted: let go before pinning it would bend the leg.
				if on and Vector2(path[i].x - anchor.x, path[i].z - anchor.z).length() > 0.07:
					on = false
					rest_for = 12
			elif rest_for == 0:
				on = pinned and speed < 0.4 and path[i].y < SOLE + 0.06 and joints[(i % count) * n].y - ground > 0.45
				anchor = path[i]
			rest_for = maxi(rest_for - 1, 0)
			down.append(on)
		var lock: PackedVector3Array = path.duplicate()
		var weight: PackedFloat64Array = PackedFloat64Array()
		weight.resize(size)
		var runs: Array[Vector2i] = []
		var i: int = 0
		while i < size:
			if not down[i]:
				i += 1
				continue
			var last: int = i
			while last + 1 < size and down[last + 1]:
				last += 1
			if last - i >= 3:
				runs.append(Vector2i(i, last))
			else:
				for k: int in range(i, last + 1):
					down[k] = false
			i = last + 1
		var ramp: int = 7
		for run: Vector2i in runs:
			var pin: Vector3 = Vector3.ZERO
			for k: int in range(run.x, run.y + 1):
				pin += path[k] / (run.y - run.x + 1)
			pin.y = SOLE
			for k: int in range(run.x, run.y + 1):
				lock[k] = pin
				weight[k] = 1.0
			for k: int in range(1, ramp + 1):
				var fade: float = smoothstep(0.0, 1.0, 1.0 - float(k) / (ramp + 1))
				for edge: Vector2i in [Vector2i(run.x - k, run.x), Vector2i(run.y + k, run.y)]:
					if edge.x >= 0 and edge.x < size and not down[edge.x] and fade > weight[edge.x]:
						weight[edge.x] = fade
						lock[edge.x] = path[edge.x] + (pin - path[edge.y])
		var first: int = count if loop else 0
		for f: int in count:
			motion.toes[f * 2 + side] = lock[first + f] if weight[first + f] > 0.0 else path[first + f]
			motion.weights[f * 2 + side] = roundi(weight[first + f] * 255.0)
			if down[first + f]:
				motion.contacts[f] |= 1 << side
