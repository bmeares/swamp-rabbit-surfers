shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The one paint of the party. Vertex color is the color (sRGB); its alpha says what it is:
//   1.0 matte · 0.75 takes the instance's `tint` (team, kart, seat color) · 0.5 glossy · 0.25 glows · 0.1 glows and takes the tint
instance uniform vec3 tint : source_color = vec3(1.0);
instance uniform float glow = 1.0;
varying vec3 at;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float wash(vec2 p) { vec2 i = floor(p), f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() { at = VERTEX; }
void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float a = COLOR.a;
	if ((a > .6 && a < .85) || a < .17) c *= tint;
	c *= .95 + .09 * wash(at.xz * 2.3 + at.y * 1.7);
	ALBEDO = c;
	ROUGHNESS = a > .35 && a < .6 ? .28 : .82;
	SPECULAR = .35;
	RIM = .12; RIM_TINT = .6;
	if (a < .35) EMISSION = c * glow * 1.4;
}
