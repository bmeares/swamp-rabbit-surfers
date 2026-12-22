// People who stand and watch: the town's far figures (crowd/crowd_lod.gd person(), the same corners), here with the round
// heads and the faces of the people one meets, and with arms that go up when Santa passes.
// They step aside for somebody who rides into them. Instance: COLOR = coat, CUSTOM = (seed, look as in crowd_lod, how shy,
// hat: 1 .. 4, below that hair).
shader_type spatial;
render_mode cull_back, specular_disabled, shadows_disabled;
uniform vec3 passing = vec3(0.0, -9999.0, 0.0);   // the sleigh
uniform float cheer = 0.0;                        // 0..1, after a trick or a bell
uniform float still = 0.0;                        // 1: reduced motion
uniform vec3 riders[4];
const vec3 PANTS[6] = vec3[6](vec3(0.20, 0.27, 0.42), vec3(0.11, 0.14, 0.24), vec3(0.55, 0.48, 0.34), vec3(0.10, 0.10, 0.11), vec3(0.35, 0.36, 0.38), vec3(0.28, 0.20, 0.15));
const vec3 SKIN[5] = vec3[5](vec3(0.95, 0.80, 0.69), vec3(0.88, 0.69, 0.55), vec3(0.76, 0.55, 0.40), vec3(0.58, 0.39, 0.27), vec3(0.42, 0.27, 0.19));
const vec3 HAIR[5] = vec3[5](vec3(0.16, 0.11, 0.09), vec3(0.32, 0.20, 0.13), vec3(0.58, 0.38, 0.20), vec3(0.78, 0.62, 0.38), vec3(0.68, 0.67, 0.67));
const vec3 WOOL[4] = vec3[4](vec3(0.22, 0.42, 0.33), vec3(0.66, 0.15, 0.17), vec3(0.82, 0.62, 0.30), vec3(0.33, 0.44, 0.56));
varying vec3 col;
varying vec3 hair;
varying vec3 local;
varying float head;
void vertex() {
	int look = int(INSTANCE_CUSTOM.y + 0.5);
	int part = int(UV.x + 0.5);
	vec3 p = VERTEX;
	head = (part == 2 || part == 3) && p.y > 1.45 ? 1.0 : 0.0;
	int hat = int(INSTANCE_CUSTOM.w + 8.5) - 8;
	hair = hat > 0 ? WOOL[min(hat, 4) - 1] : HAIR[(look / 30) % 5];
	col = part == 0 ? COLOR.rgb : part == 1 ? PANTS[look % 6] : part == 2 ? SKIN[(look / 6) % 5] : part == 3 ? hair : vec3(0.17, 0.14, 0.13);
	float shade = 0.74 + 0.26 * clamp(p.y / 1.4, 0.0, 1.0);
	col *= shade;
	float seed = INSTANCE_CUSTOM.x;
	float t = TIME * (1.0 - still);
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float near = 1.0 - smoothstep(9.0, 21.0, distance(at.xz, passing.xz));
	float up = clamp(near * 1.5 + cheer * near * 1.6 - INSTANCE_CUSTOM.z * 1.9, 0.0, 1.0);
	if (head > 0.5) p = vec3(0.0, 1.68, -0.02) + (p - vec3(0.0, 1.653, 0.0)) * vec3(1.74, 1.74, 1.68);
	else if (part == 0 || p.y > 0.98) p.xz *= 1.26;
	local = p;
	if (abs(UV2.x) > 1.5) {                       // an arm: one goes up and waves, with joy both
		float side = -sign(UV2.x);
		float mine = side == (fract(seed * 7.3) > 0.5 ? 1.0 : -1.0) ? up : up * step(0.62, cheer * fract(seed * 3.1) + 0.2);
		vec3 pivot = vec3(0.26 * side, UV2.y, UV.y);
		vec3 q = p - pivot;
		float a = mine * (2.35 + 0.24 * sin(t * 7.5 + seed * 6.0)) * side;
		p = pivot + vec3(q.x * cos(a) - q.y * sin(a), q.x * sin(a) + q.y * cos(a), q.z);
	}
	p.y += abs(sin(t * 5.2 + seed * 5.0)) * 0.10 * cheer * near * step(0.35, fract(seed * 5.7));
	p.x += sin(t * 1.3 + seed * 4.0) * 0.018 * clamp(p.y, 0.0, 1.5);
	mat3 turn = mat3(MODEL_MATRIX);
	for (int i = 0; i < 4; i++) {
		vec2 way = at.xz - riders[i].xz;
		float d = length(way);
		if (d < 1.7 && d > 0.01) p += transpose(turn) * vec3(way.x, 0.0, way.y) / d * (1.7 - d) * 0.7 / dot(turn[1], turn[1]);
	}
	VERTEX = p;
}
void fragment() {
	vec3 c = col;
	if (head > 0.5) {
		float x = abs(local.x);
		if (local.y > 1.775 - 0.5 * local.z * step(0.0, local.z) || local.z > 0.07) c = hair;     // hair, or a wool hat
		else if (local.z < 0.0) {
			c = mix(c, vec3(0.93, 0.52, 0.46), 0.34 * (1.0 - smoothstep(0.02, 0.055, length(vec2(x - 0.155, local.y - 1.595)))));
			float eye = length(vec2((x - 0.098) / 0.026, (local.y - 1.665) / 0.041));
			c = mix(vec3(0.13, 0.09, 0.08), c, smoothstep(0.85, 1.1, eye));
			float smile = abs(local.y - 1.572 - x * x * 7.0) + step(0.05, x);
			c = mix(vec3(0.45, 0.20, 0.17), c, smoothstep(0.006, 0.011, smile));
		}
	}
	ALBEDO = pow(c, vec3(2.2));
	ROUGHNESS = 1.0;
}
