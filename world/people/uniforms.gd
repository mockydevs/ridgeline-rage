class_name Uniforms
extends RefCounted
## Working clothes painted on the bodies of the town: see assets/people/source/uniform.gd. They are of no
## real force or company, and carry no emblem.

static var _looks: Dictionary = {}


## service: "police", "medic" or "fire".
static func put_on(person: Person, who: String, service: String) -> void:
	person.take_off_shirt()
	var clothes := person.find_child("Clothes", true, false) as MeshInstance3D
	if clothes == null or not clothes.material_override is StandardMaterial3D:
		return
	var key: String = "%s %s" % [service, who]
	if not _looks.has(key):
		var look: StandardMaterial3D = clothes.material_override.duplicate()
		var picture: String = Person.DIR + service + ("_woman" if who.begins_with("woman") else "_man")
		look.albedo_texture = load(picture + ".jpg")
		if ResourceLoader.exists(picture + "_normal.jpg"):
			look.normal_enabled = true
			look.normal_texture = load(picture + "_normal.jpg")
			look.normal_scale = 1.0
			look.roughness = 0.82
		_looks[key] = look
	clothes.material_override = _looks[key]
	if service == "medic":
		MedicKit.dress(person, who)
