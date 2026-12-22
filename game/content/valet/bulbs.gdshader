// The bulb string at the bike valet. COLOR.a marks glass. They light at night with every other lamp (night), and one
// after another when the golden hour comes at the end of a day at the stand (lit).
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
instance uniform float lit = 0.;
varying float order;

void vertex() {
	order = fract(sin(floor(VERTEX.x * 2.3) * 12.99 + floor(VERTEX.z * 2.3) * 4.1) * 43.7);
}

void fragment() {
	float on = max(night, smoothstep(order * .7, order * .7 + .3, lit));
	ALBEDO = COLOR.rgb * mix(1., .9, COLOR.a);
	ROUGHNESS = mix(.8, .25, COLOR.a);
	EMISSION = COLOR.a * mix(COLOR.rgb * .10, vec3(1.5, .92, .34), on);
}
