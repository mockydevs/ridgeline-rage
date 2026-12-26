shader_type spatial;
varying vec2 uv;
uniform sampler2D signs : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
void vertex(){
 float i=round(INSTANCE_CUSTOM.x);
 vec2 tile=vec2(mod(i,4.),floor(i*.25));
 uv=(tile+clamp(vec2(.5+VERTEX.x,.5-VERTEX.y),vec2(.004,.02),vec2(.996,.98)))/vec2(4.,16.);
}
void fragment(){
 ALBEDO=texture(signs,uv).rgb;
 ROUGHNESS=.79;
}
