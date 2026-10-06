// b35 EXPLORE: a soft vertical shaft of light over an ear or a revealed secret, seen from across a park. It fades
// toward the top and when the camera is close (the pickup is the point by then).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.35, 1.0);
uniform float strength = 0.32;
varying float v_dist;

void vertex() {
	v_dist = length(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
}

void fragment() {
	float up = 1.0 - UV.y;   // CylinderMesh: UV.y 0 at the top
	float edge = pow(abs(dot(NORMAL, VIEW)), 2.0);
	float a = strength * pow(1.0 - up, 1.6) * edge * smoothstep(10.0, 40.0, v_dist) * (0.85 + 0.15 * sin(TIME * 1.3));
	ALBEDO = tint.rgb * 1.2;
	ALPHA = clamp(a, 0.0, 1.0);
}
