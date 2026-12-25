shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
// Soft billboarded radial glow for fireflies and fountain sparkles (2 tris per instance in MultiMesh).
void vertex() {
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * scale.x, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * scale.y, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * scale.z, 0.0),
		MODEL_MATRIX[3]
	);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r2 = dot(p, p);
	if (r2 > 1.0) discard;
	float halo = exp(-r2 * 5.2) * (1.0 - r2);
	float core = exp(-r2 * 24.0);
	ALBEDO = COLOR.rgb * (halo * 0.78 + core * 1.35) + vec3(1.0, 0.98, 0.85) * core * 0.65;
}
