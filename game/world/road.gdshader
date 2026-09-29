// Streets, stylised (DESIGN.md art direction): flat dark asphalt with soft patches and clean paint, no photo textures.
// Ribbons: UV.x = metres along the line, UV.y = 0..1 across (0 = right of the line's direction);
//   UV2.x = marking code: 0 plain (junction patches, join fans, curb extensions), 1 the class markings,
//   2 downtown (class markings, at least a double yellow centre on two-way streets, a curb band),
//   3 / 4 sidewalk with its curb side at V = 0 / V = 1 (Main St: brick tree band along the curb);
//   UV2.y = ribbon width in m. Polygons (junction patches, curb extensions) carry world xz in UV and code 0.
// mode 0 road (centre: 0 none, 1 dashed yellow, 2 double yellow; lanes per direction 1 / 2; edge: white edge lines),
// mode 1 continental crosswalk (bars along the traffic, spaced along the walk), mode 2 brick crosswalk with white borders,
// mode 3 concrete sidewalk (score joints every 1.5 m), mode 5 gray ONE City Plaza paving,
// mode 4 Main St (two lanes, double yellow, parking bands
// with stall lines, curb band).
shader_type spatial;
render_mode cull_back;

// The kind's look comes from the vertex colour (world_builder _street_col: one mesh for all street kinds of a tile):
// r = mode, g = centre line, b = lanes + 4 x edge lines, a = the kind's index (checks), as 8-bit integers.
varying flat vec4 look;
uniform vec3 asphalt : source_color = vec3(0.27, 0.28, 0.295);
uniform vec3 worn : source_color = vec3(0.33, 0.335, 0.345);
uniform vec3 gutter : source_color = vec3(0.19, 0.195, 0.205);
uniform vec3 curb : source_color = vec3(0.66, 0.64, 0.6);
uniform vec3 yellow : source_color = vec3(0.92, 0.7, 0.15);
uniform vec3 white : source_color = vec3(0.9, 0.9, 0.86);
uniform vec3 concrete : source_color = vec3(0.72, 0.69, 0.63);
uniform vec3 brick : source_color = vec3(0.58, 0.27, 0.19);
uniform vec3 brick_alt : source_color = vec3(0.66, 0.35, 0.23);
global uniform float weather_wetness;
global uniform float weather_snow;

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float band(float x, float a, float b) {  // 1 inside [a, b], box filtered over the pixel
	float aa = max(fwidth(x), 1e-4);
	return clamp(min(x - a, b - x) / aa + 0.5, 0.0, 1.0) * clamp((b - a) / aa, 0.0, 1.0);
}

float dashes(float u, float on, float period) {
	return band(mod(u, period), 0.0, on);
}

// thin periodic lines of width lw every `period` (joints, stall lines), faded once they are under a pixel apart
float grid(float x, float period, float lw) {
	float aa = max(fwidth(x), 1e-4);
	float d = abs(mod(x + period * 0.5, period) - period * 0.5);
	return clamp((lw * 0.5 - d) / aa + 0.5, 0.0, 1.0) * (1.0 - smoothstep(period * 0.25, period * 0.5, aa));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	look = round(COLOR * 255.0);
}

void fragment() {
	int mode = int(look.r);
	int center = int(look.g);
	int lanes = int(look.b) % 4;
	bool edge = int(look.b) >= 4;
	float wet = clamp(weather_wetness, 0.0, 1.0);
	float snow = clamp(weather_snow, 0.0, 1.0);
	float code = floor(UV2.x + 0.5);
	float w = max(UV2.y, 0.5);
	float across = (UV.y - 0.5) * w;
	float ax = abs(across);
	float hw = w * 0.5;
	float patches = vnoise(world.xz * 0.09) * 0.6 + vnoise(world.xz * 0.31) * 0.4;
	vec3 c;
	float rough = 0.9;
	if (mode == 3 || mode == 5) {  // sidewalk or ONE City Plaza's gray paving
		c = (mode == 5 ? vec3(0.54, 0.55, 0.56) : concrete) * (0.95 + 0.08 * patches);
		if (code > 0.5) {
			c = mix(c, c * 0.78, max(grid(UV.x, 1.5, 0.03), grid(across, max(w * 0.5, 1.5), 0.03) * step(3.0, w)));
		}
		if (code > 2.5) {  // Main St: a brick band along the curb (tree wells and lamps stand in it)
			float fromc = (code > 3.5 ? 1.0 - UV.y : UV.y) * w;
			float inband = band(fromc, 0.25, 1.6);
			vec2 bq = vec2(UV.x / 0.4 + floor(fromc / 0.2) * 0.5, fromc / 0.2);
			vec3 bc = mix(brick, brick_alt, hash(floor(bq))) * (0.92 + 0.1 * patches);
			bc = mix(bc, concrete * 0.7, max(grid(bq.x, 1.0, 0.1), grid(bq.y, 1.0, 0.12)));
			c = mix(c, bc, inband);
			c = mix(c, curb * 0.92, band(fromc, 0.0, 0.25));
		}
		rough = 0.85;
	} else if (mode == 2) {  // brick crosswalk: U along the walk, V across it
		vec2 bq = vec2(UV.x / 0.4 + floor(across / 0.2) * 0.5, across / 0.2);
		c = mix(brick, brick_alt, hash(floor(bq))) * (0.92 + 0.1 * patches);
		c = mix(c, vec3(0.42, 0.36, 0.32), max(grid(bq.x, 1.0, 0.1), grid(bq.y, 1.0, 0.12)));
		c = mix(c, white, band(ax, hw - 0.3, hw - 0.08));
		rough = 0.8;
	} else {
		// asphalt: gutters darker, wheel paths a little lighter, broad soft patches
		float edgef = smoothstep(hw - 0.1, hw - 0.9, ax);
		c = mix(gutter, asphalt, edgef);
		float lane_w = mode == 4 ? 3.5 : hw / float(max(lanes, 1));
		float in_lane = mod(ax, max(lane_w, 0.5)) / max(lane_w, 0.5);
		c = mix(c, worn, 0.4 * (1.0 - smoothstep(0.1, 0.35, abs(in_lane - 0.5))) * edgef * step(ax, mode == 4 ? 3.5 : hw));
		c *= 0.94 + 0.12 * patches;
		float paint = 0.0;
		vec3 pc = white;
		if (mode == 1) {  // continental crosswalk: 0.6 m bars along the traffic, 0.6 m apart along the walk
			paint = band(mod(UV.x, 1.2), 0.3, 0.9) * band(ax, 0.0, hw - 0.12);
		} else if (code > 0.5) {
			float cl = float(center);
			if (mode == 4 || code > 1.5 && cl < 0.5 && w >= 6.0) {
				cl = 2.0;
			}
			float yl = 0.0;
			if (cl > 1.5) {
				yl = max(band(across, 0.08, 0.2), band(across, -0.2, -0.08));
			} else if (cl > 0.5) {
				yl = band(across, -0.06, 0.06) * dashes(UV.x, 3.048, 12.192);
			}
			paint = yl;
			pc = yellow;
			float wl = 0.0;
			if (mode == 4) {
				wl = band(ax, 3.45, 3.57);  // travel lane / parking band
				float band_w = hw - 0.35 - 3.57;
				float inpark = band(ax, 3.57, hw - 0.35);
				if (band_w > 4.0) {  // angled stalls (60 deg), 2.7 m stalls
					wl = max(wl, grid(UV.x * sign(across) + (ax - 3.57) * 0.577, 3.12, 0.1) * inpark);
				} else {  // parallel stalls: a tick every 6.7 m
					wl = max(wl, grid(UV.x, 6.7, 0.1) * band(ax, hw - 0.35 - 0.9, hw - 0.35));
				}
			} else {
				if (lanes > 1) {
					wl = band(abs(ax - hw * 0.5), 0.0, 0.06) * dashes(UV.x, 3.048, 12.192);
				}
				if (edge) {
					wl = max(wl, band(ax, hw - 0.42, hw - 0.3));
				}
			}
			if (wl > paint) {
				paint = wl;
				pc = white;
			}
			if (code > 1.5 || mode == 4) {  // downtown: the curb top along both edges
				c = mix(c, curb, band(ax, hw - 0.22, hw + 1.0));
			}
		}
		c = mix(c, pc * (0.9 + 0.1 * patches), paint * 0.92);
	}
	c = mix(c, c * 0.6, wet);
	// Sidewalks and gutters collect snow first; driven wheel paths keep their
	// dark surface. A uniform grey blend hid the dusting on Main Street.
	float snow_mask = 0.0;
	if (mode == 3) {
		snow_mask = 0.85 + 0.15 * patches;
	} else if (mode == 2) {
		snow_mask = 0.6 + 0.25 * patches;
	} else {
		float edge_snow = smoothstep(hw - 2.0, hw - 0.15, ax);
		snow_mask = mix(0.12, 0.95, edge_snow) * (0.8 + 0.2 * patches);
	}
	ALBEDO = mix(c, vec3(0.92, 0.94, 0.97), clamp(snow * snow_mask * 1.25, 0.0, 1.0));
	ROUGHNESS = mix(rough, 0.16, wet);
	SPECULAR = mix(0.35, 0.6, wet);
}
