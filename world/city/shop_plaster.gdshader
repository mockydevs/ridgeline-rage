shader_type spatial;
render_mode cull_disabled;
varying vec3 pos;
varying float height;
varying vec3 paint;
#include "res://world/city/shop_distance.gdshaderinc"
void vertex(){
 street_eye=CAMERA_POSITION_WORLD;
 shop_position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 height=(VERTEX.y+.5)*length(MODEL_MATRIX[1].xyz);
 paint=COLOR.rgb;
}
float hash(vec2 p){return fract(52.982*fract(dot(p,vec2(.06711,.005837))));}
float grain(vec2 p){
 vec2 i=floor(p), f=smoothstep(vec2(0.),vec2(1.),fract(p));
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void fragment(){
 if(beyond_shop(FRAGCOORD.xy)) discard;
 vec2 p=vec2(pos.x+pos.z,pos.y);
 float damp=grain(p*vec2(6.,1.4))*.44+grain(p*2.)*.5;
 float foot=1.-smoothstep(.02,.12+damp*.59,height);
 float grit=grain(p*80.);
 float aged=smoothstep(.61,.76,grain(p*1.34)*.84+grit*.16);
 float drip=pow(grain(p*vec2(27.,1.2)),4.)*(1.-smoothstep(.05,.74,mod(.76-height,3.2)));
 vec3 base=mix(paint,vec3(.72,.57,.39),.16*aged);
 float flakes=step(.82,grain(p*13.)*.69+grit*.31)*step(.57,damp);
 base=mix(base,vec3(.32,.245,.18),flakes*.78);
 ALBEDO=mix(base,vec3(.29,.105,.046),foot*.42)*(.89+.12*grit+.08*damp)*(1.-.45*drip);
 ROUGHNESS=.92;
}
