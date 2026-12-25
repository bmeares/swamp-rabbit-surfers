// The grounds of Unity Park (assets-src/december24/unity): paving, beds, stone edges, planting and lamps in vertex colours.
// UV2.x is what a surface is; UV is metres along and across a path, how far a leaf sways, or how strongly a lamp glows.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
global uniform float weather_wetness;
global uniform vec2 interact_wind;
varying vec3 place;
varying vec3 up;
varying flat int kind;

float fleck(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .113, .127));
	q += dot(q, q.yzx + 32.19);
	return fract((q.x + q.z) * q.y);
}
float cloud(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f *= f * (3. - 2. * f);
	return mix(mix(fleck(i), fleck(i + vec2(1., 0.)), f.x), mix(fleck(i + vec2(0., 1.)), fleck(i + 1.), f.x), f.y);
}
void vertex() {
	kind = int(round(UV2.x));
	place = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	up = NORMAL;
	if (kind == 4) {
		float breeze = sin(dot(place.xz, vec2(.433, .161)) + TIME * 1.54) + .35 * sin(dot(place.xz, vec2(.769, -.359)) + TIME * 2.43);
		VERTEX.xz += UV.x * UV.x * (vec2(.040, .016) + clamp(interact_wind, vec2(-1.), vec2(1.)) * .03) * breeze;
	}
}
void fragment() {
	if (kind == 4 && !FRONT_FACING) NORMAL = -NORMAL;   // a leaf is lit from the sky on both sides
	vec3 c = COLOR.rgb * COLOR.rgb;
	vec2 px = max(fwidth(kind == 1 ? place.xz : UV), vec2(.0002));
	float fine = max(px.x, px.y);
	float shine = 0.;
	vec3 glow = vec3(0.);
	if (kind == 1) {
		// Shredded bark: small chips lying every way, over broad damp and dry patches.
		float lod = 1. - smoothstep(.02, .09, fine);
		vec2 p = place.xz;
		vec2 a = vec2(p.x * .8 + p.y * .6, p.y * .8 - p.x * .6);
		vec2 b = vec2(p.x * .5 - p.y * .866, p.y * .5 + p.x * .866);
		float chips = fleck(floor(p * vec2(13., 41.))) * .34 + fleck(floor(a * vec2(39., 12.))) * .33 + fleck(floor(b * vec2(12., 37.))) * .33;
		c *= .86 + .30 * cloud(p * .55);
		c *= 1. + (chips - .5) * lod * .95;
	} else if (kind == 2) {
		// Brushed concrete: a joint every 2.4 m, every bay poured a little differently.
		float bay = UV.x / 2.4;
		float joint = (.5 - abs(fract(bay) - .5)) * 2.4;
		float lod = 1. - smoothstep(.02, .16, px.x);
		c *= .97 + .07 * (fleck(vec2(floor(bay), 3.)) - .5) + .07 * (cloud(place.xz * .8) - .5);
		c *= 1. - .30 * lod * (1. - smoothstep(.012, .022 + px.x, joint));
		c *= 1. + .05 * (1. - smoothstep(.008, .04, fine)) * (fleck(floor(UV * vec2(9., 160.))) - .5);
		shine = .06;
	} else if (kind == 3) {
		// Herringbone: cells of a hand's width, two and two make a paver.
		const float W = .205;
		vec2 q = vec2(UV.x + UV.y, UV.y - UV.x) * .7071 / W;
		vec2 cell = floor(q), f = fract(q);
		int v = int(mod(cell.x - cell.y, 4.));
		vec2 id = cell, e;
		if (v == 0) { e = vec2(min(f.x, 2. - f.x), min(f.y, 1. - f.y)); }
		else if (v == 1) { id.x -= 1.; e = vec2(min(1. + f.x, 1. - f.x), min(f.y, 1. - f.y)); }
		else if (v == 3) { e = vec2(min(f.x, 1. - f.x), min(f.y, 2. - f.y)); }
		else { id.y -= 1.; e = vec2(min(f.x, 1. - f.x), min(1. + f.y, 1. - f.y)); }
		float lod = 1. - smoothstep(.02, .075, fine);
		float tone = fleck(id + .5);
		c *= .95 + .10 * cloud(place.xz * .45);
		c *= 1. + lod * (tone - .5) * .34;
		c = mix(c, c * vec3(1.12, .99, .86), lod * step(.74, fleck(id * 1.7 + 9.)));
		c *= 1. - .42 * lod * (1. - smoothstep(.03, .10 + fine * 3., min(e.x, e.y)));
		shine = .08;
	} else if (kind == 5) {
		glow = c * UV.x * (.10 + 2.6 * night);
	} else if (kind == 6) {
		// Cut stone: a joint every 1.2 m and a little grain.
		float lod = 1. - smoothstep(.02, .14, px.x);
		float joint = (.5 - abs(fract(UV.x / 1.2) - .5)) * 1.2;
		c *= .96 + .10 * (fleck(vec2(floor(UV.x / 1.2), 7.)) - .5) + .06 * (cloud(place.xz * 2.3 + place.y * 3.) - .5);
		c *= 1. - .34 * lod * (1. - smoothstep(.008, .02 + px.x, joint));
	} else if (kind == 7) {
		float lod = 1. - smoothstep(.004, .03, fine);
		c *= 1. + lod * .16 * (cloud(UV * vec2(1.6, 46.)) - .5);
	}
	float flat_up = smoothstep(.55, .95, up.y);
	c *= 1. - weather_wetness * (kind == 4 ? .12 : .26);
	ALBEDO = mix(c, vec3(.876, .871, .82), weather_snow * (kind == 4 ? .55 * smoothstep(.2, .8, up.y) : kind == 5 ? 0. : .86 * flat_up));
	ROUGHNESS = mix(.93 - .4 * shine, .45, weather_wetness * flat_up * (kind == 4 || kind == 1 ? .2 : 1.));
	SPECULAR = .2;
	if (kind == 4) BACKLIGHT = ALBEDO * .28;
	EMISSION = glow;
}
