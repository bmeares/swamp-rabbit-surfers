// b47 (Bennett: "brick in Falls Park at the fork that goes near Passerelle"): the SRT slab past Larkin's to the Liberty
// Bridge fork (falls_district.gd SRT_BRICK) is red herringbone brick, not concrete. UV = world xz * 0.25 (TIER_UV), so
// the pattern is world-anchored and continuous across the slab's quads. Same palette as trail.gdshader's brick stretch.
shader_type spatial;
render_mode cull_back;
#include "res://world/paving.gdshaderinc"
uniform vec3 brick : source_color = vec3(0.55, 0.27, 0.2);  // sRGB, as road.gdshader's brick
uniform vec3 brick_alt : source_color = vec3(0.64, 0.36, 0.26);
uniform vec3 mortar_col : source_color = vec3(0.45, 0.4, 0.36);
global uniform float weather_wetness;
global uniform float weather_snow;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 wxz = UV * 4.0;  // metres
	float patches = vnoise(wxz * 0.11) * 0.6 + vnoise(wxz * 0.37) * 0.4;
	vec2 hq = vec2(wxz.x + wxz.y, wxz.x - wxz.y) * 0.7071 / 0.11;  // 45 degrees, 11 cm bricks
	vec2 footprint = fwidth(hq);
	float aa = max(footprint.x, footprint.y);
	vec3 hb = herringbone(hq, aa);
	vec3 c = mix(brick, brick_alt, mix(hash(hb.xy), 0.5, smoothstep(0.18, 0.65, aa))) * (0.92 + 0.12 * patches);
	c = mix(c, mortar_col, hb.z * 0.8);
	float wet = clamp(weather_wetness, 0.0, 1.0);
	c = mix(c, c * 0.62, wet);
	c = mix(c, vec3(0.88, 0.9, 0.94), clamp(weather_snow, 0.0, 1.0) * 0.7);
	ALBEDO = c;
	ROUGHNESS = mix(0.85, 0.3, wet);
}
