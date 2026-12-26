shader_type spatial;
render_mode cull_disabled;
#include "res://world/city/shop_distance.gdshaderinc"

void vertex(){
 street_eye=CAMERA_POSITION_WORLD;
	shop_position = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
void fragment(){
	float d = distance(shop_position,street_eye);
	float mask = street_dither(FRAGCOORD.xy);
	// Start just behind the last row of shelves to keep the transition closed.
	if (d < 53. + 10.*mask) discard;
	float span = UV2.x;
	float bays = max(1.,floor((span-.8)/2.9));
	float unit = (UV.x-.4)*bays/(span-.8);
	float u = fract(unit);
	float y = UV.y;
	float storey = fract((y-3.8)/3.2);
	float shade = fract(floor(unit)*.371 + COLOR.a*77.);
	vec3 wall = mix(vec3(.55,.46,.32),vec3(.74,.69,.57),COLOR.a);
	bool shop = y<3.8;
	vec3 c = shop ? COLOR.rgb : wall;
	bool inside = UV.x>.4 && UV.x<span-.4;
	bool pane = shop ? y>.06 && y<2.48 && abs(u-.5)<.44 : storey>.24 && storey<.76 && abs(u-.5)<.34 && y<UV2.y;
	if(inside && pane) c=mix(vec3(.022,.034,.04),vec3(.125,.156,.17),shade);
	if(d < 245.+10.*mask){
		if(inside && pane){
			if(shop && shade>.54) c=vec3(.25,.166,.089)*(.65+.35*step(.08,fract(y*2.1)));
			if(abs(u-.5)<.018 || (!shop && abs(storey-.58)<.016)) c*=.36;
		}
		if(shop && y>3.08 && y<3.72) c=mix(COLOR.rgb*.55,vec3(.84,.72,.45),.55*step(.52,fract(unit*11.))*step(abs(y-3.42),.14));
		if(!shop && storey<.075) c*=.64;
	}
	if(y<0.) c=vec3(.24,.177,.117);
	ALBEDO=c;
	ROUGHNESS=.86;
}
