// Bark, wood and succulent skins from one atlas.
shader_type spatial;

#include "res://world/plants/plant_wind.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying float occlusion;

void vertex() {
	occlusion = COLOR.a;
	plant_tint = INSTANCE_CUSTOM;
	plant_height = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	VERTEX += plant_to_local(plant_motion(VERTEX, COLOR, UV2, MODEL_MATRIX, TIME), MODEL_MATRIX);
}

void fragment() {
	vec4 texel = texture(albedo_texture, UV);
	// Baked occlusion sits in the alpha channel.
	ALBEDO = plant_colour(texel.rgb, plant_tint, plant_height) * mix(1.0, texel.a, 0.7) * mix(1.0, occlusion, 0.75);
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
