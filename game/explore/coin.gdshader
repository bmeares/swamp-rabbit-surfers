// A coin on the trail (explore/trail_finds.gd): it turns and bobs by itself, a little later than its neighbor.
shader_type spatial;

void vertex() {
	float turn = TIME * 2.4 - dot(MODEL_MATRIX[3].xz, vec2(0.31, 0.22));
	mat2 r = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	VERTEX.xz = r * VERTEX.xz;
	NORMAL.xz = r * NORMAL.xz;
	VERTEX.y += sin(turn * 0.9) * 0.05;
}

void fragment() {
	vec3 gold = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = gold;
	METALLIC = 0.3;
	ROUGHNESS = 0.34;
	EMISSION = gold * (0.20 + 0.55 * rim);
}
