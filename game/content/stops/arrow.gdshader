shader_type spatial;
// A small cream button with an arrow: which way to push the stick for the bell above it. It brightens when that bell rings.
render_mode unshaded, depth_draw_never, shadows_disabled;
uniform float turn = 0.0;                       // 0 up, quarter turns to the right
uniform float lit : hint_range(0, 1) = 0.0;
uniform float shown : hint_range(0, 1) = 0.0;
void fragment() {
	vec2 p = (UV - .5) * 2.0;
	float r = length(p);
	float a = turn * 1.5707963;
	p = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * p;
	p.y += .06;
	float edge = max(abs(p.x) * .87 - p.y * .5 - .20, p.y - .32);      // a triangle, its tip up (UV runs down)
	float w = fwidth(r) * 1.2;
	float sign_in = 1.0 - smoothstep(-w, w, edge - .06);
	float disc = 1.0 - smoothstep(.92 - w, .92, r);
	vec3 cream = mix(vec3(1.0, .91, .74), vec3(1.0, .74, .25), lit);
	ALBEDO = mix(cream, vec3(.14, .075, .045), sign_in);
	ALPHA = disc * shown;
}
