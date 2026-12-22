// OSM footprints with no kit module (world_builder _box): a clean colour block with crisp trim and a window grid
// (DESIGN.md "Art direction": buildings as colour blocks with crisp trim, windows and signage; never a blank box).
// Per vertex: COLOR = the wall colour, UV = (floor(wall length m) + building seed, metres along the wall),
// UV2 = (base y, top y). Walls: a darker plinth, a lighter parapet cap, windows on a 3 m x 3.2 m grid centred on each
// wall (dark glass with a sky sheen, light frames and sills), a taller shopfront band on the ground floor of every
// third building; roofs a flat tar grey. Box-filtered like windows.gdshader, fading to the average when the cells get
// small. Night windows (b33): lit here, on the same window grid that is drawn (night_windows.gdshaderinc), one stable
// lit state per window cell, staggered switch-on at dusk, fading to the average glow in the distance; these meshes no
// longer get the windows.gdshader overlay (world_builder _win_ok), which drew a second, misaligned world-space grid in
// an extra additive pass.
//
// Surface grain (build 3): the wall colour stays the per-building vertex colour (real neighbourhood tone); the photo
// luminance from assets/v3/textures/surface_atlas.png (Bennett's photographs, see tools/textures/manifest.json) is
// multiplied in: red-ish walls get Greenville mill brick, light walls painted brick / stucco, dark neutral walls gray
// brick; roofs get flat-deck membrane (or shingle courses on low buildings). One fetch per fragment.
shader_type spatial;
render_mode cull_disabled;
#include "res://world/surface_atlas.gdshaderinc"
global uniform float night;
#include "res://world/night_windows.gdshaderinc"

uniform vec3 roof_col : source_color = vec3(0.36, 0.34, 0.33);
uniform vec3 glass_col : source_color = vec3(0.15, 0.21, 0.28);
uniform vec3 sky_col : source_color = vec3(0.53, 0.63, 0.73);
uniform vec3 trim_col : source_color = vec3(0.97, 0.886, 0.765);
uniform float lit_share = 0.6;
uniform float night_energy = 1.7;
varying vec3 wpos;
varying vec4 wall;   // seed, along, wall length, 0
varying vec2 span;   // base y, top y

varying flat vec3 face_normal;
// b95: the per-wall constants (building seed, wall length) go to the fragment stage uninterpolated. As smooth
// varyings they came back a float ulp off from pixel to pixel (perspective interpolation of equal values is not
// exact), and the night-window hash turns one ulp into a different lit state / tone: salt-and-pepper panes and
// panes split along the wall's triangle edge (RTX 5060, build/b95/render/gpu/b3-fwd-win-before).
varying flat vec2 wall_id;   // seed, wall length

void vertex() {
	face_normal = NORMAL;
	wall_id = vec2(fract(UV.x), floor(UV.x));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall = vec4(fract(UV.x), UV.y, floor(UV.x), 0.0);
	span = UV2;
}

float ipulse(float x, float a, float b) {
	return floor(x) * (b - a) + clamp(fract(x), a, b) - a;
}

float fpulse(float x, float w, float a, float b) {
	w = max(w, 1e-4);
	return (ipulse(x + 0.5 * w, a, b) - ipulse(x - 0.5 * w, a, b)) / w;
}

void fragment() {
	// gradients for the photo grain, taken outside every branch (metres along the wall / up the wall / on the roof)
	vec2 gwx = vec2(dFdx(wall.y), dFdx(wpos.y));
	vec2 gwy = vec2(dFdy(wall.y), dFdy(wpos.y));
	vec2 grx = dFdx(wpos.xz);
	vec2 gry = dFdy(wpos.xz);
	vec3 fn = normalize(face_normal);
	vec3 base = COLOR.rgb;
	// The City's untextured massing uses white for many lots. Keep a light
	// limestone reading, but stop those walls from becoming blank white slabs.
	float chalk = smoothstep(0.78, 0.96, min(base.r, min(base.g, base.b)));
	base = mix(base, vec3(0.72, 0.66, 0.58), chalk * 0.48);
	float seed = wall_id.x;
	// A thin wash over each lot. Warm clay on the low-rise blocks and
	// pale limestone on towers, preserving the survey colour underneath.
	float high = smoothstep(11.0, 28.0, span.y - span.x);
	vec3 clay = mix(vec3(.51,.155,.085), vec3(.82,.39,.19), seed);
	vec3 stone = mix(vec3(.48,.42,.38), vec3(.80,.66,.48), seed);
	vec3 pigment = mix(clay, stone, max(high, chalk));
	base = mix(base, pigment, .32);
	if (abs(fn.y) > 0.5) {  // roof: tar grey with a faint per-building shift and a lighter parapet line
		bool low = span.y - span.x < 8.0;
		float rg = clamp(atlas_detail(low ? 11 : 13, (wpos.xz + vec2(seed * 40.0, seed * 17.0)) / 3.0, grx / 3.0, gry / 3.0), 0.55, 1.5);
		ALBEDO = roof_col * (0.9 + 0.2 * seed) * mix(1.0, rg, 0.43);
		ROUGHNESS = 0.95;
	} else {
		float h = wpos.y - span.x;
		float H = span.y - span.x;
		float L = max(wall_id.y, 1.0);
		float n = max(floor((L - 0.8) / 3.0), 0.0);          // window columns, centred on the wall
		float u = (wall.y - (L - n * 3.0) * 0.5) / 3.0;
		float inside = step(0.0, u) * step(u, n);
		float shop = step(0.66, fract(seed * 7.13)) * step(6.0, H);  // shopfront band: taller glass on the ground floor
		float v = (h - 0.9 - shop * 3.4) / 3.2;
		vec2 g = vec2(u, v);
		vec2 w = fwidth(g);
		float rowtop = (floor(v) + 0.8) * 3.2 + 0.9 + shop * 3.4;  // whole windows only, under the parapet
		float rows = step(0.0, v) * step(rowtop, H - 0.6);
		float win = fpulse(g.x, w.x, 0.2, 0.8) * fpulse(g.y, w.y, 0.25, 0.8) * inside * rows;
		float frame = fpulse(g.x, w.x, 0.16, 0.84) * fpulse(g.y, w.y, 0.2, 0.84) * inside * rows - win;
		float sill = fpulse(g.x, w.x, 0.14, 0.86) * fpulse(g.y, w.y, 0.17, 0.25) * inside * rows;
		// the shopfront: a glass band 1.0 .. 3.6 m with mullions every 1.5 m, a sign band above it
		float sg = shop * step(1.0, h) * step(h, 3.6) * fpulse(wall.y / 1.5, fwidth(wall.y / 1.5), 0.08, 1.0);
		float band = shop * step(3.6, h) * step(h, 4.2);
		float far = smoothstep(0.11, 0.34, max(w.x, w.y));
		vec3 lights = vec3(0.0);
		if (night > 0.0) {
			// per window cell (column, storey, wall length, building seed): one calm state; the shop band per building
			// b95: the lit pattern is offset per wall PLANE (its facing), not per facet length. The City massings draw one
			// wall as several coplanar facets of different lengths (stepped tiers); with the length in the hash, two facets
			// whose window grids coincide disagreed about the same window, and it showed half lit along the facet edge.
			vec2 plane_cell = vec2(floor(fn.x * 16.0 + 0.5) * 29.0 + floor(fn.z * 16.0 + 0.5) * 5.0, 0.0);
			vec3 cellc = nw_pixel(g, w, vec2(0.2, 0.25), vec2(0.8, 0.8), plane_cell, seed, lit_share) * nw_interior(fract(g), far);
			vec2 pf = (fract(g) - vec2(0.2, 0.25)) / vec2(0.6, 0.55);  // pane-local 0..1
			vec3 near_l = cellc * inside * rows * nw_bars(pf, w / vec2(0.6, 0.55));
			vec3 far_l = nw_avg(lit_share) * 0.33 * inside * rows;  // 0.33: pane share of a cell
			// b33 QA: the shopfront is a soft warm wash (dim at the sill, fuller toward the transom), not a hot strip
			// along the sidewalk; a transom bar at 2.9 m and the 1.5 m mullions stay dark.
			float tr = 1.0 - fpulse(h / 3.6, fwidth(h / 3.6), 0.795, 0.83);
			float wash = mix(0.35, 1.0, smoothstep(1.0, 3.2, h));
			vec3 shop_l = nw_cell(vec2(floor(seed * 64.0), 0.0), seed * 3.1, 0.85) * 0.7 * wash * tr * sg;
			lights = (mix(near_l, far_l, far) + shop_l) * night_energy;
		}
		win = mix(win, 0.35 * inside * rows, far);
		frame = mix(frame, 0.0, far);
		float plinth = 1.0 - step(0.9, h);
		float cap = step(H - 0.55, h);
		float storey = fpulse(h / 3.2, fwidth(h / 3.2), 0.94, 1.0) * step(4.3, h) * (1.0 - cap);
		float cornice_shadow = step(H - 0.9, h) * (1.0 - cap);
		// wall material by wall colour: brick (red-ish), painted brick / stucco (light), gray brick (dark neutral)
		float redish = smoothstep(0.06, 0.16, base.r - base.g);
		float lightw = smoothstep(0.5, 0.7, max(base.r, max(base.g, base.b)));
		int wcell = redish > 0.5 ? 0 : (lightw > 0.5 ? 2 : 1);
		float wtile = redish > 0.5 ? 0.9 : (lightw > 0.5 ? 2.4 : 1.1);
		vec2 wuv = vec2(wall.y + seed * 31.0, h) / wtile;
		float wamt = redish > 0.5 ? 0.8 : (lightw > 0.5 ? 0.45 : 0.7);
		float wg = mix(1.0, clamp(atlas_detail(wcell, wuv, gwx / wtile, gwy / wtile), 0.55, 1.6), wamt * 0.65 * (1.0 - far));
		// Broad cool reflected colour below the sill, sunlight at the eaves.
		vec3 wash = mix(vec3(.72,.82,.94),vec3(1.12,1.05,.97),smoothstep(.0,.84,h / max(H, .1)));
		vec3 wallc = base * wg * wash * mix(1.0, 0.68, plinth);
		wallc = mix(wallc, mix(base, trim_col, 0.59), storey * 0.78);
		wallc *= 1.0 - 0.22 * cornice_shadow;
		wallc = mix(wallc, mix(base, trim_col, 0.78), cap);
		vec3 enamel = mix(vec3(.031,.069,.071), vec3(.32,.089,.049), step(.63,seed));
		wallc = mix(wallc, enamel, band);
		// The pane sheen and the recessed reveal are per-pixel (raw fract): fade them to their average as the
		// window grid shrinks toward a pixel, so they do not speckle while the camera moves.
		vec2 pane = (fract(g) - vec2(.2,.25)) / vec2(.6,.55);
		float sheen = smoothstep(.16,.91,pane.y - .23*pane.x);
		vec3 glass = mix(glass_col, sky_col, mix(.12+.46*sheen, .39, far));
		// Same mullions as the lit panes. Fade their contrast before they
		// become subpixel to keep the windows calm in motion.
		float bars = nw_bars(pane, w / vec2(.6,.55));
		glass = mix(glass_col * .57, glass, mix(bars,1.0,far));
		float reveal = ((1.0 - smoothstep(0.27, 0.35, fract(g.x))) * 0.23
			+ smoothstep(0.68, 0.76, fract(g.y)) * 0.20) * (1.0 - far);
		glass *= 1.0 - reveal;
		vec3 shopglass = mix(vec3(.088,.13,.165), vec3(.48,.275,.122), step(.5,seed));
		float transom = fpulse(h / 3.6, fwidth(h / 3.6), .795, .83);
		shopglass = mix(shopglass * (.62+.38*smoothstep(1.0,2.75,h)), enamel, transom);
		glass = mix(glass, shopglass, sg);
		vec3 c = mix(wallc, trim_col * 0.95, clamp(frame + sill, 0.0, 1.0));
		c = mix(c, glass, clamp(win + sg, 0.0, 1.0));
		ALBEDO = c;
		EMISSION = lights;
		ROUGHNESS = mix(0.88, 0.49, clamp(win + sg, 0.0, 1.0));
		SPECULAR = 0.29;
	}
}
