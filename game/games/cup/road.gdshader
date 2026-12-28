shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The road. UV = metres (right of the middle, along the lap), UV2 = (half its width, what it is made of), COLOR.rgb = its color, COLOR.a = lap mark
uniform float lap = 800.;
uniform float night = 0.;
uniform bool calm = false;
varying vec3 at;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float wash(vec2 p) { vec2 i = floor(p), f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
float band(float x, float lo, float hi, float w) { return smoothstep(lo - w, lo + w, x) * (1. - smoothstep(hi - w, hi + w, x)); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; }
void fragment() {
	vec2 p = UV;
	float half_w = UV2.x;
	int kind = int(UV2.y + .5);
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	float edge = half_w - abs(p.x);
	float wx = fwidth(p.x) + .001, wy = fwidth(p.y) + .001;
	float soft = wash(at.xz * .4) * .5 + wash(at.xz * 2.1) * .3 + wash(at.xz * 7.) * .2;
	vec3 cream = vec3(.86, .77, .6);
	float line = 0.;
	ROUGHNESS = .9; SPECULAR = .25;
	if (kind == 0) {                         // smooth, warm asphalt; a darker line where everybody drives
		c *= .9 + .2 * soft;
		c *= 1. - .1 * exp(-pow(p.x / (half_w * .5), 2.));
		line = band(edge, .38, .66, wx);
		line = max(line, .5 * band(abs(p.x), -1., .1, wx) * band(fract(p.y / 7.), .0, .4, wy / 7.));
	} else if (kind == 1 || kind == 5) {     // boards across; 5: finer, steel-edged
		float b = kind == 1 ? .62 : 1.24;
		float q = p.y / b;
		float near = 1. - smoothstep(.15, .6, wy / b);
		c *= mix(1., .84 + .3 * hash(vec2(floor(q), 3.)), near);
		c *= 1. - .5 * near * (1. - band(fract(q), .05, .95, wy / b));
		c *= .94 + .12 * wash(vec2(p.x * .8 + floor(q) * 7., p.y * 9.));
		line = kind == 5 ? band(edge, .3, .5, wx) : 0.;
	} else if (kind == 2) {                  // pavers in a running bond
		vec2 q = vec2(p.x / .8, p.y / .4);
		q.x += .5 * mod(floor(q.y), 2.);
		vec2 w = vec2(wx / .8, wy / .4);
		float near = 1. - smoothstep(.15, .55, max(w.x, w.y));
		c *= mix(1., .84 + .3 * hash(floor(q)), near);
		vec2 e = abs(fract(q) - .5);
		c *= 1. - .28 * near * max(smoothstep(.45 - w.x, .45 + w.x, e.x), smoothstep(.41 - w.y, .41 + w.y, e.y));
		c *= .93 + .14 * soft;
		line = band(edge, .38, .66, wx) * .9;
	} else if (kind == 3) {                  // packed earth with two wheel tracks
		c *= .82 + .36 * soft;
		c *= 1. - .16 * exp(-pow((abs(p.x) - .75) / .32, 2.));
	} else if (kind == 9) {                  // curb, rust and cream
		float s = smoothstep(.5 - wy / 3., .5 + wy / 3., abs(fract(p.y / 3.) - .5) * 2.);
		c = mix(vec3(.68, .13, .07), cream, s);
		ROUGHNESS = .55;
	} else if (kind == 8) {                  // boost pad: arrows that run ahead. UV = -1..1, 0..1
		float q = fract((p.y * 3. + abs(p.x) * .55) - (calm ? 0. : TIME * 2.2));
		float s = smoothstep(.0, .06, q) * (1. - smoothstep(.5, .56, q));
		float r = max(abs(p.x), abs(p.y * 2. - 1.));
		c = mix(vec3(.70, .16, .03), vec3(.95, .55, .08), s);
		c = mix(c, cream * .8, smoothstep(.9, .92, r));
		EMISSION = c * mix(.35, .8, night) * s; ROUGHNESS = .5;
	} else if (kind == 10) {                 // blue spring ramp, three broad upward arrows and two rows of runway lights
		float x = abs(p.x);
		float q = p.y * 3. + x * .78;
		float aa = min(.24, fwidth(q) * .65);
		float arrows = band(fract(q), .39, .72, aa) * band(x, -1., .63, wx) * band(p.y, 0., .96, wy);
		float lamps = band(x, .78, .94, wx) * band(fract(p.y * 9. - (calm ? 0. : TIME * 2.)), .1, .75, min(.25, wy * 9.));
		float rim = max(band(x, .68, .74, wx), band(p.y, .96, 1., wy));
		c = mix(vec3(.014, .29, .53), vec3(.025, .63, .65), p.y);
		c = mix(c, vec3(.025, .12, .24), smoothstep(.68, .74, x));
		c = mix(c, vec3(1., .64, .08), max(arrows, lamps));
		c = mix(c, vec3(.98, .93, .73), rim);
		EMISSION = c * (.2 + .45 * night + .46 * max(arrows, lamps));
		ROUGHNESS = .55;
	}
	if (kind < 8) {
		float worn = .82 + .18 * wash(at.xz * 3.);
		c = mix(c, cream, line * worn * .92);
		float s = p.y < lap * .5 ? p.y : p.y - lap;      // the line everybody wants to see first
		if (COLOR.a > .5 && abs(s) < 1.5) {
			vec2 q = floor(vec2(p.x + 50., s + 1.5));
			c = mix(vec3(.02), vec3(.85, .8, .7), mod(q.x + q.y, 2.));
		}
	}
	if (night > 0. && kind != 8 && kind != 10 && COLOR.a > .5) {      // warm pools under the street lamps, one every 14 m, left and right in turn
		float n = p.y / 28.;
		vec2 l = vec2(p.x + half_w + 1., (fract(n + .5) - .5) * 28.);
		vec2 r = vec2(p.x - half_w - 1., (fract(n) - .5) * 28.);
		float g = exp(-dot(l, l) / 26.) + exp(-dot(r, r) / 26.);
		EMISSION += c * vec3(1.0, .62, .30) * g * 1.7 * night;
	}
	ALBEDO = c;
}
