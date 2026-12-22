// LiDAR infill for the Poinsett block. The doors and windows belong to
// the surveyed street faces. Keep the stairwells and parapets solid.
shader_type spatial;
render_mode cull_disabled;
uniform vec4 wall_color : source_color = vec4(.445, .244, .212, 1.);
uniform vec4 roof_color : source_color = vec4(.51, .46, .395, 1.);
varying vec3 world;
varying vec3 local_normal;
void vertex() {
	local_normal = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}
void fragment() {
	float line = fract(world.y * 7.);
	float aa = fwidth(world.y) * 7.;
	float course = (1. - smoothstep(.15, .64, aa)) * (1. - smoothstep(.07, .11 + aa, line));
	vec3 masonry = wall_color.rgb + vec3(.084,.062,.037)*course;
	ALBEDO = mix(masonry, roof_color.rgb, smoothstep(.4, .8, abs(local_normal.y)));
	ROUGHNESS = .88;
}
