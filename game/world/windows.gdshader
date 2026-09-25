// Night windows, drawn as a material_overlay on box buildings and on the storefront/house/mill kits:
// a 3 m x 3.2 m world-space grid on walls (not roofs), ~60% of windows lit in warm 2700 K, seeded per
// building (UV.x on boxes, INSTANCE_ID on kits). world_builder only attaches it while `night` > 0.
// Anti-aliased: the wall axis comes from the flat face normal (screen derivatives), not the interpolated
// vertex normal (on smooth-shaded kits the old dot(world xz, normal tangent) swung by metres per pixel and
// made zebra moire); the window pulse is box-filtered over the pixel footprint, and once a cell shrinks
// under a few pixels the per-window lit/unlit pattern fades to its average: a soft even glow in the distance.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

global uniform float night;
uniform float lit_share = 0.6;
uniform float energy = 1.6;
varying vec3 wpos;
varying float seed;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	seed = UV.x * 17.0 + float(INSTANCE_ID) * 0.618;
}

// integral of a unit-period pulse that is 1 on [a, b] from 0 to x
float ipulse(float x, float a, float b) {
	return floor(x) * (b - a) + clamp(fract(x), a, b) - a;
}

// fraction of the footprint [x - w/2, x + w/2] inside the pulse
float fpulse(float x, float w, float a, float b) {
	w = max(w, 1e-4);
	return (ipulse(x + 0.5 * w, a, b) - ipulse(x - 0.5 * w, a, b)) / w;
}

void fragment() {
	vec3 fn = normalize(cross(dFdx(wpos), dFdy(wpos)));
	if (night <= 0.0 || abs(fn.y) > 0.3) { discard; }
	float along = abs(fn.x) > abs(fn.z) ? wpos.z : wpos.x;  // the wall's own horizontal axis, no big-number lever
	vec2 g = vec2(along / 3.0, wpos.y / 3.2);
	vec2 w = fwidth(g);
	float cov = fpulse(g.x, w.x, 0.25, 0.75) * fpulse(g.y, w.y, 0.3, 0.78);
	float h = fract(sin(dot(floor(g) + seed, vec2(12.9898, 78.233))) * 43758.5453);
	float cell = step(h, lit_share) * (0.55 + 0.45 * fract(h * 7.31));
	float avg = lit_share * 0.775;                       // mean of the lit pattern
	float far = smoothstep(0.12, 0.45, max(w.x, w.y));   // cells under ~8 px: average
	float v = mix(cell * cov, avg * 0.24, far);                // 0.24 = window area share of a cell
	ALBEDO = vec3(1.0, 0.66, 0.35) * v * night * energy;
}
