shader_type spatial;
render_mode cull_disabled;
varying vec2 wall;
void vertex(){ wall=VERTEX.xy+vec2(.5); }
void fragment(){
 vec2 p=wall*vec2(2.7,1.);
 vec3 c=mix(vec3(.97,.42,.119),vec3(.96,.70,.32),p.y);
 if(distance(p,vec2(1.8,.54))<.36)c=vec3(1.,.89,.55);
 float ridge=.48+.08*sin(5.*p.x)+.035*sin(12.*p.x);
 if(p.y<ridge)c=vec3(.18,.37,.32);
 float lake=.37+.025*sin(11.*p.x);
 if(p.y<lake)c=vec3(.016,.23,.25);
 if(p.y<lake && fract(12.*p.y+sin(12.*p.x)*.24)<.18)c=vec3(.15,.53,.47);
 vec2 q=p-vec2(1.25,.36);
 if(q.y>-.09 && q.y<.052 && abs(q.x)<.37+q.y*1.3)c=vec3(.012,.054,.071);
 if(q.y>.04 && q.y<.57 && abs(q.x)<.014)c=vec3(.06,.045,.026);
 if(q.y>.09 && q.x<-.028 && q.x>-.38+.64*q.y)c=vec3(.99,.89,.6);
 if(q.y>.09 && q.x>.024 && q.x<.31-.59*q.y)c=vec3(.79,.15,.045);
 for(int i=0;i<3;i++){
  vec2 b=p-vec2(.31+.185*float(i),.72+.09*sin(float(i)*4.));
  if(abs(b.x)<.079 && abs(b.y-abs(b.x)*.45)<.011)c=vec3(.015,.048,.057);
 }
 float pigment=fract(52.982*fract(dot(floor(p*440.),vec2(.06711,.005837))));
 ALBEDO=c*(.85+.18*pigment)*smoothstep(-.16,.26,p.y);
 ROUGHNESS=.97;
}
