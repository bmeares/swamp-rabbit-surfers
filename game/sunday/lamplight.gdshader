shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The warm round pool a street lamp leaves on the path. It fades with the distance as everything else does in the haze.
uniform float evening : hint_range(0.,1.) = 0.;
void fragment() {
	float r = clamp(1. - length(UV - .5) * 2., 0., 1.);
	float haze = 1. - smoothstep(17., 50., -VERTEX.z);
	ALBEDO = vec3(1., .66, .27) * r * r * .6 * evening * haze;
}
