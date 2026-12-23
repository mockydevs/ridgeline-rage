class_name BikeStateCodec
extends RefCounted
## Fixed-size network form of BikeState. Input to decode() comes from strangers.

const VERSION: int = 2
const SIZE: int = 43

const MAX_HORIZONTAL: float = 8000.0
const MAX_HEIGHT: float = 4000.0
const MAX_SPEED: float = 100.0
const MAX_SPIN: float = 40.0
const MAX_WHEEL_SPEED: float = 400.0
const MAX_COMPRESSION: float = 0.5
const MAX_RPM: float = 20000.0
const MAX_GEAR: int = 15

const _POSITION_STEP: float = 0.001
const _SPEED_STEP: float = 0.01
const _SPIN_STEP: float = 0.005
const _WHEEL_STEP: float = 0.02
const _COMPRESSION_STEP: float = 0.002
const _STEER_SCALE: float = 127.0
const _QUAT_HALF: int = 16383
const _QUAT_LIMIT: float = 0.70710678


static func encode(state: BikeState) -> PackedByteArray:
	var data: PackedByteArray = PackedByteArray()
	data.resize(SIZE)
	data.encode_u8(0, VERSION)
	data.encode_u32(1, clampi(state.tick, 0, 0xFFFFFFFF))
	_put_s24(data, 5, _quantize(state.position.x, MAX_HORIZONTAL, _POSITION_STEP))
	_put_s24(data, 8, _quantize(state.position.y, MAX_HEIGHT, _POSITION_STEP))
	_put_s24(data, 11, _quantize(state.position.z, MAX_HORIZONTAL, _POSITION_STEP))
	_put_rotation(data, 14, state.rotation)
	for axis: int in 3:
		data.encode_s16(20 + axis * 2, _quantize(state.linear_velocity[axis], MAX_SPEED, _SPEED_STEP))
		data.encode_s16(26 + axis * 2, _quantize(state.angular_velocity[axis], MAX_SPIN, _SPIN_STEP))
	data.encode_s8(32, _quantize(state.steer, 1.0, 1.0 / _STEER_SCALE))
	data.encode_u8(33, _quantize(maxf(state.front_compression, 0.0), MAX_COMPRESSION, _COMPRESSION_STEP))
	data.encode_u8(34, _quantize(maxf(state.rear_compression, 0.0), MAX_COMPRESSION, _COMPRESSION_STEP))
	data.encode_s16(35, _quantize(state.front_wheel_speed, MAX_WHEEL_SPEED, _WHEEL_STEP))
	data.encode_s16(37, _quantize(state.rear_wheel_speed, MAX_WHEEL_SPEED, _WHEEL_STEP))
	data.encode_u16(39, _quantize(maxf(state.rpm, 0.0), MAX_RPM, 1.0))
	data.encode_u8(41, clampi(state.gear, 0, MAX_GEAR) | (0x10 if state.crashed else 0))
	data.encode_u8(42, _quantize(maxf(state.throttle, 0.0), 1.0, 1.0 / 255.0))
	return data


## Returns null for anything encode() could not have produced.
static func decode(data: PackedByteArray) -> BikeState:
	if data.size() != SIZE or data.decode_u8(0) != VERSION:
		return null
	var state: BikeState = BikeState.new()
	state.tick = data.decode_u32(1)

	var px: int = _get_s24(data, 5)
	var py: int = _get_s24(data, 8)
	var pz: int = _get_s24(data, 11)
	var horizontal_limit: int = roundi(MAX_HORIZONTAL / _POSITION_STEP)
	if absi(px) > horizontal_limit or absi(pz) > horizontal_limit or absi(py) > roundi(MAX_HEIGHT / _POSITION_STEP):
		return null
	state.position = Vector3(px * _POSITION_STEP, py * _POSITION_STEP, pz * _POSITION_STEP)

	# Three 15-bit components; the top bits of the first two words name the one left out.
	var words: Array[int] = [data.decode_u16(14), data.decode_u16(16), data.decode_u16(18)]
	if words[2] & 0x8000:
		return null
	var largest: int = (words[0] >> 15) | ((words[1] >> 15) << 1)
	var parts: Array[float] = []
	var sum: float = 0.0
	for word: int in words:
		var raw: int = (word & 0x7FFF) - _QUAT_HALF
		if raw > _QUAT_HALF:
			return null
		var part: float = raw * _QUAT_LIMIT / _QUAT_HALF
		parts.append(part)
		sum += part * part
	if sum > 1.0:
		return null
	var missing: float = sqrt(1.0 - sum)
	for part: float in parts:
		if absf(part) > missing + 0.001:
			return null
	parts.insert(largest, missing)
	state.rotation = Quaternion(parts[0], parts[1], parts[2], parts[3]).normalized()

	for axis: int in 3:
		var speed: int = data.decode_s16(20 + axis * 2)
		var spin: int = data.decode_s16(26 + axis * 2)
		if absi(speed) > roundi(MAX_SPEED / _SPEED_STEP) or absi(spin) > roundi(MAX_SPIN / _SPIN_STEP):
			return null
		state.linear_velocity[axis] = speed * _SPEED_STEP
		state.angular_velocity[axis] = spin * _SPIN_STEP

	var steer: int = data.decode_s8(32)
	var front: int = data.decode_u8(33)
	var rear: int = data.decode_u8(34)
	var front_wheel: int = data.decode_s16(35)
	var rear_wheel: int = data.decode_s16(37)
	var rpm: int = data.decode_u16(39)
	var flags: int = data.decode_u8(41)
	var compression_limit: int = roundi(MAX_COMPRESSION / _COMPRESSION_STEP)
	var wheel_limit: int = roundi(MAX_WHEEL_SPEED / _WHEEL_STEP)
	if steer < -127 or front > compression_limit or rear > compression_limit \
			or absi(front_wheel) > wheel_limit or absi(rear_wheel) > wheel_limit \
			or rpm > int(MAX_RPM) or flags & 0xE0:
		return null
	state.steer = steer / _STEER_SCALE
	state.front_compression = front * _COMPRESSION_STEP
	state.rear_compression = rear * _COMPRESSION_STEP
	state.front_wheel_speed = front_wheel * _WHEEL_STEP
	state.rear_wheel_speed = rear_wheel * _WHEEL_STEP
	state.rpm = float(rpm)
	state.gear = flags & 0x0F
	state.crashed = (flags & 0x10) != 0
	state.throttle = data.decode_u8(42) / 255.0
	return state


## Clamps to +/- limit and returns whole steps. NaN becomes zero.
static func _quantize(value: float, limit: float, step: float) -> int:
	if is_nan(value):
		return 0
	return roundi(clampf(value, -limit, limit) / step)


static func _put_s24(data: PackedByteArray, offset: int, value: int) -> void:
	data.encode_u16(offset, value & 0xFFFF)
	data.encode_u8(offset + 2, (value >> 16) & 0xFF)


static func _get_s24(data: PackedByteArray, offset: int) -> int:
	var value: int = data.decode_u16(offset) | (data.decode_u8(offset + 2) << 16)
	return value - 0x1000000 if value & 0x800000 else value


static func _put_rotation(data: PackedByteArray, offset: int, rotation: Quaternion) -> void:
	var length: float = rotation.length()
	var q: Quaternion = rotation / length if is_finite(length) and length > 0.000001 else Quaternion.IDENTITY
	var parts: Array[float] = [q.x, q.y, q.z, q.w]
	var largest: int = 0
	for i: int in range(1, 4):
		if absf(parts[i]) > absf(parts[largest]):
			largest = i
	# q and -q are the same rotation, so the dropped component can be taken as positive.
	var flip: float = -1.0 if parts[largest] < 0.0 else 1.0
	var slot: int = 0
	for i: int in 4:
		if i == largest:
			continue
		var word: int = _quantize(parts[i] * flip, _QUAT_LIMIT, _QUAT_LIMIT / _QUAT_HALF) + _QUAT_HALF
		if slot < 2:
			word |= ((largest >> slot) & 1) << 15
		data.encode_u16(offset + slot * 2, word)
		slot += 1
