extends TestCase
## Hair and shoes that take the place of what a figure has (make_hair.gd).


func test_they_sit_on_the_head_and_the_feet() -> void:
	var seen: Dictionary = {}
	for called: String in Person.OUT:
		var wears: Dictionary = Person.worn(called)
		var hairdo: String = wears.get("Hair", "")
		if not Person.HAIRDOS.has(hairdo) and not wears.has("ShoesOf"):
			continue
		var person := Person.new()
		tree.root.add_child(person)
		person.setup_as(called)
		var skeleton: Skeleton3D = person._skeleton
		if Person.HAIRDOS.has(hairdo):
			seen[hairdo] = true
			var hair: MeshInstance3D = skeleton.get_node(^"Hair")
			var arrays: Array = hair.mesh.surface_get_arrays(0)
			check(hair.skin != null and hair.skin.get_bind_name(arrays[Mesh.ARRAY_BONES][0]) == &"Head", "the %s of %s does not go with the head: run make_hair.gd" % [hairdo, called])
			var head: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin
			var box: AABB = hair.mesh.get_aabb()
			check(box.end.y > head.y + 0.1 and box.end.y < head.y + 0.32, "the %s of %s ends %.2f m over the neck" % [hairdo, called, box.end.y - head.y])
			check(box.size.x < 0.42 and box.size.z < 0.5 and box.position.y > head.y - 0.6, "the %s of %s is %s m big" % [hairdo, called, box.size])
			check(absf(box.get_center().x) < 0.03, "the %s of %s hangs to one side" % [hairdo, called])
			# In front of the face there is none.
			var before: int = 0
			for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				before += int(point.z < head.z - 0.08 and point.y < head.y + 0.06)
			check(before == 0, "%d points of the %s of %s are before the face" % [before, hairdo, called])
		if wears.has("ShoesOf"):
			var shoes: AABB = (skeleton.get_node(^"Shoes") as MeshInstance3D).mesh.get_aabb()
			var foot: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone("LeftFoot")).origin
			check(absf(shoes.position.y) < 0.012, "%s stands %.3f m off the ground" % [called, shoes.position.y])
			check(shoes.position.z < foot.z and shoes.end.z > foot.z, "%s has their shoes beside the feet" % called)
		person.free()
	check(seen.size() == Person.HAIRDOS.size(), "nobody wears some of %s" % [Person.HAIRDOS.keys()])
