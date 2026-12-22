// The Reedy's granite. The model carries the painting (warm sunny tops, plum hollows, dark wet stone, COLOR.a = wetness);
// this adds the grain you see from the saddle: soft weather patches, split lines on steep faces, a sheen where it is wet, snow.
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
global uniform float weather_snow;
global uniform float night;
#include "res://world/reedy_lights.gdshaderinc"
uniform float seams = 1.;      // 0 on laid stone and paving
varying vec3 wp;
varying vec3 wn;
varying vec3 lamp;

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
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz);
	lamp = falls_light(wp, wn, night);
}
void fragment() {
	vec3 n = normalize(wn);
	float up = clamp(n.y, 0., 1.);
	vec3 rock = pow(max(COLOR.rgb, vec3(0.)), vec3(2.2));      // max: at a triangle's rim a dark colour can come in below zero
	vec2 st = wp.xz + vec2(.7, .5) * wp.y;
	float broad = cloud(st * .52), fine = cloud(st * 3.1 + broad * 2.);
	rock *= .86 + .20 * broad + .10 * fine;
	rock = mix(rock, rock * vec3(.98, 1.03, 1.02) + .025, smoothstep(.62, .80, broad) * up);     // pale lichen on the backs
	// the stone parts in sheets: here and there a long level seam on a steep face
	float here = cloud(vec2(wp.x + wp.z, wp.y * 2.) * .27 + 11.);
	float w = wp.y * .92 + .9 * cloud(wp.xz * .21) + .16 * fine, aa = fwidth(w) * 1.3;
	float seam = 1. - smoothstep(.012 + aa * .3, .045 + aa, abs(fract(w) - .5));
	rock *= 1. - .30 * seams * seam * smoothstep(.66, .34, up) * smoothstep(.40, .62, here) * smoothstep(.6, .15, aa);
	float wet = COLOR.a;
	float snow = clamp(weather_snow, 0., 1.) * smoothstep(.35, .8, up) * (1. - wet) * (.75 + .25 * broad);
	ALBEDO = mix(rock, vec3(.90, .92, .96), snow);
	ROUGHNESS = mix(mix(.92, .36, wet), .8, snow);
	SPECULAR = mix(.2, .45, wet);
	EMISSION = ALBEDO * lamp;
}
