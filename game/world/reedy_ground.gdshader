// The banks of the Reedy in Falls Park. The model carries the painted earth (COLOR.rgb) and how much lawn grows on it (COLOR.a);
// the lawn is the park's own Terrain3D grass with the same tint from the aerial picture (and the average of its slow colour drift),
// so there is no seam where the model meets the surrounding land.
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
global uniform float weather_snow;
global uniform float night;
#include "res://world/reedy_lights.gdshaderinc"
uniform bool use_lawn = false;
uniform sampler2D lawn_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 lawn_tint = vec3(1.0);
uniform float lawn_uv = 0.04;      // terrain_tex.json's .08, halved by Terrain3D's own control scale
uniform sampler2D tint_tex : filter_linear, repeat_disable, hint_default_white;      // half the lawn's tint from the aerial picture (reedy_field.gd)
uniform vec4 tint_box = vec4(0.);
varying vec2 plan;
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
	plan = (VERTEX.xz - tint_box.xy) * tint_box.zw;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz);
	lamp = falls_light(wp, wn, night);
}
void fragment() {
	float up = clamp(normalize(wn).y, 0., 1.);
	float broad = cloud(wp.xz * .42), fine = cloud(wp.xz * 2.7 + wp.y);
	vec3 earth = pow(max(COLOR.rgb, vec3(0.)), vec3(2.2)) * (.84 + .20 * broad + .14 * fine);
	vec3 turf = use_lawn ? texture(lawn_tex, wp.xz * lawn_uv).rgb * lawn_tint * texture(tint_tex, plan).rgb * 2. * vec3(.90, .93, .78) : vec3(.205, .325, .070) * (.86 + .3 * broad);
	float g = smoothstep(.30, .70, COLOR.a + (fine - .5) * .34 + (broad - .5) * .25);      // the grass ends in tufts, not in a fade
	float snow = clamp(weather_snow, 0., 1.) * smoothstep(.3, .8, up) * (1. - (use_lawn ? g : 0.)) * .85;
	ALBEDO = mix(mix(earth, turf, g), vec3(.90, .92, .96), snow);
	ROUGHNESS = .96;
	SPECULAR = .15;
	EMISSION = ALBEDO * lamp;
}
