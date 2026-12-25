class_name GraphicsMonitor
extends CanvasLayer
## Lives with a ride. Leaving it for the garage releases the GPU timer and restores the preset.

const SAMPLE_US: int = 250000
const REPORT_US: int = 2000000

var settings: GraphicsSettings
var budget: GraphicsBudget
var _label: Label
var _last: int
var _sample: int
var _start: int
var _frames := PackedFloat32Array()
var _gpu_ms: float = 0.0


func _init(options: GraphicsSettings) -> void:
	settings = options
	layer = 12
	if settings.show_stats:
		_label = Label.new()
		_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_label.offset_right = -24
		_label.offset_top = 24
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_label.add_theme_font_size_override("font_size", 22)
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.025, 0.04, 0.055, 0.84)
		box.set_corner_radius_all(7)
		box.set_content_margin_all(12)
		_label.add_theme_stylebox_override("normal", box)
		_label.text = "Measuring..."
		add_child(_label)


func _enter_tree() -> void:
	budget = GraphicsBudget.new(GraphicsSettings.SCALES[settings.preset], settings.limit)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_reset()


func _exit_tree() -> void:
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), false)
	if settings.adaptive:
		viewport.scaling_3d_scale = GraphicsSettings.SCALES[clampi(settings.preset, 0, GraphicsSettings.SCALES.size() - 1)] * 0.01


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_reset()


func _reset() -> void:
	_frames.clear()
	_last = Time.get_ticks_usec()
	_start = _last
	_sample = _last


func _process(_delta: float) -> void:
	# Use wall time: the physics delta can be clamped or smoothed by the engine.
	var now: int = Time.get_ticks_usec()
	if _label != null:
		_frames.append((now - _last) * 0.001)
	_last = now
	if now - _sample < SAMPLE_US:
		return
	_sample = now
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	_gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(viewport.get_viewport_rid())
	if settings.adaptive and budget != null and budget.sample(_gpu_ms):
		viewport.scaling_3d_scale = budget.scale * 0.01
	if _label != null and now - _start >= REPORT_US and not _frames.is_empty():
		_frames.sort()
		var p95_idx: int = clampi(ceili(_frames.size() * 0.95) - 1, 0, _frames.size() - 1)
		var p95: float = _frames[p95_idx]
		var elapsed_us: int = maxi(now - _start, 1)
		var fps: float = _frames.size() * 1000000.0 / float(elapsed_us)
		var gpu: String = "%.1f ms" % _gpu_ms if _gpu_ms > 0.0 else "n/a"
		_label.text = "%.0f FPS    %d%% 3D\nP95  %.1f ms    GPU  %s" % [fps, budget.scale if budget != null else 100, p95, gpu]
		_start = now
		_frames.clear()
