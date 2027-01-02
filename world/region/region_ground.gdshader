// A square of a place's ground from far off, where its own posts and textures are not on the graphics card:
// what the ground's shader shows beyond the plants, from a colour picture and the bush cover.
shader_type spatial;

uniform sampler2D ground_map : repeat_disable, filter_linear_mipmap; // the roots of the surfaces' mean colours
uniform sampler2D tint_map : repeat_disable, filter_linear_mipmap;
uniform sampler2D cover_map : repeat_disable, filter_linear_mipmap;
uniform sampler2D canopy : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform vec3 canopy_tint = vec3(1.0);
uniform float canopy_tile = 40.0;
uniform vec2 size = vec2(4096.0);
uniform vec4 sward = vec4(0.0); // linear, and whether there is any
uniform vec2 damp = vec2(-9000.0, -8999.0);
uniform vec3 macro = vec3(1.0);
uniform vec3 low_grass : source_color = vec3(0.5); // of the ground below these heights, where a place reaches from wet highland to dry valley
uniform vec2 low_heights = vec2(-9001.0, -9000.0);
uniform float reeds = 0.0; // whether the place has swamps, marked in the fourth channel of the tint
uniform float olive = 0.0;
uniform float walls = 0.0; // whether the place has rock faces of its own colours
uniform vec3 wall_rock : source_color = vec3(0.4);
uniform vec3 wall_rust : source_color = vec3(0.4);
uniform vec4 alpine = vec4(9000.0, 9001.0, 9000.0, 9001.0); // from and to which height scree, and snow
uniform vec3 scree_stone : source_color = vec3(0.4);
uniform bool sandy = false; // bare earth is pale sand: see sandy_colour
uniform float beach = -9000.0; // height of the sea, where there is one with a beach

#include "res://world/region/rock_and_leaves.gdshaderinc"

varying vec3 at;
varying vec3 lies; // which way the ground itself faces

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lies = NORMAL;
}

// How level it is, 1 on the flat. The rim that hangs from a square's edge is upright, yet no cliff: it
// passes for the ground it hangs from.
float level() {
	float drawn = abs(normalize(cross(dFdx(at), dFdy(at))).y);
	return drawn < 0.05 ? normalize(lies).y : drawn;
}

void fragment() {
	vec2 uv = (at.xz + 0.5 * size + 0.5) / size;
	vec4 cover = texture(cover_map, uv);
	vec4 ground = texture(ground_map, uv);
	float broad = texture(noise_texture, at.xz * 0.0021).r;
	float fine = texture(noise_texture, at.xz * 0.011).r;
	float drift = texture(noise_texture, at.xz * 0.0047).r;
	ground.rgb *= ground.rgb;
	vec4 told = texture(tint_map, uv);
	vec3 tint = told.rgb;
	vec3 colour = ground.rgb * tint * (1.0 - 0.45 * cover.g);
	float tar = cover.a * (255.0 / 32.0) - 4.0;
	float dirt = cover.b * (255.0 / 32.0) - 4.0;
	if (sward.a > 0.0) {
		float open = smoothstep(0.6, 3.0, min(dirt, tar) + (fine - 0.5) * 2.0) * (1.0 - smoothstep(0.35, 0.8, cover.r));
		vec3 straw = mix(low_grass, sward.rgb, smoothstep(low_heights.x, low_heights.y, at.y + 60.0 * (broad - 0.5))) * (0.5 + 0.45 * broad + 0.3 * fine + 0.25 * drift);
		straw = mix(straw, straw * vec3(0.72, 0.86, 0.6), smoothstep(0.5, 0.75, drift) * 0.7);
		straw = mix(straw, vec3(0.115, 0.15, 0.035) * (0.55 + 0.5 * broad + 0.3 * fine), (1.0 - smoothstep(damp.x, damp.y, at.y + 3.0 * drift)) * 0.85);
		colour = mix(colour, straw, open * 0.92);
	}
	if (reeds > 0.0) {
		colour = mix(colour, vec3(0.07, 0.15, 0.028) * (0.5 + 0.55 * broad + 0.45 * fine), smoothstep(0.62, 0.85, told.a + (fine - 0.5) * 0.2));
	}
	if (walls > 0.0) {
		float face = 1.0 - level();
		colour = mix(colour, wall_colour(at, wall_rock.rgb, wall_rust.rgb, noise_texture), smoothstep(0.17, 0.32, face + (fine - 0.5) * 0.12));
	}
	if (alpine.x < 8999.0) {
		colour = alpine_colour(colour, at, level(), alpine.xy, alpine.zw, scree_stone, noise_texture);
	}
	if (sandy) {
		colour = sandy_colour(colour, at, noise_texture);
	}
	if (beach > -8999.0) {
		colour = beach_colour(colour, at, beach, noise_texture);
	}
	float round_about = textureLod(cover_map, uv, 3.5).r;
	float bush = smoothstep(0.08, 0.45, max(cover.r, round_about * 0.8) + (fine - 0.5) * 0.3);
	vec3 leaves = mix(texture(canopy, at.xz / canopy_tile).rgb, texture(canopy, at.xz / canopy_tile * 0.21 + 0.5).rgb, 0.5);
	colour = mix(colour, olive_leaves(leaves * canopy_tint * (0.7 + 0.6 * broad), olive), bush);
	ALBEDO = colour * macro;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
