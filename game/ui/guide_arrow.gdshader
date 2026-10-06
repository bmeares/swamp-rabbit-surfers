// b33 road guidance arrows (ui/mission_guide.gd): one flat quad per arrow, a chevron drawn as a distance field so its
// edges are anti-aliased at any distance (the old hard-edged polygon shimmered as the camera moved), with a soft halo
// and a slow brightness wave that flows along the route toward the goal. INSTANCE_CUSTOM: r = opacity (the guide fades
// arrows in and out instead of popping them), g = the arrow's arc length along the route (wave phase).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(0.38, 0.88, 0.93);
uniform vec3 core : source_color = vec3(0.86, 0.99, 1.0);
uniform float flow_speed = 1.4;
varying vec2 lp;
varying float alpha;
varying float phase;

void vertex() {
	lp = vec2(VERTEX.x, -VERTEX.z) / 1.6;  // quad +-1.6 m -> +-1; +y = forward (the quad's -Z)
	alpha = INSTANCE_CUSTOM.r;
	phase = INSTANCE_CUSTOM.g;
}

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

void fragment() {
	// b33 QA: a longer chevron (1.5 m deep instead of 1.2) so it still reads as an arrow at a rider's grazing view
	vec2 tip = vec2(0.0, 0.6);
	float d = min(seg(lp, vec2(-0.58, -0.36), tip), seg(lp, vec2(0.58, -0.36), tip)) - 0.17;
	float aa = max(fwidth(d), 1e-4);
	float body = 1.0 - smoothstep(-aa, aa, d);
	float edge = 1.0 - smoothstep(0.7, 0.98, max(abs(lp.x), abs(lp.y)));  // the halo never reaches the quad's edge
	float halo = exp(-max(d, 0.0) * 9.0) * 0.32 * (1.0 - body) * edge;
	float inner = 1.0 - smoothstep(-0.12, -0.02, d);  // a lighter core line down the stroke
	float wave = 0.5 + 0.5 * sin(TIME * flow_speed - phase * 0.35);
	float glow = 0.82 + 0.18 * wave;
	ALBEDO = mix(color, core, inner * 0.6) * glow;
	ALPHA = clamp(body * 0.92 + halo * (0.7 + 0.3 * wave), 0.0, 1.0) * alpha;
}
