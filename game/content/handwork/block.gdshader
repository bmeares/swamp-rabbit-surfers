// One half of a cut block, drawn as a few layers one above the other: what is cut away is open down to the bed. The top
// layer takes the ink where the roller has been. It shows the picture mirrored, as a block does.
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D plates : filter_linear_mipmap, repeat_disable;
uniform sampler2D rolled : filter_linear, repeat_disable;
uniform vec3 ink : source_color = vec3(.7, .3, .2);
uniform int part = 0;
uniform float full = 0.;
instance uniform float level = 1.;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x), mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), f.x), f.y);
}
void fragment() {
	vec4 cut = texture(plates, vec2(1. - UV.x, UV.y));
	if ((part == 0 ? cut.r : cut.g) < .5) discard;
	vec3 lino = vec3(.60, .545, .455) * (.94 + .1 * noise(UV * 180.));
	float n = noise(UV * vec2(150., 190.)) * .6 + noise(UV * vec2(38., 46.)) * .4;
	float wet = max(smoothstep(.30, .62, texture(rolled, UV).r + (n - .5) * .42), full) * step(.95, level);
	ALBEDO = mix(lino * mix(.38, 1., level), ink * (.93 + .12 * n), wet);
	ROUGHNESS = mix(.85, .24, wet);
	SPECULAR = mix(.2, .55, wet);
	NORMAL = normalize(NORMAL + vec3(dFdx(n), 0., dFdy(n)) * wet * .35);
}
