class_name GraphicsSettings
extends RefCounted
## Local display choices. The rider save can move between machines without changing them.

enum Preset { LOW, MEDIUM, HIGH, ULTRA }

const TITLES: Array[String] = ["Low", "Medium", "High", "Ultra"]
const LIMITS: Array[int] = [0, 30, 60, 90, 120]
const SCALES: Array[int] = [70, 85, 100, 100]
const SHADOW_FACTORS: Array[float] = [0.35, 0.65, 1.0, 1.0]
const LOD_PIXELS: Array[float] = [3.0, 1.75, 1.0, 0.65]

var preset: int = Preset.HIGH
var limit: int = 0
var adaptive: bool = false
var show_stats: bool = false


static func load_from(path: String) -> GraphicsSettings:
	var result := GraphicsSettings.new()
	if path.is_empty() or not FileAccess.file_exists(path):
		return result
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 4096:
		return result
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	if bytes.has(0) or not SafeFile.is_valid_utf8(bytes):
		return result
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_utf8()) != OK or not parser.data is Dictionary:
		return result
	var data: Dictionary = parser.data
	var title: Variant = data.get("quality")
	if title is String and title in TITLES:
		result.preset = TITLES.find(title)
	var fps: Variant = data.get("fps")
	if (fps is int or fps is float) and fps >= 0 and fps <= 120 and fps == int(fps) and int(fps) in LIMITS:
		result.limit = int(fps)
	result.adaptive = data.get("adaptive") is bool and data.adaptive
	result.show_stats = data.get("stats") is bool and data.stats
	return result


func save_to(path: String) -> Error:
	if path.is_empty():
		return OK
	var temp: String = path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var safe_preset: int = clampi(preset, 0, TITLES.size() - 1)
	var ok: bool = file.store_string(JSON.stringify({
		"quality": TITLES[safe_preset], "fps": limit, "adaptive": adaptive, "stats": show_stats
	}))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if not ok or error != OK:
		DirAccess.remove_absolute(temp)
		return ERR_FILE_CANT_WRITE
	if DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(path)
		if DirAccess.rename_absolute(temp, path) != OK:
			DirAccess.remove_absolute(temp)
			return ERR_FILE_CANT_WRITE
	return OK


func apply_viewport(viewport: Viewport) -> void:
	var safe_preset: int = clampi(preset, 0, TITLES.size() - 1)
	viewport.scaling_3d_scale = SCALES[safe_preset] * 0.01
	viewport.mesh_lod_threshold = LOD_PIXELS[safe_preset]
	viewport.msaa_3d = Viewport.MSAA_2X if safe_preset == Preset.ULTRA else Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if safe_preset == Preset.ULTRA else Viewport.SCREEN_SPACE_AA_FXAA


## Called once on each new map. The disc, sky, ambient energy and time of day stay as authored.
func apply_map(map: Node3D) -> void:
	var sun := map.get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		return
	var safe_preset: int = clampi(preset, 0, TITLES.size() - 1)
	sun.directional_shadow_max_distance *= SHADOW_FACTORS[safe_preset]
	if safe_preset <= Preset.MEDIUM:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits = false
