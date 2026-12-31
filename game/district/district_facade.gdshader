// b36 DISTRICT: one facade shader for the Falls Park Conference District buildings (district_kit.gd).
// Per vertex: COLOR = the wall colour, UV = (metres along the wall, metres above the mass's base), UV2 = (seed, mass
// height). Walls get a window grid (cell = win_size m, pane = pane_frac of a cell) over a taller glass ground floor;
// roofs (normal up) are flat membrane. Night windows reuse the shared night_windows.gdshaderinc (stable per cell,
// staggered switch-on at dusk, no flicker), driven by the global `night` (world/env.gd).
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
#include "res://world/night_windows.gdshaderinc"

uniform vec3 glass_col : source_color = vec3(0.17, 0.24, 0.29);
uniform vec3 sky_col : source_color = vec3(0.55, 0.66, 0.74);
uniform vec3 trim_col : source_color = vec3(0.92, 0.9, 0.85);
uniform vec3 roof_col : source_color = vec3(0.42, 0.42, 0.41);
uniform vec2 win_size = vec2(3.0, 3.4);
uniform vec2 pane_frac = vec2(0.62, 0.62);
uniform float ground_h = 5.0;      // ground floor glass band height (lobbies, cafes)
uniform float lit_share = 0.6;
uniform float night_energy = 1.8;
varying vec3 wn;
varying vec2 wall;
varying flat vec2 meta;   // b95: per-mass constants (seed, mass height), uninterpolated (see building.gdshader wall_id)

void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wall = UV;
	meta = UV2;
}

float band(float x, float w, float a, float b) {   // anti-aliased box pulse on fract(x) in [a, b]
	float f = fract(x);
	float e = max(w, 1e-4);
	return smoothstep(a - e, a + e, f) * (1.0 - smoothstep(b - e, b + e, f));
}

void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(2.2));  // the walls' colours are written as they should look (sRGB)
	float seed = meta.x;
	vec3 c;
	vec3 lights = vec3(0.0);
	float rough = 0.85;
	if (wn.y > 0.6) {
		c = roof_col * (0.92 + 0.12 * seed);
		rough = 0.95;
	} else if (wn.y < -0.6) {
		c = base * 0.5;
	} else {
		float h = wall.y;
		float H = meta.y;
		vec2 g = vec2(wall.x / win_size.x, (h - ground_h) / win_size.y);
		vec2 fw = fwidth(g);
		float far = smoothstep(0.2, 0.55, max(fw.x, fw.y));
		float px = (1.0 - pane_frac.x) * 0.5;
		float py = (1.0 - pane_frac.y) * 0.5;
		float upper = step(0.0, g.y) * step(h, H - 1.1);
		float pane = band(g.x, fw.x, px, 1.0 - px) * band(g.y, fw.y, py, 1.0 - py) * upper;
		float lobby = step(0.6, h) * step(h, ground_h - 0.7);
		float mull = band(wall.x / 2.0, fwidth(wall.x / 2.0), 0.06, 1.0);
		float lob = lobby * mull;
		float cap = step(H - 1.1, h);
		float slab = (1.0 - band(g.y, fw.y, 0.0, 0.93)) * upper;   // a thin floor-slab line each storey
		vec3 wallc = mix(base, base * 0.86, slab * 0.6);
		wallc = mix(wallc, trim_col, cap * 0.8);
		wallc = mix(wallc, base * 0.62, step(h, 0.6));
		vec3 glass = mix(glass_col, sky_col, 0.27 * clamp(fract(g.y) + 0.15 * wn.x, 0.0, 1.0));
		float gl = clamp(mix(pane, 0.55 * pane_frac.x * pane_frac.y * upper, far) + lob, 0.0, 1.0);
		c = mix(wallc, glass, gl);
		rough = mix(0.82, 0.18, gl);
		if (night > 0.0) {
			vec3 cell = nw_cell(floor(g) + vec2(seed * 97.0, 0.0), seed, lit_share) * nw_interior(fract(g), far);
			vec3 near_l = cell * pane;
			vec3 far_l = nw_avg(lit_share) * pane_frac.x * pane_frac.y * upper;
			vec3 lob_l = vec3(1.0, 0.62, 0.32) * NW_GAIN * 0.85 * lob * smoothstep(0.1, 0.5, night);
			lights = (mix(near_l, far_l, far) + lob_l) * night_energy;
		}
	}
	ALBEDO = c;
	EMISSION = lights;
	ROUGHNESS = rough;
	SPECULAR = 0.45;
}
