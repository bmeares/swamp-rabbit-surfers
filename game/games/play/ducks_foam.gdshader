shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
// The froth at the foot of the falls: many soft bubbles that swell and sink, each at its own time.
uniform float river_time = 0.0;
varying float up;
void vertex() {
	float t = river_time * 2.2 + float(INSTANCE_ID) * 1.7;
	VERTEX *= 1.0 + .16 * sin(t);
	VERTEX.y += .14 * sin(t * .7 + 1.0);
	up = NORMAL.y * .5 + .5;
}
void fragment() {
	ALBEDO = mix(vec3(.70, .89, .90), vec3(1.0), smoothstep(.15, .8, up));
	EMISSION = ALBEDO * .22;
	ROUGHNESS = 1.0;
}
