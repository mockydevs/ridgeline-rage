// Triplanar weathered rock, mapped in the rock's own space so it moves with the instance.
shader_type spatial;

#include "res://world/plants/plant_level.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_metres = 2.2;
uniform vec3 dust_colour : source_color = vec3(0.62, 0.45, 0.30);
uniform vec3 soil_colour : source_color = vec3(0.50, 0.34, 0.23);

varying vec3 rock_position;
varying vec3 rock_normal;
varying vec3 rock_up;
varying vec4 rock_tint;
varying float occlusion;
varying float ground_height;

void vertex() {
	float scale = length(MODEL_MATRIX[1].xyz);
	rock_position = VERTEX * scale;
	ground_height = VERTEX.y * scale;
	rock_normal = NORMAL;
	rock_up = normalize((vec4(0.0, 1.0, 0.0, 0.0) * MODEL_MATRIX).xyz);
	rock_tint = INSTANCE_CUSTOM;
	occlusion = COLOR.a;
	if (plant_out_of_level(MODEL_MATRIX[3].xyz, MAIN_CAM_INV_VIEW_MATRIX[3].xyz)) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 n = normalize(rock_normal);
	vec3 blend = pow(abs(n), vec3(4.0));
	blend /= blend.x + blend.y + blend.z;
	vec3 p = rock_position / tile_metres;
	vec4 x = texture(albedo_texture, p.zy);
	vec4 y = texture(albedo_texture, p.xz);
	vec4 z = texture(albedo_texture, p.xy);
	vec4 texel = x * blend.x + y * blend.y + z * blend.z;
	vec2 nx = texture(normal_texture, p.zy).rg * 2.0 - 1.0;
	vec2 ny = texture(normal_texture, p.xz).rg * 2.0 - 1.0;
	vec2 nz = texture(normal_texture, p.xy).rg * 2.0 - 1.0;
	// Image rows run downwards, so the green channel is reversed against each projection's v axis.
	vec3 bumped = n
			+ vec3(0.0, -nx.y, nx.x) * blend.x
			+ vec3(ny.x, 0.0, -ny.y) * blend.y
			+ vec3(nz.x, -nz.y, 0.0) * blend.z;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(bumped), 0.0)).xyz);
	float top = clamp(dot(n, rock_up), 0.0, 1.0);
	vec3 colour = texel.rgb * max(vec3(1.0) + rock_tint.rgb, vec3(0.0));
	colour = mix(colour, dust_colour, clamp(rock_tint.a, 0.0, 1.0) * top * 0.6);
	// Rain splashes soil up the foot of a rock in an uneven skirt.
	float splash = 1.0 - smoothstep(0.0, 0.16, ground_height - (texel.r - 0.4) * 0.5);
	colour = mix(colour, soil_colour * (0.7 + texel.g), splash * 0.75);
	ALBEDO = colour * mix(1.0, texel.a, 0.6) * mix(0.45, 1.0, occlusion) * (0.9 + 0.2 * top);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
