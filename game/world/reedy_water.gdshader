// All the water of the Reedy Falls in one opaque pass: the wide river above, the chutes, the pools. No screen or depth reads.
// COLOR.r foam / strength, COLOR.g distance to the shore (1 = 2 m) or steepness on a slide, COLOR.b depth (1 = 3 m) or edge fade, COLOR.a = 1 on slides.
// UV metres across and along the current, UV2.x its speed. UV2.y = 1 on flat water where the model hands over to the game's plain
// river ribbon (world_builder.WATER_SHADER): there it takes the ribbon's colour, river_deep, so the seam does not show.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
global uniform float night;
#include "res://world/reedy_lights.gdshaderinc"
uniform vec3 deep : source_color = vec3(.075, .315, .335);
uniform vec3 shallow : source_color = vec3(.42, .60, .50);
uniform vec3 stone : source_color = vec3(.235, .205, .215);
uniform vec3 foam_col : source_color = vec3(1., .985, .935);
uniform vec3 river_deep : source_color = vec3(.09, .3, .33);

varying vec3 lamp;

void vertex() {
	lamp = falls_light((MODEL_MATRIX * vec4(VERTEX, 1.)).xyz, normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz), night);
}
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
void fragment() {
	float t = TIME * UV2.x;
	vec2 at = vec2(UV.x, UV.y - t);
	float white, bump;
	vec3 body;
	if (COLOR.a > .5) {      // sliding and falling: long bright threads over dark wet stone, thicker where the stream is strong
		float wide = cloud(vec2(at.x * .8 + 4., at.y * .26)), thread = cloud(vec2(at.x * 2.3 + wide * 1.4, at.y * .40)), fine = cloud(vec2(at.x * 6.5, at.y * .9));
		float cover = COLOR.r * 1.05 - .12 + COLOR.g * .10 * COLOR.r;
		white = smoothstep(-.06, .12, cover - (.52 * thread + .30 * wide + .18 * fine));
		white *= smoothstep(.0, .45, COLOR.b + thread * .3 - .12);
		body = mix(stone, mix(deep, shallow, .62), smoothstep(.12, .55, COLOR.r + (wide - .5) * .3));
		bump = thread * .7 + fine * .3;
	} else {
		float slow = cloud(vec2(at.x * .30, at.y * .16)), rip = cloud(vec2(at.x * 1.15 + slow * 2., at.y * .55)), fine = cloud(vec2(at.x * 3.2, at.y * 1.7 + rip));
		body = mix(shallow, deep, smoothstep(.02, .62, COLOR.b + (slow - .5) * .12));
		body *= .92 + .16 * slow;
		float glint = smoothstep(.70, .76, .62 * rip + .38 * fine) * (.25 + .5 * UV2.x);                 // little running ripples
		body += vec3(.10, .15, .14) * glint;
		float shore = COLOR.g * 2.;                                                                 // metres
		float lap = .16 + .13 * fine + .06 * sin(TIME * .9 + UV.y * .7 + UV.x * .4);
		float line = 1. - smoothstep(lap, lap + .07, shore);
		float ring = (1. - smoothstep(.05, .10, abs(shore - .62 - .10 * sin(TIME * .55 + UV.x * .5)))) * smoothstep(.52, .66, rip) * .55;
		float froth = smoothstep(.0, .14, COLOR.r * 1.12 - (.40 * rip + .34 * fine + .26 * slow) - .06);
		white = clamp(max(line, max(ring, froth)), 0., 1.) * (1. - UV2.y);
		vec3 ribbon = max(mix(vec3(dot(river_deep, vec3(.3, .59, .11))), river_deep, 1.9), vec3(0.)) * 1.25;
		ribbon = mix(ribbon, ribbon * 1.6 + .03, smoothstep(.55, .75, slow * .7 + rip * .3) * .6);          // and its lighter patches
		body = mix(body, ribbon, UV2.y);
		bump = rip * .6 + fine * .4;
	}
	vec3 foam = COLOR.a > .5 ? mix(vec3(.60, .74, .74), foam_col, smoothstep(.22, .66, bump)) : foam_col * (.86 + .14 * bump);      // falling water shows its threads
	float rim = pow(1. - clamp(dot(NORMAL, VIEW), 0., 1.), 4.);
	body = mix(body, vec3(.50, .66, .72), rim * .45 * (1. - night * .8) * (COLOR.a > .5 ? 1. : 1. - UV2.y));      // the game's own river has no such sheen: where a reach turns into it, it goes
	ALBEDO = mix(body, foam, white);
	ROUGHNESS = mix(mix(.22, .46, COLOR.a), .85, white);
	SPECULAR = mix(.5, .15, white);
	EMISSION = foam * white * (vec3(.12, .10, .08) * night * step(.5, COLOR.a) + .06 * (1. - night)) + ALBEDO * lamp;      // the falls keep a glow of their own at night
	vec3 n = NORMAL + (VIEW_MATRIX * vec4((bump - .5) * .26, 0., (bump - .5) * .20, 0.) * (1. - .6 * COLOR.a)).xyz * (1. - white * .5);
	NORMAL = normalize(n);
}
