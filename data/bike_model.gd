class_name BikeModel
extends Resource
## One bike a player can own, before customization.

@export var id: StringName
@export var display_name: String ## original name; never a real manufacturer or model
@export_enum("utility", "trail", "enduro", "motocross", "trials", "rally", "dual_sport", "scrambler", "adventure", "electric") var category: String = "enduro"
@export_multiline var description: String
@export_range(1, 5) var tier: int = 1
@export var price: int = 0 ## in-game money
@export var spec: BikeSpec
@export var look: BikeLook
@export var blocked_slots: Array[StringName] = [] ## part slots this bike cannot use
