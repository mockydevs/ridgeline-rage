class_name BikeMaterials
extends RefCounted
## Materials shared between all bikes; one instance per distinct kind and colour. One shader lays
## photo scanned CC0 detail over each colour by bike space position, so grain keeps real world scale
## on every part. Colour always comes from the look; the scans only give relief, gloss and shading.

const GRAPHICS: PackedStringArray = ["plain", "stripe", "split", "fade", "chevron", "beadwork"]

enum Kind { PAINT, MATTE, CAST, MACHINED, SATIN, PAINTED_METAL, EXHAUST, TYRE, VINYL, DISC, HOSE }

const TEXTURE_DIR: String = "res://assets/textures/bike/"
## Per kind: texture set, tile size in metres, relief strength, gloss variation, shade variation.
const SCANS: Dictionary = {
	Kind.PAINT: ["plastic_smooth", 0.35, 0.25, 0.5, 0.0],
	Kind.MATTE: ["plastic_grain", 0.16, 0.8, 0.6, 0.35],
	Kind.CAST: ["metal_aluminium", 0.22, 0.6, 0.8, 0.45],
	Kind.MACHINED: ["metal_brushed", 0.2, 0.45, 0.8, 0.4],
	Kind.SATIN: ["metal_brushed", 0.12, 0.15, 0.6, 0.2],
	Kind.PAINTED_METAL: ["metal_dark_worn", 0.3, 0.35, 0.7, 0.3],
	Kind.EXHAUST: ["metal_aged", 0.14, 0.35, 0.7, 0.6],
	Kind.TYRE: ["rubber", 0.12, 0.7, 0.4, 0.45],
	Kind.VINYL: ["seat_vinyl", 0.14, 1.0, 0.6, 0.4],
	Kind.DISC: ["metal_brushed", 0.1, 0.3, 0.8, 0.35],
	Kind.HOSE: ["rubber", 0.08, 0.4, 0.5, 0.3],
}

const SURFACE_SHADER: String = """
shader_type spatial;
render_mode cull_back;

uniform vec3 base_color : source_color;
uniform vec3 accent_color : source_color;
uniform int kind = 0;
uniform int graphic = 0;
uniform float metal = 0.0;
uniform float rough = 0.3;
uniform float tile = 0.2;
uniform float relief = 0.5;
uniform float gloss_vary = 0.5;
uniform float shade_vary = 0.3;
uniform sampler2D scan_color : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scuff_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Sculpted parts only: normal xy and occlusion baked from the high detail model, laid out on UV.
// Their graphics coordinates are then in UV2.
uniform bool baked = false;
uniform sampler2D bake_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float beads = 48.0;
uniform float band_low = 0.28;
uniform float band_height = 0.44;
instance uniform float dirt = 0.0;
// Folds the whole surface to a point: how a number plate with no number goes away.
uniform bool hidden = false;

varying vec3 rest;
varying vec3 local;
varying float side_on;
varying vec3 local_normal;
varying float up_facing;
varying float ao_in;
varying float tag;

void vertex() {
	if (hidden) VERTEX = vec3(0.0);
	rest = CUSTOM0.xyz;
	local = VERTEX;
	side_on = abs(NORMAL.x);
	local_normal = NORMAL;
	up_facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
	ao_in = COLOR.r;
	tag = COLOR.g;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Returns the colour; w is 1 on the applied decal so it can be given a raised edge.
vec4 livery(vec2 p) {
	vec3 c = base_color;
	float decal = 0.0;
	if (graphic == 1) {
		float d = p.y - 0.62 + (p.x - 0.5) * 0.35;
		if (abs(d) < 0.09 || abs(d + 0.19) < 0.035) { c = accent_color; decal = 1.0; }
	} else if (graphic == 2) {
		if (p.y < 0.56 - (p.x - 0.5) * 0.45) { c = accent_color; decal = 1.0; }
	} else if (graphic == 3) {
		c = mix(base_color, accent_color, smoothstep(0.2, 0.85, p.x));
	} else if (graphic == 4) {
		float v = fract(p.x * 3.0 + abs(p.y - 0.5) * 1.8);
		if (v < 0.34 && p.x > 0.15) { c = accent_color; decal = 1.0; }
	} else if (graphic == 5) {
		// Rows of beads in bands of triangles and diamonds, after East African beadwork.
		float band = (p.y - band_low) / band_height;
		if (band > 0.0 && band < 1.0) {
			vec2 bead = floor(vec2(p.x * beads, band * 15.0));
			float row = bead.y;
			float tri = abs(mod(bead.x, 12.0) - 6.0);
			vec3 white = vec3(0.75, 0.73, 0.68);
			vec3 black = vec3(0.012);
			if (row < 1.0 || row > 13.0) c = white;
			else if (row < 2.0 || row > 12.0) c = black;
			else if (row < 6.0) c = tri < row - 1.0 ? accent_color : vec3(0.01, 0.08, 0.3);
			else if (row < 9.0) c = tri + abs(row - 7.0) * 2.0 < 4.0 ? vec3(0.8, 0.38, 0.01) : black;
			else c = tri < 13.0 - row ? accent_color : vec3(0.01, 0.16, 0.05);
			vec2 cell = fract(vec2(p.x * beads, band * 15.0)) - 0.5;
			c *= 1.0 - smoothstep(0.3, 0.5, length(cell)) * 0.45 * clamp(1.5 - length(fwidth(p * vec2(beads, 15.0 / band_height))), 0.0, 1.0);
			decal = 1.0;
		}
	}
	return vec4(c, decal);
}

// Tilts the normal by a tangent space normal map laid along uv. The frame comes from screen space
// derivatives, so it holds on parts that steer and spin without stored tangents.
vec3 tilted(vec3 normal, vec3 position, vec2 uv, vec2 tilt) {
	vec3 dp1 = dFdx(position);
	vec3 dp2 = dFdy(position);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);
	vec3 dp2perp = cross(dp2, normal);
	vec3 dp1perp = cross(normal, dp1);
	float hand = sign(dot(dp1, dp2perp));
	vec3 t = (dp2perp * duv1.x + dp1perp * duv2.x) * hand;
	vec3 b = (dp2perp * duv1.y + dp1perp * duv2.y) * hand;
	float longest = max(dot(t, t), dot(b, b));
	if (longest < 1e-20) return vec3(0.0);
	float scale = inversesqrt(longest);
	return t * scale * tilt.x - b * scale * tilt.y;
}

void fragment() {
	// Three flat projections, blended by which way the surface faces.
	vec3 facing = pow(abs(local_normal), vec3(4.0));
	facing /= facing.x + facing.y + facing.z;
	vec2 uv_x = rest.zy / tile;
	vec2 uv_y = rest.xz / tile;
	vec2 uv_z = rest.xy / tile;
	float scan_r = texture(scan_rough, uv_x).r * facing.x + texture(scan_rough, uv_y).r * facing.y + texture(scan_rough, uv_z).r * facing.z;
	float mean_r = textureLod(scan_rough, vec2(0.5), 12.0).r;
	const vec3 LUMA = vec3(0.299, 0.587, 0.114);
	float scan_l = dot(texture(scan_color, uv_x).rgb * facing.x + texture(scan_color, uv_y).rgb * facing.y
		+ texture(scan_color, uv_z).rgb * facing.z, LUMA);
	float shade = scan_l / max(dot(textureLod(scan_color, vec2(0.5), 12.0).rgb, LUMA), 0.002);
	vec2 tilt_x = texture(scan_normal, uv_x).rg * 2.0 - 1.0;
	vec2 tilt_y = texture(scan_normal, uv_y).rg * 2.0 - 1.0;
	vec2 tilt_z = texture(scan_normal, uv_z).rg * 2.0 - 1.0;

	vec3 col = base_color;
	float r = rough;
	float m = metal;
	float h = 0.0;
	// Fine relief fades out before it can shimmer.
	float pixel = length(fwidth(rest));
	float fine = clamp(1.6 - pixel / 0.0012, 0.0, 1.0);
	float mid = clamp(1.6 - pixel / 0.006, 0.0, 1.0);

	if (kind == 0) {
		vec4 l = livery(baked ? UV2 : UV);
		col = l.rgb;
		h = (noise(rest * 160.0) - 0.5) * 0.00012 * mid + l.a * 0.00018;
		float scratch = smoothstep(0.78, 0.9, noise(vec3(rest.x * 60.0, rest.y * 900.0 + rest.z * 120.0, rest.z * 25.0))) * noise(rest * 9.0);
		r += scratch * 0.3 * fine + (noise(rest * 22.0) - 0.5) * 0.08;
		CLEARCOAT = 0.55;
		CLEARCOAT_ROUGHNESS = 0.12 + scratch * 0.3;
		RIM = 0.15;
		RIM_TINT = 0.4;
	} else if (kind == 1) {
		h = noise(rest * 700.0) * 0.00035 * fine;
		r += (noise(rest * 30.0) - 0.5) * 0.12;
	} else if (kind == 2) {
		float grain = noise(rest * 650.0);
		float mottle = noise(rest * 35.0);
		h = grain * 0.00045 * fine + noise(rest * 120.0) * 0.0004 * mid;
		col *= 0.82 + mottle * 0.3 + (grain - 0.5) * 0.2 * fine;
		r += (mottle - 0.5) * 0.25;
	} else if (kind == 3) {
		float brush = noise(vec3(rest.x * 45.0, rest.y * 1400.0, rest.z * 45.0));
		r += (brush - 0.5) * 0.3 * fine + (noise(rest * 14.0) - 0.5) * 0.1;
		col *= 0.93 + brush * 0.12;
		h = brush * 0.00008 * fine;
	} else if (kind == 4) {
		r += (noise(rest * 40.0) - 0.5) * 0.14;
		col *= 0.94 + noise(rest * 220.0) * 0.1;
	} else if (kind == 5) {
		h = (noise(rest * 260.0) - 0.5) * 0.00012 * mid;
		r += (noise(rest * 25.0) - 0.5) * 0.14;
	} else if (kind == 6) {
		float t = clamp(tag + (noise(rest * 28.0) - 0.5) * 0.22, 0.0, 1.0);
		col = mix(col, vec3(0.44, 0.29, 0.1), smoothstep(0.25, 0.7, t));
		col = mix(col, vec3(0.24, 0.13, 0.12), smoothstep(0.72, 0.9, t));
		col = mix(col, vec3(0.1, 0.13, 0.25), smoothstep(0.9, 1.0, t));
		r += (noise(rest * 90.0) - 0.5) * 0.22;
	} else if (kind == 7) {
		float radius = length(local.yz);
		if (side_on > 0.6) {
			// Ribs vanish well before they reach the pixel pitch, or they ring.
			float ribs = 1.0 - smoothstep(0.0005, 0.0012, pixel);
			h = sin(radius * 1500.0) * 0.0003 * ribs * step(0.5, fract(radius * 38.0));
		}
		h += noise(rest * 500.0) * 0.00025 * fine;
		// Block edges and crowns pick up grey scuffing.
		col = mix(col, col * 2.3 + vec3(0.012), tag * smoothstep(0.35, 0.8, noise(rest * 160.0)));
		r -= tag * 0.1;
	} else if (kind == 8) {
		vec2 g = vec2(rest.x + rest.z, rest.x - rest.z) * 760.0;
		h = abs(sin(g.x) * sin(g.y)) * 0.0007 * fine;
		r += (noise(rest * 45.0) - 0.5) * 0.18;
		col *= 0.9 + noise(rest * 18.0) * 0.25;
	} else if (kind == 9) {
		float radius = length(local.yz);
		float ring = floor(radius / 0.017);
		float a = atan(local.z, local.y);
		float du = (fract(a * 26.0 / TAU + ring * 0.37) - 0.5) * TAU * radius / 26.0;
		float dv = (fract(radius / 0.017) - 0.5) * 0.017;
		if (mod(ring, 2.0) < 0.5 && length(vec2(du, dv)) < 0.0042) discard;
		float wear = noise(vec3(radius * 900.0, 0.0, 0.0));
		r += (wear - 0.5) * 0.35;
		col *= 0.75 + wear * 0.4;
	} else {
		h = noise(rest * 400.0) * 0.0002 * fine;
	}

	if (kind == 0 || kind == 1 || kind == 5) {
		// Panels are never one even colour: slow fading, patchy gloss and rubbed edges.
		float patch = noise(rest * 9.0) * 0.65 + noise(rest * 31.0) * 0.35;
		col *= 0.9 + patch * 0.2;
		r += (noise(rest * 14.0 + 5.0) - 0.5) * 0.18;
		float curve = length(fwidth(normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz))) / max(length(fwidth(VERTEX)), 1e-6);
		float wear = smoothstep(35.0, 110.0, curve) * smoothstep(0.45, 0.75, noise(rest * 55.0)) * (1.0 - smoothstep(0.001, 0.005, pixel));
		col = mix(col, col * 1.5 + vec3(0.05), wear * 0.7);
		r = mix(r, 0.6, wear);
	}

	col *= mix(1.0, clamp(shade, 0.35, 2.0), shade_vary);
	r *= mix(1.0, clamp(scan_r / max(mean_r, 0.02), 0.4, 1.9), gloss_vary);
	if (kind == 0) {
		// Low panels get scuffed by boots and stones.
		float low = smoothstep(0.85, 0.45, rest.y) + smoothstep(0.55, 0.8, noise(rest * 7.0)) * 0.5;
		r += texture(scuff_rough, rest.zy / 0.4).r * clamp(low, 0.0, 1.0) * 0.22;
	}
	float covered = 0.0;

	if (dirt > 0.001) {
		float n = noise(rest * 11.0) * 0.6 + noise(rest * 47.0) * 0.4;
		float level = dirt * 1.05 + (n - 0.5) * 0.7;
		float caked = clamp((level - rest.y) * 2.6, 0.0, 1.0);
		float splash = smoothstep(0.74 - dirt * 0.25, 0.9, noise(rest * 160.0)) * 0.75 * clamp((level + 0.3 - rest.y) * 2.0, 0.0, 1.0);
		float under = clamp(-up_facing * 1.4, 0.0, 1.0) * dirt * n;
		if (kind == 7) caked = smoothstep(1.0 - dirt, 1.35 - dirt, n) + (1.0 - tag) * dirt * 0.55;
		float cover = clamp(max(max(caked, splash), under) * min(dirt * 3.0, 1.0), 0.0, 1.0);
		// A dusting lets the surface show through; only heavy mud hides it.
		cover *= mix(0.65, 1.0, dirt);
		covered = cover;
		vec3 murram = mix(vec3(0.11, 0.03, 0.012), vec3(0.34, 0.12, 0.045), noise(rest * 23.0));
		col = mix(col, murram, cover);
		r = mix(r, 0.95, cover);
		m = mix(m, 0.0, cover);
		h += cover * (noise(rest * 130.0) * 0.0022 + 0.0006) * mid;
		CLEARCOAT *= 1.0 - cover;
		RIM *= 1.0 - cover;
	}

	float strength = relief * (1.0 - covered * 0.7);
	vec3 bend = tilted(NORMAL, VERTEX, uv_x, tilt_x) * facing.x + tilted(NORMAL, VERTEX, uv_y, tilt_y) * facing.y
		+ tilted(NORMAL, VERTEX, uv_z, tilt_z) * facing.z;
	NORMAL = normalize(NORMAL + bend * strength);

	// Bump from screen space derivatives, so no tangents are needed.
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 slope = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	if (abs(det) > 1e-12) NORMAL = normalize(abs(det) * NORMAL - slope);

	float occlusion = ao_in;
	vec3 moulded = vec3(0.5, 0.5, 1.0);
	if (baked) {
		vec3 bake = texture(bake_map, UV).rgb;
		moulded.rg = bake.rg;
		occlusion *= bake.b;
	}
	NORMAL_MAP = moulded;
	ALBEDO = col * mix(1.0, occlusion, 0.45);
	METALLIC = m;
	ROUGHNESS = clamp(r, 0.04, 1.0);
	AO = occlusion;
	AO_LIGHT_AFFECT = 0.4;
}
"""

static var _cache: Dictionary[String, Material] = {}
static var _shader: Shader = null


static func _surface(kind: Kind, color: Color, metallic: float, roughness: float,
		accent: Color = Color.BLACK, graphic: int = 0) -> ShaderMaterial:
	var id: String = "%d %s %s %d %.2f %.2f" % [kind, color.to_html(), accent.to_html(), graphic, metallic, roughness]
	if not _cache.has(id):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SURFACE_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = _shader
		mat.set_shader_parameter(&"kind", kind)
		mat.set_shader_parameter(&"base_color", color)
		mat.set_shader_parameter(&"accent_color", accent)
		mat.set_shader_parameter(&"graphic", graphic)
		mat.set_shader_parameter(&"metal", metallic)
		mat.set_shader_parameter(&"rough", roughness)
		var scan: Array = SCANS[kind]
		mat.set_shader_parameter(&"tile", scan[1])
		mat.set_shader_parameter(&"relief", scan[2])
		mat.set_shader_parameter(&"gloss_vary", scan[3])
		mat.set_shader_parameter(&"shade_vary", scan[4])
		for map: String in ["color", "normal", "rough"]:
			mat.set_shader_parameter("scan_" + map, load("%s%s_%s.jpg" % [TEXTURE_DIR, scan[0], map]))
		mat.set_shader_parameter(&"scuff_rough", load(TEXTURE_DIR + "plastic_scuffed_rough.jpg"))
		_cache[id] = mat
	return _cache[id]


static func body_paint(look: BikeLook) -> ShaderMaterial:
	return _surface(Kind.PAINT, look.primary, 0.0, 0.24, look.secondary, maxi(0, GRAPHICS.find(look.graphic)))


## Glossy moulded bodywork in a paint colour.
static func plastic(color: Color) -> Material:
	return _surface(Kind.PAINT, color, 0.0, 0.3)


## Unpainted black trim: guards, mudflaps, covers.
static func matte() -> Material:
	return _surface(Kind.MATTE, Color(0.045, 0.045, 0.05), 0.0, 0.68)


## Sand cast aluminium: engine cases, frame spars.
static func cast() -> Material:
	return _surface(Kind.CAST, Color(0.42, 0.43, 0.44), 0.75, 0.55)


static func alloy() -> Material:
	return _surface(Kind.MACHINED, Color(0.74, 0.75, 0.77), 0.95, 0.3)


static func chrome() -> Material:
	return _surface(Kind.SATIN, Color(0.83, 0.84, 0.86), 1.0, 0.17)


## Black coated castings.
static func dark_metal() -> Material:
	return _surface(Kind.CAST, Color(0.13, 0.13, 0.14), 0.55, 0.5)


static func painted_metal(color: Color) -> Material:
	return _surface(Kind.PAINTED_METAL, color, 0.4, 0.34)


static func exhaust_steel() -> Material:
	return _surface(Kind.EXHAUST, Color(0.5, 0.48, 0.45), 0.92, 0.33)


## Tyre rubber.
static func rubber() -> Material:
	return _surface(Kind.TYRE, Color(0.025, 0.025, 0.027), 0.0, 0.88)


## Grips, hoses and cables.
static func hose() -> Material:
	return _surface(Kind.HOSE, Color(0.02, 0.02, 0.022), 0.0, 0.55)


## Raised lettering on a sidewall.
static func lettering() -> Material:
	return _surface(Kind.HOSE, Color(0.09, 0.09, 0.095), 0.0, 0.7)


static func stitch() -> Material:
	return _surface(Kind.HOSE, Color(0.33, 0.32, 0.29), 0.0, 0.8)


static func vinyl(color: Color) -> Material:
	return _surface(Kind.VINYL, color, 0.0, 0.62)


static func brake_disc() -> Material:
	return _surface(Kind.DISC, Color(0.62, 0.62, 0.64), 0.95, 0.32)


static func _standard(key: String, color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var id: String = key + color.to_html()
	if not _cache.has(id):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.metallic = metallic
		mat.roughness = roughness
		_cache[id] = mat
	return _cache[id]


static func lamp() -> Material:
	var mat: StandardMaterial3D = _standard("lamp", Color(0.82, 0.84, 0.86), 0.7, 0.07)
	mat.clearcoat_enabled = true
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.9, 0.8)
	mat.emission_energy_multiplier = 0.08
	return mat


static func tail_lamp() -> Material:
	var mat: StandardMaterial3D = _standard("tail", Color(0.45, 0.01, 0.01), 0.2, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.0, 0.0)
	return mat


static func screen() -> Material:
	var mat: StandardMaterial3D = _standard("screen", Color(0.3, 0.38, 0.45, 0.3), 0.3, 0.04)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


## Cast magnesium covers: a warm grey that sets them apart from the black cases.
static func magnesium() -> Material:
	return _surface(Kind.CAST, Color(0.3, 0.295, 0.29), 0.72, 0.4)


static func _clear_lens() -> Material:
	var mat: StandardMaterial3D = _standard("lens", Color(0.85, 0.9, 0.95, 0.16), 0.25, 0.02)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.clearcoat_enabled = true
	return mat


static func _reflector() -> Material:
	var mat: StandardMaterial3D = _standard("reflector", Color(0.93, 0.94, 0.95), 1.0, 0.06)
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.6, 0.55)
	mat.emission_energy_multiplier = 0.12
	return mat


## A stand in for a material whose colour comes from the look. MeshKit swaps it for the real one
## and remembers the role, so a repaint only has to swap materials.
static func role(name: StringName) -> Material:
	var id: String = "role " + name
	if not _cache.has(id):
		var mat := StandardMaterial3D.new()
		mat.resource_name = name
		mat.set_meta(&"role", name)
		_cache[id] = mat
	return _cache[id]


## The material for a role in this look's colours. bake is the sculpted part's baked map, if any.
static func resolve(name: StringName, look: BikeLook, bake: String = "") -> Material:
	var mat: Material = null
	match name:
		&"body":
			mat = body_paint(look)
		&"primary":
			mat = plastic(look.primary)
		&"secondary":
			mat = plastic(look.secondary)
		&"plate":
			mat = plastic(look.secondary) if look.number > 0 else _hidden(plastic(look.primary))
		&"primary_metal":
			mat = painted_metal(look.primary)
		&"frame":
			mat = painted_metal(look.frame_color)
		&"rim":
			mat = painted_metal(look.rim_color)
		&"seat":
			mat = vinyl(look.seat_color)
		&"seat_plastic":
			mat = plastic(look.seat_color)
		&"spring":
			mat = painted_metal(look.secondary if look.secondary.s > 0.3 else Color(0.8, 0.62, 0.05))
	assert(mat != null, "unknown material role " + name)
	return mat if bake.is_empty() else baked(mat, bake)


## The role a sculpted surface's Blender material name stands for, or "" for a fixed material.
static func sculpted_role(name: String) -> StringName:
	match name:
		"body", "primary", "secondary", "primary_metal", "frame":
			return StringName(name)
		"plate":
			return &"plate"
		"seat", "seat_top":
			return &"seat"
		"frame":
			return &"frame"
	return &""


static func sculpted(name: String) -> Material:
	match name:
		"trim", "matte":
			return matte()
		"cast":
			return cast()
		"magnesium":
			return magnesium()
		"alloy":
			return alloy()
		"steel":
			return chrome()
		"dark_metal":
			return dark_metal()
		"hose":
			return hose()
		"seat_piping":
			return stitch()
		"tail_lamp":
			return tail_lamp()
		"reflector":
			return _reflector()
		"lens":
			return _clear_lens()
		"lamp":
			return lamp()
		"chrome":
			return chrome()
		"screen":
			return screen()
		"grey":
			return plastic_matte(Color(0.085, 0.09, 0.098))
		"amber":
			return plastic(Color(0.9, 0.4, 0.01))
		"oil":
			return painted_metal(Color(0.55, 0.3, 0.03))
		"polished":
			return _surface(Kind.SATIN, Color(0.8, 0.81, 0.83), 1.0, 0.1)
		"black_paint":
			return _surface(Kind.PAINTED_METAL, Color(0.035, 0.035, 0.04), 0.35, 0.36)
		"bronze":
			return _surface(Kind.CAST, Color(0.47, 0.33, 0.15), 0.8, 0.42)
		"brass":
			return _surface(Kind.MACHINED, Color(0.72, 0.56, 0.28), 0.95, 0.34)
		"braid":
			return _surface(Kind.MACHINED, Color(0.36, 0.37, 0.39), 0.8, 0.42)
		"ceramic":
			return plastic(Color(0.86, 0.85, 0.8))
		"orange":
			return plastic(Color(0.95, 0.36, 0.02))
		"pack":
			return _surface(Kind.MATTE, Color(0.075, 0.08, 0.09), 0.2, 0.5)
	push_error("sculpted part uses an unknown material " + name)
	return matte()


## The same material reading a part's baked map. Plain materials are returned unchanged.
static func baked(base: Material, bake: String) -> Material:
	var source := base as ShaderMaterial
	if source == null:
		return base
	var id: String = "%d %s" % [base.get_instance_id(), bake]
	if not _cache.has(id):
		var mat: ShaderMaterial = source.duplicate()
		mat.set_shader_parameter(&"baked", true)
		mat.set_shader_parameter(&"bake_map", load(bake))
		mat.set_shader_parameter(&"beads", BikeSculpt.BEADS)
		mat.set_shader_parameter(&"band_height", BikeSculpt.BAND_HEIGHT)
		mat.set_shader_parameter(&"band_low", 0.5 - BikeSculpt.BAND_HEIGHT * 0.5)
		_cache[id] = mat
	return _cache[id]


## Textured unpainted plastic in a colour of its own.
static func plastic_matte(color: Color) -> Material:
	return _surface(Kind.MATTE, color, 0.0, 0.6)


## A copy of a paint that draws nothing, leaving whatever it was standing on whole.
static func _hidden(base: Material) -> Material:
	var id: String = "hidden %d" % base.get_instance_id()
	if not _cache.has(id):
		var mat: ShaderMaterial = (base as ShaderMaterial).duplicate()
		mat.set_shader_parameter(&"hidden", true)
		_cache[id] = mat
	return _cache[id]
