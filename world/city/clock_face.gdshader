shader_type spatial;
uniform float minutes;
varying vec2 face;
void vertex(){face=VERTEX.xy*2.;}
float hand(vec2 p,float a,float len,float width){
	vec2 ray=vec2(sin(a),cos(a));
	return 1.-smoothstep(width,width+.009,length(p-ray*clamp(dot(ray,p),-.095,len)));
}
void fragment(){
	float r=length(face);
	float a=atan(face.x,face.y);
	vec3 brass=vec3(.66,.39,.114);
	vec3 ink=vec3(.009,.036,.034);
	vec3 c=r>.93?ink:r>.87?brass:vec3(.93,.85,.61);
	if(r>.63 && r<.83 && abs(sin(a*6.))<.235)c=ink;
	if(r>.78 && r<.825 && abs(sin(a*30.))<.22)c=ink;
	c=mix(c,ink,max(hand(face,minutes*TAU/720.,.51,.047),hand(face,minutes*TAU/60.,.76,.026)));
	ALBEDO=r<.069?brass:c;
	EMISSION=ALBEDO*.19;
	ROUGHNESS=.43;
}
