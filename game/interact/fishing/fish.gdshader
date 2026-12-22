// Everything that comes out of the water: a painted coat, wet where it is smooth, and a tail that beats. The vertex paint
// multiplies the sheet (finds carry only paint), its alpha is how wet the thing is. beat bends the body, most at the tail.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform float beat = 0.;      // how far the tail swings, in body lengths
instance uniform float pace = 9.;      // beats, rad/s
varying float wet;

void vertex() {
	float back = clamp(.42 - VERTEX.x, 0., 1.);
	float swing = sin(TIME * pace + back * 3.2) * beat * back * back;
	VERTEX.z += swing;
	NORMAL = normalize(NORMAL + vec3(cos(TIME * pace + back * 3.2) * beat * back * 1.6 * NORMAL.z, 0., 0.));
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	wet = COLOR.a;
}

void fragment() {
	vec4 coat = texture(sheet, UV);
	float shine = coat.a * wet;
	ALBEDO = coat.rgb * COLOR.rgb;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ROUGHNESS = mix(.86, .10, shine);
	SPECULAR = mix(.25, .62, shine);
	RIM = .22 * shine;
	RIM_TINT = .6;
	BACKLIGHT = ALBEDO * .22 * (1. - shine);
}
