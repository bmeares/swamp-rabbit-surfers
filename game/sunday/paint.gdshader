shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 wp;
varying vec3 wn;
varying float finish;
uniform float evening : hint_range(0.,1.) = 0.;   // Sunday's lamps and windows: 0 by day, 1 at dusk
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float wash(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	finish = COLOR.a;
}
void fragment() {
	vec3 paint = COLOR.rgb;
	float grain = hash(floor(wp.xz * 380. + wp.y * 150.));
	float shade = .93 + .07*wn.y;
	if (finish < .2) {
		// Layers of meadow greens, with individual tufts along the trail.
		float m = wash(wp.xz*.36)+.35*wash(wp.xz*2.)+.1*wash(wp.xz*11.);
		paint *= mix(vec3(.54,.76,.85),vec3(1.15,1.02,.83),smoothstep(.3,1.,m));
	} else if (finish < .4) {
		vec2 v = UV * vec2(11.,28.);
		v.x += sin(v.y*.8)*.2 + wash(v)*.8;
		float lines = wash(v*vec2(3.7,.27))*.23 + wash(v*vec2(12.,.33))*.09;
		paint *= .81 + lines + .04*sin(v.x*6.);
	} else if (finish < .6) {
		// Dappled leaf clusters with a warm sun-facing crown.
		float m = wash(wp.xz*3.7+wp.y*2.)+.36*wash(wp.xz*10.);
		paint *= mix(vec3(.56,.74,.78),vec3(1.24,1.13,.9),smoothstep(.28,1.1,m*.75+wn.y*.31));
		shade = .84+.16*wn.y;
	} else if (finish < .7) {
		// A window somebody turns a lamp on behind, once the sun is low.
		EMISSION = vec3(.86,.47,.16) * evening * .85;
		paint = mix(paint,vec3(.80,.48,.22),evening*.7);
	} else if (finish < .8) {
		// A lamp in its own color.
		EMISSION = paint * vec3(1.05,.80,.46) * evening;
		paint = mix(paint,paint*vec3(1.,.84,.6),evening);
	} else {
		shade *= .96+.04*wash(wp.xz*47.+wp.y);
	}
	ALBEDO = paint * shade * (.97+.06*grain);
	ROUGHNESS = .77;
	SPECULAR = .28;
	RIM = .035;
	RIM_TINT = .42;
}
