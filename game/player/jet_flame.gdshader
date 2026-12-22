// b52 JETFX: jetpack exhaust. Two round flames, one in the other (outer flame + white-hot core, see jet_flame.gd), unshaded
// alpha with soft edges (reads orange against a bright sky; > 1 values glow at night). The node's Y/X scale ratio carries the throttle (0 pilot .. 1 full thrust), so every rider
// shares this one material and one draw call. UV.y: 0 at the nozzle, 1 at the tip. COLOR.r: 1 on the core cone.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

varying float heat;

void vertex() {
	heat = clamp(length(MODEL_MATRIX[1].xyz) / max(length(MODEL_MATRIX[0].xyz), 0.0001), 0.0, 1.2);
	float seed = dot(NODE_POSITION_WORLD, vec3(1.7, 3.1, 2.3));
	float t = UV.y;
	// lick: the length breathes fast, the body wobbles sideways toward the tip
	float flick = sin(TIME * 37.0 + seed) * 0.5 + sin(TIME * 23.0 + seed * 1.9) * 0.5;
	VERTEX.y *= 1.0 + 0.16 * flick * t;
	VERTEX.x += sin(TIME * 29.0 + seed + VERTEX.y * 9.0) * 0.022 * t;
	VERTEX.z += cos(TIME * 31.0 + seed * 1.3 + VERTEX.y * 7.0) * 0.022 * t;
}

void fragment() {
	float t = UV.y;
	float core = COLOR.r;
	vec3 hot = vec3(1.0, 0.92, 0.55);
	vec3 mid = vec3(1.0, 0.5, 0.08);
	vec3 tip = vec3(0.9, 0.18, 0.03);
	vec3 c = mix(hot, mid, smoothstep(0.05, 0.4, t));
	c = mix(c, tip, smoothstep(0.4, 0.95, t));
	c = mix(c, vec3(1.0, 0.97, 0.82), core * (1.0 - t * 0.6));
	// scrolling bands (a cheap shock-diamond read) and a fade to nothing at the tip
	float band = 0.8 + 0.2 * sin(t * 20.0 - TIME * 42.0 + UV.x * 6.2832);
	float a = pow(1.0 - t, 0.8) * band * (core > 0.5 ? 1.0 : 0.9);
	a *= mix(0.7, 1.0, clamp(heat, 0.0, 1.0));
	// thin at its edge, thick in the middle, from wherever one looks: only the turn around the flame's own axis counts
	vec3 axis = normalize((VIEW_MATRIX * vec4(MODEL_MATRIX[1].xyz, 0.0)).xyz);
	vec3 across = VIEW - axis * dot(VIEW, axis) + 0.0001;
	a *= smoothstep(0.0, 0.65, abs(dot(normalize(NORMAL), normalize(across))));
	ALBEDO = c * (1.0 + 0.6 * core) * mix(1.0, 1.35, clamp(heat, 0.0, 1.0));
	ALPHA = clamp(a, 0.0, 1.0);
}
