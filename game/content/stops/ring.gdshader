shader_type spatial;
// The batting ring: a wide thin circle closes round the spot where the ball will be, and glows when it is time.
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, depth_test_disabled;
uniform float open : hint_range(0, 1) = 1.0;
uniform float lit : hint_range(0, 1) = 0.0;
void fragment() {
	float r = length(UV - .5) * 3.4;
	float w = fwidth(r) * 1.2;
	float still = 1.0 - smoothstep(.030, .030 + w, abs(r - .42));
	float closing = 1.0 - smoothstep(.022, .022 + w, abs(r - (.42 + open * 1.15)));
	float fill = (1.0 - smoothstep(.40, .42, r)) * mix(.10, .34, lit);
	ALBEDO = mix(vec3(1.0, .95, .84), vec3(1.0, .70, .12), lit);
	ALPHA = clamp(max(max(still, closing * (1.0 - open * .55)), fill), 0.0, .96);
}
