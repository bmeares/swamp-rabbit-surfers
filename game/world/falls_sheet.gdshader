// Reedy Falls cascade sheets (PS2 style, no textures, no depth/screen reads, one alpha pass).
// Mesh UV: x = 0..1 across the lane, y = 0..1 along the flow. The lip is at y = 0.22, the base at y = 0.72.
// White scrolling streaks over the face, a bright foam line at the lip, a churn band at the base, soft ends.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform vec3 water_col : source_color = vec3(0.55, 0.68, 0.66);
uniform vec3 foam_col : source_color = vec3(0.93, 0.96, 0.96);
uniform float flow_speed = 2.4;
uniform float lanes = 14.0;
global uniform float night;

float h1(float n) { return fract(sin(n * 91.3458) * 47453.5453); }

void fragment() {
	float t = UV.y;
	float lane = floor(UV.x * lanes);
	float sp = flow_speed * (0.7 + 0.6 * h1(lane));
	float face = smoothstep(0.20, 0.26, t) * (1.0 - smoothstep(0.70, 0.76, t));
	float band = fract(t * 5.0 - TIME * sp * 0.35 + h1(lane + 3.0) * 9.0);
	float streak = smoothstep(0.35, 0.8, band) * face;
	float lip = 1.0 - smoothstep(0.0, 0.055, abs(t - 0.22));
	float churn = smoothstep(0.64, 0.74, t) * (1.0 - smoothstep(0.80, 0.98, t));
	churn *= 0.65 + 0.35 * sin(TIME * 4.0 + UV.x * 55.0 + h1(lane) * 6.0);
	float foam = clamp(lip + churn + streak * 0.75 + face * 0.15, 0.0, 1.0);
	float ends = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.90, 1.0, t));
	float side = smoothstep(0.0, 0.07, UV.x) * (1.0 - smoothstep(0.93, 1.0, UV.x));
	vec3 col = mix(water_col, foam_col, foam);
	ALBEDO = col * (1.0 - 0.55 * night);
	ALPHA = mix(0.5, 0.92, foam) * ends * side;
}
