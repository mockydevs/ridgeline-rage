class_name NetProtocol
extends RefCounted
## Wire framing for the online prototype. Every incoming byte array comes from an untrusted peer,
## so decode() checks version, type, exact bounds and embedded BikeStateCodec payloads.

const VERSION: int = 1
const MAX_PACKET_SIZE: int = 128
const MAX_BIKE_ID_BYTES: int = 32
const MAX_NAME_BYTES: int = 40
const MAX_PEER_ID: int = 0xFFFF
const SERVER_PEER_ID: int = 0
const DEFAULT_BIKE_ID: StringName = &"savanna_450"
const PEER_STATE_FLAG_GHOSTED: int = 0x01

enum Type {
	JOIN = 1,
	WELCOME = 2,
	PEER_JOINED = 3,
	PEER_LEFT = 4,
	STATE = 5,
	PEER_STATE = 6,
	REJECT = 7,
	PING = 8,
	PONG = 9,
	RESPAWN = 10,
	PEER_RESPAWN = 11,
}

## Fixed reject reason codes sent on the wire.
const REJECT_REASONS: Array[StringName] = [
	&"unknown",
	&"bad_tick",
	&"tick_ahead",
	&"tick_behind",
	&"rate_limited",
	&"not_finite",
	&"too_fast",
	&"teleport",
	&"impossible_acceleration",
	&"ghosted",
	&"kicked",
]

const CHANNEL_UNRELIABLE: int = 0
const CHANNEL_RELIABLE: int = 1
const CHANNEL_COUNT: int = 2

const HEADER_SIZE: int = 2 ## version (u8), type (u8)
const STATE_PACKET_SIZE: int = HEADER_SIZE + BikeStateCodec.SIZE ## 45 bytes
const PEER_STATE_PACKET_SIZE: int = HEADER_SIZE + 2 + 1 + BikeStateCodec.SIZE ## 48 bytes (<= 48 B budget)
const PEER_LEFT_PACKET_SIZE: int = HEADER_SIZE + 2
const WELCOME_PACKET_SIZE: int = HEADER_SIZE + 2 + 4 + 1 + 1 + 1 ## 11 bytes
const REJECT_PACKET_SIZE: int = HEADER_SIZE + 1 + 4 + BikeStateCodec.SIZE ## 50 bytes
const PING_PACKET_SIZE: int = HEADER_SIZE + 4 + 4 ## 10 bytes
const PONG_PACKET_SIZE: int = HEADER_SIZE + 4 + 4 + 4 ## 14 bytes
const RESPAWN_PACKET_SIZE: int = HEADER_SIZE + BikeStateCodec.SIZE ## 45 bytes
const PEER_RESPAWN_PACKET_SIZE: int = HEADER_SIZE + 2 + BikeStateCodec.SIZE ## 47 bytes


static func encode_join(bike_id: StringName, display_name: String) -> PackedByteArray:
	var bike_bytes: PackedByteArray = _cap_ascii(String(bike_id), MAX_BIKE_ID_BYTES)
	var name_bytes: PackedByteArray = _cap_utf8(clean_name(display_name), MAX_NAME_BYTES)
	var data := PackedByteArray()
	data.resize(HEADER_SIZE + 2 + bike_bytes.size() + name_bytes.size())
	_write_header(data, Type.JOIN)
	data.encode_u8(2, bike_bytes.size())
	data.encode_u8(3, name_bytes.size())
	var offset: int = 4
	for i: int in bike_bytes.size():
		data[offset + i] = bike_bytes[i]
	offset += bike_bytes.size()
	for i: int in name_bytes.size():
		data[offset + i] = name_bytes[i]
	return data


static func encode_welcome(peer_id: int, server_tick: int, send_hz: int,
		tick_hz: int, max_players: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(WELCOME_PACKET_SIZE)
	_write_header(data, Type.WELCOME)
	data.encode_u16(2, clampi(peer_id, 1, MAX_PEER_ID))
	data.encode_u32(4, clampi(server_tick, 0, 0xFFFFFFFF))
	data.encode_u8(8, clampi(send_hz, 1, 255))
	data.encode_u8(9, clampi(tick_hz, 1, 255))
	data.encode_u8(10, clampi(max_players, 1, 255))
	return data


static func encode_peer_joined(peer_id: int, bike_id: StringName, display_name: String) -> PackedByteArray:
	var bike_bytes: PackedByteArray = _cap_ascii(String(bike_id), MAX_BIKE_ID_BYTES)
	var name_bytes: PackedByteArray = _cap_utf8(clean_name(display_name), MAX_NAME_BYTES)
	var data := PackedByteArray()
	data.resize(HEADER_SIZE + 4 + bike_bytes.size() + name_bytes.size())
	_write_header(data, Type.PEER_JOINED)
	data.encode_u16(2, clampi(peer_id, 1, MAX_PEER_ID))
	data.encode_u8(4, bike_bytes.size())
	data.encode_u8(5, name_bytes.size())
	var offset: int = 6
	for i: int in bike_bytes.size():
		data[offset + i] = bike_bytes[i]
	offset += bike_bytes.size()
	for i: int in name_bytes.size():
		data[offset + i] = name_bytes[i]
	return data


static func encode_peer_left(peer_id: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(PEER_LEFT_PACKET_SIZE)
	_write_header(data, Type.PEER_LEFT)
	data.encode_u16(2, clampi(peer_id, 1, MAX_PEER_ID))
	return data


static func encode_state(state: BikeState) -> PackedByteArray:
	return encode_state_bytes(BikeStateCodec.encode(state))


static func encode_state_bytes(encoded: PackedByteArray) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(STATE_PACKET_SIZE)
	_write_header(data, Type.STATE)
	for i: int in BikeStateCodec.SIZE:
		data[HEADER_SIZE + i] = encoded[i]
	return data


static func encode_peer_state(peer_id: int, state: BikeState, ghosted: bool = false) -> PackedByteArray:
	return encode_peer_state_bytes(peer_id, BikeStateCodec.encode(state), ghosted)


static func encode_peer_state_bytes(peer_id: int, encoded: PackedByteArray,
		ghosted: bool = false) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(PEER_STATE_PACKET_SIZE)
	_write_header(data, Type.PEER_STATE)
	data.encode_u16(2, clampi(peer_id, 1, MAX_PEER_ID))
	data.encode_u8(4, PEER_STATE_FLAG_GHOSTED if ghosted else 0)
	for i: int in BikeStateCodec.SIZE:
		data[5 + i] = encoded[i]
	return data


static func encode_reject(reason: StringName, rejected_tick: int, last_state: BikeState) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(REJECT_PACKET_SIZE)
	_write_header(data, Type.REJECT)
	data.encode_u8(2, reason_code(reason))
	data.encode_u32(3, clampi(rejected_tick, 0, 0xFFFFFFFF))
	var fallback: BikeState = last_state if last_state != null else BikeState.new()
	var encoded: PackedByteArray = BikeStateCodec.encode(fallback)
	for i: int in BikeStateCodec.SIZE:
		data[7 + i] = encoded[i]
	return data


static func encode_ping(seq: int, client_tick: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(PING_PACKET_SIZE)
	_write_header(data, Type.PING)
	data.encode_u32(2, clampi(seq, 0, 0xFFFFFFFF))
	data.encode_u32(6, clampi(client_tick, 0, 0xFFFFFFFF))
	return data


static func encode_pong(seq: int, client_tick: int, server_tick: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(PONG_PACKET_SIZE)
	_write_header(data, Type.PONG)
	data.encode_u32(2, clampi(seq, 0, 0xFFFFFFFF))
	data.encode_u32(6, clampi(client_tick, 0, 0xFFFFFFFF))
	data.encode_u32(10, clampi(server_tick, 0, 0xFFFFFFFF))
	return data


static func encode_respawn(state: BikeState) -> PackedByteArray:
	var encoded: PackedByteArray = BikeStateCodec.encode(state)
	var data := PackedByteArray()
	data.resize(RESPAWN_PACKET_SIZE)
	_write_header(data, Type.RESPAWN)
	for i: int in BikeStateCodec.SIZE:
		data[HEADER_SIZE + i] = encoded[i]
	return data


static func encode_peer_respawn(peer_id: int, state: BikeState) -> PackedByteArray:
	var encoded: PackedByteArray = BikeStateCodec.encode(state)
	var data := PackedByteArray()
	data.resize(PEER_RESPAWN_PACKET_SIZE)
	_write_header(data, Type.PEER_RESPAWN)
	data.encode_u16(2, clampi(peer_id, 1, MAX_PEER_ID))
	for i: int in BikeStateCodec.SIZE:
		data[4 + i] = encoded[i]
	return data


## Returns an empty Dictionary for any malformed, truncated, oversized or unknown packet.
static func decode(data: PackedByteArray) -> Dictionary:
	var size: int = data.size()
	if size < HEADER_SIZE or size > MAX_PACKET_SIZE:
		return {}
	if data.decode_u8(0) != VERSION:
		return {}
	var msg_type: int = data.decode_u8(1)
	match msg_type:
		Type.JOIN:
			if size < 4:
				return {}
			var bike_len: int = data.decode_u8(2)
			var name_len: int = data.decode_u8(3)
			if bike_len > MAX_BIKE_ID_BYTES or name_len > MAX_NAME_BYTES or size != 4 + bike_len + name_len:
				return {}
			var bike_text: String = _read_ascii(data, 4, bike_len)
			if bike_len > 0 and bike_text.is_empty():
				return {}
			if name_len > 0 and not _is_valid_utf8(data, 4 + bike_len, name_len):
				return {}
			var name_text: String = clean_name(_read_utf8(data, 4 + bike_len, name_len))
			return {
				&"type": Type.JOIN,
				&"bike_id": StringName(bike_text),
				&"name": name_text,
			}
		Type.WELCOME:
			if size != WELCOME_PACKET_SIZE:
				return {}
			var peer_id: int = data.decode_u16(2)
			var send_hz: int = data.decode_u8(8)
			var tick_hz: int = data.decode_u8(9)
			var max_players: int = data.decode_u8(10)
			if peer_id == 0 or send_hz == 0 or tick_hz == 0 or max_players == 0:
				return {}
			return {
				&"type": Type.WELCOME,
				&"peer_id": peer_id,
				&"server_tick": data.decode_u32(4),
				&"send_hz": send_hz,
				&"tick_hz": tick_hz,
				&"max_players": max_players,
			}
		Type.PEER_JOINED:
			if size < 6:
				return {}
			var peer_id: int = data.decode_u16(2)
			var bike_len: int = data.decode_u8(4)
			var name_len: int = data.decode_u8(5)
			if peer_id == 0 or bike_len > MAX_BIKE_ID_BYTES or name_len > MAX_NAME_BYTES or size != 6 + bike_len + name_len:
				return {}
			var bike_text: String = _read_ascii(data, 6, bike_len)
			if bike_len > 0 and bike_text.is_empty():
				return {}
			if name_len > 0 and not _is_valid_utf8(data, 6 + bike_len, name_len):
				return {}
			var name_text: String = clean_name(_read_utf8(data, 6 + bike_len, name_len))
			return {
				&"type": Type.PEER_JOINED,
				&"peer_id": peer_id,
				&"bike_id": StringName(bike_text),
				&"name": name_text,
			}
		Type.PEER_LEFT:
			if size != PEER_LEFT_PACKET_SIZE:
				return {}
			var peer_id: int = data.decode_u16(2)
			if peer_id == 0:
				return {}
			return {&"type": Type.PEER_LEFT, &"peer_id": peer_id}
		Type.STATE:
			if size != STATE_PACKET_SIZE:
				return {}
			var raw: PackedByteArray = data.slice(HEADER_SIZE, STATE_PACKET_SIZE)
			var state: BikeState = BikeStateCodec.decode(raw)
			if state == null:
				return {}
			return {&"type": Type.STATE, &"state": state, &"raw": raw}
		Type.PEER_STATE:
			if size != PEER_STATE_PACKET_SIZE:
				return {}
			var peer_id: int = data.decode_u16(2)
			if peer_id == 0:
				return {}
			var flags: int = data.decode_u8(4)
			if (flags & ~PEER_STATE_FLAG_GHOSTED) != 0:
				return {}
			var raw: PackedByteArray = data.slice(5, PEER_STATE_PACKET_SIZE)
			var state: BikeState = BikeStateCodec.decode(raw)
			if state == null:
				return {}
			return {
				&"type": Type.PEER_STATE,
				&"peer_id": peer_id,
				&"ghosted": (flags & PEER_STATE_FLAG_GHOSTED) != 0,
				&"state": state,
				&"raw": raw,
			}
		Type.REJECT:
			if size != REJECT_PACKET_SIZE:
				return {}
			var code: int = data.decode_u8(2)
			if code >= REJECT_REASONS.size():
				return {}
			var raw: PackedByteArray = data.slice(7, REJECT_PACKET_SIZE)
			var state: BikeState = BikeStateCodec.decode(raw)
			if state == null:
				return {}
			return {
				&"type": Type.REJECT,
				&"reason": REJECT_REASONS[code],
				&"rejected_tick": data.decode_u32(3),
				&"state": state,
			}
		Type.PING:
			if size != PING_PACKET_SIZE:
				return {}
			return {
				&"type": Type.PING,
				&"seq": data.decode_u32(2),
				&"client_tick": data.decode_u32(6),
			}
		Type.PONG:
			if size != PONG_PACKET_SIZE:
				return {}
			return {
				&"type": Type.PONG,
				&"seq": data.decode_u32(2),
				&"client_tick": data.decode_u32(6),
				&"server_tick": data.decode_u32(10),
			}
		Type.RESPAWN:
			if size != RESPAWN_PACKET_SIZE:
				return {}
			var raw: PackedByteArray = data.slice(HEADER_SIZE, RESPAWN_PACKET_SIZE)
			var state: BikeState = BikeStateCodec.decode(raw)
			if state == null:
				return {}
			return {&"type": Type.RESPAWN, &"state": state, &"raw": raw}
		Type.PEER_RESPAWN:
			if size != PEER_RESPAWN_PACKET_SIZE:
				return {}
			var peer_id: int = data.decode_u16(2)
			if peer_id == 0:
				return {}
			var raw: PackedByteArray = data.slice(4, PEER_RESPAWN_PACKET_SIZE)
			var state: BikeState = BikeStateCodec.decode(raw)
			if state == null:
				return {}
			return {&"type": Type.PEER_RESPAWN, &"peer_id": peer_id, &"state": state, &"raw": raw}
		_:
			return {}


static func reason_code(reason: StringName) -> int:
	var index: int = REJECT_REASONS.find(reason)
	return index if index >= 0 else 0


static func channel_for(msg_type: int) -> int:
	if msg_type == Type.STATE or msg_type == Type.PEER_STATE or msg_type == Type.PING or msg_type == Type.PONG:
		return CHANNEL_UNRELIABLE
	return CHANNEL_RELIABLE


## Payload bytes per second one player receives for `nearby` riders at `send_hz` (excludes UDP/ENet headers).
static func bytes_per_second_for_nearby(nearby: int, send_hz: int = 30) -> int:
	return maxi(nearby, 0) * maxi(send_hz, 0) * PEER_STATE_PACKET_SIZE


static func _write_header(data: PackedByteArray, msg_type: int) -> void:
	data.encode_u8(0, VERSION)
	data.encode_u8(1, msg_type)


static func _cap_ascii(text: String, max_bytes: int) -> PackedByteArray:
	var out := PackedByteArray()
	for i: int in mini(text.length(), max_bytes):
		var code: int = text.unicode_at(i)
		if code >= 32 and code <= 126:
			out.append(code)
	return out


static func _read_ascii(data: PackedByteArray, offset: int, length: int) -> String:
	if length == 0:
		return ""
	for i: int in length:
		var b: int = data[offset + i]
		if b < 32 or b > 126:
			return ""
	return data.slice(offset, offset + length).get_string_from_ascii()


static func _cap_utf8(text: String, max_bytes: int) -> PackedByteArray:
	var bytes: PackedByteArray = text.to_utf8_buffer()
	if bytes.size() <= max_bytes:
		return bytes
	# Trim back to a valid UTF-8 character boundary.
	var cut: int = max_bytes
	while cut > 0 and (bytes[cut] & 0xC0) == 0x80:
		cut -= 1
	return bytes.slice(0, cut)


## Validates a bike ID against BikeCatalog and falls back to DEFAULT_BIKE_ID if unknown.
static func sanitize_bike_id(bike_id: StringName) -> StringName:
	if bike_id != &"" and BikeCatalog.bike(bike_id) != null:
		return bike_id
	return DEFAULT_BIKE_ID


## Strips control, Unicode direction/invisible and markup characters until CharacterName.clean is on main.
static func clean_name(text: String) -> String:
	var out: String = ""
	var pending_space: bool = false
	for i: int in text.length():
		var code: int = text.unicode_at(i)
		if code < 0x20 or (code >= 0x7F and code <= 0x9F):
			continue
		if code == 0x061C or (code >= 0x200B and code <= 0x200F) or (code >= 0x202A and code <= 0x202E) \
				or (code >= 0x2060 and code <= 0x2069) or code == 0xFEFF:
			continue
		if code == 60 or code == 62 or code == 91 or code == 93 or code == 123 or code == 125 or code == 92:
			continue
		if code == 0x20 or code == 0x00A0 or code == 0x1680 or (code >= 0x2000 and code <= 0x200A) \
				or code == 0x202F or code == 0x205F or code == 0x3000:
			pending_space = not out.is_empty()
			continue
		if pending_space:
			out += " "
			pending_space = false
		out += String.chr(code)
	return _cap_utf8(out, MAX_NAME_BYTES).get_string_from_utf8()


static func _read_utf8(data: PackedByteArray, offset: int, length: int) -> String:
	if length == 0:
		return ""
	return data.slice(offset, offset + length).get_string_from_utf8()


## Strict RFC 3629 UTF-8 check so fuzzed random bytes never trigger Godot string decode errors.
static func _is_valid_utf8(data: PackedByteArray, offset: int, length: int) -> bool:
	var i: int = offset
	var end: int = offset + length
	while i < end:
		var b0: int = data[i]
		if b0 <= 0x7F:
			i += 1
		elif b0 >= 0xC2 and b0 <= 0xDF:
			if i + 1 >= end:
				return false
			var b1: int = data[i + 1]
			if (b1 & 0xC0) != 0x80:
				return false
			i += 2
		elif b0 >= 0xE0 and b0 <= 0xEF:
			if i + 2 >= end:
				return false
			var b1: int = data[i + 1]
			var b2: int = data[i + 2]
			if (b1 & 0xC0) != 0x80 or (b2 & 0xC0) != 0x80:
				return false
			if b0 == 0xE0 and b1 < 0xA0:
				return false
			if b0 == 0xED and b1 >= 0xA0:
				return false
			i += 3
		elif b0 >= 0xF0 and b0 <= 0xF4:
			if i + 3 >= end:
				return false
			var b1: int = data[i + 1]
			var b2: int = data[i + 2]
			var b3: int = data[i + 3]
			if (b1 & 0xC0) != 0x80 or (b2 & 0xC0) != 0x80 or (b3 & 0xC0) != 0x80:
				return false
			if b0 == 0xF0 and b1 < 0x90:
				return false
			if b0 == 0xF4 and b1 > 0x8F:
				return false
			i += 4
		else:
			return false
	return true
