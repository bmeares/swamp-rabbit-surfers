shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The cup's scenery and karts. Vertex color is the color (sRGB), its alpha is the stuff:
//   1.0 matte · .9 brick · .8 rough stone · .75 takes `tint` · .5 glossy · .25 glows
instance uniform vec3 tint : source_color = vec3(1.0);
uniform float night = 0.;          // 1: lit windows and lamps shine
varying vec3 at;
varying vec3 up;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float wash(vec2 p) { vec2 i = floor(p), f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; up = mat3(MODEL_MATRIX) * NORMAL; }
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float a = COLOR.a;
	ROUGHNESS = .85; SPECULAR = .3;
	if (a > .85 && a < .95) {                 // courses of brick, gone before they could flicker
		float u = abs(up.x) > abs(up.z) ? at.z : at.x;
		vec2 q = vec2(u / .5, at.y / .2);
		q.x += .5 * mod(floor(q.y), 2.);
		vec2 w = fwidth(q);
		float near = 1. - smoothstep(.12, .5, max(w.x, w.y));
		vec2 e = abs(fract(q) - .5);
		float joint = max(smoothstep(.46 - w.x, .46 + w.x, e.x), smoothstep(.42 - w.y, .42 + w.y, e.y));
		c *= mix(1., .86 + .26 * hash(floor(q)), near);
		c = mix(c, c * 1.25 + .035, joint * near * .55);
	} else if (a > .77 && a < .85) {          // field stone
		vec2 q = (abs(up.y) > .7 ? at.xz : vec2(at.x + at.z, at.y)) * vec2(1.5, 2.4);
		q.x += .5 * mod(floor(q.y), 2.);
		vec2 w = fwidth(q);
		float near = 1. - smoothstep(.15, .6, max(w.x, w.y));
		vec2 e = abs(fract(q + .12 * (wash(q * 2.) - .5)) - .5);
		c *= mix(1., (.8 + .36 * hash(floor(q))) * (1. - .35 * smoothstep(.36, .5, max(e.x, e.y))), near);
	} else if (a > .6 && a < .77) { c *= tint; ROUGHNESS = .42; }
	else if (a > .35 && a < .6) ROUGHNESS = .25;
	else if (a < .35) EMISSION = c * mix(.12, 1.05, night);
	c *= .94 + .11 * wash(at.xz * 1.1 + at.y * .9);
	ALBEDO = c;
	RIM = .1; RIM_TINT = .6;
}
