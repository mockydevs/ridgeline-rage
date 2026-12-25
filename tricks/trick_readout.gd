class_name TrickReadout
extends CanvasLayer
## Standalone readout for mid-air tricks, combo multiplier and landing feedback.
## Kept separate from ui/ride_hud.gd so it can be attached independently.

const TOAST_SECONDS: float = 2.4

var _panel: PanelContainer
var _title: Label
var _phase_bar: ProgressBar
var _detail: Label
var _toast: Label
var _score: Label
var _toast_left: float = 0.0
var _last_outcome_ref: Dictionary = {}


func _ready() -> void:
	layer = 12
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	root.offset_top = 18.0
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.11, 0.78)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	_panel.add_child(col)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", Color(0.98, 0.90, 0.45))
	col.add_child(_title)

	_phase_bar = ProgressBar.new()
	_phase_bar.min_value = 0.0
	_phase_bar.max_value = 1.0
	_phase_bar.show_percentage = false
	_phase_bar.custom_minimum_size = Vector2(210.0, 10.0)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.16, 0.19, 0.24, 0.95)
	bar_bg.corner_radius_top_left = 4
	bar_bg.corner_radius_top_right = 4
	bar_bg.corner_radius_bottom_left = 4
	bar_bg.corner_radius_bottom_right = 4
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.98, 0.76, 0.24, 1.0)
	bar_fill.corner_radius_top_left = 4
	bar_fill.corner_radius_top_right = 4
	bar_fill.corner_radius_bottom_left = 4
	bar_fill.corner_radius_bottom_right = 4
	_phase_bar.add_theme_stylebox_override("background", bar_bg)
	_phase_bar.add_theme_stylebox_override("fill", bar_fill)
	col.add_child(_phase_bar)

	_detail = Label.new()
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.add_theme_font_size_override("font_size", 14)
	_detail.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98))
	col.add_child(_detail)

	_toast = Label.new()
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 16)
	_toast.visible = false
	root.add_child(_toast)

	_score = Label.new()
	_score.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_score.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_score.offset_left = -240.0
	_score.offset_right = -18.0
	_score.offset_top = 18.0
	_score.offset_bottom = 46.0
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score.add_theme_font_size_override("font_size", 16)
	_score.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99))
	_score.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.9))
	_score.add_theme_constant_override("outline_size", 4)
	_score.text = "TRICK SCORE: 0"
	add_child(_score)

	_panel.visible = false


func update_from(snap: Dictionary, dt: float = 0.0) -> void:
	if _panel == null:
		return
	var banked: int = int(snap.get(&"banked_score", 0))
	var pending: int = int(snap.get(&"pending_score", 0))
	_score.text = "TRICK SCORE: %d (+%d)" % [banked, pending] if pending > 0 else "TRICK SCORE: %d" % banked
	_score.visible = banked + pending > 0
	var active_name: String = String(snap.get(&"trick_name", ""))
	var live_pts: int = int(snap.get(&"live_points", 0))
	var combo_mult: float = float(snap.get(&"combo_multiplier", 1.0))
	var combo_count: int = int(snap.get(&"combo_count", 0))
	var warning_id: StringName = snap.get(&"warning", &"")

	if not active_name.is_empty() or live_pts > 0:
		_panel.visible = true
		var tier: String = String(snap.get(&"tier", "")).to_upper()
		_title.text = "%s (%s)" % [active_name.to_upper(), tier] if not active_name.is_empty() else "COMBO"
		_phase_bar.value = float(snap.get(&"progress", 0.0))
		_detail.text = "%s  |  %d pts  |  x%.2f (%d)" % [
			String(snap.get(&"phase_name", "IDLE")),
			live_pts,
			combo_mult,
			maxi(combo_count, 1),
		]
	elif warning_id == &"air_too_short":
		_panel.visible = true
		_title.text = "NOT ENOUGH AIR"
		_phase_bar.value = 0.0
		_detail.text = "JUMP HIGHER OR LONGER"
	else:
		_panel.visible = false

	var outcome: Dictionary = snap.get(&"last_outcome", {})
	if not outcome.is_empty() and outcome != _last_outcome_ref:
		_last_outcome_ref = outcome.duplicate()
		_toast_left = TOAST_SECONDS
		var grade: String = String(outcome.get(&"grade_name", ""))
		if bool(outcome.get(&"score_lost", false)):
			_toast.add_theme_color_override("font_color", Color(1.0, 0.38, 0.32))
			_toast.text = "%s (%s) - LOST %d" % [
				grade, String(outcome.get(&"reason", "")), int(outcome.get(&"lost_points", 0))
			]
		else:
			_toast.add_theme_color_override("font_color", Color(0.55, 0.96, 0.62))
			_toast.text = "%s +%d  (x%.2f)" % [
				grade, int(outcome.get(&"points", 0)), float(outcome.get(&"combo_multiplier", 1.0))
			]
		_toast.visible = true
	elif _toast_left > 0.0:
		_toast_left = maxf(_toast_left - maxf(dt, 0.0), 0.0)
		_toast.visible = _toast_left > 0.0
