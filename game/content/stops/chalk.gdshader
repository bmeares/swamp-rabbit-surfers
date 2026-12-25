// Chalk on the trail. It gives way to the grain of the ground and comes stroke by stroke.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float done = 0.;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x), mix(hash(i + vec2(0., 1.)), hash(i + vec2(1., 1.)), f.x), f.y);
}
void fragment() {
	vec4 c = texture(art, UV);
	float ragged = (noise(UV * vec2(6., 6.)) - .5) * .2;
	float here = smoothstep(0., .08, done * 1.5 - (UV.x * .7 + (1. - UV.y) * .3) - ragged - .1);
	float grain = .62 + .38 * smoothstep(.25, .62, noise(UV * 150.) * .6 + noise(UV * 47.) * .4);
	ALBEDO = c.rgb;
	ALPHA = c.a * here * grain * .92;
	ROUGHNESS = 1.;
	SPECULAR = 0.;
}
