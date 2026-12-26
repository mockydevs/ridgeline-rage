class_name MapText
extends RefCounted
## Plain English and Swahili ("sw") words for the map screen and driving guidance, kept in one
## table without changing UI code.

const KEPT: String = "user://map_language.txt"

static var language: String = "en"

const WORDS: Dictionary = {
	&"map_title": {"en": "Map", "sw": "Ramani"},
	&"route_title": {"en": "Route", "sw": "Njia"},
	&"drawing_map": {"en": "Drawing map...", "sw": "Inachora ramani..."},
	&"no_route_yet": {"en": "Click a road or press A to set a destination.", "sw": "Bofya barabara au bonyeza A kuweka unakoenda."},
	&"add_stop_hint": {"en": "Click another road or press A to add a stop on the way.", "sw": "Bofya barabara nyingine au bonyeza A kuongeza kituo njiani."},
	&"destination": {"en": "Destination", "sw": "Unakoenda"},
	&"stop_numbered": {"en": "Stop %d", "sw": "Kituo %d"},
	&"remove": {"en": "Remove", "sw": "Ondoa"},
	&"clear_all": {"en": "Clear all", "sw": "Futa zote"},
	&"other_language": {"en": "Kiswahili", "sw": "English"},
	&"close": {"en": "Close", "sw": "Funga"},
	&"mode_fastest": {"en": "Fastest", "sw": "Haraka zaidi"},
	&"mode_scenic": {"en": "Scenic", "sw": "Yenye mandhari"},
	&"mode_tarmac": {"en": "Tarmac only", "sw": "Lami pekee"},
	&"mode_off_road": {"en": "Off-road", "sw": "Njia za vumbi"},
	&"country_title": {"en": "Map of Kenya", "sw": "Ramani ya Kenya"},
	&"country_choose": {"en": "Where do you want to go?", "sw": "Unataka kwenda wapi?"},
	&"country_here": {"en": "You are here.", "sw": "Uko hapa."},
	&"country_here_short": {"en": "(here)", "sw": "(hapa)"},
	&"country_km": {"en": "%d km by road", "sw": "km %d kwa barabara"},
	&"country_via": {"en": "By way of %s", "sw": "Kupitia %s"},
	&"country_boat": {"en": "The last part is by boat, from the pier.", "sw": "Sehemu nyingine ni kwa mashua, kutoka gatini."},
	&"country_coming": {"en": "coming", "sw": "inakuja"},
	&"country_roads": {"en": "Roads to take", "sw": "Barabara za kupita"},
	&"country_off_road_hint": {"en": "Dirt roads wherever they lead there: slower, rougher and more to see.", "sw": "Njia za vumbi kila zinapofika huko: polepole, ngumu, na mengi ya kuona."},
	&"country_go": {"en": "Set destination", "sw": "Weka unakoenda"},
	&"country_clear": {"en": "Cancel journey", "sw": "Futa safari"},
	&"country_local": {"en": "Map of this place", "sw": "Ramani ya hapa"},
	&"country_controls": {"en": "Click a place or choose it in the list   Drag: move   Wheel: zoom   M: map of this place   Tab: close", "sw": "Bofya mahali au chagua kwenye orodha   Buruta: sogeza   Gurudumu: kuza   M: ramani ya hapa   Tab: funga"},
	&"country_set": {"en": "Destination: %s. Follow the line on the small map.", "sw": "Unakoenda: %s. Fuata mstari kwenye ramani ndogo."},
	&"country_take_boat": {"en": "For %s, take a boat from the pier.", "sw": "Kwenda %s, panda mashua gatini."},
	&"country_on_to": {"en": "On to %s", "sw": "Endelea hadi %s"},
	&"country_left": {"en": "%s: %d km", "sw": "%s: km %d"},
	&"country_arrived": {"en": "You have arrived: %s", "sw": "Umefika: %s"},
	&"distance_m": {"en": "%d m", "sw": "m %d"},
	&"distance_km": {"en": "%.1f km", "sw": "km %.1f"},
	&"time_under_min": {"en": "< 1 min", "sw": "< dak 1"},
	&"time_min": {"en": "%d min", "sw": "dak %d"},
	&"time_hr_min": {"en": "%d hr %d min", "sw": "saa %d dak %d"},
	&"eta_left": {"en": "%s  /  %s", "sw": "%s  /  %s"},
	&"status_off_road": {"en": "No road near that spot.", "sw": "Hakuna barabara karibu na hapo."},
	&"status_no_route": {"en": "No way found with these settings.", "sw": "Hakuna njia iliyopatikana kwa mipangilio hii."},
	&"status_no_tarmac": {"en": "No tarmac-only way found.", "sw": "Hakuna njia ya lami pekee iliyopatikana."},
	&"status_rerouting": {"en": "Finding a new way...", "sw": "Inatafuta njia mpya..."},
	&"status_arrived": {"en": "Arrived", "sw": "Umefika"},
	&"status_wrong_way": {"en": "Turn round", "sw": "Geuka nyuma"},
	&"map_controls_hint": {"en": "Click / A: set destination or stop   Drag / Arrows / Left stick: move   Wheel / Triggers: zoom   Tab: side list   M: close", "sw": "Bofya / A: weka unakoenda au kituo   Buruta / Mishale / Kijiti cha kushoto: sogeza   Gurudumu / Vifyatuzi: kuza   Tab: orodha   M: funga"},
	&"drive_map_hint": {"en": "M: map   Tab: Kenya", "sw": "M: ramani   Tab: Kenya"},
	&"compass_north": {"en": "N", "sw": "K"},
	&"turn_depart": {"en": "Head along the road", "sw": "Fuata barabara"},
	&"turn_straight": {"en": "Go straight", "sw": "Nenda moja kwa moja"},
	&"turn_slight_left": {"en": "Keep left", "sw": "Kaa kushoto"},
	&"turn_left": {"en": "Turn left", "sw": "Geuka kushoto"},
	&"turn_sharp_left": {"en": "Sharp left", "sw": "Geuka kushoto sana"},
	&"turn_slight_right": {"en": "Keep right", "sw": "Kaa kulia"},
	&"turn_right": {"en": "Turn right", "sw": "Geuka kulia"},
	&"turn_sharp_right": {"en": "Sharp right", "sw": "Geuka kulia sana"},
	&"turn_u_turn": {"en": "Turn round", "sw": "Geuka nyuma"},
	&"turn_arrive": {"en": "Destination ahead", "sw": "Unakoenda mbele"},
	&"turn_stop": {"en": "Stop ahead", "sw": "Kituo mbele"},
	&"legend_title": {"en": "Map key", "sw": "Alama za ramani"},
	&"legend_main": {"en": "Main road", "sw": "Barabara kuu"},
	&"legend_side": {"en": "Side street", "sw": "Barabara ya mtaa"},
	&"legend_dirt": {"en": "Dirt track", "sw": "Njia ya vumbi"},
	&"legend_route": {"en": "Your way", "sw": "Njia yako"},
}


static func set_language(lang: String) -> void:
	language = "sw" if lang == "sw" else "en"


## The language chosen last time.
static func recall(path: String = KEPT) -> void:
	if FileAccess.file_exists(path):
		set_language(FileAccess.get_file_as_string(path).left(8).strip_edges())


static func keep(path: String = KEPT) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(language)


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
		Route.Mode.OFF_ROAD:
			return t(&"mode_off_road")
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
