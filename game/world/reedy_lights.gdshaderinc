// The warm floodlights at the feet of the Reedy Falls, as in the real park after dark. Not real lights: every corner of the rock,
// the banks and the water works out how much reaches it, and only at night, so they cost next to nothing and need no shadows.
// x, y, z in the world and how far the lamp reaches: main chute, east slide, west ledge, far west spout.
const vec4 FALLS_LAMPS[4] = { vec4(12.6, -9.6, 66.4, 15.), vec4(29.4, -10.2, 73.6, 16.), vec4(1.6, -9.4, 67.4, 11.), vec4(-9.6, -9.6, 65.6, 9.) };

vec3 falls_light(vec3 p, vec3 n, float dark) {
	float on = smoothstep(.12, .62, dark), sum = 0.;
	if (on <= 0.) return vec3(0.);
	for (int i = 0; i < 4; i++) {
		vec3 d = FALLS_LAMPS[i].xyz - p;
		float r = length(d), reach = max(0., 1. - r / FALLS_LAMPS[i].w);
		sum += reach * reach * (.16 + .84 * max(0., dot(n, d / max(r, .01))));
	}
	return vec3(1., .72, .43) * (1.5 * sum * on);
}
