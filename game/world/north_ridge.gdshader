shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

void fragment() {
	ALBEDO = COLOR.rgb;
}
