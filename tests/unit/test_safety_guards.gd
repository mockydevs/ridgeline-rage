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
	var authored_sky := ProceduralSkyMaterial.new()
	var day_top := Color(0.2, 0.45, 0.85)
	authored_sky.sky_top_color = day_top
	sky.sky_material = authored_sky
	env.sky = sky
	env.ambient_light_energy = 1.2
	sun.light_energy = 1.8
	TimeOfDay.apply(map, TimeOfDay.NIGHT)
	check(env.sky.sky_material is ShaderMaterial, "NIGHT applies night shader")
	TimeOfDay.apply(map, TimeOfDay.DUSK)
	check(env.sky.sky_material is ProceduralSkyMaterial, "NIGHT followed by DUSK restores procedural sky")
	TimeOfDay.apply(map, TimeOfDay.DAY)
	check_near(env.ambient_light_energy, 1.2, 0.001, "DAY restores ambient energy")
	check_near(sun.light_energy, 1.8, 0.001, "DAY restores sun energy")
	check((env.sky.sky_material as ProceduralSkyMaterial).sky_top_color.is_equal_approx(day_top),
			"DAY restores authored sky top color")
	check(authored_sky.sky_top_color.is_equal_approx(day_top),
			"authored sky resource is never mutated")

	TimeOfDay.current = TimeOfDay.DAY
	map.free()
