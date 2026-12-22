// A soft patch of light on the ground: the wheel stand she is about to use, the bike that waits for her.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
instance uniform float shown = 1.;
instance uniform vec2 size = vec2(1., 2.2);
void fragment() {
	vec2 p = (UV - .5) * size;
	vec2 q = abs(p) - size * .5 + .30;
	float d = length(max(q, 0.)) + min(max(q.x, q.y), 0.) - .30 + .10;
	float line = smoothstep(.055, .02, abs(d + .02));
	float fill = smoothstep(.02, -.30, d) * .20 + smoothstep(.10, -.02, d) * .10;
	float breath = .86 + .14 * sin(TIME * 2.6);
	ALBEDO = vec3(1., .87, .55);
	ALPHA = clamp(line * .78 + fill, 0., 1.) * shown * breath;
}
