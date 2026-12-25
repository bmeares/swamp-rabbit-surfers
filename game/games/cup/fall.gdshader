shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// Falling water. UV = metres across, metres down
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float wash(vec2 p) { vec2 i = floor(p), f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	float t = TIME;
	float a = wash(vec2(UV.x * 2.4, UV.y * .55 - t * 2.6));
	float b = wash(vec2(UV.x * 5.5 + 7., UV.y * 1.1 - t * 4.2));
	float s = smoothstep(.36, .72, a * .62 + b * .38 + .16 * smoothstep(.6, 2.2, UV.y));
	ALBEDO = mix(vec3(.13, .42, .47), vec3(.86, .94, .95), s);
	EMISSION = ALBEDO * .12;
	ROUGHNESS = .35; SPECULAR = .3;
}
