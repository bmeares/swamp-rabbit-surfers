// Reedy Falls cascade sheets (PS2 style, no textures, no depth/screen reads, one alpha pass).
// Mesh UV: x = 0..1 across the lane, y = 0..1 along the flow. The lip is at y = 0.22, the base at y = 0.72.
// Build 3 playtest fix: thin vertical white / blue-white streaks scrolling down the face (many narrow lanes with gaps, each
// its own speed and phase, no blocky per-lane cells), a bright noise-broken foam line at the lip, a soft churn at the base,
// translucent between the streaks.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform vec3 water_col : source_color = vec3(0.50, 0.70, 0.82);
uniform vec3 foam_col : source_color = vec3(0.95, 0.98, 1.0);
uniform float flow_speed = 2.4;
uniform float lanes = 46.0;
global uniform float night;

float h1(float n) { return fract(sin(n * 91.3458) * 47453.5453); }
float vn(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h1(i), h1(i + 1.0), f); }

void fragment() {
	float t = UV.y;
	float x = UV.x * lanes + 0.6 * vn(t * 6.0 + UV.x * 3.0);   // slight wander so streaks are not ruler-straight
	float lane = floor(x);
	float fx = fract(x);
	float thin = smoothstep(0.0, 0.25, fx) * (1.0 - smoothstep(0.45, 0.85, fx));   // a narrow streak with a gap beside it
	float sp = flow_speed * (0.7 + 0.6 * h1(lane));
	float face = smoothstep(0.20, 0.25, t) * (1.0 - smoothstep(0.72, 0.78, t));
	float dash = fract(t * 1.6 - TIME * sp * 0.30 + h1(lane + 3.0) * 9.0);   // long dashes racing down the face
	dash = smoothstep(0.05, 0.4, dash) * (1.0 - smoothstep(0.65, 1.0, dash));
	float bright = 0.4 + 0.6 * h1(lane + 11.0);
	float streak = thin * dash * bright * face;
	float wob = 0.65 + 0.35 * vn(UV.x * 38.0 + TIME * 2.0);
	float lip = (1.0 - smoothstep(0.0, 0.045, abs(t - 0.225))) * (0.55 + 0.45 * wob) * (0.75 + 0.25 * h1(floor(UV.x * 90.0)));
	float churn = smoothstep(0.64, 0.74, t) * (1.0 - smoothstep(0.80, 0.98, t));
	churn *= 0.35 + 0.65 * vn(UV.x * 30.0 + TIME * 3.0 + t * 12.0);
	float foam = clamp(lip + churn * 0.8 + streak, 0.0, 1.0);
	float ends = smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.90, 1.0, t));
	float side = smoothstep(0.0, 0.07, UV.x) * (1.0 - smoothstep(0.93, 1.0, UV.x));
	vec3 col = mix(water_col, foam_col, foam);
	col = mix(col, vec3(0.78, 0.9, 0.98), streak * 0.35 * (1.0 - lip));   // streaks lean blue-white, the lip is pure white
	// b40 HERO: the falls are floodlit at night (Falls Park's uplights): the foam keeps a warm-white glow, the clear water dims
	ALBEDO = col * (1.0 - 0.55 * night) + vec3(1.0, 0.93, 0.82) * foam * 0.45 * night;
	float a = mix(0.28 * face + 0.12, 0.95, foam);
	ALPHA = a * ends * side;
}
