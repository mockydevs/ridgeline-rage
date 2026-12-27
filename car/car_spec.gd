class_name CarSpec
extends Resource
## Everything that makes one car drive differently from another. SI units. Data only.

const DIR: String = "res://data/cars"
const RIGIDS: Array[StringName] = [&"city_180", &"beba_240", &"rift_320"]
const HAULERS: Array[StringName] = [&"nyati_460", &"kifaru_540", &"simba_660"]
const TRUCKS := RIGIDS + HAULERS
const TRAILERS := {&"simba_660": &"trailer_curtain", &"nyati_460": &"trailer_curtain", &"kifaru_540": &"trailer_cold"}
# Fictional showroom prices in Kenyan shillings. Each trim uses the same cab mounts.
const PRICES := {&"simba_660": 7480000, &"city_180": 2400000, &"beba_240": 3850000, &"rift_320": 5900000, &"nyati_460": 6450000, &"kifaru_540": 7250000}
const TRIMS := {&"simba_660": "Simba • High roof / 12.4 m curtain-side", &"nyati_460": "Nyati • Regional / 12.4 m curtain-side", &"kifaru_540": "Kifaru • Long haul / 12.4 m refrigerated", &"city_180": "Work • woven cloth", &"beba_240": "Touring • graphite leather",
	&"rift_320": "Executive • perforated saddle leather"}
const FINISHES := ["Factory", "Ocean", "Merlot"]
const IDS: Array[StringName] = [&"saloon", &"pickup"]

const PAINTS := [Color.WHITE, Color("#146477"), Color("#a52a22"), Color("#252f40"), Color("#e8aa2c"), Color("#e4e6dd"), Color("#304d37"), Color("#354978")]
const PARTS := [
	["Stock bumper", "Chrome bar", "Ranch guard"],
	["Stock lamps", "Round spots", "LED roof bar"],
	["Stock horn", "Air trumpet", "Twin trumpets"],
	["Stock trim", "Side rails", "Sun visor", "Rails + visor"],
	["Factory", "Lagoon", "Oxide", "Midnight", "Acacia", "Pearl", "Forest", "Indigo"],
]
const SLEEPER_PARTS := [
	["12 t freight", "Empty", "6 t parcels", "18 t dense"],
	["Standard", "Amber", "Ice blue"],
]
const PAYLOAD := [12000, 0, 6000, 18000]


static func trailer_mass(truck: StringName, parts: Array) -> float:
	# Existing traffic weights represent the default 12 t freight configuration.
	var tare := 8500.0 if truck == &"kifaru_540" else 7000.0
	return tare + PAYLOAD[parts[5] if parts.size() > 5 else 0]


var cab_finish: int = 0
var equipment: Array = [0, 0, 0, 0, 0]

@export var id: StringName = &"saloon"
@export var display_name: String = "Saloon"
@export var model: StringName = &"saloon_new" ## file name in assets/vehicles, and row in vehicles.json
@export var paint: Color = Color(0.55, 0.07, 0.06)

@export_group("Size and mass")
@export var mass: float = 1500.0
@export var length: float = 4.75
@export var width: float = 1.84
@export var height: float = 1.45
@export var wheelbase: float = 2.82
@export var track: float = 1.6
@export var wheel_radius: float = 0.34
@export var front_weight: float = 0.6 ## share of the weight on the front axle
@export var com_height: float = 0.53
@export var clearance: float = 0.2 ## underside above the ground at rest
@export var drag_area: float = 0.65 ## Cd times frontal area, m^2

@export_group("Suspension")
@export var front_spring: float = 33000.0 ## N/m at each wheel
@export var rear_spring: float = 29000.0
@export var bump_damping: float = 2400.0 ## Ns/m
@export var rebound_damping: float = 4200.0
@export var front_anti_roll: float = 9000.0 ## N per metre of difference between the two sides
@export var rear_anti_roll: float = 4000.0
@export var travel: float = 0.22 ## m from full droop to the bump stop
@export var bump_stop_rate: float = 160000.0

@export_group("Tyres")
@export var tyre_grip_front: float = 0.96 ## times the surface's grip
@export var tyre_grip_rear: float = 1.0 ## a little more, so that the car runs wide rather than spins
@export var load_sensitivity: float = 0.08 ## grip lost per static load added
@export var peak_slip_ratio: float = 0.1
@export var peak_slip_angle_deg: float = 7.0
@export var surface_grip: Dictionary = {} ## surface id -> factor, for tyres made for some ground
@export var wheel_inertia: float = 1.0 ## kg m^2

@export_group("Engine and gearbox")
@export var torque_curve: PackedVector2Array = [Vector2(800, 110), Vector2(4000, 145), Vector2(6000, 120)]
@export var idle_rpm: float = 800.0
@export var stall_rpm: float = 2600.0 ## the clutch lets the engine run up to this when pulling away
@export var redline_rpm: float = 6400.0
@export var gears: PackedFloat32Array = [3.6, 2.05, 1.38, 1.03, 0.82]
@export var reverse_gear: float = 3.4
@export var final_drive: float = 4.1
@export var efficiency: float = 0.9
@export var engine_inertia: float = 0.12 ## kg m^2 at the crank
@export var engine_brake_torque: float = 35.0 ## Nm at the redline
@export var shift_time: float = 0.3
@export var reverse_top_speed: float = 9.0 ## m/s

@export_group("Drive")
@export var drive_front: float = 1.0 ## share of the torque to the front axle: 1 front, 0 rear, between four
@export var low_speed_lock: bool = false ## differentials held together when slow

@export_group("Brakes and steering")
@export var brake_torque: float = 6200.0 ## Nm, all four wheels, pedal fully down
@export var brake_bias: float = 0.66 ## share at the front
@export var handbrake_torque: float = 2600.0 ## Nm, both rear wheels
@export var abs_slip: float = 1.3 ## brake released past this many peak slips
@export var steer_lock_deg: float = 34.0

@export_group("Class figures")
@export var top_speed_kmh: float = 170.0 ## what a car of this class reaches, for the tests


static func of(car_id: StringName) -> CarSpec:
	return load(DIR.path_join("%s.tres" % car_id)) as CarSpec


static func trim_colour(truck: StringName, finish: int) -> Color:
	if finish == 1:
		return Color("176574")
	if finish == 2:
		return Color("872f40")
	if truck == &"simba_660":
		return Color("365257")
	if truck == &"city_180":
		return Color("556575")
	return Color("414953") if truck in [&"beba_240", &"nyati_460"] else Color("bc6337")


static func enamel(source: StandardMaterial3D, colour: Color) -> StandardMaterial3D:
	# Keep the atlas, including the baked occlusion and small recesses.
	var paint := source.duplicate() as StandardMaterial3D
	paint.albedo_color = colour
	paint.metallic = .24
	paint.roughness = .44
	paint.clearcoat_enabled = true
	paint.clearcoat = .76
	paint.clearcoat_roughness = .17
	return paint
