// The shadow of a fish close under the surface, soft, with a tail that beats.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never, specular_disabled, unshaded;
instance uniform float fade = 0.;
instance uniform float beat = 5.;
instance uniform float swing = .10;
instance uniform float whiskers = 0.;
uniform float night = 0.;

void fragment() {
	float x = UV.x;                                  // 0 the nose, 1 the tip of the tail
	float y = (UV.y - .5) * .62 - sin(TIME * beat - x * 3.6) * swing * x * x;
	float k = clamp(x / .78, 0., 1.);
	float w = .150 * pow(sin(3.14159 * pow(k, .60)), .80) * step(x, .78);
	float t = clamp((x - .70) / .30, 0., 1.);
	w = max(w, step(.70, x) * mix(.018, .135, t));
	float notch = max(0., (x - .90) * 1.1);          // the tail is forked
	float in_ = (w - abs(y)) / .040;
	in_ = min(in_, x > .90 ? (abs(y) - notch) / .02 + .5 : 9.);
	float fin = (.052 - length(vec2((x - .33) * .55, abs(y) - .150))) / .035;      // two fins to the sides
	float a = clamp(max(in_, fin * .8), 0., 1.) * smoothstep(1., .94, x) * smoothstep(0., .03, x);
	float hair = smoothstep(.010, .003, abs(abs(y) - .055 - (.10 - x) * .9)) * step(x, .13) * step(.015, x);      // and four long whiskers
	hair += smoothstep(.009, .003, abs(abs(y) - .100 - x * .42)) * step(x, .16) * step(.02, x);
	a = max(a, hair * whiskers);
	// round it the water is a little lighter, the way it is over a shallow place: a dark fish shows in a dark river too
	float r = length(vec2((x - .44) * (x < .44 ? 2.35 : 1.80), y * 3.1));
	float pale = smoothstep(1., .25, r) * (1. - a);
	vec3 water = mix(vec3(.30, .47, .47), vec3(.20, .32, .36), night);
	vec3 back = mix(vec3(.006, .022, .026), vec3(.010, .020, .034), night);
	float over = pale * mix(.42, .50, night);
	ALPHA = (a * .86 + over) * fade;
	ALBEDO = mix(water, back, a * .86 / max(a * .86 + over, .001));
}
