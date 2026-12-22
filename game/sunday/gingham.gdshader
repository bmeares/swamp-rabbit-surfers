shader_type spatial;
varying vec2 fabric;
void vertex() {
	fabric = vec2(VERTEX.x+VERTEX.z*.35,VERTEX.y)*28.;
}
void fragment() {
	vec2 aa = max(fwidth(fabric),vec2(.01));
	vec2 check = smoothstep(.5-aa*.5,.5+aa*.5,abs(fract(fabric)-.5)*2.);
	check = mix(check,vec2(.5),smoothstep(.25,.7,aa));
	ALBEDO = mix(vec3(.08,.27,.54),vec3(.62,.84,.92),.5*(check.x+check.y));
	ROUGHNESS = .86;
}
