// Far crowd LOD (crowd.gd): low-poly people, riders and dogs as MultiMesh instances beyond the pooled-node range.
// Mesh data: UV.x = region (0 shirt/coat, 1 pants, 2 skin, 3 hair, 4 shoes, 5 dark, 6 bike paint), UV.y = limb pivot z,
// UV2.x = limb swing sign (0 = rigid), UV2.y = limb pivot y. Instance colour = shirt / coat colour; INSTANCE_CUSTOM =
// (seed, look code = pants + 6 skin + 30 hair, stamp, speed). Walking is a vertex sway; position is extrapolated along the
// facing for `now - stamp` s so the 2.5 Hz far simulation looks smooth.
shader_type spatial;
render_mode cull_back, specular_disabled, shadows_disabled;

uniform float now = 0.0;
uniform float leg_amp = 0.65;
uniform float arm_amp = 0.55;
uniform float rate = 4.6;        // radians per metre of travel (cadence follows speed); rider: fixed rad/s in fixed_rate
uniform float fixed_rate = 0.0;

const vec3 PANTS[6] = vec3[6](vec3(0.20, 0.27, 0.42), vec3(0.11, 0.14, 0.24), vec3(0.55, 0.48, 0.34), vec3(0.10, 0.10, 0.11), vec3(0.35, 0.36, 0.38), vec3(0.28, 0.30, 0.20));
const vec3 SKIN[5] = vec3[5](vec3(0.93, 0.76, 0.62), vec3(0.85, 0.65, 0.50), vec3(0.72, 0.52, 0.38), vec3(0.52, 0.36, 0.26), vec3(0.34, 0.23, 0.17));
const vec3 HAIR[5] = vec3[5](vec3(0.10, 0.07, 0.05), vec3(0.28, 0.18, 0.10), vec3(0.55, 0.38, 0.18), vec3(0.72, 0.62, 0.42), vec3(0.55, 0.55, 0.56));

varying vec3 col;

void vertex() {
	float reg = UV.x;
	float look = INSTANCE_CUSTOM.y;
	int pidx = int(mod(look, 6.0));
	int si = int(mod(floor(look / 6.0), 5.0));
	int hi = int(mod(floor(look / 30.0), 5.0));
	vec3 c = vec3(0.5);
	if (reg < 0.5) c = COLOR.rgb;
	else if (reg < 1.5) c = PANTS[pidx];
	else if (reg < 2.5) c = SKIN[si];
	else if (reg < 3.5) c = HAIR[hi];
	else if (reg < 4.5) c = vec3(0.13, 0.11, 0.10);
	else if (reg < 5.5) c = vec3(0.08, 0.08, 0.09);
	else c = vec3(0.06, 0.37, 0.31);
	// cheap baked AO: darker toward the ground
	col = c * (0.72 + 0.28 * clamp(VERTEX.y / 1.4, 0.0, 1.0));
	float spd = INSTANCE_CUSTOM.w;
	float moving = smoothstep(0.15, 0.6, spd);
	float ph = (fixed_rate > 0.0 ? now * fixed_rate : now * spd * rate) + INSTANCE_CUSTOM.x;
	vec3 p = VERTEX;
	float limb = UV2.x;
	if (limb != 0.0) {
		float amp = abs(limb) > 1.5 ? arm_amp : leg_amp;
		float a = sin(ph) * amp * sign(limb) * moving;
		vec3 pv = vec3(0.0, UV2.y, UV.y);
		vec3 q = p - pv;
		float cs = cos(a);
		float sn = sin(a);
		p = pv + vec3(q.x, q.y * cs - q.z * sn, q.y * sn + q.z * cs);
	}
	p.y += abs(sin(ph)) * 0.025 * moving;
	p.z -= clamp(now - INSTANCE_CUSTOM.z, 0.0, 0.9) * spd;   // model -Z is forward
	VERTEX = p;
}

void fragment() {
	ALBEDO = col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
