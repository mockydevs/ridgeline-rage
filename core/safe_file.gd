class_name SafeFile
extends RefCounted
## Small JSON files of the player's. Written beside the old one and then swapped in, so that a crash or a
## full disk never leaves half a file; read without trusting what is in them.

const MAX_BYTES: int = 1048576


static func write(path: String, data: Dictionary) -> bool:
	var temp: String = path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	var written: bool = file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	written = written and file.get_error() == OK
	file.close()
	if not written:
		DirAccess.remove_absolute(temp)
		return false
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(path)
		if DirAccess.rename_absolute(temp, path) != OK:
			DirAccess.remove_absolute(temp)
			return false
	return true


## What is in the file, or nothing when it is missing, damaged or far too big.
static func read(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {}
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	var json := JSON.new()
	# Zero bytes and invalid UTF-8 are what a crash often leaves behind.
	if bytes.has(0) or not is_valid_utf8(bytes) or json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	return json.data


## Strict RFC 3629 UTF-8 check so damaged files are rejected without console decode errors.
static func is_valid_utf8(bytes: PackedByteArray) -> bool:
	var i: int = 0
	var n: int = bytes.size()
	while i < n:
		var b: int = bytes[i]
		if b < 0x80:
			i += 1
		elif (b & 0xE0) == 0xC0:
			if i + 1 >= n or b < 0xC2 or (bytes[i + 1] & 0xC0) != 0x80:
				return false
			i += 2
		elif (b & 0xF0) == 0xE0:
			if i + 2 >= n or (bytes[i + 1] & 0xC0) != 0x80 or (bytes[i + 2] & 0xC0) != 0x80:
				return false
			var b1: int = bytes[i + 1]
			if (b == 0xE0 and b1 < 0xA0) or (b == 0xED and b1 >= 0xA0):
				return false
			i += 3
		elif (b & 0xF8) == 0xF0:
			if i + 3 >= n or b > 0xF4 or (bytes[i + 1] & 0xC0) != 0x80 or (bytes[i + 2] & 0xC0) != 0x80 or (bytes[i + 3] & 0xC0) != 0x80:
				return false
			var b1f: int = bytes[i + 1]
			if (b == 0xF0 and b1f < 0x90) or (b == 0xF4 and b1f >= 0x90):
				return false
			i += 4
		else:
			return false
	return true


## A number from such a file, or the other one when it is something else.
static func number(value: Variant, otherwise: float = 0.0) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else otherwise
