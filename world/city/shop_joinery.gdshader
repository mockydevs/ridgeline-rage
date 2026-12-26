shader_type spatial;
render_mode cull_disabled;
varying vec3 local;
void vertex(){
 local=VERTEX;
}
void fragment(){
 vec3 tint=COLOR.rgb;
 // Blue panes take a sharp reflection, painted steel and timber stay matte.
 float pane=step(tint.r*1.65,tint.b)*step(tint.r*1.3,tint.g);
 float grime=(1.-smoothstep(.0,.4,local.y))*.28;
 float grain=fract(52.982*fract(dot(floor(local.xy*230.),vec2(.06711,.005837))));
 ALBEDO=tint*(.94+.1*grain-grime);
 METALLIC=.32*pane;
 ROUGHNESS=mix(.65,.135,pane);
 SPECULAR=.5+.39*pane;
}
