shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Lawn, earth, bank and paving around the track. The vertex color says which; soft patches make it alive. COLOR.a < .5: sidewalk slabs
varying vec3 at;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float wash(vec2 p) { vec2 i = floor(p), f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; }
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float m = wash(at.xz * .13) * .45 + wash(at.xz * .5) * .35 + wash(at.xz * 3.) * .2;
	if (COLOR.a > .5) c *= mix(vec3(.80, .84, .82), vec3(1.16, 1.12, 1.02), m);
	else {
		vec2 q = at.xz / 1.6, w = fwidth(q);
		vec2 e = abs(fract(q) - .5);
		float near = 1. - smoothstep(.1, .4, max(w.x, w.y));
		c *= mix(1., .93 + .13 * hash(floor(q)), near) * (1. - .2 * near * smoothstep(.485 - max(w.x, w.y), .485, max(e.x, e.y)));
		c *= .95 + .1 * m;
	}
	ALBEDO = c; ROUGHNESS = .95; SPECULAR = .12;
}
