// OSM footprints with no kit module (world_builder _box): a clean colour block with crisp trim and a window grid
// (DESIGN.md "Art direction": buildings as colour blocks with crisp trim, windows and signage; never a blank box).
// Per vertex: COLOR = the wall colour, UV = (floor(wall length m) + building seed, metres along the wall),
// UV2 = (base y, top y). Walls: a darker plinth, a lighter parapet cap, windows on a 3 m x 3.2 m grid centred on each
// wall (dark glass with a sky sheen, light frames and sills), a taller shopfront band on the ground floor of every
// third building; roofs a flat tar grey. Box-filtered like windows.gdshader, fading to the average when the cells get
// small. The night windows are still the windows.gdshader overlay (world_builder apply_night).
shader_type spatial;
render_mode cull_disabled;

uniform vec3 roof_col : source_color = vec3(0.36, 0.35, 0.34);
uniform vec3 glass_col : source_color = vec3(0.11, 0.14, 0.18);
uniform vec3 sky_col : source_color = vec3(0.42, 0.52, 0.62);
uniform vec3 trim_col : source_color = vec3(0.9, 0.87, 0.8);
varying vec3 wpos;
varying vec4 wall;   // seed, along, wall length, 0
varying vec2 span;   // base y, top y

void vertex() {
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
	vec3 fn = normalize(cross(dFdx(wpos), dFdy(wpos)));
	vec3 base = COLOR.rgb;
	// The City's untextured massing uses white for many lots. Keep a light
	// limestone reading, but stop those walls from becoming blank white slabs.
	float chalk = smoothstep(0.78, 0.96, min(base.r, min(base.g, base.b)));
	base = mix(base, vec3(0.72, 0.66, 0.58), chalk * 0.48);
	float seed = wall.x;
	if (abs(fn.y) > 0.5) {  // roof: tar grey with a faint per-building shift and a lighter parapet line
		ALBEDO = roof_col * (0.9 + 0.2 * seed);
		ROUGHNESS = 0.95;
	} else {
		float h = wpos.y - span.x;
		float H = span.y - span.x;
		float L = max(wall.z, 1.0);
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
		float sg = shop * step(1.0, h) * step(h, 3.6) * fpulse(wall.y / 1.5, fwidth(wall.y / 1.5), 0.06, 1.0);
		float band = shop * step(3.6, h) * step(h, 4.2);
		float far = smoothstep(0.15, 0.5, max(w.x, w.y));
		win = mix(win, 0.35 * inside * rows, far);
		frame = mix(frame, 0.0, far);
		float plinth = 1.0 - step(0.9, h);
		float cap = step(H - 0.55, h);
		float storey = fpulse(h / 3.2, fwidth(h / 3.2), 0.94, 1.0) * step(4.3, h) * (1.0 - cap);
		float cornice_shadow = step(H - 0.9, h) * (1.0 - cap);
		vec3 wallc = base * mix(1.0, 0.72, plinth);
		wallc = mix(wallc, mix(base, trim_col, 0.23), storey * 0.65);
		wallc *= 1.0 - 0.12 * cornice_shadow;
		wallc = mix(wallc, mix(base, trim_col, 0.55), cap);
		wallc = mix(wallc, base * 0.55, band);
		vec3 glass = mix(glass_col, sky_col, 0.35 * fract(g.y));  // a sky sheen toward the top of each pane
		// A dark upper/left reveal reads as a shallow recessed pane at street
		// distance without adding thousands of tiny window meshes to each tile.
		float reveal = (1.0 - smoothstep(0.27, 0.35, fract(g.x))) * 0.23
			+ smoothstep(0.68, 0.76, fract(g.y)) * 0.20;
		glass *= 1.0 - reveal;
		vec3 c = mix(wallc, trim_col * 0.95, clamp(frame + sill, 0.0, 1.0));
		c = mix(c, glass, clamp(win + sg, 0.0, 1.0));
		ALBEDO = c;
		ROUGHNESS = mix(0.85, 0.3, clamp(win + sg, 0.0, 1.0));
		SPECULAR = 0.4;
	}
}
