// Far crowd LOD (crowd.gd): low-poly people, riders and dogs as MultiMesh instances beyond the pooled-node range.
// Mesh data: UV.x = region (0 shirt/coat, 1 pants, 2 skin, 3 hair, 4 shoes, 5 dark, 6 bike enamel, 7 helmet, 8 wicker,
// 9 saddle, 10 to 12 cream, coral and yellow flowers, 13 to 18 dog), UV.y = limb pivot z (a dog's ears and tail: which),
// UV2.x = limb swing sign (0 = rigid), UV2.y = limb pivot y. Instance colour = shirt / coat colour; INSTANCE_CUSTOM =
// (seed, look code = pants + 6 skin + 30 hair, stamp, speed). Walking is a vertex sway; position is extrapolated along the
// facing for `now - stamp` s so the 2.5 Hz far simulation looks smooth.
shader_type spatial;
render_mode cull_back, specular_disabled, shadows_disabled;

uniform bool skating = false;
uniform float glide_limit = 0.9;
uniform float now = 0.0;
uniform float leg_amp = 0.65;
uniform float arm_amp = 0.55;
uniform float rate = 4.6;        // radians per metre of travel (cadence follows speed); rider: fixed rad/s in fixed_rate
uniform float fixed_rate = 0.0;

const vec3 PANTS[6] = vec3[6](vec3(0.20, 0.27, 0.42), vec3(0.11, 0.14, 0.24), vec3(0.55, 0.48, 0.34), vec3(0.10, 0.10, 0.11), vec3(0.35, 0.36, 0.38), vec3(0.28, 0.30, 0.20));
const vec3 SKIN[5] = vec3[5](vec3(0.93, 0.76, 0.62), vec3(0.85, 0.65, 0.50), vec3(0.72, 0.52, 0.38), vec3(0.52, 0.36, 0.26), vec3(0.34, 0.23, 0.17));
const vec3 HAIR[5] = vec3[5](vec3(0.10, 0.07, 0.05), vec3(0.28, 0.18, 0.10), vec3(0.55, 0.38, 0.18), vec3(0.72, 0.62, 0.42), vec3(0.55, 0.55, 0.56));

// The ten liveries of cyclist.gd (CLUB), one by the rider's seed: what turns into the touring bike up close is one from afar.
const vec3 ENAMEL[10] = vec3[10](vec3(0.009, 0.141, 0.098), vec3(0.905, 0.434, 0.070), vec3(0.220, 0.058, 0.038), vec3(0.558, 0.067, 0.032), vec3(0.041, 0.198, 0.191), vec3(0.521, 0.107, 0.054), vec3(0.839, 0.371, 0.191), vec3(0.305, 0.515, 0.423), vec3(0.037, 0.100, 0.168), vec3(0.392, 0.068, 0.047));
const vec3 HELMET[10] = vec3[10](vec3(0.913, 0.509, 0.089), vec3(0.024, 0.091, 0.120), vec3(0.905, 0.723, 0.497), vec3(0.791, 0.296, 0.065), vec3(0.807, 0.423, 0.080), vec3(0.024, 0.082, 0.063), vec3(0.242, 0.031, 0.033), vec3(0.847, 0.591, 0.266), vec3(0.017, 0.087, 0.098), vec3(0.730, 0.188, 0.070));
const vec3 TRIM[5] = vec3[5](vec3(0.745, 0.323, 0.060), vec3(0.279, 0.048, 0.021), vec3(1.0, 0.847, 0.578), vec3(1.0, 0.191, 0.095), vec3(1.0, 0.591, 0.050));

// The six dogs of breeds.gd, whose number is in the look code: back, sides, belly, face, ears, legs. The averages of their own coats
// (assets-src/wildlife/dogs.py --far).
const vec3 DOG[36] = vec3[36](
	vec3(0.115, 0.042, 0.023), vec3(0.270, 0.097, 0.034), vec3(0.728, 0.546, 0.399), vec3(0.664, 0.494, 0.362), vec3(0.241, 0.069, 0.023), vec3(0.878, 0.730, 0.564),  // hound
	vec3(0.513, 0.215, 0.050), vec3(0.592, 0.267, 0.068), vec3(0.701, 0.438, 0.195), vec3(0.629, 0.371, 0.155), vec3(0.446, 0.190, 0.050), vec3(0.737, 0.437, 0.173),  // golden
	vec3(0.179, 0.053, 0.020), vec3(0.193, 0.058, 0.022), vec3(0.194, 0.058, 0.022), vec3(0.202, 0.061, 0.023), vec3(0.163, 0.048, 0.019), vec3(0.212, 0.064, 0.024),  // Boykin
	vec3(0.593, 0.275, 0.130), vec3(0.706, 0.394, 0.222), vec3(0.834, 0.702, 0.555), vec3(0.712, 0.551, 0.419), vec3(0.509, 0.216, 0.099), vec3(0.885, 0.762, 0.619),  // corgi
	vec3(0.053, 0.045, 0.054), vec3(0.223, 0.205, 0.203), vec3(0.761, 0.712, 0.648), vec3(0.603, 0.551, 0.505), vec3(0.196, 0.140, 0.127), vec3(0.905, 0.852, 0.773),  // husky
	vec3(0.445, 0.133, 0.036), vec3(0.557, 0.181, 0.049), vec3(0.786, 0.578, 0.409), vec3(0.677, 0.453, 0.303), vec3(0.468, 0.181, 0.078), vec3(0.864, 0.663, 0.480));  // shiba

varying vec3 col;
varying vec3 look_at_me;   // from the middle of the head, in head radii; z is 1 for everything that has no face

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
	else if (reg < 7.5) {
		int club = clamp(int(INSTANCE_CUSTOM.x * 1.5915), 0, 9);  // the seed runs from 0 to TAU
		c = reg < 6.5 ? ENAMEL[club] : HELMET[club];
	}
	else if (reg < 12.5) c = TRIM[clamp(int(reg) - 8, 0, 4)];
	else c = DOG[clamp(int(look), 0, 5) * 6 + clamp(int(reg) - 13, 0, 5)];
	if (reg < 3.5) c = pow(c, vec3(2.2));   // coats, pants, skin and hair are written in sRGB; used as they are they looked bleached
	// cheap baked AO: darker toward the ground
	col = c * (reg > 12.5 ? 0.88 + 0.12 * clamp(VERTEX.y / 0.4, 0.0, 1.0) : 0.72 + 0.28 * clamp(VERTEX.y / 1.4, 0.0, 1.0));
	float spd = INSTANCE_CUSTOM.w;
	float moving = smoothstep(0.15, 0.6, spd);
	float ph = (fixed_rate > 0.0 ? now * fixed_rate : now * spd * rate) + INSTANCE_CUSTOM.x;
	vec3 p = VERTEX;
	vec3 head = fixed_rate > 0.0 ? vec3(0.0, 1.69, -0.13) : vec3(0.0, 1.653, -0.008);   // rider() and person() in crowd_lod.gd
	look_at_me = reg > 1.5 && reg < 3.5 && UV2.x == 0.0 && p.y > 1.3 ? (p - head) / vec3(0.28, 0.302, 0.274) : vec3(0.0, 0.0, 1.0);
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
	if (reg > 12.5) {
		bool corgi = look > 2.5 && look < 3.5;
		if (limb == 0.0 && (UV.y > 0.5 && UV.y < 1.5 && look > 2.5 || UV.y > 1.5 && UV.y < 2.5 && look < 2.5)) p = vec3(0.0, 0.45, -0.2);  // not its ears
		if (corgi && UV.y > 2.5) p = mix(vec3(0.0, 0.3, 0.17), p, 0.3);
		if (corgi) p.y -= 0.1 * smoothstep(0.0, 0.22, p.y);
	}
	if (skating) {
		// Push off one blade at a time, keep the supporting foot on the ice.
		float push = max(0.0, sin(ph) * sign(limb));
		float reach = max(UV2.y - p.y, 0.0);
		p.x += sign(limb) * reach * (abs(limb) > 1.5 ? -0.6 : 0.37 * push);
		p.z -= 0.19 * max(p.y - 0.95, 0.0);
		p.y -= 0.023 * abs(sin(ph)) * max(0.0, 1.0 - p.y);
	} else {
		p.y += abs(sin(ph)) * 0.025 * moving;
	}
	p.z -= clamp(now - INSTANCE_CUSTOM.z, 0.0, glide_limit) * spd;   // model -Z is forward
	VERTEX = p;
}

void fragment() {
	vec3 paint = col;
	if (look_at_me.z < -0.3) {
		// Two eyes, warm cheeks and a smile, as the neighbors up close have them.
		vec2 f = vec2(abs(look_at_me.x), look_at_me.y);
		float soft = max(fwidth(look_at_me.x), 0.02);
		float cheek = 1.0 - smoothstep(0.08, 0.2, length((f - vec2(0.52, -0.24)) * vec2(1.0, 1.3)));
		paint = mix(paint, paint * vec3(1.0, 0.72, 0.66), cheek * 0.55);
		float eye = 1.0 - smoothstep(1.0 - soft * 7.0, 1.0 + soft * 7.0, length((f - vec2(0.33, -0.03)) / vec2(0.085, 0.135)));
		float curve = abs(f.y + 0.40 - f.x * f.x * 1.6);
		float smile = (1.0 - smoothstep(0.018, 0.03 + soft, curve)) * (1.0 - smoothstep(0.17, 0.2 + soft, f.x));
		paint = mix(paint, vec3(0.05, 0.035, 0.03), max(eye, smile * 0.75));
	}
	ALBEDO = paint;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
