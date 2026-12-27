// Bark, wood and succulent skins from one atlas.
shader_type spatial;

#include "res://world/plants/plant_wind.gdshaderinc"
#include "res://world/plants/plant_level.gdshaderinc"
#include "res://world/plants/plant_clear.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying float occlusion;
varying vec3 plant_at;
varying flat float plant_ours;

void vertex() {
	occlusion = COLOR.a;
	plant_tint = INSTANCE_CUSTOM;
	plant_height = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	VERTEX += plant_to_local(plant_motion(VERTEX, COLOR, UV2, MODEL_MATRIX, TIME), MODEL_MATRIX);
	if (plant_out_of_level(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz)) {
		VERTEX = vec3(0.0);
	}
	plant_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	plant_ours = distance(CAMERA_POSITION_WORLD, MAIN_CAM_INV_VIEW_MATRIX[3].xyz) < 0.01 ? 1.0 : 0.0;
}

void fragment() {
	if (plant_gone(plant_kept(plant_at, CAMERA_POSITION_WORLD, plant_ours), FRAGCOORD.xy)) {
		discard;
	}
	vec4 texel = texture(albedo_texture, UV);
	// Baked occlusion sits in the alpha channel.
	ALBEDO = plant_colour(texel.rgb, plant_tint, plant_height) * mix(1.0, texel.a, 0.7) * mix(1.0, occlusion, 0.75);
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
