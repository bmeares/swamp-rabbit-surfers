// The rod: a meter ninety of painted wood that bends more the nearer it is to its tip. tackle.gd knows the same curve, so
// the line starts where the tip really is.
shader_type spatial;
render_mode cull_back, diffuse_burley;
instance uniform float bend = 0.;                  // m the tip is pulled aside
instance uniform vec3 way = vec3(0., 0., 1.);      // to where, in the rod's own space
varying float wet;

void vertex() {
	float s = clamp(VERTEX.y / 1.9, 0., 1.);
	VERTEX += way * bend * s * s;
	VERTEX.y -= .55 * bend * bend * s * s * s;
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	wet = COLOR.a;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(.88, .18, wet);
	SPECULAR = mix(.2, .6, wet);
}
