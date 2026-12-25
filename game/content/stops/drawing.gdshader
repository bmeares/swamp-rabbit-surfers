// A drawing that comes into being while she draws it: first the pencil, from the left to the right, then the colors.
// The picture holds the finished painting in its upper half and the pencil lines alone in the lower one.
// chalk: nothing but the strokes, on whatever lies below.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float done = 0.;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x), mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), f.x), f.y);
}
void fragment() {
	vec3 sheet = vec3(.985, .952, .872) * (.985 + .02 * noise(UV * 160.));
	float ragged = (noise(UV * vec2(5., 9.)) - .5) * .22;
	float pencil = smoothstep(0., .06, done * 2.3 - UV.x - ragged - .12);
	float color = smoothstep(0., .28, (done - .42) * 2.4 - UV.x * .8 - ragged - .05);
	vec4 lines = texture(art, vec2(UV.x, .5 + UV.y * .5));
	vec4 paint = texture(art, vec2(UV.x, UV.y * .5));
	vec3 col = mix(sheet, lines.rgb, pencil);
	ALBEDO = mix(col, paint.rgb, color);
	EMISSION = ALBEDO * .12;
	ROUGHNESS = .95;
	SPECULAR = .2;
}
