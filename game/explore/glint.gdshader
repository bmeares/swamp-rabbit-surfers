// b35 EXPLORE: the secret glint. A billboard four-ray star that keeps a readable size at distance (it grows with
// the camera distance up to max_size m) and twinkles slowly. Unshaded additive: no lights, no shadows.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.82, 0.38, 1.0);
uniform float base_size = 0.7;
uniform float grow = 0.022;
uniform float max_size = 7.0;
uniform float strength = 1.0;
varying float v_dist;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	v_dist = length(CAMERA_POSITION_WORLD - centre);
	float s = min(base_size + v_dist * grow, max_size);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX *= s;
}

void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float phase = MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.21;
	float tw = 0.7 + 0.3 * sin(TIME * 2.3 + phase) * sin(TIME * 0.9 + phase * 1.7);
	float r = length(uv);
	float rays = max(0.0, 1.0 - abs(uv.x) * 14.0) * max(0.0, 1.0 - abs(uv.y)) + max(0.0, 1.0 - abs(uv.y) * 14.0) * max(0.0, 1.0 - abs(uv.x));
	float core = exp(-r * r * 22.0) + 0.35 * exp(-r * r * 5.0);
	float a = (core + rays * 0.8 * tw) * (1.0 - smoothstep(0.7, 1.0, r)) * strength * tw;
	// up close the star steps back so the pickup itself reads
	a *= mix(0.35, 1.0, smoothstep(3.0, 12.0, v_dist));
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.97, 0.85), clamp(core, 0.0, 1.0)) * 1.25;
	ALPHA = clamp(a, 0.0, 1.0);
}
