class_name BikeLook
extends Resource
## Shape and colour of a bike. Wheelbase and wheel radii come from BikeSpec. Metres and degrees.

@export_group("Shape")
@export_enum("single", "parallel_twin", "v_twin", "electric") var engine: String = "single"
## Which engine is drawn. "auto" picks one that suits the engine and exhaust, as does a form that does
## not fit the engine chosen (a garage swap from a single to a twin, say).
@export_enum("auto", "liquid_450", "small_air", "trail_air", "trials", "big_air", "two_stroke", "twin_retro", "twin_modern") var engine_form: String = "auto"
@export_enum("silver", "bronze") var engine_finish: String = "silver" ## finish of the 450's covers
@export_enum("perimeter", "cradle", "trellis", "backbone") var frame: String = "perimeter"
@export_enum("slim", "teardrop", "rally", "adventure", "none") var tank: String = "slim"
## The family of bodywork on a slim tank and high fender, so bikes that share those choices still
## have shapes of their own.
@export_enum("modern", "soft_trail", "small", "two_stroke", "sharp_mx", "electric") var body_line: String = "modern"
@export_enum("flat", "bench", "stepped", "trials") var seat: String = "flat"
@export_enum("high", "low", "beak", "minimal") var front_fender: String = "high"
@export_enum("plate", "mask", "round", "tower", "twin") var headlight: String = "mask"
@export_enum("high_single", "low_single", "high_twin", "expansion", "none") var exhaust: String = "high_single"
@export_enum("spoke", "cast") var wheels: String = "spoke"
@export_enum("none", "hand_guards", "rally_screen", "full_screen") var wind: String = "none"
@export_enum("none", "bash_plate", "crash_bars", "full") var protection: String = "none"
@export_enum("none", "tail_rack", "passenger_rack", "panniers") var luggage: String = "none"
@export_enum("standard", "knobby", "rally", "road", "trials") var tyre_tread: String = "knobby"
@export var seat_height: float = 0.94
@export var rake_deg: float = 27.0 ## steering head angle from vertical
@export var bar_width: float = 0.81
@export var bar_rise: float = 0.09
@export var front_tyre_width: float = 0.090
@export var rear_tyre_width: float = 0.140

@export_group("Colour")
@export var primary: Color = Color(0.85, 0.25, 0.1)
@export var secondary: Color = Color(0.95, 0.95, 0.93)
@export var frame_color: Color = Color(0.12, 0.12, 0.13)
@export var rim_color: Color = Color(0.1, 0.1, 0.1)
@export var seat_color: Color = Color(0.06, 0.06, 0.06)
@export_enum("plain", "stripe", "split", "fade", "chevron", "beadwork") var graphic: String = "plain"
@export_range(0, 999) var number: int = 0 ## 0 hides it
