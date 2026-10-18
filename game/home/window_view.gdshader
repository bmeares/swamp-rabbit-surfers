shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform sampler2D neighborhood : source_color, filter_linear;
void fragment() {
	ALBEDO = texture(neighborhood, SCREEN_UV).rgb;
}
