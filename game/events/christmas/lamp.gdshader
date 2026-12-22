// The little lamps in garlands, lanterns and stars. They shine in the color of their corners, by day and by night.
shader_type spatial;
render_mode specular_disabled;
void fragment() {
	vec3 light = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = light;
	EMISSION = light * vec3(1.35, 1.0, 0.62);
	ROUGHNESS = 0.6;
}
