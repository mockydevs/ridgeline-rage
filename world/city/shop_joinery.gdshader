shader_type spatial;
render_mode cull_disabled;
uniform bool glazed = false;
varying vec3 local;
#include "res://world/city/shop_distance.gdshaderinc"
void vertex(){
 street_eye=CAMERA_POSITION_WORLD;
 shop_position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 local=VERTEX;
}
void fragment(){
 if(beyond_shop(FRAGCOORD.xy)) discard;
 vec3 tint=COLOR.rgb;
 // Blue panes take a sharp reflection, painted steel and timber stay matte.
 float pane=glazed && abs(local.z-.085)<.005 && tint.b>tint.r*1.65 ? 1. : 0.;
 float grime=(1.-smoothstep(.0,.4,local.y))*.28;
 float grain=fract(52.982*fract(dot(floor(local.xy*230.),vec2(.06711,.005837))));
 ALBEDO=tint*(.94+.1*grain-grime);
 // Morning bounce on timber, warm strips under the lintels and reflected sky on glass.
 float depth=smoothstep(.03,1.25,-local.z);
 float light=step(.95,tint.r)*step(.78,tint.g)*step(2.36,local.y);
 vec3 sky=vec3(.06,.106,.148)*smoothstep(.08,.47,reflect(-VIEW,NORMAL).y+local.y*.13);
 EMISSION=sky*pane+vec3(1.,.67,.32)*(tint*depth*.37+vec3(light*1.8));
 METALLIC=.32*pane;
 ROUGHNESS=mix(.65,.135,pane);
 SPECULAR=.5+.39*pane;
}
