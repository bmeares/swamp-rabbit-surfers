shader_type spatial;
render_mode cull_disabled;
uniform float cycle = 0.55;
varying float foam;
void vertex() {
	float i=INSTANCE_CUSTOM.r;
	float phase = 6.283185*i;
	float beat = smoothstep(.0,.35,cycle) * (1.-smoothstep(5.56,6.,cycle));
	float high = .82 + .64*(1.+sin(phase+cycle*2.31)) + .22*cos(phase*3.+cycle*4.);
	float t = max(.0,VERTEX.y);
	float drop = UV.x;
	if(drop>.5) {
		float arc = fract(cycle*1.83+i+drop/3.);
		VERTEX.y += .224*sin(arc*3.14159)-.411*arc*arc;
		VERTEX.xz *= 1.+1.63*arc;
	}
	VERTEX.xz += t*t*vec2(sin(phase),cos(phase))*.24;
	VERTEX.xz += vec2(sin(cycle*14.+phase+t*6.),cos(cycle*11.+phase+t*5.))*.018*t;
	VERTEX.y *= beat*high;
	foam = mix(smoothstep(.25,.96,t)*.45,1.,step(.5,drop));
}
void fragment(){
	vec3 blue = mix(vec3(.072,.567,.681),vec3(.60,.91,.97),foam);
	float shine = pow(1.-abs(dot(VIEW,NORMAL)),3.);
	ALBEDO = mix(blue,vec3(.96,1.,.93),shine*.8);
	ROUGHNESS = .19;
	EMISSION = blue*(.11+.5*foam);
}
