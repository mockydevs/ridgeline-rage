extends TestCase


func test_clouds_leave_the_skyline_clear() -> void:
	var map := MaiMahiu.new()
	share(map)
	map._build_sky()
	var world := map.get_node("Sky") as WorldEnvironment
	var material := world.environment.sky.sky_material as ProceduralSkyMaterial
	check(material.sky_cover != null, "The map uses a cloud layer")
	var image := Image.new()
	image.load_png_from_buffer(FileAccess.get_file_as_bytes("res://world/mai_mahiu/clouds.png"))
	var clouds: int = 0
	var samples: int = 0
	var horizon: float = 0.0
	for x: int in range(0, image.get_width(), 16):
		horizon = maxf(horizon, image.get_pixel(x, image.get_height() / 2 - 1).a)
		for y: int in range(image.get_height() / 4, image.get_height() / 2, 16):
			samples += 1
			if image.get_pixel(x, y).a > 0.2:
				clouds += 1
	check_near(horizon, 0.0, 0.01, "Clouds fade before the terrain meets the haze")
	check_between(float(clouds) / samples, 0.05, 0.65, "Broken clouds with visible blue sky")
