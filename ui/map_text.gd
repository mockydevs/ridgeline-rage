class_name MapText
extends RefCounted
## Plain English words for the map screen and driving guidance, kept in one table so that Swahili
## ("sw") can be added beside "en" later without changing UI code.

static var language: String = "en"

const WORDS: Dictionary = {
	&"map_title": {"en": "Map"},
	&"route_title": {"en": "Route"},
	&"drawing_map": {"en": "Drawing map..."},
	&"no_route_yet": {"en": "Click a road or press A to set a destination."},
	&"add_stop_hint": {"en": "Click another road or press A to add a stop on the way."},
	&"destination": {"en": "Destination"},
	&"stop_numbered": {"en": "Stop %d"},
	&"remove": {"en": "Remove"},
	&"clear_all": {"en": "Clear all"},
	&"close": {"en": "Close"},
	&"mode_fastest": {"en": "Fastest"},
	&"mode_scenic": {"en": "Scenic"},
	&"mode_tarmac": {"en": "Tarmac only"},
	&"distance_m": {"en": "%d m"},
	&"distance_km": {"en": "%.1f km"},
	&"time_under_min": {"en": "< 1 min"},
	&"time_min": {"en": "%d min"},
	&"time_hr_min": {"en": "%d hr %d min"},
	&"eta_left": {"en": "%s  /  %s"},
	&"status_off_road": {"en": "No road near that spot."},
	&"status_no_route": {"en": "No way found with these settings."},
	&"status_no_tarmac": {"en": "No tarmac-only way found."},
	&"status_rerouting": {"en": "Finding a new way..."},
	&"status_arrived": {"en": "Arrived"},
	&"status_wrong_way": {"en": "Turn round"},
	&"map_controls_hint": {"en": "Click / A: set destination or stop   Drag / Arrows / Left stick: move   Wheel / Triggers: zoom   Tab: side list   M / LB: close"},
	&"drive_map_hint": {"en": "M / LB: map"},
	&"compass_north": {"en": "N"},
	&"turn_depart": {"en": "Head along the road"},
	&"turn_straight": {"en": "Go straight"},
	&"turn_slight_left": {"en": "Keep left"},
	&"turn_left": {"en": "Turn left"},
	&"turn_sharp_left": {"en": "Sharp left"},
	&"turn_slight_right": {"en": "Keep right"},
	&"turn_right": {"en": "Turn right"},
	&"turn_sharp_right": {"en": "Sharp right"},
	&"turn_u_turn": {"en": "Turn round"},
	&"turn_arrive": {"en": "Destination ahead"},
	&"turn_stop": {"en": "Stop ahead"},
	&"legend_title": {"en": "Map key"},
	&"legend_main": {"en": "Main road"},
	&"legend_side": {"en": "Side street"},
	&"legend_dirt": {"en": "Dirt track"},
	&"legend_route": {"en": "Your way"},
}


static func t(key: StringName) -> String:
	var entry: Variant = WORDS.get(key, null)
	if entry is Dictionary:
		var dict: Dictionary = entry
		if dict.has(language):
			return String(dict[language])
		if dict.has("en"):
			return String(dict["en"])
	return String(key)


static func fmt(key: StringName, args: Array) -> String:
	return t(key) % args


static func distance(metres: float) -> String:
	var clamped: float = maxf(metres, 0.0)
	if clamped < 950.0:
		var rounded: int = roundi(clamped / 10.0) * 10 if clamped >= 100.0 else roundi(clamped)
		return fmt(&"distance_m", [rounded])
	return fmt(&"distance_km", [clamped / 1000.0])


static func duration(seconds: float) -> String:
	var s: float = maxf(seconds, 0.0)
	if s < 45.0:
		return t(&"time_under_min")
	var total_min: int = maxi(1, roundi(s / 60.0))
	if total_min < 60:
		return fmt(&"time_min", [total_min])
	@warning_ignore("integer_division")
	return fmt(&"time_hr_min", [total_min / 60, total_min % 60])


static func mode_label(mode: Route.Mode) -> String:
	match mode:
		Route.Mode.SCENIC:
			return t(&"mode_scenic")
		Route.Mode.TARMAC_ONLY:
			return t(&"mode_tarmac")
		_:
			return t(&"mode_fastest")


static func turn_label(turn: Route.Turn) -> String:
	if turn == null:
		return ""
	if turn.stop_index >= 0:
		return t(&"turn_stop")
	match turn.kind:
		Route.TurnKind.DEPART:
			return t(&"turn_depart")
		Route.TurnKind.STRAIGHT:
			return t(&"turn_straight")
		Route.TurnKind.SLIGHT_LEFT:
			return t(&"turn_slight_left")
		Route.TurnKind.LEFT:
			return t(&"turn_left")
		Route.TurnKind.SHARP_LEFT:
			return t(&"turn_sharp_left")
		Route.TurnKind.SLIGHT_RIGHT:
			return t(&"turn_slight_right")
		Route.TurnKind.RIGHT:
			return t(&"turn_right")
		Route.TurnKind.SHARP_RIGHT:
			return t(&"turn_sharp_right")
		Route.TurnKind.U_TURN:
			return t(&"turn_u_turn")
		Route.TurnKind.ARRIVE:
			return t(&"turn_arrive")
		_:
			return t(&"turn_straight")
