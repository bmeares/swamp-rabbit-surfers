shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

void fragment() {
 float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);
 ALBEDO = vec3(0.45, 0.84, 0.96);
 EMISSION = ALBEDO * 0.35;
 ALPHA = 0.025 + rim * 0.34;
}
