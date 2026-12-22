// The round card with half a ribbon on it: over the head of whoever waits, over the saddle it is tied to.
shader_type canvas_item;
#include "res://content/valet/ribbon.gdshaderinc"
uniform float px = 100.;                           // the whole square
uniform vec4 paper : source_color = vec4(1., .945, .84, 1.);
uniform vec4 ink : source_color = vec4(.145, .094, .067, 1.);
uniform vec4 ground : source_color = vec4(1.);
uniform vec4 mark : source_color = vec4(1.);
uniform int pattern = 0;
uniform int half_side = 0;                         // -1 the saddle's half, 1 the owner's, 0 both

void fragment() {
	vec2 p = (UV - .5) * vec2(1., -1.) * px;
	float r = px * .5 - 7.;
	float d = length(p) - r;
	vec2 u = p / r;
	float e = 1.1 / r;
	float wave = .10 * sin(u.x * 3.6 + TIME * 1.6);
	vec2 q = vec2(u.x, u.y - wave);
	float teeth = .10 * abs(fract(q.y * 2.1 + .25) - .5) * 2.;
	float from = half_side > 0 ? -.60 + teeth : -.80;
	float to = half_side < 0 ? .50 + teeth : .80;
	float band = smoothstep(.42 + e, .42 - e, abs(q.y)) * smoothstep(from - e, from + e, q.x) * smoothstep(to + e, to - e, q.x);
	vec3 c = mix(paper.rgb, ribbon_color(vec2(q.x * 1.25, q.y / .84 + .5), pattern, ground.rgb, mark.rgb, e * 1.6), band);
	c = mix(c, ground.rgb, smoothstep(-r * .10 - .8, -r * .10 + .8, d));
	c = mix(c, ink.rgb, smoothstep(-2.4, -1.0, d) * .8);
	float shade = smoothstep(7., 0., length(p + vec2(0., 2.5)) - r) * .30;
	float inside = smoothstep(.8, -.8, d);
	COLOR = vec4(mix(ink.rgb, c, inside), max(inside, shade) * COLOR.a);
}
