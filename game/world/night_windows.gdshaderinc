// b33 night windows, shared by building.gdshader (box / downtown buildings, own window grid), windows.gdshader (the kit
// overlay) and hero_glass.gdshader (Falls Tower). Bennett: "the lights in windows are flickering and static-noise
// filled". Every lit decision here is made per WINDOW CELL from small, stable integers (cell column / row and a
// per-building seed in [0, 1)): never per pixel, never from TIME, never from big world coordinates (the old
// sin(dot(...)) * 43758 hash lost precision on big inputs and, on the kits, was fed the interpolated UV.x, i.e. a new
// random value every pixel = static). Lights come on slowly and staggered as `night` rises at dusk (each window has its
// own switch-on point), so a street fills in over the dusk band instead of popping; they never flicker.
// Needs `global uniform float night;` in the including shader.

// b33 QA: one gain for every night window (building, kit overlay, Falls Tower). Night exposure is x2.3 (env.gd LOOK
// "exp"), so the old ~1.7 emission landed near 4 after exposure: past the glow threshold (golden_hour.tres 1.4), lit
// panes and shopfronts read as white slabs. At 0.22 a lit pane peaks ~0.85 after exposure: warm amber glass, no bloom.
const float NW_GAIN = 0.22;
// Keep the same amber in the shop glass and in its distant, filtered glow.
const vec3 NW_LOW = vec3(1.0, 0.41, 0.125);
const vec3 NW_HIGH = vec3(1.0, 0.61, 0.285);
const vec3 NW_MEAN = (NW_LOW + NW_HIGH) * 0.5;

// Dave Hoskins' hash13 (sin-free; stable on mobile / Metal / Deck for the small inputs used here)
float nw_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// Warm interior colour * brightness of one window cell, 0 when unlit or not yet switched on. cell = floor(grid),
// seed = per building (any value, wrapped here), share = fraction of windows lit by full night.
vec3 nw_cell(vec2 cell, float seed, float share) {
	// b95: the seed is snapped to one of 4096 steps and the cell to whole numbers, so a caller's float noise (an
	// interpolated per-building value differs by an ulp between neighbouring pixels) cannot change the hash.
	float s = (floor(fract(seed) * 4096.0) + 0.5) / 4096.0;
	float h = nw_hash(vec3(mod(floor(cell + 0.5), 512.0), s * 211.0));
	if (h >= share) {
		return vec3(0.0);
	}
	float r = h / share;                                   // uniform in [0, 1) for the lit ones
	float t0 = 0.04 + 0.62 * fract(r * 7.13);              // this window's switch-on point in `night`
	float on = smoothstep(t0, t0 + 0.12, night);
	float k = fract(r * 13.7);
	vec3 tone = mix(NW_LOW, NW_HIGH, k);
	tone = k > 0.92 ? vec3(0.70, 0.80, 1.0) * 0.6 : tone;             // the odd cool office / TV-lit room, steady
	return tone * on * (0.6 + 0.4 * fract(r * 5.31)) * NW_GAIN;
}

// The mean of nw_cell over many cells at this `night` (what a window cell averages to in the distance).
vec3 nw_avg(float share) {
	float on = clamp((night - 0.1) / 0.62, 0.0, 1.0);
	return NW_MEAN * share * 0.8 * on * NW_GAIN;
}

// Integrate both the pane and its lit state over a pixel. Filtering only the
// pane mask while choosing one random cell made bright windows blink whenever
// that pixel crossed a cell boundary. Farther than one cell, use the mean.
vec3 nw_pixel(vec2 g, vec2 footprint, vec2 lo, vec2 hi, vec2 offset, float seed, float share) {
	vec2 w = max(footprint, vec2(1e-4));
	if (max(w.x, w.y) >= 1.0) {
		return nw_avg(share) * (hi.x - lo.x) * (hi.y - lo.y);
	}
	vec2 lower = g - w * 0.5;
	vec2 upper = g + w * 0.5;
	vec2 first = floor(lower);
	vec3 result = vec3(0.0);
	for (int y = 0; y < 2; y++) {
		for (int x = 0; x < 2; x++) {
			vec2 cell = first + vec2(float(x), float(y));
			vec2 area = max(min(upper, cell + hi) - max(lower, cell + lo), vec2(0.0)) / w;
			if (area.x * area.y > 0.0) {
				result += nw_cell(cell + offset, seed, share) * area.x * area.y;
			}
		}
	}
	return result;
}

// Soft interior falloff inside a pane (brighter toward the ceiling light, dimmer at the sill); f = fract of the cell
// coordinate, far = 0 near .. 1 when cells are a few pixels (then a constant, no moire).
float nw_interior(vec2 f, float far) {
	float g = 0.72 + 0.4 * smoothstep(0.3, 0.75, f.y) - 0.18 * abs(f.x - 0.5);
	return mix(g, 0.9, far);
}

// Coverage of the glazing bars inside a pane (1 = glass, 0 = a bar), box-filtered like the pane edges so it never
// shimmers. p = pane-local 0..1 coordinate, w = its screen footprint. A centre mullion and a transom at 62% height:
// a lit window reads as framed sashes, not a solid slab. Fades to plain glass once the bars are under a pixel.
float nw_bars(vec2 p, vec2 w) {
	float bx = clamp(abs(p.x - 0.5) / max(w.x, 1e-4) - 0.045 / max(w.x, 1e-4) + 0.5, 0.0, 1.0);
	float by = clamp(abs(p.y - 0.62) / max(w.y, 1e-4) - 0.035 / max(w.y, 1e-4) + 0.5, 0.0, 1.0);
	float fade = smoothstep(0.03, 0.12, max(w.x, w.y));   // bars thinner than ~a pixel: drop them
	return mix(bx * by, 1.0, fade);
}
