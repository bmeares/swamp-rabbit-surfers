// A sheet of printing paper. Flat it is a finished print. On the block (bends) its back is up and blank; pulled off, it
// rolls over to the left like the page of a book and shows what is on it.
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D plates : filter_linear_mipmap, repeat_disable;
uniform vec3 ink_a : source_color = vec3(.7, .3, .2);
uniform vec3 ink_b : source_color = vec3(.2, .4, .5);
uniform bool bends = false;
uniform float fold = 1.;       // 1 lies on the block, 0 is all turned over
uniform float wide = .5;       // m, only for the fold
uniform float pressed = 0.;    // how much shows through its back
const float R = .042;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x), mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), f.x), f.y);
}
void vertex() {
	if (bends) {
		float s = VERTEX.x + wide * .5 - fold * wide;
		if (s > 0.) {
			float a = min(s / R, PI);
			float along = fold * wide - wide * .5 + R * sin(a) - max(s - PI * R, 0.);
			VERTEX.x = along;
			VERTEX.y += R * (1. - cos(a));
			NORMAL = normalize(vec3(sin(a), cos(a), 0.));
		}
	}
}
void fragment() {
	vec2 uv = bends ? vec2(1. - UV.x, UV.y) : UV;
	vec2 q = (uv - .5) * 1.09 + .5;
	float on = step(0., q.x) * step(q.x, 1.) * step(0., q.y) * step(q.y, 1.);
	float a = texture(plates, q + vec2(.0022, -.0016)).r * on;      // the two plates never sit quite alike
	float b = texture(plates, q).g * on;
	float grain = noise(uv * vec2(230., 288.)) * .6 + noise(uv * vec2(61., 76.)) * .4;
	float worn = smoothstep(.10, .27, grain);
	float shown = bends && FRONT_FACING ? pressed * .13 : 1.;
	vec3 paper = vec3(.972, .935, .845) * (.975 + .035 * noise(uv * vec2(90., 420.)));
	vec3 col = mix(paper, paper * ink_a * .22 + ink_a * .80, a * worn * shown);
	col = mix(col, paper * ink_b * .22 + ink_b * .80, b * worn * shown);
	ALBEDO = col;
	ROUGHNESS = mix(.92, .62, max(a, b) * shown);
	SPECULAR = .3;
	if (!FRONT_FACING) NORMAL = NORMAL;
}
