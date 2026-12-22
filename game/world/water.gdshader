// Reedy River + lakes, stylised (DESIGN.md "Art direction": water as flat colour with foam lines): a flat
// saturated body colour, thin drifting foam lines (contours of a slow noise field carried by the flow), simple
// sun sparkles (round glints on a hashed grid that flicker, day only), and a soft sky sheen from the radiance
// map at grazing angles (rough enough to read as colour, not a mirror). The ribbons float 0.1 m over the
// terrain (world_builder Y.water), so depth-based shore foam would light the whole river: none here.
// Opaque, the same on Forward+ and Mobile.
shader_type spatial;
render_mode cull_disabled;

global uniform float night;
uniform vec3 deep : source_color = vec3(0.09, 0.3, 0.33);
uniform vec3 foam_col : source_color = vec3(0.93, 0.96, 0.95);
uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 flow = vec2(0.03, 0.015);
uniform float sparkle = 1.6;
uniform float saturate = 1.9;   // world_builder's SEASON_WATER greys are muted: push them to a bold teal-green
uniform float lift = 1.25;
// Falls Park (Codex falls_park_foam.json): foam faces use the glTF atlas cell column 0, row 3; their UV
// remaps into falls_park_foam.png; the foam mask's alpha is drawn as crisp foam.
uniform bool use_foam = false;
uniform sampler2D foam_tex : source_color, filter_linear_mipmap, repeat_disable;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;  // world position: tiles match across meshes
	vec3 n1 = texture(ripples, w.xz * 0.05 + flow * TIME).rgb;
	vec3 n2 = texture(ripples, w.xz * 0.11 - flow.yx * TIME * 1.3).rgb;
	NORMAL_MAP = normalize(n1 + n2 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.35;
	vec2 fp = w.xz * 0.09 - flow * TIME * 10.0;
	float n = vnoise(fp) * 0.7 + vnoise(fp * 2.3 + 5.1) * 0.3;
	// build 3 playtest: the crisp contour lines read as road paint. Now a soft, broken, translucent, drifting foam wisp.
	float aa = fwidth(n) * 1.2 + 1e-4;
	float line = 1.0 - smoothstep(0.004, 0.03 + aa, abs(n - 0.5));
	float brk = smoothstep(0.42, 0.7, vnoise(w.xz * 0.35 + flow * TIME * 25.0 + vec2(7.3, 1.9)) * 0.65 + vnoise(w.xz * 1.1 - flow * TIME * 30.0) * 0.35);
	float foam = line * brk * 0.4;
	vec3 base = max(mix(vec3(dot(deep, vec3(0.3, 0.59, 0.11))), deep, saturate), vec3(0.0)) * lift;
	vec3 col = mix(base, base * 1.6 + 0.03, smoothstep(0.55, 0.75, n) * 0.6);  // painterly lighter patches (deep follows the season)
	vec2 g = w.xz * 2.6 + flow * TIME * 13.0;
	vec2 cell = floor(g);
	float hsh = h21(cell + floor(TIME * 1.5 + h21(cell) * 3.0));
	float glint = step(0.994, hsh) * (1.0 - smoothstep(0.12, 0.22, length(fract(g) - 0.5)));  // sparse: a few, not a starfield
	// The gentler reach through Unity Park is shaded by willow and
	// winterberry. Keep the moving glints narrow on the small screen.
	float park = 1.0 - smoothstep(250.0,325.0,distance(w.xz,vec2(-992.,-633.)));
	float shade = smoothstep(.2,.465,abs(UV.y-.5));
	col = mix(col, col*vec3(1.14,.92,.74) + vec3(.021,.008,.002), park*.81);
	col *= 1. - (shade*.22 + .05*n)*park;
	foam *= 1. - park*.81;
	ALBEDO = mix(col, foam_col, foam);
	EMISSION = vec3(1.0, 0.97, 0.9) * glint * sparkle * (1.0 - park*.42) * (1.0 - night) * (1.0 - foam);
	ROUGHNESS = mix(0.22, 0.6, foam);
	SPECULAR = 0.4;
	if (use_foam && floor(UV.x * 4.0) == 0.0 && floor(UV.y * 4.0) == 3.0) {
		vec2 tuv = clamp((UV - vec2(0.0025, 0.7525)) / 0.245, vec2(0.0), vec2(1.0));
		vec4 f = texture(foam_tex, tuv);
		float a = f.a * (0.8 + 0.2 * sin(TIME * 2.0 + w.x * 0.7));
		float k = smoothstep(0.45, 0.55, a);
		ALBEDO = mix(ALBEDO, foam_col, k);
		ROUGHNESS = mix(ROUGHNESS, 0.6, k);
	}
}
