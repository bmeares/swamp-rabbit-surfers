// A ring that runs out over calm water, with a second one behind it.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never, specular_disabled;
instance uniform float age = 1.;        // 0 just born, 1 gone
instance uniform float strength = 1.;

varying flat float thin;                 // a large ring is no thicker than a small one

void vertex() {
	NORMAL = vec3(0., 1., 0.);
	thin = clamp(2.0 / length(MODEL_MATRIX[0].xyz), .35, 1.);
}

void fragment() {
	float d = length(UV - .5) * 2.;
	float r = mix(.10, .93, 1. - (1. - age) * (1. - age));
	float w = mix(.10, .040, age) * thin;
	float ring = smoothstep(w, 0., abs(d - r)) + smoothstep(w * .8, 0., abs(d - r * .58)) * .5 * smoothstep(.10, .3, age);
	ALBEDO = vec3(.93, .97, .96);
	ALPHA = clamp(ring * (1. - age) * strength * .72, 0., 1.);
	ROUGHNESS = 1.;
}
