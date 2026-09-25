// Night windows, drawn as a material_overlay on box buildings and on the storefront/house/mill kits:
// a 3 m x 3.2 m world-space grid on walls (not roofs), ~60% of windows lit in warm 2700 K, seeded per
// building (UV.x on boxes, INSTANCE_ID on kits). world_builder only attaches it while `night` > 0.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;

global uniform float night;
uniform float lit_share = 0.6;
uniform float energy = 1.6;
varying vec3 wpos;
varying vec3 wnrm;
varying float seed;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	seed = UV.x * 17.0 + float(INSTANCE_ID) * 0.618;
}

void fragment() {
	if (night <= 0.0 || abs(wnrm.y) > 0.3) { discard; }
	vec2 t = normalize(vec2(-wnrm.z, wnrm.x) + vec2(1e-5));
	vec2 g = vec2(dot(wpos.xz, t) / 3.0, wpos.y / 3.2);
	vec2 f = fract(g);
	if (f.x < 0.25 || f.x > 0.75 || f.y < 0.3 || f.y > 0.78) { discard; }
	float h = fract(sin(dot(floor(g) + seed, vec2(12.9898, 78.233))) * 43758.5453);
	if (h > lit_share) { discard; }
	ALBEDO = vec3(1.0, 0.66, 0.35) * (0.55 + 0.45 * fract(h * 7.31)) * night * energy;
}
