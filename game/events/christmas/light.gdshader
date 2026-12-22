shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The soft light that comes out of an opened box: strongest at the box, gone at the top of the cone.
uniform vec3 tint : source_color = vec3(1., .82, .5);
uniform float power = 0.;
void fragment() {
	float side = pow(max(abs(dot(NORMAL, VIEW)), 0.), 1.6);
	ALBEDO = tint * power * side * pow(clamp(1. - UV.y, 0., 1.), 1.7) * .38;
}
