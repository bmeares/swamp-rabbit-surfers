// Small paper sparks: a star, a heart, a drop or a round dot, always facing the camera.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform int shape = 0;
void vertex() {
	float k = length(MODEL_MATRIX[0].xyz);
	float a = float(INSTANCE_ID) * 1.7;
	mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	if (shape == 1 || shape == 2) turn = mat2(1.);
	VERTEX.xy = turn * VERTEX.xy;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * k, INV_VIEW_MATRIX[1] * k, INV_VIEW_MATRIX[2] * k, MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = (UV - .5) * vec2(2., -2.);
	float d;
	if (shape == 0) {
		float a = atan(p.x, p.y);
		d = length(p) * (1. + .42 * cos(a * 5.)) - .62;
	} else if (shape == 1) {
		vec2 q = p * 1.25 + vec2(0., .12);
		d = q.x * q.x + pow(q.y - .62 * sqrt(abs(q.x)), 2.) - .72;
	} else if (shape == 2) {
		d = length(vec2(p.x * (1.2 + p.y * .9), p.y)) - .62;
	} else d = length(p) - .8;
	float aa = fwidth(d);
	ALBEDO = COLOR.rgb;
	ALPHA = smoothstep(aa, -aa, d) * COLOR.a;
}
