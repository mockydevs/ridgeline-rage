// The far level of every plant: one card turned to face the camera, so there are no crossed
// planes to show as seams. Shared by each kind's own far mesh and the field's merged cards.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley;

#include "res://world/plants/plant_wind.gdshaderinc"
#include "res://world/plants/plant_level.gdshaderinc"

const int SLOTS = 88;
const float SHEET_CELLS = 8.0; // side by side; a mesh of one kind counts its rows in eighths too
const float SHEET_ROWS = 11.0;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float translucency = 0.4;
uniform float coverage_boost = 0.45;
uniform float bleached = 0.0;
uniform float olive = 0.0;
uniform vec3 soil_colour : source_color = vec3(0.50, 0.36, 0.25);
uniform vec4 boxes[SLOTS]; // half width, bottom, top, depth radius
uniform vec4 extras[SLOTS]; // shrink start, shrink end, soil blend height, first other crown shape

varying vec3 card_normal;
varying float soil_height;

varying flat vec2 plant_spot;

void vertex() {
	plant_spot = MODEL_MATRIX[3].xz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float wide = length(MODEL_MATRIX[0].xyz);
	float size = length(MODEL_MATRIX[1].xyz);
	// Merged cards are a unit square and name their kind in the fourth custom value.
	bool merged = INSTANCE_CUSTOM.a > 0.5;
	int slot = merged ? int(INSTANCE_CUSTOM.a + 0.5) - 1
			: int(floor(UV.x * SHEET_CELLS)) + int(SHEET_CELLS) * int(floor(UV.y * SHEET_CELLS));
	slot = clamp(slot, 0, SLOTS - 1);
	vec2 local = merged ? UV : fract(UV * SHEET_CELLS);
	// Some kinds have two more crown shapes; where the plant stands picks one.
	float first = extras[slot].w;
	if (first > 0.5) {
		int pick = int(fract(origin.x * 0.367 + origin.z * 0.593) * 3.0);
		if (pick > 0) {
			slot = clamp(int(first + 0.5) + pick - 1, 0, SLOTS - 1);
		}
	}
	vec4 box = boxes[slot];
	vec4 extra = extras[slot];
	vec2 corner = UV2;
	UV = (vec2(float(slot % int(SHEET_CELLS)), float(slot / int(SHEET_CELLS)))
			+ clamp(local, vec2(0.002), vec2(0.998))) / vec2(SHEET_CELLS, SHEET_ROWS);
	float x = corner.x * box.x;
	float y = corner.y > 0.0 ? box.z : box.y;
	// Far tufts of grass close up into one low sward; else each is a ball of its own.
	if (extra.z > 0.0) {
		float away = smoothstep(35.0, 80.0, distance(CAMERA_POSITION_WORLD.xz, origin.xz));
		x *= 1.0 + 0.7 * away;
		y *= 1.0 - 0.3 * away;
	}
	// Half the plants are mirrored, so neighbours of a kind do not repeat.
	float mirror = fract(origin.x * 0.73 + origin.z * 0.41) < 0.5 ? -1.0 : 1.0;
	vec3 middle = origin + vec3(0.0, box.z * 0.5 * size, 0.0);
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - middle);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_camera));
	vec3 up = normalize(cross(to_camera, right));
	float shrink = 1.0;
	if (extra.y > 0.0) {
		shrink = 1.0 - smoothstep(extra.x, extra.y, distance(CAMERA_POSITION_WORLD.xz, origin.xz));
	}
	// Brought forward a little so that a slope behind does not cut into the card.
	vec3 offset = (right * x * wide * mirror + up * y * size + to_camera * box.w * 0.4 * wide) * shrink;
	VERTEX = plant_to_local(offset, MODEL_MATRIX);
	if (plant_out_of_level(origin, MAIN_CAM_INV_VIEW_MATRIX[3].xyz)) {
		VERTEX = vec3(0.0);
	}
	// A rounded normal lights the flat card like the mass of leaves it stands for.
	card_normal = normalize(right * corner.x * mirror * 0.75 + up * (corner.y > 0.0 ? 0.6 : -0.2)
			+ to_camera * 0.55 + vec3(0.0, 0.55, 0.0));
	plant_tint = vec4(INSTANCE_CUSTOM.rgb, merged ? 0.0 : INSTANCE_CUSTOM.a);
	plant_height = y * size;
	soil_height = extra.z;
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(card_normal, 0.0)).xyz);
	vec4 texel = texture(albedo_texture, UV);
	vec2 texels = UV * vec2(textureSize(albedo_texture, 0));
	vec2 dx = dFdx(texels);
	vec2 dy = dFdy(texels);
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	ALPHA = texel.a * (1.0 + mip * coverage_boost);
	// Where a thin crown has run together in the small pictures, as many of its cells stay as there were leaves:
	// it is seen through still, and not a solid urn. The cells lie fast on the plant, so nothing flickers.
	vec2 cell = floor(texels / exp2(floor(mip)));
	float pick = fract(52.9829189 * fract(dot(cell, vec2(0.06711056, 0.00583715))));
	float thin = smoothstep(0.75, 0.35, texel.a) * smoothstep(0.5, 1.5, mip);
	ALPHA_SCISSOR_THRESHOLD = mix(0.45, 0.25 + 0.75 * pick, thin);
	vec3 colour = plant_colour(texel.rgb, plant_tint, plant_height);
	float straw = plant_straw(colour, bleached);
	colour = plant_bleached(colour, straw);
	colour = plant_meadow(colour, straw, plant_height, plant_patch(plant_spot));
	colour = plant_olive(colour, olive);
	if (soil_height > 0.0) {
		vec3 foot = mix(soil_colour, vec3(0.26, 0.235, 0.12), bleached * 0.75);
		colour = mix(foot, colour, 0.45 + 0.55 * smoothstep(0.0, soil_height, plant_height));
	}
	ALBEDO = colour;
	BACKLIGHT = colour * mix(vec3(1.15, 1.0, 0.7), vec3(0.75, 0.7, 0.5), straw) * translucency;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}
