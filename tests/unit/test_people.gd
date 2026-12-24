extends TestCase
## The figures of assets/people: complete, on the rider's bones, standing and sitting right.

const BONES: Array[String] = ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftUpperArm", "RightLowerArm", "LeftHand",
	"RightUpperLeg", "LeftLowerLeg", "RightFoot", "LeftToes", "RightIndexProximal"]


func test_everybody_is_complete() -> void:
	for called: String in Person.NAMES:
		var person := Person.new()
		tree.root.add_child(person)
		person.setup_as(called, true)
		var skeleton := person.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for bone: String in BONES:
			check(skeleton.find_bone(bone) >= 0, "%s has the bone %s" % [called, bone])
		var parts: Dictionary = {}
		for part: MeshInstance3D in person.find_children("*", "MeshInstance3D", true, false):
			parts[String(part.name)] = part
			var look: Material = part.material_override
			check((look.get_shader_parameter(&"cloth") if look is ShaderMaterial else (look as StandardMaterial3D).albedo_texture) != null, "%s: %s has its picture" % [called, part.name])
		for part: String in ["Skin", "Eyes", "Brows", "Lashes", "Teeth", "Clothes", "Shoes", "Jacket"]:
			if part == "Brows" and String(Person.WEARS[called.trim_suffix("_b")]["Skin"]).begins_with("designed_"):
				continue # painted on the skin
			check(parts.has(part), "%s has %s" % [called, part])
		check(parts.has("Hair") == (Person.WEARS[called.trim_suffix("_b")] as Dictionary).has("Hair"), "%s: hair as listed" % called)
		check_between(person.joint("Head").y, 1.35, 1.70, "%s: height of the head's joint" % called)
		check_between(person.ankle, 0.06, 0.16, "%s: ankle over the ground" % called)
		var lowest: float = INF
		for corner: Vector3 in (parts["Shoes"] as MeshInstance3D).mesh.get_faces():
			lowest = minf(lowest, corner.y)
		check_near(lowest, 0.0, 0.01, "%s: soles on the ground" % called)
		person.free()


func test_a_skirt_knows_where_the_thighs_are() -> void:
	for called: String in SkirtCloth.WORN:
		var one := Person.new()
		tree.root.add_child(one)
		one.setup_as(called)
		var cloth := one.find_child(SkirtCloth.WORN[called], true, false) as MeshInstance3D
		check(cloth.material_override is ShaderMaterial, "%s: the skirt stretches" % called)
		one.set_process(false)
		one.gait = 1.4
		var apart: float = 0.0
		for i: int in 50:
			one.pose(0.03)
			await tree.process_frame
			var left: Vector3 = cloth.get_instance_shader_parameter(&"knee_left")
			var right: Vector3 = cloth.get_instance_shader_parameter(&"knee_right")
			apart = maxf(apart, absf(left.z - right.z))
			if i > 0: # the bones are only settled once a frame has passed
				check_near(left.y, one.joint("LeftLowerLeg").y, 0.03, "%s: at the knee" % called)
		check(apart > 0.1, "%s: it follows the stride, %.2f m" % [called, apart])
		one.set_wet(1.0)
		check(cloth.get_instance_shader_parameter(&"wet") == 1.0, "%s: gets wet" % called)
		one.free()


func test_wet_clothes_are_ones_own() -> void:
	var swimmer := Person.new()
	var other := Person.new()
	tree.root.add_child(swimmer)
	tree.root.add_child(other)
	swimmer.setup_as("man")
	other.setup_as("man")
	swimmer.set_wet(1.0)
	var wet := swimmer.find_child("Clothes", true, false) as MeshInstance3D
	var dry := other.find_child("Clothes", true, false) as MeshInstance3D
	check((wet.material_override as StandardMaterial3D).albedo_color.v < 0.7, "wet cloth is dark")
	check((dry.material_override as StandardMaterial3D).albedo_color.v > 0.99, "the other stays dry")
	swimmer.free()
	other.free()
