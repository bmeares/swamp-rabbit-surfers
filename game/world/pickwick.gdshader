// One opaque material for the shop row. Vertex alpha selects glass, lamps,
// running bond or plain paint. UV on brick faces is distance in metres.
shader_type spatial;
render_mode cull_disabled;
#include "res://world/paving.gdshaderinc"
global uniform float night;

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	vec3 paint = COLOR.rgb;
	vec2 courses = UV / vec2(.32, .133);
	vec2 footprint = fwidth(courses);
	ROUGHNESS = .84;
	if (COLOR.a < .25) {
		EMISSION = paint * (.24 + 1.6 * night);
	} else if (COLOR.a < .5) {
		ROUGHNESS = .32;
		EMISSION = vec3(.66, .36, .14) * (.05 + .62 * night);
	} else if (COLOR.a < .75) {
		vec3 brick = bond_joints(courses, footprint, vec2(.066, .12));
		float dye = fract(dot(brick.xy, vec2(.763, .431)));
		float detail = 1.0 - smoothstep(.26, .88, max(footprint.x, footprint.y));
		paint *= 1.0 + (dye - .5) * detail * .26;
		paint = mix(paint, vec3(.56, .41, .31), brick.z * .58);
	}
	ALBEDO = paint;
}
