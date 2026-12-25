class_name MissionSave
extends RefCounted
## Persists mission completion records in its own file, keeping core/player_profile.gd untouched.
## Untrusted JSON is validated like PlayerProfile; unreadable files are preserved as <path>.bad.

const DEFAULT_PATH: String = "user://missions_save.json"
const SCHEMA_VERSION: int = 1
const MAX_FILE_BYTES: int = 262144
const MAX_RECORDS: int = 128
const MAX_TEXT: int = 128
const MAX_COUNT: int = 1000000
const MAX_PAYOUT: int = 100000000
const MAX_TIME_S: float = 86400.0

var file_path: String = DEFAULT_PATH
var total_earned: int = 0
var records: Dictionary = {} ## mission_id (String) -> {completed, failed, best_payout, best_time_s, best_condition, last_rating}


func _init(p_path: String = DEFAULT_PATH) -> void:
	file_path = p_path


func load_from_disk() -> Error:
	total_earned = 0
	records = {}
	if not FileAccess.file_exists(file_path):
		return ERR_FILE_NOT_FOUND
	var file: FileAccess = FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()
	var length: int = file.get_length()
	if length <= 0 or length > MAX_FILE_BYTES:
		file.close()
		_preserve_bad_file()
		return ERR_FILE_CORRUPT
	var bytes: PackedByteArray = file.get_buffer(length)
	file.close()
	# Reject zero bytes and invalid UTF-8 cleanly before calling get_string_from_utf8().
	if bytes.has(0) or not _is_valid_utf8(bytes):
		_preserve_bad_file()
		return ERR_PARSE_ERROR
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_utf8()) != OK or not (parser.data is Dictionary):
		_preserve_bad_file()
		return ERR_PARSE_ERROR
	var root: Dictionary = parser.data
	var version: Variant = root.get("version")
	if not _is_valid_int_like(version) or int(version) != SCHEMA_VERSION:
		_preserve_bad_file()
		return ERR_FILE_CORRUPT

	total_earned = _clean_int(root.get("total_earned", 0), 0, MAX_PAYOUT, 0)
	var raw_records: Variant = root.get("records")
	if raw_records is Dictionary:
		for key: Variant in (raw_records as Dictionary).keys():
			if records.size() >= MAX_RECORDS:
				break
			if not (key is String or key is StringName):
				continue
			var id_str: String = String(key).left(MAX_TEXT)
			if id_str.is_empty():
				continue
			var raw_rec: Variant = (raw_records as Dictionary)[key]
			if not (raw_rec is Dictionary):
				continue
			records[id_str] = _clean_record(raw_rec as Dictionary)
	return OK


func save_to_disk() -> Error:
	var payload := {
		"version": SCHEMA_VERSION,
		"total_earned": total_earned,
		"records": records,
	}
	var json: String = JSON.stringify(payload, "\t")
	if json.to_utf8_buffer().size() > MAX_FILE_BYTES:
		return ERR_OUT_OF_MEMORY
	var tmp_path: String = file_path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var ok_write: bool = file.store_string(json)
	file.flush()
	file.close()
	if not ok_write:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		return ERR_FILE_CANT_WRITE
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_dst: String = ProjectSettings.globalize_path(file_path)
	var err: Error = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if err != OK:
		# Fallback if destination already exists on Windows without overwrite semantics.
		DirAccess.remove_absolute(abs_dst)
		err = DirAccess.rename_absolute(abs_tmp, abs_dst)
	return err


func record_result(result: Dictionary) -> void:
	if result.is_empty():
		return
	var id: String = String(result.get(&"mission_id", &"")).left(MAX_TEXT)
	if id.is_empty():
		return
	var entry: Dictionary = _clean_record(records.get(id, {}) as Dictionary)
	if bool(result.get(&"succeeded", false)):
		var payout: int = _clean_int(result.get(&"payout", 0), 0, MAX_PAYOUT, 0)
		var elapsed: float = _clean_float(result.get(&"elapsed_s", 0.0), 0.0, MAX_TIME_S, 0.0)
		var cond: float = _clean_float(result.get(&"condition", 0.0), 0.0, 1.0, 0.0)
		entry["completed"] = mini(int(entry.get("completed", 0)) + 1, MAX_COUNT)
		entry["best_payout"] = maxi(int(entry.get("best_payout", 0)), payout)
		var prev_time: float = float(entry.get("best_time_s", 0.0))
		entry["best_time_s"] = elapsed if prev_time <= 0.0 else minf(prev_time, elapsed)
		entry["best_condition"] = maxf(float(entry.get("best_condition", 0.0)), cond)
		entry["last_rating"] = _clean_text(result.get(&"rating", ""))
		total_earned = mini(total_earned + payout, MAX_PAYOUT)
	else:
		entry["failed"] = mini(int(entry.get("failed", 0)) + 1, MAX_COUNT)
		entry["last_rating"] = _clean_text(result.get(&"rating", ""))
	records[id] = entry


func record_for(mission_id: StringName) -> Dictionary:
	var rec: Variant = records.get(String(mission_id), {})
	return (rec as Dictionary).duplicate() if rec is Dictionary else {}


func _preserve_bad_file() -> void:
	var bad_path: String = file_path + ".bad"
	if FileAccess.file_exists(file_path) and not FileAccess.file_exists(bad_path):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(file_path), ProjectSettings.globalize_path(bad_path))


static func _clean_record(raw: Dictionary) -> Dictionary:
	return {
		"completed": _clean_int(raw.get("completed", 0), 0, MAX_COUNT, 0),
		"failed": _clean_int(raw.get("failed", 0), 0, MAX_COUNT, 0),
		"best_payout": _clean_int(raw.get("best_payout", 0), 0, MAX_PAYOUT, 0),
		"best_time_s": _clean_float(raw.get("best_time_s", 0.0), 0.0, MAX_TIME_S, 0.0),
		"best_condition": _clean_float(raw.get("best_condition", 0.0), 0.0, 1.0, 0.0),
		"last_rating": _clean_text(raw.get("last_rating", "")),
	}


static func _is_valid_int_like(value: Variant) -> bool:
	if value is int:
		return true
	if value is float:
		return is_finite(value as float)
	return false


static func _clean_int(value: Variant, low: int, high: int, fallback: int) -> int:
	if not _is_valid_int_like(value):
		return fallback
	return clampi(int(value), low, high)


static func _clean_float(value: Variant, low: float, high: float, fallback: float) -> float:
	if not _is_valid_int_like(value):
		return fallback
	return clampf(float(value), low, high)


static func _clean_text(value: Variant) -> String:
	if value is String or value is StringName:
		return String(value).left(MAX_TEXT)
	return ""


static func _is_valid_utf8(bytes: PackedByteArray) -> bool:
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
