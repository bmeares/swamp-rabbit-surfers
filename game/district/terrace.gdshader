// Clay pavers in running bond, with limestone courses leading to the park.
shader_type spatial;
render_mode cull_disabled;
#include "res://world/paving.gdshaderinc"
global uniform float weather_snow;
global uniform float weather_wetness;
global uniform float night;
varying vec2 site;
void vertex() {
	vec2 q = (MODEL_MATRIX * vec4(VERTEX, 1.)).xz - vec2(147.1, -78.5);
	site = vec2(dot(q,vec2(.9347,.3564)),dot(q,vec2(-.3564,.9347)));
}
void fragment() {
	vec2 size = vec2(.46,.23);
	vec2 width = fwidth(site);
	vec3 block = bond_joints(site / size,width / size,vec2(.013,.025));
	float tint = fract(dot(fract(block.xy * vec2(.417,.673)), vec2(4.7,9.3)));
	tint = mix(tint,.5,smoothstep(.04,.23,max(width.x,width.y)));
	float line = band_aa(abs(site.x-100.),1.82,2.18,width.x);
	vec3 brick = mix(vec3(.31,.128,.076),vec3(.50,.265,.168),tint);
	brick = mix(brick,vec3(.66,.55,.42),line) * (1.-.38*block.z);
	ALBEDO = mix(brick,vec3(.83,.85,.89),weather_snow*.83);
	ROUGHNESS = .9 - .52 * weather_wetness;
	EMISSION = brick * night * vec3(.22,.15,.09);
}
