// The soft light around each bulb of the string, once they are on. One quad per bulb, always turned to whoever looks.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
global uniform float night;
instance uniform float lit = 0.;
varying float on;

void vertex() {
	vec4 at = MODEL_MATRIX[3];
	float order = fract(sin(floor(at.x * 2.3) * 12.99 + floor(at.z * 2.3) * 4.1) * 43.7);
	on = max(night, smoothstep(order * .7, order * .7 + .3, lit));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], at);
	VERTEX *= step(.01, on);
}

void fragment() {
	float d = length(UV - .5) * 2.;
	float soft = pow(max(0., 1. - d), 2.4);
	ALBEDO = vec3(1., .62, .24) * soft * .55 * on;
}
