// Leaf cards and far cards: alpha scissor with mip coverage, soft bent normals, backlight.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley;

#include "res://world/plants/plant_wind.gdshaderinc"
#include "res://world/plants/plant_level.gdshaderinc"
#include "res://world/plants/plant_clear.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float translucency = 0.55;
uniform float occlusion_strength = 0.75;
uniform float coverage_boost = 0.32;
uniform float bleached = 0.0;
uniform float olive = 0.0;
// 1 = hide cards seen edge-on, which would read as loose blades. For bush and tree crowns.
uniform float edge_fade = 0.0;
// Low plants take the soil's colour where they meet it, so they do not end in a hard line.
uniform vec3 soil_colour : source_color = vec3(0.50, 0.36, 0.25);
uniform float soil_height = 0.0; // metres; 0 = no blending
// Low plants shrink into the ground between these distances instead of vanishing all at once.
uniform vec2 shrink_range = vec2(0.0, 0.0);

varying float occlusion;
varying vec3 plant_at;
varying flat float plant_ours;

varying flat vec2 plant_spot;

void vertex() {
	plant_spot = MODEL_MATRIX[3].xz;
	occlusion = COLOR.a;
	plant_tint = INSTANCE_CUSTOM;
	plant_height = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	VERTEX += plant_to_local(plant_motion(VERTEX, COLOR, UV2, MODEL_MATRIX, TIME), MODEL_MATRIX);
	if (shrink_range.y > 0.0) {
		float away = distance(CAMERA_POSITION_WORLD.xz, MODEL_MATRIX[3].xz);
		VERTEX *= 1.0 - smoothstep(shrink_range.x, shrink_range.y, away);
	}
	if (plant_out_of_level(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz)) {
		VERTEX = vec3(0.0);
	}
	plant_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	plant_ours = distance(CAMERA_POSITION_WORLD, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) < 0.01 ? 1.0 : 0.0;
}

void fragment() {
	// Grass stays: it is low and hides nobody.
	if (shrink_range.y <= 0.0 && plant_gone(plant_kept(plant_at, CAMERA_POSITION_WORLD, plant_ours), FRAGCOORD.xy)) {
		discard;
	}
	// The painted atlas is shaded, not lit: flip the bent normal back on rear faces.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 texel = texture(albedo_texture, UV);
	vec2 texels = UV * vec2(textureSize(albedo_texture, 0));
	vec2 dx = dFdx(texels);
	vec2 dy = dFdy(texels);
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	// Mipmaps thin out leaf coverage; put it back so crowns do not dissolve with distance.
	ALPHA = texel.a * (1.0 + mip * coverage_boost);
	if (edge_fade > 0.0) {
		vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		ALPHA *= mix(1.0, smoothstep(0.03, 0.24, abs(dot(face, normalize(VIEW)))), edge_fade);
	}
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	vec3 colour = plant_colour(texel.rgb, plant_tint, plant_height);
	float straw = plant_straw(colour, bleached);
	colour = plant_bleached(colour, straw);
	colour = plant_meadow(colour, straw, plant_height, plant_patch(plant_spot));
	colour = plant_olive(colour, olive);
	if (soil_height > 0.0) {
		vec3 foot = mix(soil_colour, vec3(0.26, 0.235, 0.12), bleached * 0.75);
		colour = mix(foot, colour, 0.45 + 0.55 * smoothstep(0.0, soil_height, plant_height));
	}
	ALBEDO = colour * mix(1.0, occlusion, occlusion_strength);
	// Light through a leaf comes out warm; without this the shaded side turns sky blue.
	// Blossom keeps its own colour: warmed, violet would go pink.
	vec3 through = mix(vec3(1.0), vec3(1.15, 1.0, 0.7), smoothstep(-0.02, 0.02, texel.g - texel.b));
	BACKLIGHT = colour * mix(through, vec3(0.75, 0.7, 0.5), straw) * translucency * occlusion;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}
