shader_type spatial;
render_mode cull_disabled;
global uniform float night;

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .82;
	EMISSION = COLOR.rgb * (1.0 - step(.5, COLOR.a)) * (.14 + 2.35 * night);
}
