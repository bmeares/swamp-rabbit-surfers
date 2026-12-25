shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Tina's play yard: one paint for everything (assets-src/room_to_grow/build.py). Vertex color is the color (sRGB), its alpha the finish:
//   1.0 wood and cloth, matte · 0.8 leaves · 0.65 loose sand, chips and soil · 0.5 glossy paint and brass
varying vec3 at;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float wash(vec2 p) { vec2 i = floor(p), f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	at = VERTEX;
	if (COLOR.a > .72 && COLOR.a < .9)   // leaves stir a little, more the higher they are
		VERTEX.xz += vec2(sin(TIME * 1.3 + at.x * 5.), cos(TIME * 1.1 + at.z * 5.)) * .012 * clamp(at.y, 0., 1.2);
}
void fragment() {
	if (!(dot(NORMAL, NORMAL) > .5)) NORMAL = VIEW;   // two faces meeting back to back: never an undefined light
	vec3 c = pow(max(COLOR.rgb, vec3(0.)), vec3(2.2));   // at an edge the color can run below nothing
	float a = COLOR.a;
	bool loose = a > .58 && a < .72;
	float brush = wash(at.xz * 2.3 + at.y * 1.7) * .7 + wash(at.xy * 9. + at.z * 4.) * .3;
	c *= .94 + .12 * brush;
	if (loose) c *= .86 + .26 * wash(at.xz * 19.) * (.5 + .5 * wash(at.xz * 47.));
	ALBEDO = c;
	ROUGHNESS = a < .58 ? .34 : .85;
	SPECULAR = a < .58 ? .4 : .2;
	RIM = loose ? 0. : .12; RIM_TINT = .6;
}
