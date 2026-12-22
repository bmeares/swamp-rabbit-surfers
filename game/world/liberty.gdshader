// The Liberty Bridge's paint, near and far model (assets-src/landmarks/liberty_2026.py). No pictures: the model carries its colours,
// UV2.x * 16 says what a surface is and UV2.y how much of the handrail's light reaches it. By day all lights are off.
shader_type spatial;
global uniform float night;
global uniform float weather_snow;
varying flat float finish;
varying vec3 paint;
varying vec3 spot;
varying float sky;            // 1 where a surface looks up, -1 where it looks down

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(.1031, .1030, .0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float cloud(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float line(float away, float half_width, float pixel) {      // a drawn line that thins out instead of flickering
	float aa = max(.0005, pixel * .6);
	return (1. - smoothstep(half_width - aa, half_width + aa, abs(away))) * min(1., half_width * 2. / aa);
}

void vertex() {
	finish = round(UV2.x * 16.);
	paint = COLOR.rgb * COLOR.rgb;
	spot = VERTEX;
	sky = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	vec3 surface = paint;
	float wash = UV2.y, rough = .62, shine = .32;
	vec3 glow = vec3(0.);
	float on = smoothstep(.12, .62, night);
	if (finish == 1.) {              // the deck: UV metres across and along
		float s = abs(UV.x), along = UV.y / 1.61308, pixel = fwidth(along);
		float broad = cloud(UV * vec2(.8, .45)), fine = cloud(UV * 3.7);
		surface *= .93 + .09 * broad + .05 * fine;
		float band = smoothstep(1.555, 1.565, s);
		surface = mix(surface, vec3(.70, .685, .65) * (.95 + .08 * fine), band * .8);
		float joint = line(fract(along) - .5, .0045, pixel), edge = line(s - 1.555, .006, fwidth(UV.x));
		surface *= 1. - .42 * max(joint, edge * .7);
		surface += .10 * line(fract(along) - .492, .003, pixel);
		surface *= 1. - .20 * smoothstep(1.66, 1.80, s);
		rough = .86;
		shine = .18;
		// both handrails light the deck: strongest beside the curbs, soft in the middle
		vec2 d = vec2(2.02 - UV.x, 2.02 + UV.x);
		vec2 lamp = 1.19 / (1.19 + d * d);
		wash = (lamp.x * lamp.x + lamp.y * lamp.y) * .95;
	} else if (finish == 2.) {       // brushed steel, on the handrail with a thin dark ring at every second post
		float ring = fract(UV.y / 3.22616 + .12) - .5;
		surface *= 1. - .62 * line(ring, .0042, fwidth(UV.y) / 3.22616) * step(1., UV.y);
		surface *= mix(.50, 1.10, smoothstep(-.75, .8, sky));      // steel mirrors the ground from below and the sky from above
		rough = .36;
		shine = .55;
	} else if (finish == 3.) {       // the light line under both handrails
		glow = vec3(1., .965, .90) * 2.3 * on;
		wash = 0.;
	} else if (finish == 4.) {       // masts: lit from the ground at night; UV.y is 1 at the tip and 0 at the foot
		float up = clamp(1. - UV.y, 0., 1.);
		glow = paint * vec3(1., .80, .58) * (.10 + .85 * pow(up, 1.8)) * on;
		wash = 0.;
	} else if (finish == 5.) {       // concrete
		float broad = cloud(vec2(spot.x + spot.z, spot.y * .6) * 1.1), fine = cloud((spot.xz + spot.y) * 5.3);
		surface *= .88 + .16 * broad + .06 * fine;
		rough = .92;
		shine = .14;
	} else if (finish == 6.) {       // fieldstone
		float broad = cloud(vec2(spot.x + spot.z, spot.y) * 2.1), fine = cloud(vec2(spot.x - spot.z, spot.y) * 9.);
		surface *= .84 + .20 * broad + .16 * fine;
		rough = .95;
		shine = .12;
	}
	glow += surface * vec3(1., .955, .89) * wash * on * .92;
	ALBEDO = surface;
	EMISSION = glow;
	ROUGHNESS = rough;
	SPECULAR = shine;
}
