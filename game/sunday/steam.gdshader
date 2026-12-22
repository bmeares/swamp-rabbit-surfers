shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Two thin curls over a cup of tea, always turned to whoever looks.
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], vec4(0., 1., 0., 0.), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float up = 1. - UV.y;
	float clock = TIME * .7 + NODE_POSITION_WORLD.x * 3.;
	float bend = sin(up * 7. - clock * 2.2) * .13 * up;
	float a = smoothstep(.16, .0, abs(UV.x - .38 - bend));
	float b = smoothstep(.13, .0, abs(UV.x - .62 - bend * 1.4 - .03 * sin(clock * 3.)));
	float fade = smoothstep(.0, .22, up) * smoothstep(1., .3, up);
	ALBEDO = vec3(1., .98, .94);
	ALPHA = (a + b * .7) * fade * .3;
}
