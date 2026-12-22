shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Wrapping paper: a ground color with a small printed pattern, drawn in meters on the sides of the box.
uniform vec3 ground : source_color = vec3(.7, .12, .14);
uniform vec3 mark : source_color = vec3(1., .94, .8);
uniform vec3 second : source_color = vec3(.2, .42, .26);
uniform int pattern = 0;     // 0 plain, 1 stars, 2 dots, 3 slanted stripes, 4 plaid, 5 holly, 6 rabbits, 7 snowflakes, 8 trees
uniform float size = .085;   // from one print to the next

float ellipse(vec2 p, vec2 at, vec2 r, float turn) {
	p -= at;
	p = vec2(cos(turn) * p.x + sin(turn) * p.y, cos(turn) * p.y - sin(turn) * p.x);
	return (length(p / r) - 1.) * min(r.x, r.y);
}
float star(vec2 p, float r) {
	float a = atan(p.x, p.y);
	float k = 6.2831853 / 5.;
	a = abs(mod(a + k * .5, k) - k * .5);
	vec2 q = length(p) * vec2(cos(a), sin(a));
	vec2 tip = vec2(r, 0.);
	vec2 dent = r * .46 * vec2(cos(k * .5), sin(k * .5));
	vec2 edge = dent - tip;
	return dot(q - tip, normalize(vec2(edge.y, -edge.x)));
}
float rabbit(vec2 p) {
	float d = ellipse(p, vec2(-.07, -.17), vec2(.22, .15), .12);
	d = min(d, ellipse(p, vec2(.13, -.02), vec2(.125, .105), 0.));
	d = min(d, ellipse(p, vec2(.045, .22), vec2(.043, .175), .30));
	d = min(d, ellipse(p, vec2(.185, .23), vec2(.043, .175), -.12));
	return min(d, ellipse(p, vec2(-.30, -.12), vec2(.075, .075), 0.));
}
float flake(vec2 p) {
	float a = atan(p.y, p.x);
	float k = 6.2831853 / 6.;
	a = abs(mod(a, k) - k * .5);
	vec2 q = length(p) * vec2(cos(a), sin(a));
	float d = max(q.y - .022, q.x - .34);
	vec2 b = q - vec2(.20, 0.);
	b = vec2(b.x * .6 + b.y * .8, b.y * .6 - b.x * .8);
	return min(d, max(abs(b.y) - .02, abs(b.x - .05) - .07));
}
float tree(vec2 p) {
	float d = max(abs(p.x) - (.24 - p.y) * .52, abs(p.y - .02) - .23);
	return min(d, max(abs(p.x) - .035, abs(p.y + .27) - .06));
}
void fragment() {
	vec2 uv = UV / size;
	vec3 c = ground;
	if (pattern == 3) {
		float s = abs(fract((uv.x + uv.y) * .72) - .5);
		float w = fwidth(s);
		c = mix(c, mark, smoothstep(.25 - w, .25 + w, s));
		c = mix(c, second, (1. - smoothstep(.030 - w, .030 + w, abs(s - .115))));
	} else if (pattern == 4) {
		vec2 g = abs(fract(uv * .62) - .5);
		vec2 w = fwidth(g);
		vec2 wide = 1. - smoothstep(vec2(.17) - w, vec2(.17) + w, g);
		vec2 thin = 1. - smoothstep(vec2(.018) - w, vec2(.018) + w, abs(g - .33));
		c = mix(c, second, (wide.x + wide.y) * .46);
		c = mix(c, mark, max(thin.x, thin.y) * .85);
	} else if (pattern > 0) {
		float row = floor(uv.y);
		uv.x += .5 * mod(row, 2.);
		vec2 cell = floor(uv);
		vec2 p = fract(uv) - .5;
		p.y = -p.y;
		float turn = (fract(sin(dot(cell, vec2(12.9, 78.2))) * 437.5) - .5) * (pattern == 1 ? 1.1 : pattern == 5 ? .9 : .14);
		p = vec2(cos(turn) * p.x + sin(turn) * p.y, cos(turn) * p.y - sin(turn) * p.x);
		float d = 1.;
		if (pattern == 1) d = star(p, .30);
		else if (pattern == 2) d = length(p) - .19;
		else if (pattern == 5) {
			d = min(ellipse(p, vec2(-.17, .03), vec2(.19, .085), .42), ellipse(p, vec2(.17, .03), vec2(.19, .085), -.42));
			float berries = min(min(length(p - vec2(-.05, -.09)), length(p - vec2(.06, -.10))), length(p - vec2(.005, -.19))) - .058;
			float wb = fwidth(berries);
			c = mix(c, second, 1. - smoothstep(-wb, wb, berries));
		}
		else if (pattern == 6) d = rabbit(p * vec2(mod(cell.x, 2.) < 1. ? 1. : -1., 1.));
		else if (pattern == 7) d = flake(p);
		else d = tree(p);
		float w = fwidth(d);
		c = mix(c, mark, 1. - smoothstep(-w, w, d));
	}
	ALBEDO = c;
	ROUGHNESS = .55;
	SPECULAR = .38;
}
