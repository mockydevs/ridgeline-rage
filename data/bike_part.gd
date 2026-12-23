class_name BikePart
extends Resource
## One part a player can fit. A build holds at most one part per slot; an empty slot is stock.

const SLOTS: Array[StringName] = [&"tyres", &"wheels", &"suspension", &"brakes", &"engine", &"exhaust",
	&"gearing", &"handlebar", &"protection", &"luggage", &"seat", &"front_fender", &"headlight", &"wind"]

@export var id: StringName
@export var slot: StringName
@export var display_name: String
@export_multiline var description: String
@export var price: int = 0
@export_range(1, 5) var tier: int = 1
@export var categories: Array[StringName] = [] ## bike categories it fits; empty fits all
## BikeSpec number -> factor. Also "torque" (scales the curve) and "gearing" (scales all ratios).
@export var multiply: Dictionary[StringName, float] = {}
@export var add: Dictionary[StringName, float] = {} ## BikeSpec number -> amount, applied after multiply
@export var surface_grip: Dictionary[StringName, float] = {} ## surface id -> factor
@export var look: Dictionary[StringName, Variant] = {} ## BikeLook property -> new value
