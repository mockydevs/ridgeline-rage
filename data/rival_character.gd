class_name RivalCharacter
extends Resource
## One computer rider as data: who they are, what they ride and how they ride it. Add a .tres in
## data/rivals to add a rider; the race takes them in the order of `order`.

enum Weight { LIGHT, MIDDLE, BIG } ## of the player's bike, to choose a rival's that can stay with it

const DIR: String = "res://data/rivals"

@export var id: StringName
@export var order: int = 0
@export var shown_name: String
@export_enum("man", "woman") var body: String = "man"
@export var number: int = 1
@export var paint: Color = Color.RED
@export var other_paint: Color = Color.BLUE ## worn instead when the player's bike is near the first
@export var jersey: Color = Color.RED
@export var pants: Color = Color.BLACK
@export var helmet: Color = Color.WHITE
## One bike for each Weight of the player's.
@export var bikes: Array[StringName] = []

@export_group("Personality")
@export_range(-0.3, 0.3) var skill: float = 0.0 ## added to the difficulty's
@export_range(0.0, 1.0) var risk: float = 0.5 ## brakes later, errs more, takes shortcuts
@export_range(0.0, 1.0) var aggression: float = 0.5 ## how soon they start a fight; 0 never does
## How they fight: "guard" covers up and drops back, "raid" strikes going by and rides on,
## "hold" keeps the middle and shoves whoever comes alongside.
@export_enum("guard", "raid", "hold") var style: String = "guard"
@export_range(0.0, 1.0) var loyalty: float = 0.5 ## how long a wrong done to them is remembered
@export var margin: float = 0.7 ## m of air wanted beside another rider when passing
@export_range(0.0, 1.0) var yields: float = 0.5 ## how readily they move over for a faster rider


func bike_for(player_model: StringName) -> StringName:
	return bikes[weight_of(player_model)]


static func weight_of(model_id: StringName) -> Weight:
	var spec: BikeSpec = BikeCatalog.bike(model_id).spec
	var torque: float = 0.0
	var power: float = 0.0
	for point: Vector2 in spec.torque_curve:
		power = maxf(power, point.y * point.x * TAU / 60.0)
		torque = maxf(torque, point.y)
	if power < 20000.0:
		return Weight.LIGHT
	return Weight.BIG if torque >= 50.0 and spec.total_mass() > 230.0 else Weight.MIDDLE


static func roster() -> Array[RivalCharacter]:
	var found: Array[RivalCharacter] = []
	# list_directory also works in exported games, where files are renamed.
	for file: String in ResourceLoader.list_directory(DIR):
		var character: RivalCharacter = load(DIR.path_join(file)) as RivalCharacter if file.ends_with(".tres") else null
		if character != null:
			found.append(character)
	found.sort_custom(func(a: RivalCharacter, b: RivalCharacter) -> bool: return a.order < b.order)
	return found
