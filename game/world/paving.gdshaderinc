// Box-filter paint in metres. Measure the pixel footprint on the continuous
// coordinates, before folding the lane or wrapping the dash pattern.
float band_aa(float x, float a, float b, float aa) {
	aa = max(aa, 1e-4);
	return clamp((min(x + aa * 0.5, b) - max(x - aa * 0.5, a)) / aa, 0.0, 1.0);
}

float pulse_integral(float x, float on, float period) {
	return floor(x / period) * on + min(mod(x, period), on);
}

float dashes_aa(float u, float on, float period, float aa) {
	aa = max(aa, 1e-4);
	// Keep the subtraction local even kilometers along a trail.
	float phase = mod(u, period);
	return clamp((pulse_integral(phase + aa * 0.5, on, period) - pulse_integral(phase - aa * 0.5, on, period)) / aa, 0.0, 1.0);
}

// Mortar in staggered courses. The half-brick offset jumps at each row.
// Measure aa on the original grid, then fade the stagger to its mean as
// one pixel spans several rows. Return the brick id and mortar coverage.
vec3 bond_joints(vec2 q, vec2 aa, vec2 joint) {
	q.x += floor(q.y) * 0.5;
	float vertical = dashes_aa(q.x + joint.x * 0.5, joint.x, 1.0, aa.x);
	float horizontal = dashes_aa(q.y + joint.y * 0.5, joint.y, 1.0, aa.y);
	vertical = mix(vertical, joint.x, smoothstep(0.25, 0.9, aa.y));
	return vec3(floor(q), mix(vertical, 1.0, horizontal));
}

// The 2:1 herringbone shared by the Falls slab and trail. Return a stable
// brick id and mortar coverage. Each short side has one joint per unit,
// each long side one per two units. Fade to that mean below pixel scale.
vec3 herringbone(vec2 uv, float footprint) {
	vec2 cell = floor(uv);
	vec2 f = fract(uv);
	float d = mod(cell.x - cell.y, 4.0);
	float along = d < 2.0 ? f.x + d : f.y + 3.0 - d;
	float across = d < 2.0 ? f.y : f.x;
	vec2 id = d < 2.0 ? cell - vec2(d, 0.0) : cell + vec2(500.0, d - 3.0);
	float edge = min(min(along, 2.0 - along), min(across, 1.0 - across));
	float half_pixel = max(0.01, footprint * 0.5);
	float joint = 1.0 - smoothstep(0.09 - half_pixel, 0.09 + half_pixel, edge);
	return vec3(id, mix(joint, 1.0 - 0.91 * 0.82, smoothstep(0.18, 0.65, footprint)));
}
