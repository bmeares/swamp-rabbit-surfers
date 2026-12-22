// Shared sand-coloured path and two rings of fired clay around the garden.
// World-aligned joints continue through the survey line intersections.
shader_type spatial;
global uniform float weather_wetness;
uniform vec2 center = vec2(-265.43, -424.19);
varying vec2 garden;

float grain(vec2 p) {
	vec3 k = fract(p.xyx * vec3(0.1031, 0.117, 0.0973));
	k += dot(k, k.yzx + 31.7);
	return fract((k.x + k.y) * k.z);
}

void vertex() {
	garden = (MODEL_MATRIX * vec4(VERTEX, 1.)).xz - center;
}

void fragment() {
	float footprint = clamp(length(fwidth(garden)), 0.001, 0.17);
	float near = 1. - smoothstep(0.021, 0.104, footprint);
	vec2 course = mat2(vec2(0.75, -0.66144), vec2(0.66144, 0.75)) * garden / vec2(0.535, 0.355);
	course.x += 0.5 * mod(floor(course.y), 2.);
	vec2 seams = abs(fract(course) - 0.5);
	float joint = smoothstep(0.47 - footprint, 0.501 + footprint, max(seams.x, seams.y));
	float fleck = grain(floor(garden * 65.)) - 0.5;
	float tint = grain(floor(course)) - 0.5;
	float stone = 1. + (0.11 * tint - 0.21 * joint + 0.093 * fleck) * near;
	float r = length(garden);
	float band = min(abs(abs(r - 5.95) - 0.615), abs(abs(r - 12.39) - 0.815));
	float clay = 1. - smoothstep(0.075 - footprint * 0.5, 0.081 + footprint * 0.5, band);
	float angle = atan(garden.y, garden.x);
	float blocks = angle * (r < 9. ? 27.215495 : 55.70423);
	float score = smoothstep(0.44 - footprint, 0.5 + footprint, abs(fract(blocks) - 0.5));
	vec3 brick = vec3(0.474, 0.18, 0.09) * (1. + near * (0.31 * score + 0.2 * (grain(vec2(floor(blocks), 1.)) - 0.5)));
	vec3 col = mix(vec3(0.595, 0.464, 0.315) * stone, brick, clay);
	ALBEDO = col * (1. - weather_wetness * 0.15);
	ROUGHNESS = 0.88 - weather_wetness * 0.29;
	SPECULAR = 0.2;
}
