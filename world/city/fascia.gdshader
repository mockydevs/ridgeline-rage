shader_type spatial;
varying vec2 uv;
varying flat vec2 ends;
uniform sampler2D signs : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
#include "res://world/city/shop_distance.gdshaderinc"
void vertex(){
 street_eye=CAMERA_POSITION_WORLD;
 shop_position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float i=round(INSTANCE_CUSTOM.x);
 float aspect=length(MODEL_MATRIX[0].xyz)/length(MODEL_MATRIX[1].xyz);
 float across=VERTEX.x*aspect/6.4;
 vec2 tile=vec2(mod(i,4.),floor(i*.25));
 ends=(vec2(.005,.995)+tile.x)/4.;
 uv=(tile+vec2(.5+across,clamp(.5-VERTEX.y,.02,.98)))/vec2(4.,16.);
}
void fragment(){
 if(beyond_shop(FRAGCOORD.xy)) discard;
 ALBEDO=texture(signs,vec2(clamp(uv.x,ends.x,ends.y),uv.y)).rgb;
 ROUGHNESS=.79;
}
