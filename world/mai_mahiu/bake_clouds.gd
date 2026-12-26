extends SceneTree
## Bake with Godot --path . --script res://world/mai_mahiu/bake_clouds.gd (needs a graphics card, about a minute)
## Fair-weather clouds of the savanna as they look from the ground: flat below, heaped above, lit by the sun of
## the lake towns, with thin ice clouds far above. Worked out once by following every line of sight through a
## block of air; the game only shows the picture.

const WIDTH: int = 4096
const TILE: int = 256
const OUT: String = "res://world/mai_mahiu/clouds.png"
const CODE: String = """
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform vec2 tile; // pixels
uniform vec2 whole; // pixels
uniform vec3 sun = vec3(-0.551, 0.721, -0.421);
uniform vec3 top_colour : source_color = vec3(0.20, 0.40, 0.72); // of the sky behind
uniform vec3 horizon_colour : source_color = vec3(0.74, 0.79, 0.83);

const float BASE = 1450.0; // m, the height at which the air grows damp enough: all clouds are flat there
const float DEEP = 900.0; // m, the highest heap
const float THICK = 0.034; // of the light lost in a metre
const int STEPS = 190;

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float value2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x), mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm2(vec2 p) {
	float s = 0.0;
	float w = 0.5;
	for (int i = 0; i < 4; i++) {
		s += value2(p) * w;
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 17.3;
		w *= 0.5;
	}
	return s / 0.9375;
}

// 1 in the middle of round cells, 0 between them: heads of a cauliflower.
float heads(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	float near = 1.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 c = vec3(float(x), float(y), float(z));
				vec3 d = c + hash3(i + c) - f;
				near = min(near, dot(d, d));
			}
		}
	}
	return 1.0 - sqrt(near);
}

float density(vec3 p, bool fine) {
	float up = (p.y - BASE) / DEEP;
	if (up <= 0.0 || up >= 1.0) {
		return 0.0;
	}
	// Wide fields of cloud and of blue, and in them the single heaps.
	float field = value2(p.xz / 9000.0 + 3.7);
	float heap = fbm2(p.xz / 1500.0 + 41.0);
	float cover = heap + (field - 0.5) * 0.22;
	// Domes: steep sides, a round top, and no skirt at the foot.
	float body = cover - 0.645 - 0.27 * up * up - 0.035 * (1.0 - smoothstep(0.0, 0.12, up));
	if (body < -0.05) {
		return 0.0;
	}
	float lumps = heads(p / 380.0) * 0.55 + heads(p / 170.0 + 5.1) * 0.34;
	if (fine) {
		lumps += heads(p / 70.0 + 9.7) * 0.17;
	} else {
		lumps += 0.07;
	}
	float d = body * 7.0 + (lumps - 0.55) * (0.45 + 0.95 * smoothstep(0.0, 0.2, up));
	return clamp(d * 2.1, 0.0, 1.0) * smoothstep(0.0, 0.035, up);
}

float phase(float c, float g) {
	return (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * c, 1.5);
}

vec4 look(vec2 pixel, float jitter) {
	float turn = TAU * pixel.x / whole.x;
	float rise = PI * (0.5 - pixel.y / whole.y);
	if (rise <= 0.012) {
		return vec4(0.0);
	}
	vec3 way = vec3(sin(turn) * cos(rise), sin(rise), -cos(turn) * cos(rise));
	float from = BASE / way.y;
	float to = min((BASE + DEEP) / way.y, from + 15000.0);
	float step_ = (to - from) / float(STEPS);
	float along = from + step_ * jitter;
	float c = dot(way, sun);
	float glows = mix(phase(c, 0.55), phase(c, -0.18), 0.55) * 0.62 + 0.38;
	float clear = 1.0;
	vec3 light = vec3(0.0);
	float far = 0.0;
	float weight = 0.0;
	for (int i = 0; i < STEPS; i++) {
		vec3 p = way * along;
		float d = density(p, true);
		if (d > 0.004) {
			float reach = 35.0;
			float behind = 0.0;
			float gone = 0.0;
			for (int n = 0; n < 6; n++) {
				behind += density(p + sun * (gone + reach * 0.5), n < 2) * reach;
				gone += reach;
				reach *= 1.6;
			}
			float dim = behind * THICK;
			// Light that is thrown about inside a cloud reaches further than the straight one.
			float sunny = exp(-dim) * 0.62 + exp(-dim * 0.22) * 0.30 + exp(-dim * 0.05) * 0.08;
			float up = clamp((p.y - BASE) / 650.0, 0.0, 1.0);
			// Never darker than the blue behind: the engine can only add to it.
			vec3 sky_light = mix(vec3(0.40, 0.55, 0.60), vec3(0.48, 0.61, 0.70), up);
			vec3 here = vec3(1.0, 0.955, 0.885) * sunny * glows * 0.95 + sky_light;
			float lost = exp(-d * THICK * step_);
			light += here * clear * (1.0 - lost);
			far += along * clear * (1.0 - lost);
			weight += clear * (1.0 - lost);
			clear *= lost;
			if (clear < 0.01) {
				break;
			}
		}
		along += step_;
	}
	float a = 1.0 - clear;
	vec3 colour = a > 0.001 ? light / a : vec3(0.0);
	// The air in between takes the contrast out of far heaps.
	float air = 1.0 - exp(-(weight > 0.0 ? far / weight : 0.0) / 17000.0);
	colour = mix(colour, horizon_colour * 1.02, air);
	// Ice clouds, combed by the wind of the upper air.
	vec2 q = way.xz * (7600.0 / max(way.y, 0.06));
	q = mat2(vec2(0.86, 0.5), vec2(-0.5, 0.86)) * q;
	q += (fbm2(q / 5200.0) - 0.5) * 2600.0;
	float veil = smoothstep(0.50, 0.86, fbm2(vec2(q.x / 11000.0, q.y / 2300.0))) * (0.45 + 0.55 * fbm2(vec2(q.x / 2600.0, q.y / 420.0)));
	veil *= 0.34 * smoothstep(0.10, 0.45, rise);
	float all = a + (1.0 - a) * veil;
	vec3 mixed = all > 0.001 ? (colour * a + vec3(0.80, 0.94, 1.0) * (1.0 - a) * veil) / all : vec3(0.0);
	return vec4(mixed * all, all * smoothstep(0.028, 0.115, rise));
}

void fragment() {
	vec2 pixel = tile + UV * vec2(textureSize(TEXTURE, 0));
	vec4 sum = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 off = vec2(float(i & 1), float(i >> 1)) * 0.5 - 0.25;
		sum += look(pixel + off, fract(hash2(pixel) + float(i) * 0.25));
	}
	sum *= 0.25;
	float rise = PI * (0.5 - pixel.y / whole.y);
	vec3 colour = sum.a > 0.001 ? sum.rgb / max(sum.a / max(smoothstep(0.028, 0.115, rise), 0.0001), 0.001) : vec3(0.0);
	// The engine adds the picture to its blue: what is behind the cloud is taken off here.
	float high = 1.0 - (PI * 0.5 - rise) / (PI * 0.5);
	vec3 behind = mix(horizon_colour, top_colour, clamp(1.0 - pow(1.0 - high, 5.0), 0.0, 1.0));
	colour = clamp(colour - behind, 0.0, 1.0);
	vec3 written = mix(12.92 * colour, 1.055 * pow(colour, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, colour));
	COLOR = vec4(written, sum.a);
}
"""


func _initialize() -> void:
	_bake()


func _bake() -> void:
	await process_frame
	var view := SubViewport.new()
	view.size = Vector2i(TILE, TILE)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var paper := TextureRect.new()
	paper.texture = ImageTexture.create_from_image(Image.create_empty(TILE, TILE, false, Image.FORMAT_RGBA8))
	var ink := ShaderMaterial.new()
	ink.shader = Shader.new()
	ink.shader.code = CODE
	ink.set_shader_parameter(&"whole", Vector2(WIDTH, WIDTH / 2.0))
	paper.material = ink
	view.add_child(paper)
	var image := Image.create_empty(WIDTH, WIDTH / 2, false, Image.FORMAT_RGBA8)
	for y: int in range(0, WIDTH / 4, TILE):
		for x: int in range(0, WIDTH, TILE):
			ink.set_shader_parameter(&"tile", Vector2(x, y))
			for n: int in 2:
				await process_frame
			await RenderingServer.frame_post_draw
			var piece: Image = view.get_texture().get_image()
			piece.convert(Image.FORMAT_RGBA8)
			image.blit_rect(piece, Rect2i(0, 0, TILE, TILE), Vector2i(x, y))
	var to: PackedStringArray = OS.get_cmdline_user_args()
	quit(image.save_png(to[0] if not to.is_empty() else OUT))
