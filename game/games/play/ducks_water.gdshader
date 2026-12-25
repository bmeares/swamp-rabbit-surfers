shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Reedy River water: flows along the curved river using UV (x = across 0..1, y = distance m).
// Vertex color: r = rapids whitewater, g = fast current line, b = bank/rock edge foam, a = 1 river / 0 waterfall sheet.
uniform vec3 deep : source_color = vec3(.08, .36, .42);
uniform vec3 shallow : source_color = vec3(.21, .56, .58);
uniform vec3 fast_col : source_color = vec3(.32, .72, .70);
uniform vec3 foam : source_color = vec3(.94, .98, .95);
uniform float flow_speed = 3.2;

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
	float rapids = COLOR.r;
	float edge = COLOR.b;
	float falls = 1.0 - COLOR.a;
	float wave = sin(UV.y * .85 - TIME * 4.0 + UV.x * 5.0) * .04
		+ cos(UV.y * 1.5 - TIME * 6.0 - UV.x * 7.0) * .025;
	float chop = sin(UV.y * 2.4 - TIME * 9.0 + UV.x * 10.0) * .045 * rapids;
	VERTEX.y += (wave + chop) * (1.0 - edge * .85) * (1.0 - falls * .65);
}

void fragment() {
	float rapids = vcol.r;
	float fast_line = vcol.g;
	float edge = vcol.b;
	float falls = 1.0 - vcol.a;

	float spd = flow_speed * (1.0 + rapids * .55 + fast_line * .35 + falls * 2.1);
	// Near-isotropic river coordinates (channel is ~14 m wide, so x * 13 ~ y * 1.0)
	vec2 p = vec2(river_uv.x * 12.0, river_uv.y * .85 - TIME * spd * .55);

	float n1 = wash(p * .65 + vec2(0., -TIME * .35));
	float n2 = wash(p * 1.45 + vec2(n1 * 1.1, -TIME * .75));
	float n3 = wash(p * 2.8 - vec2(n2 * .8, TIME * 1.1));
	float m = n1 * .55 + n2 * .35 + n3 * .10;

	vec3 base = mix(deep, shallow, smoothstep(.18, .85, m + edge * .22));

	// Fast current ribbon: subtle sparkling aqua current with gentle downstream chevrons
	float chev_u = abs(fract(river_uv.x * 1.0) - .5);
	float chev = smoothstep(.62, .92, sin(river_uv.y * 1.2 - TIME * 5.8 - chev_u * 4.0) * .5 + .5);
	float fast_shimmer = smoothstep(.42, .85, wash(vec2(river_uv.x * 18.0, river_uv.y * .55 - TIME * 3.4)));
	base = mix(base, fast_col, fast_line * (.36 + .32 * fast_shimmer));

	// Calm water bands (water.gdshader heritage)
	float ring = smoothstep(.032, .0, abs(fract(m * 2.6 + TIME * .05) - .5) - .011);
	float river_foam = ring * smoothstep(.46, .95, wash(p * .45 + 7.0)) * .58;

	// Bubbly whitewater rapids foam (soft patchy froth, not vertical stripes!)
	float rapid_foam = smoothstep(.62 - rapids * .24, .88 - rapids * .16, n2 * .65 + n3 * .35) * rapids * .78;

	// Fast-lane foam glints
	float fast_foam = chev * fast_shimmer * fast_line * .30;

	// Organic wavy shoreline foam (no hard white straight line!)
	float bank_foam = smoothstep(.58, .98, edge * .88 + n2 * .38) * smoothstep(.15, .95, edge) * .72;

	// Cascading waterfall whitewater sheets
	float fall_streak = smoothstep(.20, .74, wash(vec2(river_uv.x * 16.0, river_uv.y * .45 - TIME * 7.5)));
	float fall_foam = falls * (.55 + .45 * fall_streak);

	float f = clamp(max(max(river_foam, rapid_foam), max(max(bank_foam, fall_foam), fast_foam)), 0.0, 1.0);

	ALBEDO = mix(base, foam, f * .88);
	ROUGHNESS = mix(.16, .74, f);
	SPECULAR = mix(.55, .25, f);
	EMISSION = base * .08 + foam * (f * .08 + falls * .10);
}
