shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Reedy River water: flows along the curved river using UV (x = across in m, y = distance in m).
// Vertex color: r = rapids whitewater, g = signed distance to fast current, b = bank/rock edge foam, a = 1 river / 0 waterfall sheet.
uniform vec3 deep : source_color = vec3(.08, .36, .42);
uniform vec3 shallow : source_color = vec3(.21, .56, .58);
uniform vec3 fast_col : source_color = vec3(.32, .72, .70);
uniform vec3 foam : source_color = vec3(.94, .98, .95);
uniform float river_time = 0.0;

varying vec2 river_uv;
varying vec4 vcol;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float wash(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x),
		mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), f.x), f.y);
}

void vertex() {
	river_uv = UV;
	vcol = COLOR;
	// Same displacement as COURSE.wave_height, even during the slow-motion finish.
	float wave = sin(UV.y * .85 - river_time * 2.0 + UV.x * .32) * .035
		+ cos(UV.y * 1.5 - river_time * 3.6 - UV.x * .47) * .02;
	VERTEX.y += wave + sin(UV.y * 2.4 - river_time * 7.2 + UV.x * .66) * .032 * COLOR.r;
}

void fragment() {
	float rapids = vcol.r;
	float edge = vcol.b;
	float falls = 1.0 - vcol.a;
	float lane_dist = abs(vcol.g - .5) * 9.0;
	float fast_line = (1.0 - smoothstep(.12, 2.2, lane_dist)) * (1.0 - smoothstep(296., 300., river_uv.y));

	// Each layer travels at a constant speed. Blending their colors instead of
	// varying UV velocity keeps the banks and rapids from shearing over time.
	vec2 p = river_uv - vec2(0., river_time * 2.15);
	float swell = wash(p * vec2(.68, .86));
	vec2 ripples = river_uv - vec2(0., river_time * 2.85);
	float chop = wash(ripples * vec2(1.45, 1.82) + swell * .78);
	float bubbles = wash(ripples * vec2(3.9, 4.8) + chop * 1.1);
	float m = swell * .62 + chop * .38;
	vec3 base = mix(deep, shallow, smoothstep(.14, .88, m + edge * .19));

	// Curved chevrons follow the actual racing line, pointing downstream.
	float phase = (river_uv.y - river_time * 3.12 + lane_dist * .62) * 1.58;
	float chevron = smoothstep(.84, .995, cos(phase)) * (1.0 - smoothstep(.7, 1.65, lane_dist));
	base = mix(base, fast_col, fast_line * (.43 + .22 * chop + .25 * chevron));

	float width = max(.018, fwidth(m));
	float glint = 1.0 - smoothstep(.008, .008 + width, abs(m - .59));
	float sheen = glint * smoothstep(.38, .77, chop) * .38;
	float broken = chop * .55 + bubbles * .3 + swell * .15;
	float whitewater = smoothstep(.57, .80, broken) * rapids * .72;
	float bank = smoothstep(.58, 1.12, edge * .84 + broken * .51) * edge * .85;
	float f = max(max(sheen, whitewater), max(bank, chevron * fast_line * .32));

	// Long ribbons of tumbling water, with froth collecting on each shelf.
	float stream = wash(vec2(river_uv.x * 2.6 + swell * .44, river_uv.y * .47 - river_time * 3.65));
	float lip = smoothstep(.45, 1., cos((river_uv.y - 300.) * 2.0944));
	float lace = clamp(.16 + .73 * smoothstep(.18, .86, stream) + lip * .20 + .12 * bubbles, .0, 1.);
	f = mix(f, lace, falls);
	ALBEDO = mix(base, foam, f * .88);
	ROUGHNESS = mix(.3, .74, f);
	SPECULAR = mix(.42, .25, f);
	EMISSION = base * .08 + foam * (f * .08 + falls * .10);
}
