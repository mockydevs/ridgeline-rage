extends TestCase


func test_club_wear_guards_missing_skeleton_and_bones() -> void:
	ClubWear.hat(null, ClubWear.Hat.BUCKET, Color.WHITE)
	ClubWear.phone(null, 0)

	var blank := Person.new()
	ClubWear.hat(blank, ClubWear.Hat.CAP, Color.BLACK)
	ClubWear.phone(blank, 1)
	check(blank.get_child_count() == 0, "no attachments added without skeleton")

	var skel := Skeleton3D.new()
	skel.add_bone("Root")
	blank.add_child(skel)
	ClubWear.hat(blank, ClubWear.Hat.BUCKET, Color.RED)
	ClubWear.phone(blank, 0)
	ClubWear.phone(blank, 99)
	check(skel.get_child_count() == 0, "no attachments added when required bones are missing")
	blank.free()


func test_time_of_day_guards_missing_sky_and_night_to_dusk() -> void:
	var map := Node3D.new()
	var world := WorldEnvironment.new()
	world.name = "Sky"
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	map.add_child(world)
	map.add_child(sun)

	TimeOfDay.apply(map, TimeOfDay.DUSK)
	TimeOfDay.apply(map, TimeOfDay.NIGHT)

	var env := Environment.new()
	world.environment = env
	TimeOfDay.apply(map, TimeOfDay.DUSK)
	TimeOfDay.apply(map, TimeOfDay.NIGHT)

	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	TimeOfDay.apply(map, TimeOfDay.NIGHT)
	TimeOfDay.apply(map, TimeOfDay.DUSK)
	check(env.sky.sky_material is ShaderMaterial, "NIGHT followed by DUSK does not crash")

	TimeOfDay.current = TimeOfDay.DAY
	map.free()
