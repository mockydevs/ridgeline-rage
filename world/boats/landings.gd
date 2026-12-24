class_name Landings
extends RefCounted
## Where boats leave from and arrive: for each place its pier, two berths and the way out to the
## open lake. Metres in the place's own map; y is up, bows point along `way`.

const ALL: Dictionary = {
	&"kisumu": {"title": "Kisumu", "at": Vector2(0.0, 0.0),
		"stand": Vector3(-828.0, 1.1, 460.5), "way": Vector3(-0.949, 0.0, -0.316),
		"hire": Vector3(-840.4, 0.0, 468.4), "taxi": Vector3(-862.4, 0.0, 461.1),
		"route": [Vector3(-896, 0, 449), Vector3(-935, 0, 420), Vector3(-950, 0, 320)],
		"waiting": Vector3(-846.0, 1.1, 456.0),
		"fishers": [Vector3(-900, 0, -260), Vector3(-880, 0, 760), Vector3(-760, 0, -600)]},
	&"homa_bay": {"title": "Homa Bay", "at": Vector2(-31.8, 47.0),
		"stand": Vector3(9.5, 1.1, -283.0), "way": Vector3(-0.419, 0.0, -0.908),
		"hire": Vector3(-0.64, 0.0, -313.9), "taxi": Vector3(-7.6, 0.0, -329.0),
		"route": [Vector3(-22, 0, -365), Vector3(-60, 0, -470), Vector3(-100, 0, -640), Vector3(-120, 0, -800)],
		"waiting": Vector3(1.0, 1.1, -302.0),
		"fishers": [Vector3(-320, 0, -420), Vector3(260, 0, -620), Vector3(-560, 0, -760)]},
	&"mbita": {"title": "Mbita, for Rusinga Island", "at": Vector2(-59.8, 35.4),
		"stand": Vector3(133.5, 1.1, -265.8), "way": Vector3(-0.643, 0.0, -0.766),
		"hire": Vector3(156.3, 0.0, -279.6), "taxi": Vector3(150.4, 0.0, -286.6),
		"route": [Vector3(150, 0, -310), Vector3(185, 0, -350), Vector3(330, 0, -440), Vector3(560, 0, -560)],
		"waiting": Vector3(147.0, 1.1, -278.5),
		"fishers": [Vector3(520, 0, -240), Vector3(-560, 0, -60), Vector3(420, 0, -760)]},
}
const FARE_KM: float = 7.0 ## shillings a kilometre


static func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(ALL.keys())
	return result


static func title(id: StringName) -> String:
	return ALL[id]["title"]


## Kilometres over the lake.
static func distance(from: StringName, to: StringName) -> float:
	return (ALL[from]["at"] as Vector2).distance_to(ALL[to]["at"])


static func fare(from: StringName, to: StringName) -> int:
	return roundi(distance(from, to) * FARE_KM / 50.0) * 50


static func berth(id: StringName, which: String) -> Transform3D:
	return Transform3D(Basis.looking_at(ALL[id]["way"]), ALL[id][which])


static func route(id: StringName) -> PackedVector3Array:
	return PackedVector3Array(ALL[id]["route"])


## Where a boat from another place comes into sight, bow to the pier.
static func arrival(id: StringName) -> Transform3D:
	var way: PackedVector3Array = route(id)
	return Transform3D(Basis.looking_at((way[-2] - way[-1]).normalized()), way[-1])
