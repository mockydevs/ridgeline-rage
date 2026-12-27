// The riders of the boda bodas: faces, skins, clothes, shoes and hair from one picture atlas, made
// by assets/boda/source/folk.py. Vertex colour: rgb ambient shade, a dust. UV2.x: what it is (0 cloth,
// 1 skin, 2 shoe, 3 leather or padding, 4 eye, 5 waistcoat, 6 hair).
// CUSTOM0: r is how far a point of the driver is above his
// seat, 0 at the hips to 1 at the head, hands 0; g the same for the passenger. See README.md. `sway`
// moves them by so much: the metres a head goes to the right, back and up (the traffic uses it).
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D colour_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float vest_shift = 0.0;
uniform float fill = 0.0; // a little light of their own, for those under a roof
uniform vec3 dust_colour : source_color = vec3(0.55, 0.36, 0.22);

instance uniform vec4 sway : instance_index(1) = vec4(0.0); // 0 is the lamps, on the same mesh

varying flat int kind;

void vertex() {
	kind = int(UV2.x + 0.5);
	float high = max(CUSTOM0.r, CUSTOM0.g);
	VERTEX += vec3(sway.x, 0.0, sway.y) * high + vec3(0.0, sway.z * step(0.001, high), 0.0);
	if (kind == 5) {
		UV.x += vest_shift;
	}
}

void fragment() {
	vec4 picture = texture(colour_map, UV);
	// shoes are wiped: dusted as the rest is, dark leather reads as a bare foot
	float mud = COLOR.a * (kind == 2 ? 0.15 : 0.7);
	ALBEDO = mix(picture.rgb * COLOR.rgb, dust_colour * COLOR.rgb, mud);
	float rough[7] = float[](0.9, 0.55, 0.6, 0.64, 0.15, 0.7, 0.75);
	ROUGHNESS = rough[kind];
	SPECULAR = kind == 0 || kind == 6 ? 0.25 : 0.5;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	EMISSION = ALBEDO * fill;
	ALPHA = picture.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
}
