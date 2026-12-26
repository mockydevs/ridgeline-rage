shader_type spatial;
varying vec2 metres;
varying float seed;
void vertex(){
	metres=(VERTEX.xy+vec2(.5))*vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
	seed=INSTANCE_CUSTOM.x;
}
void fragment(){
	vec2 unit=metres/vec2(1.32,3.2);
	vec2 f=fract(unit);
	float room=fract(dot(floor(unit),vec2(.3147,.732))+seed*.171);
	vec3 base=COLOR.rgb;
	float sky=clamp(reflect(-VIEW,NORMAL).y*.87+.33,.0,1.);
	vec3 glass=mix(vec3(.017,.049,.061),vec3(.12,.25,.32),sky);
	if(room<.33) glass=mix(glass,vec3(.28,.25,.205),.54+.06*sin(f.y*163.));
	if(room>.78) glass*=.45;
	float frame=step(.026,abs(f.x-.5))*step(.024,f.x)*step(.012,abs(f.y-.65));
	float opening=step(.22,f.y)*step(f.y,.81);
	float edge=smoothstep(.0,.027,abs(f.y-.8));
	ALBEDO=mix(base*(.88+.12*edge),mix(vec3(.035,.049,.047),glass,frame)*(.78+.22*edge),opening);
	ROUGHNESS=mix(.84,.225,opening*frame);
	METALLIC=.21*opening*frame;
}
