// Leaf cards and far cards: alpha scissor with mip coverage, soft bent normals, backlight.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley;

#include "res://world/plants/plant_wind.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float translucency = 0.55;
uniform float occlusion_strength = 0.75;
uniform float coverage_boost = 0.3;

varying float occlusion;

void vertex() {
	occlusion = COLOR.a;
	plant_tint = INSTANCE_CUSTOM;
	plant_height = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	VERTEX += plant_to_local(plant_motion(VERTEX, COLOR, UV2, MODEL_MATRIX, TIME), MODEL_MATRIX);
}

void fragment() {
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
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	vec3 colour = plant_colour(texel.rgb, plant_tint, plant_height);
	ALBEDO = colour * mix(1.0, occlusion, occlusion_strength);
	BACKLIGHT = colour * translucency * occlusion;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}
