// The six ribbons of the bike valet (and hers). Every one has its own two colors and its own pattern, so they can be
// told apart by either. x runs along the ribbon in ribbon widths, y across it from 0 to 1.
vec3 ribbon_color(vec2 at, int pattern, vec3 ground, vec3 mark, float soft) {
	float edge = abs(at.y - .5);
	float m = 0.;
	if (pattern == 0) {            // slanted stripes
		float s = abs(fract((at.x + at.y) * 1.25) - .5);
		m = smoothstep(.25 + soft, .25 - soft, s);
	} else if (pattern == 1) {     // dots, every other row between the last
		vec2 g = vec2(at.x * 1.9, at.y * 2.);
		g.x += .5 * floor(g.y);
		m = smoothstep(.31 + soft * 2., .31 - soft * 2., length(fract(g) - .5));
	} else if (pattern == 2) {     // checks
		vec2 g = abs(fract(vec2(at.x, at.y) * 1.5 + vec2(0., .25)) - .5);
		float a = smoothstep(.25 + soft, .25 - soft, g.x);
		float b = smoothstep(.25 + soft, .25 - soft, g.y);
		m = a * .55 + b * .55;
	} else if (pattern == 3) {     // zigzag
		float z = at.y - .5 - (abs(fract(at.x * .9) - .5) - .25) * 1.15;
		m = smoothstep(.15 + soft, .15 - soft, abs(z));
	} else if (pattern == 4) {     // stars
		vec2 g = vec2((fract(at.x * .95) - .5) / .95, at.y - .5);
		float a = atan(g.x, -g.y);
		float r = length(g) * (1. + .34 * cos(a * 5.));
		m = smoothstep(.25 + soft, .25 - soft, r);
	} else if (pattern == 5) {     // one broad line down the middle, two thin ones
		m = max(smoothstep(.12 + soft, .12 - soft, edge), smoothstep(.035 + soft, .035 - soft, abs(edge - .30)));
	} else {                       // hearts: hers
		vec2 g = vec2((fract(at.x * .95) - .5) / .95, .5 - at.y) * 3.1;
		g.y += .12;
		float h = g.x * g.x + pow(g.y - .62 * sqrt(abs(g.x)), 2.);
		m = smoothstep(.62 + soft * 3., .62 - soft * 3., h);
	}
	vec3 c = mix(ground, mark, clamp(m, 0., 1.));
	return c * (1. - .16 * smoothstep(.43, .5, edge));   // the woven edge
}
