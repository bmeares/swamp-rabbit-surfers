shader_type spatial;
render_mode diffuse_burley;
// Lawn, dirt, plank and paving for flat party grounds. No textures: two tones, soft patches, optional mowing stripes.
uniform vec3 a : source_color = vec3(.42, .62, .27);
uniform vec3 b : source_color = vec3(.52, .70, .33);
uniform float stripes = 0.0;      // m per stripe, 0 = none
uniform float grain = 1.0;
varying vec3 at;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float wash(vec2 p) { vec2 i = floor(p), f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; }
void fragment() {
	float m = wash(at.xz * .35) * .6 + wash(at.xz * 1.7) * .3 + wash(at.xz * 9.) * .18 * grain;
	if (stripes > 0.) m = m * .45 + .5 * smoothstep(.46, .54, abs(fract(at.x / stripes * .5) - .5) * 2.);
	vec3 c = mix(a, b, clamp(m, 0., 1.));
	ALBEDO = mix(vec3(dot(c, vec3(.3, .6, .1))), c, .86) * .8;      // the sun is strong: keeps lawns from going neon
	ROUGHNESS = .95; SPECULAR = .1;
}
