class_name MissionSave
extends RefCounted
## Persists mission completion records in its own file, keeping core/player_profile.gd untouched.

const DEFAULT_PATH: String = "user://missions_save.json"
const SCHEMA_VERSION: int = 1

var file_path: String = DEFAULT_PATH
var total_earned: int = 0
var records: Dictionary = {} ## mission_id (String) -> {completed, best_payout, best_time_s, best_condition, last_rating}


func _init(p_path: String = DEFAULT_PATH) -> void:
	file_path = p_path


func load_from_disk() -> Error:
	total_earned = 0
	records = {}
	if not FileAccess.file_exists(file_path):
		return ERR_FILE_NOT_FOUND
	var text: String = FileAccess.get_file_as_string(file_path)
	var parser := JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		return ERR_PARSE_ERROR
	var root: Dictionary = parser.data
	if int(root.get("version", 0)) != SCHEMA_VERSION:
		return ERR_FILE_CORRUPT
	total_earned = maxi(int(root.get("total_earned", 0)), 0)
	var raw_records: Variant = root.get("records", {})
	if raw_records is Dictionary:
		for key: Variant in (raw_records as Dictionary).keys():
			var rec: Variant = (raw_records as Dictionary)[key]
			if rec is Dictionary:
				records[String(key)] = (rec as Dictionary).duplicate()
	return OK


func save_to_disk() -> Error:
	var payload := {
		"version": SCHEMA_VERSION,
		"total_earned": total_earned,
		"records": records,
	}
	var json: String = JSON.stringify(payload, "\t")
	var tmp_path: String = file_path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(json)
	file.flush()
	file.close()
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
	var id: String = String(result.get(&"mission_id", &""))
	if id.is_empty():
		return
	var entry: Dictionary = records.get(id, {
		"completed": 0,
		"failed": 0,
		"best_payout": 0,
		"best_time_s": 0.0,
		"best_condition": 0.0,
		"last_rating": "",
	})
	if bool(result.get(&"succeeded", false)):
		var payout: int = maxi(int(result.get(&"payout", 0)), 0)
		var elapsed: float = maxf(float(result.get(&"elapsed_s", 0.0)), 0.0)
		var cond: float = clampf(float(result.get(&"condition", 0.0)), 0.0, 1.0)
		entry["completed"] = int(entry.get("completed", 0)) + 1
		entry["best_payout"] = maxi(int(entry.get("best_payout", 0)), payout)
		var prev_time: float = float(entry.get("best_time_s", 0.0))
		entry["best_time_s"] = elapsed if prev_time <= 0.0 else minf(prev_time, elapsed)
		entry["best_condition"] = maxf(float(entry.get("best_condition", 0.0)), cond)
		entry["last_rating"] = String(result.get(&"rating", ""))
		total_earned += payout
	else:
		entry["failed"] = int(entry.get("failed", 0)) + 1
		entry["last_rating"] = String(result.get(&"rating", ""))
	records[id] = entry


func record_for(mission_id: StringName) -> Dictionary:
	var rec: Dictionary = records.get(String(mission_id), {})
	return rec.duplicate()
