extends SceneTree
## Bake with Godot --headless --script res://world/mai_mahiu/bake_clouds.gd

const WIDTH: int = 4096


func _initialize() -> void:
	var image := Image.create_empty(WIDTH, WIDTH / 2, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 417
	noise.frequency = 1.35
	noise.fractal_octaves = 7
	var light := Vector2(-0.88, 0.3)
	# Project rays onto a cloud deck so distant banks compress toward the skyline.
	for y: int in range(WIDTH / 4):
		var elevation: float = PI * (0.5 - (y + 0.5) * 2.0 / WIDTH)
		var radius: float = 1.0 / tan(elevation)
		var haze: float = smoothstep(0.035, 0.21, elevation)
		for x: int in range(WIDTH):
			var angle: float = TAU * (x + 0.5) / WIDTH
			var p := Vector2(cos(angle), sin(angle)) * radius
			var density: float = noise.get_noise_2dv(p)
			var opacity: float = smoothstep(0.08, 0.34, density) * haze
			if opacity <= 0.0:
				continue
			var shade: float = noise.get_noise_2dv(p + light * 0.09)
			var rim: float = smoothstep(-0.12, 0.31, density - shade)
			var color := Color(0.61, 0.68, 0.78).lerp(Color(1.0, 0.94, 0.82), rim)
			color.a = opacity * 0.87
			image.set_pixel(x, y, color)
	quit(image.save_png("res://world/mai_mahiu/clouds.png"))
