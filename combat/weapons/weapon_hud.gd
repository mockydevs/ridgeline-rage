class_name WeaponHud
extends Control
## Compact, dark-glass weapon readout (bottom-right) and spread-reactive reticle (center).
## Anchored strictly via offsets (resize-safe); updates labels only when values change.

const ACCENT_OK := Color(0.95, 0.94, 0.90)
const ACCENT_MUTED := Color(0.68, 0.70, 0.72)
const ACCENT_WARN := Color(0.95, 0.62, 0.24)
const ACCENT_EMPTY := Color(0.92, 0.30, 0.26)
const ACCENT_QUIET := Color(0.45, 0.85, 0.70)

@export var show_reticle: bool = true

var _panel: PanelContainer
var _name_label: Label
var _badge_label: Label
var _mode_label: Label
var _ammo_label: Label
var _reload_bar: ProgressBar
var _slot_labels: Array[Label] = []
var _reticle: ReticleView
var _last_sig: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	if _panel != null:
		return
	_reticle = ReticleView.new()
	_reticle.name = "Reticle"
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.visible = show_reticle
	add_child(_reticle)

	_panel = PanelContainer.new()
	_panel.name = "WeaponCard"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -252.0
	_panel.offset_right = -22.0
	_panel.offset_top = -108.0
	_panel.offset_bottom = -20.0
	_panel.pivot_offset = Vector2(230.0, 88.0)
	_panel.scale = Vector2.ONE * 1.45
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.08, 0.72)
	style.border_color = Color(1.0, 1.0, 1.0, 0.14)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	_panel.add_child(vbox)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	vbox.add_child(top)
	_name_label = Label.new()
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.add_theme_font_size_override("font_size", 14)
	_name_label.add_theme_color_override("font_color", ACCENT_OK)
	top.add_child(_name_label)
	_badge_label = Label.new()
	_badge_label.add_theme_font_size_override("font_size", 11)
	_badge_label.add_theme_color_override("font_color", ACCENT_QUIET)
	top.add_child(_badge_label)

	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 8)
	vbox.add_child(mid)
	_ammo_label = Label.new()
	_ammo_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ammo_label.add_theme_font_size_override("font_size", 22)
	_ammo_label.add_theme_color_override("font_color", ACCENT_OK)
	mid.add_child(_ammo_label)
	_mode_label = Label.new()
	_mode_label.add_theme_font_size_override("font_size", 11)
	_mode_label.add_theme_color_override("font_color", ACCENT_MUTED)
	_mode_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mid.add_child(_mode_label)

	_reload_bar = ProgressBar.new()
	_reload_bar.show_percentage = false
	_reload_bar.min_value = 0.0
	_reload_bar.max_value = 1.0
	_reload_bar.custom_minimum_size.y = 4.0
	_reload_bar.visible = false
	vbox.add_child(_reload_bar)

	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 10)
	vbox.add_child(slots)
	_slot_labels.clear()
	for s: int in range(1, 5):
		var lbl := Label.new()
		lbl.text = str(s)
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", ACCENT_MUTED)
		slots.add_child(lbl)
		_slot_labels.append(lbl)


static func mode_label(mode: int) -> String:
	match mode:
		WeaponDef.Mode.SEMI:
			return "SEMI"
		WeaponDef.Mode.BURST:
			return "BURST"
		WeaponDef.Mode.AUTO:
			return "AUTO"
		WeaponDef.Mode.PUMP:
			return "PUMP"
		WeaponDef.Mode.BOLT:
			return "BOLT"
		WeaponDef.Mode.BREAK:
			return "BREAK"
		_:
			return "MELEE"


static func ammo_text(snapshot: Dictionary) -> String:
	var cap: int = int(snapshot.get("mag_capacity", 0))
	if cap <= 0:
		return "∞"
	var loaded: int = int(snapshot.get("loaded", 0))
	var reserve: int = int(snapshot.get("reserve", 0))
	if bool(snapshot.get("chambered", false)) and loaded > cap:
		return "%d+1 / %d" % [cap, reserve]
	return "%d / %d" % [loaded, reserve]


## Moves the readout up by so much.
func raise_card(by: float) -> void:
	_panel.offset_top -= by
	_panel.offset_bottom -= by


func update_from(snapshot: Dictionary) -> void:
	if _panel == null:
		_build_ui()
	if snapshot.is_empty():
		return
	var sig: String = "%s|%d|%d|%d|%s|%.2f|%.2f" % [
		snapshot.get("id", ""),
		int(snapshot.get("loaded", 0)),
		int(snapshot.get("reserve", 0)),
		int(snapshot.get("mode", 0)),
		str(snapshot.get("reloading", false)),
		float(snapshot.get("reload_share", 0.0)),
		float(snapshot.get("spread_deg", 0.0)),
	]
	if sig == _last_sig:
		return
	_last_sig = sig

	_name_label.text = str(snapshot.get("name", ""))
	if bool(snapshot.get("is_suppressed", false)):
		_badge_label.text = "QUIET"
		_badge_label.add_theme_color_override("font_color", ACCENT_QUIET)
	elif not bool(snapshot.get("is_lethal", true)):
		_badge_label.text = "NL"
		_badge_label.add_theme_color_override("font_color", ACCENT_WARN)
	else:
		_badge_label.text = ""

	var mode: int = int(snapshot.get("mode", WeaponDef.Mode.MELEE))
	_mode_label.text = mode_label(mode)
	_ammo_label.text = ammo_text(snapshot)
	var cap: int = int(snapshot.get("mag_capacity", 0))
	var loaded: int = int(snapshot.get("loaded", 0))
	var ammo_color: Color = ACCENT_OK
	if cap > 0 and loaded <= 0:
		ammo_color = ACCENT_EMPTY
	elif cap > 0 and loaded <= maxi(1, int(cap * 0.25)):
		ammo_color = ACCENT_WARN
	_ammo_label.add_theme_color_override("font_color", ammo_color)

	var reloading: bool = bool(snapshot.get("reloading", false))
	_reload_bar.visible = reloading
	if reloading:
		_reload_bar.value = float(snapshot.get("reload_share", 0.0))

	var active_slot: int = int(snapshot.get("slot", 1))
	var owned: PackedInt32Array = snapshot.get("owned_slots", PackedInt32Array([1])) as PackedInt32Array
	for i: int in _slot_labels.size():
		var slot_num: int = i + 1
		var lbl: Label = _slot_labels[i]
		if slot_num == active_slot:
			lbl.add_theme_color_override("font_color", ACCENT_OK)
		elif owned.has(slot_num):
			lbl.add_theme_color_override("font_color", ACCENT_MUTED)
		else:
			lbl.add_theme_color_override("font_color", Color(0.45, 0.45, 0.45, 0.45))

	_reticle.visible = show_reticle and mode != WeaponDef.Mode.MELEE
	_reticle.set_spread(float(snapshot.get("spread_deg", 0.0)))


class ReticleView extends Control:
	var _spread_deg: float = 0.0

	func set_spread(deg: float) -> void:
		var clamped: float = clampf(deg if is_finite(deg) else 0.0, 0.0, 14.0)
		if absf(clamped - _spread_deg) > 0.02:
			_spread_deg = clamped
			queue_redraw()

	func _ready() -> void:
		resized.connect(queue_redraw)

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var gap: float = 5.0 + _spread_deg * 4.2
		var len_: float = 12.0
		var col := Color(0.95, 0.95, 0.92, 0.85)
		for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + way * (gap - 1.0), c + way * (gap + len_ + 1.0), Color(0.0, 0.0, 0.0, 0.55), 5.0)
			draw_line(c + way * gap, c + way * (gap + len_), col, 2.5)
		draw_circle(c, 3.0, Color(0.0, 0.0, 0.0, 0.5))
		draw_circle(c, 2.0, col)
