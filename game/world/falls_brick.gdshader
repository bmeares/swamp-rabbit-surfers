// b47 (Bennett: "brick in Falls Park at the fork that goes near Passerelle"): the SRT slab past Larkin's to the Liberty
// Bridge fork (falls_district.gd SRT_BRICK) is red herringbone brick, not concrete. UV = world xz * 0.25 (TIER_UV), so
// the pattern is world-anchored and continuous across the slab's quads. Same palette as trail.gdshader's brick stretch.
shader_type spatial;
render_mode cull_back;
uniform vec3 brick : source_color = vec3(0.55, 0.27, 0.2);  // sRGB, as road.gdshader's brick
uniform vec3 brick_alt : source_color = vec3(0.64, 0.36, 0.26);
uniform vec3 mortar_col : source_color = vec3(0.45, 0.4, 0.36);
global uniform float weather_wetness;
global uniform float weather_snow;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// 90-degree herringbone of 2:1 bricks in brick-width units: (brick id, mortar 0..1).
vec3 herringbone(vec2 uv, float aa) {
	vec2 cell = floor(uv);
	vec2 f = fract(uv);
	float d = mod(cell.x - cell.y, 4.0);
	float m = 0.09;
	float e_l = 1.0 - smoothstep(m, m + aa, f.x);
	float e_r = smoothstep(1.0 - m - aa, 1.0 - m, f.x);
	float e_b = 1.0 - smoothstep(m, m + aa, f.y);
	float e_t = smoothstep(1.0 - m - aa, 1.0 - m, f.y);
	float mortar;
	vec2 id;
	if (d < 0.5) { mortar = max(e_l, max(e_b, e_t)); id = cell; }
	else if (d < 1.5) { mortar = max(e_r, max(e_b, e_t)); id = cell - vec2(1.0, 0.0); }
	else if (d < 2.5) { mortar = max(max(e_l, e_r), e_t); id = cell + vec2(500.0, -1.0); }
	else { mortar = max(max(e_l, e_r), e_b); id = cell + vec2(500.0, 0.0); }
	return vec3(id, mortar);
}

void fragment() {
	vec2 wxz = UV * 4.0;  // metres
	float patches = vnoise(wxz * 0.11) * 0.6 + vnoise(wxz * 0.37) * 0.4;
	vec2 hq = vec2(wxz.x + wxz.y, wxz.x - wxz.y) * 0.7071 / 0.11;  // 45 degrees, 11 cm bricks
	float aa = clamp(fwidth(hq.x), 0.02, 0.5);
	vec3 hb = herringbone(hq, aa);
	vec3 c = mix(brick, brick_alt, hash(hb.xy)) * (0.92 + 0.12 * patches);
	c = mix(c, mortar_col, hb.z * 0.8 * (1.0 - smoothstep(0.25, 0.5, aa)));
	float wet = clamp(weather_wetness, 0.0, 1.0);
	c = mix(c, c * 0.62, wet);
	c = mix(c, vec3(0.88, 0.9, 0.94), clamp(weather_snow, 0.0, 1.0) * 0.7);
	ALBEDO = c;
	ROUGHNESS = mix(0.85, 0.3, wet);
}
