shader_type spatial;
render_mode cull_disabled;
uniform bool cascade;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	if (cascade) VERTEX.z += .03*sin(VERTEX.x*14.+TIME*4.);
}
void fragment() {
	vec2 q = wp.xz;
	float phase = q.y*11.-TIME*2.8+sin(q.x*3.+q.y*2.+TIME);
	float r = sin(phase) + sin(q.x*5.+phase*.4) + sin(q.x*16.+q.y*19.+TIME*.7)*.35;
	vec3 col = mix(vec3(.026,.26,.32),vec3(.125,.62,.55),UV.x*.8+r*.08);
	if (cascade) {
		float streak = sin(wp.x*45.+sin(UV.y*8.-TIME*3.))*sin(wp.x*27.-UV.y*3.);
		float falls = smoothstep(.48,.9,sin(UV.y*26.-TIME*6.+sin(wp.x*11.))*.4+streak);
		col = mix(vec3(.22,.67,.70),vec3(.9,1.,.98),clamp(UV.y*.58+streak*.25+falls*.41,0.,1.));
	} else {
		col += smoothstep(1.84,2.26,r)*vec3(.43,.58,.56);
		col += smoothstep(.90,.96,UV.x)*.28;
	}
	ALBEDO = col;
	EMISSION = col*.13;
	ROUGHNESS = .32;
}
