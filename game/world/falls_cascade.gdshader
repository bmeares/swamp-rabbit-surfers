// RiverPlace stepped water sheet (PS2 style): scrolling streaks + a foam line on every step edge.
// UV.x = 0..1 across the sheet, UV.y = step index + phase: fract 0 = the lip, 0..0.35 the falling face,
// 0.35..1 the tread it lands on, so the same fract() drives the foam. No textures, no depth/screen reads: one cheap alpha pass.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform vec4 water_col : source_color = vec4(0.42, 0.66, 0.68, 0.72);
uniform vec4 foam_col : source_color = vec4(0.93, 0.96, 0.95, 0.95);
uniform float flow_speed = 1.4;
uniform float streaks = 9.0;

float h11(float n) { return fract(sin(n * 91.3458) * 47453.5453); }

void fragment() {
	float step_f = fract(UV.y);            // 0 at a step's top edge, 1 at its bottom edge
	float lane = floor(UV.x * streaks);
	float lane_speed = 0.75 + 0.5 * h11(lane);
	float band = fract(step_f * 1.0 - TIME * flow_speed * lane_speed * 0.5 + h11(lane) * 7.0);
	float streak = smoothstep(0.55, 0.95, band) * 0.35;
	// foam: bright lip where water leaves a step, and a wider churn where it lands
	float lip = (1.0 - smoothstep(0.0, 0.06, step_f)) + smoothstep(0.94, 1.0, step_f);  // foam leaving a lip (seam-safe)
	float churn = smoothstep(0.30, 0.38, step_f) * (1.0 - smoothstep(0.42, 0.62, step_f)) * (0.6 + 0.4 * sin(TIME * 5.0 + UV.x * 40.0));
	float foam = clamp(lip + churn * 0.9 + streak * 0.5, 0.0, 1.0);
	// soften the side edges so the sheet has no hard cut
	float edge = smoothstep(0.0, 0.05, UV.x) * (1.0 - smoothstep(0.95, 1.0, UV.x));
	vec3 col = mix(water_col.rgb + streak, foam_col.rgb, foam);
	ALBEDO = col;
	ALPHA = mix(water_col.a, foam_col.a, foam) * edge;
}
