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
	return DirAccess.rename_absolute(temp, path) == OK


## What is in the file, or nothing when it is missing, damaged or far too big.
static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {}
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	var json := JSON.new()
	# Zero bytes are what a crash often leaves behind.
	if bytes.has(0) or json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {}
	return json.data


## A number from such a file, or the other one when it is something else.
static func number(value: Variant, otherwise: float = 0.0) -> float:
	return float(value) if (value is float or value is int) and is_finite(value) else otherwise
