// Streets, stylised (DESIGN.md art direction): flat dark asphalt with soft patches and clean paint, no photo textures.
// Ribbons: UV.x = metres along the line, UV.y = 0..1 across (0 = right of the line's direction);
//   UV2.x = marking code: 0 plain (junction patches, join fans, curb extensions), 1 the class markings,
//   2 downtown (class markings, at least a double yellow centre on two-way streets, a curb band),
//   3 / 4 sidewalk with its curb side at V = 0 / V = 1 (Main St: brick tree band along the curb);
//   5 one-way carriageway, -3 on the matching bridge. -2 is the undivided viaduct.
//   6..8 surveyed one-way (2..4 lanes), 9..11 reversed in the ribbon, 12 shared center lane.
//   14..17 two-way, total lanes in units digit. Odd counts have a shared left lane.
//   25/27 extra forward lane, 35/37 extra backward lane (reversed when chained).
//   Add 40 over the opening 18 metres of a wider odd-lane section.
//   UV2.y = ribbon width in m. Polygons (junction patches, curb extensions) carry world xz in UV and code 0.
// mode 0 road (centre: 0 none, 1 dashed yellow, 2 double yellow; lanes per direction 1 / 2; edge: white edge lines),
// mode 1 continental crosswalk (bars along the traffic, spaced along the walk), mode 2 brick crosswalk with white borders,
// mode 3 concrete sidewalk (score joints every 1.5 m), mode 5 gray ONE City Plaza paving,
// mode 4 Main St (two lanes, double yellow, parking bands
// with stall lines, curb band).
//
// Surface grain (build 3, PS2 look): the asphalt / concrete / brick tones come from Bennett's own photographs, packed in
// assets/v3/textures/surface_atlas.png (tools/textures/build_textures.py; manifest.json lists source photo per cell).
// world-space tiling; the shader multiplies its palette by the photo's luminance ("detail"), so hues stay art-directed and
// tuned to the SC RFA aerial (tools/textures/aerial_palette_*.json) while cracks, patches and slab joints are real.
shader_type spatial;
render_mode cull_back;
#include "res://world/surface_atlas.gdshaderinc"
#include "res://world/paving.gdshaderinc"
const int CELL_BRICK = 0;
const int CELL_CONCRETE = 3;
const int CELL_PAVERS = 4;
const int CELL_ASPHALT = 5;
const int CELL_TRAIL_ASPHALT = 6;
const int CELL_ASPHALT_CRACK = 7;
float grain(int cell, vec2 uv, vec2 dx, vec2 dy, float amount) {
	return mix(1.0, clamp(atlas_detail(cell, uv, dx, dy), 0.55, 1.6), amount);
}

// The kind's look comes from the vertex colour (world_builder _street_col: one mesh for all street kinds of a tile):
// r = mode, g = centre line, b = lanes + 4 x edge lines, a = the kind's index (checks), as 8-bit integers.
varying flat vec4 look;
uniform vec3 asphalt : source_color = vec3(0.30, 0.30, 0.30);  // aerial (graded RFA): 0.50/0.48/0.41 sunlit; photos 0.32-0.36: in between
uniform vec3 worn : source_color = vec3(0.37, 0.365, 0.36);
uniform vec3 gutter : source_color = vec3(0.20, 0.20, 0.20);
uniform vec3 curb : source_color = vec3(0.66, 0.64, 0.6);
uniform vec3 yellow : source_color = vec3(0.92, 0.7, 0.15);
uniform vec3 white : source_color = vec3(0.9, 0.9, 0.86);
uniform vec3 concrete : source_color = vec3(0.70, 0.68, 0.63);  // aerial sidewalk median (0.72, 0.69, 0.63)
uniform vec3 brick : source_color = vec3(0.58, 0.27, 0.19);
uniform vec3 brick_alt : source_color = vec3(0.66, 0.35, 0.23);
global uniform float night;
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

float band(float x, float a, float b) {
	return band_aa(x, a, b, fwidth(x));
}
float grid(float x, float period, float lw) {
	return dashes_aa(x + lw * 0.5, lw, period, fwidth(x));
}

// Resolve subpixel bricks to their mean tint and mortar fraction.
vec2 running_bond(vec2 p, vec2 dx, vec2 dy, vec2 joint) {
	vec2 size = vec2(0.4, 0.2);
	vec2 aa = (abs(dx) + abs(dy)) / size;
	vec3 bond = bond_joints(p / size, aa, joint);
	float tint = mix(hash(bond.xy), 0.5, smoothstep(0.18, 0.85, max(aa.x, aa.y)));
	return vec2(tint, bond.z);
}

vec2 court_axes(vec2 v) {
	return vec2(dot(v, vec2(0.9366, 0.3503)), dot(v, vec2(-0.3503, 0.9366)));
}

vec2 diagonal_axes(vec2 v) {
	return vec2(v.x + v.y, v.x - v.y) * 0.707107;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	look = round(COLOR * 255.0);
}

void fragment() {
	vec2 wdx = dFdx(world.xz);  // gradients for the photo grain, taken outside every branch
	vec2 wdy = dFdy(world.xz);
	vec2 ux = vec2(dFdx(UV.x), dFdx(UV.y) * max(UV2.y, 0.5));
	vec2 uy = vec2(dFdy(UV.x), dFdy(UV.y) * max(UV2.y, 0.5));
	int mode = int(look.r);
	// Concrete belongs to pedestrian paving. Main St carriageway stays asphalt.
	vec2 plaza_delta = world.xz - vec2(195.0,-706.5);
	vec2 plaza_local = vec2(dot(plaza_delta,vec2(.936,.351)),dot(plaza_delta,vec2(-.351,.936)));
	bool west_of_main_curb = dot(world.xz-vec2(196.1,-587.0),vec2(.934,.356)) < -8.5;
	bool one_plaza = abs(plaza_local.x)<66.0 && abs(plaza_local.y)<32.0 && west_of_main_curb;
	bool laurens = abs(dot(world.xz-vec2(144.3,-716.2),vec2(.936,.351)))<9.0 && world.z< -620.0 && world.z> -812.0;
	if ((one_plaza || laurens) && (mode == 3 || mode == 5 || int(look.a) == 8)) { mode=5; }
	// Court Square's pedestrian forecourt is brick (its Main St roadway too since b47: court_road below).
	vec2 court_d = world.xz - vec2(100.0, -350.0);
	vec2 court_l = vec2(dot(court_d, vec2(-0.379, 0.926)), dot(court_d, vec2(0.926, 0.379)));
	if ((mode == 3 || mode == 6) && abs(court_l.x) < 12.0 && court_l.y > -15.0 && court_l.y < 16.0) { mode = 6; }
	// b47 (Bennett: "Court Square: roadway needs to be brick all the way across ... the only portion of Main St that is
	// not entirely asphalt"): S Main's carriageway is brick pavers curb to curb, no paint, from the plaza's north edge by
	// the Poinsett to the flared kerbs at its south end (SC RFA z20 + Esri aerials: 56 m, build/b47/court_square_refs).
	// Frame on the Main St centre line: s along (+ south), t across (+ east). Road kinds only; the walks keep theirs.
	vec2 csq_d = world.xz - vec2(107.5, -350.2);
	float csq_s = dot(csq_d, vec2(-0.3503, 0.9366));
	float csq_t = dot(csq_d, vec2(0.9366, 0.3503));
	bool court_road = abs(csq_s) < 28.0 && abs(csq_t) < 9.5 && (mode == 0 || mode == 1 || mode == 2 || mode == 4)
		&& int(look.a) != 9;
	if (court_road) { mode = 6; }
	int center = int(look.g);
	int lanes = int(look.b) % 4;
	bool edge = int(look.b) >= 4;
	float wet = clamp(weather_wetness, 0.0, 1.0);
	float snow = clamp(weather_snow, 0.0, 1.0);
	// -2 is Church Street's profiled four-lane viaduct. Negative codes
	// still select the CPU deck profile; paint remains visible on its top.
	int marking = int(floor(UV2.x + 0.5));
	float taper = 0.0;
	if (mode == 0 && marking >= 55) {
		marking -= 40;
		taper = 1.0 - smoothstep(0.0, 18.0, UV.x);
	}
	bool surveyed = mode == 0 && marking >= 6;
	bool two_way = surveyed && marking >= 14;
	bool shared_center = surveyed && (marking == 12 || marking == 15 || marking == 17);
	bool divided = mode == 0 && (UV2.x < -2.5 || (marking >= 5 && marking <= 11));
	bool viaduct = mode == 0 && UV2.x < -1.5;
	float code = surveyed ? 1.0 : (viaduct ? 2.0 : float(marking));
	if (divided) lanes = 1;
	else if (viaduct) lanes = 2;
	float w = max(UV2.y, 0.5);
	float across = (UV.y - 0.5) * w;
	float across_aa = max(abs(ux.y) + abs(uy.y), 1e-4);
	float along_aa = abs(ux.x) + abs(uy.x);
	float ax = abs(across);
	float hw = w * 0.5;
	float patches = vnoise(world.xz * 0.09) * 0.6 + vnoise(world.xz * 0.31) * 0.4;
	vec3 c;
	float rough = 0.9;
	if (mode == 3 || mode == 5) {  // sidewalk or ONE City Plaza's gray paving
		vec2 wuv = world.xz;
		c = (mode == 5 ? vec3(0.70, 0.70, 0.68) : concrete) * (0.95 + 0.08 * patches);
		c *= mode == 5 ? grain(CELL_CONCRETE, wuv / 3.2, wdx / 3.2, wdy / 3.2, one_plaza ? .16 : .9) : grain(CELL_CONCRETE, wuv / 2.6, wdx / 2.6, wdy / 2.6, 0.42);
		if (mode == 5 && one_plaza) {
			// Silver granite thresholds and a darker woven field along
			// Coffee Street. The pattern stays aligned across tile edges.
			vec2 p = court_axes(wuv - vec2(164.,-716.));
			vec2 pitch = vec2(.63,.72);
			vec2 bond = running_bond(p.yx*pitch, court_axes(wdx).yx*pitch,
				court_axes(wdy).yx*pitch, vec2(.036,.062));
			float weave = grid(p.x + p.y*.125, 4.7, .52);
			float banding = grid(p.y, 3.8, .32);
			float threshold = smoothstep(59.8, 60.3, p.x);
			vec3 color = mix(vec3(.244,.251,.264),vec3(.374,.373,.37),bond.x);
			color += .069 * (weave + banding*.56 + threshold);
			float u = p.x-47.;
			float side = p.y-10.84+.093*u+.00464*u*u;
			// Darker, narrow coursing below the shade. The six rows of
			// lamps share a pool of warm light at each crossbeam.
			float canopy = 1.-smoothstep(2.65,3.18,abs(side)+max(abs(u)-16.,0.)*.96);
			c *= color * (1.43 - .4*bond.y) * (1.-.245*canopy);
			float row = mod(u,6.48)-3.24;
			float lit = canopy * (1.-smoothstep(.65,4.72,length(vec2(side*.72,row))));
			EMISSION = vec3(.245,.162,.083) * (night * lit);
		} else if (code > 0.5) {
			c = mix(c, c * 0.78, max(grid(UV.x, 1.5, 0.03), grid(across, max(w * 0.5, 1.5), 0.03) * step(3.0, w)));
		}
		if (code > 2.5 && !one_plaza && !laurens) {  // Main St: a brick band along the curb (tree wells and lamps stand in it)
			float fromc = (code > 3.5 ? 1.0 - UV.y : UV.y) * w;
			float inband = band(fromc, 0.25, 1.6);
			vec2 scale = vec2(1.0, code > 3.5 ? -1.0 : 1.0);
			vec2 bond = running_bond(vec2(UV.x, fromc), ux * scale, uy * scale, vec2(0.1, 0.12));
			vec3 bc = mix(brick, brick_alt, bond.x) * (0.92 + 0.1 * patches);
			bc = mix(bc, concrete * 0.7, bond.y);
			bc *= grain(CELL_BRICK, vec2(UV.x, fromc) / 0.9, ux * scale / 0.9, uy * scale / 0.9, 0.5);
			c = mix(c, bc, inband);
			c = mix(c, curb * 0.92, band(fromc, 0.0, 0.25));
		}
		rough = 0.85;
	} else if (mode == 7) {  // the curb round a parking lot and its planted islands: pale stone, a joint every 2 m
		c = curb * 0.92 * (0.95 + 0.08 * patches) * grain(CELL_CONCRETE, world.xz / 2.6, wdx / 2.6, wdy / 2.6, 0.6);
		c = mix(c, c * 0.72, grid(UV.x, 2.0, 0.03));
	} else if (court_road) {  // Court Square's brick carriageway: running bond laid across the traffic
		vec2 p = vec2(csq_t, csq_s);
		vec2 dx = court_axes(wdx);
		vec2 dy = court_axes(wdy);
		vec2 bond = running_bond(p, dx, dy, vec2(0.08, 0.1));
		c = mix(brick, brick_alt, bond.x * 0.8) * vec3(0.93, 0.9, 0.9) * (0.9 + 0.12 * patches);
		c = mix(c, vec3(0.40, 0.35, 0.31), bond.y);
		c *= grain(CELL_BRICK, p / 0.9, dx / 0.9, dy / 0.9, 0.5);
		float act = abs(csq_t);
		c = mix(c, c * vec3(1.12, 1.1, 1.06), 0.35 * grid(csq_t, 1.8, 0.12) * step(act, 7.6));  // paler courses along the street
		c = mix(c, c * 0.8, band(act, 7.7, 8.25));  // a darker soldier-course gutter at each kerb
		c = mix(c, curb, band(act, 8.3, 9.6));  // the granite kerb top
		c = mix(c, vec3(0.62, 0.6, 0.56), band(abs(csq_s), 27.6, 28.1));  // concrete header where the asphalt resumes
		rough = 0.8;
	} else if (mode == 2 || mode == 6) {  // brick crosswalk: U along the walk, V across it
		// Court's walks change bond at the square, following the coursing of
		// the limestone borders around the clock, both basins and the bronzes.
		bool square = mode == 6 && abs(csq_t)<46. && abs(csq_s)<49.;
		vec2 flags = vec2(csq_t,csq_s);
		vec2 buv = square ? flags : mode == 6 ? world.xz : vec2(UV.x, across);
		vec2 dx = square ? court_axes(wdx) : mode == 6 ? wdx : ux;
		vec2 dy = square ? court_axes(wdy) : mode == 6 ? wdy : uy;
		if (square && csq_t > 10.) {
			buv = diagonal_axes(buv);
			dx = diagonal_axes(dx);
			dy = diagonal_axes(dy);
		}
		vec2 bond = running_bond(buv, dx, dy, vec2(.097, .108));
		c = mix(brick, brick_alt, bond.x) * (0.92 + 0.1 * patches);
		float grout = bond.y;
		if (square) {
			// Hairline mortar stays quiet at a low viewing angle.
			c = mix(c, vec3(.174,.107,.075),grout*.76);
			vec2 court = flags - (csq_t>0. ? vec2(23.20,-25.52) : vec2(-13.70,1.84));
			float trim = band(abs(court.y),3.42,3.596);
			float paving = band(abs(court.y),3.64,4.03);
			float pad = max(max(abs(court.x),abs(court.y)),dot(abs(court),vec2(.707107)));
			trim = max(trim, band(pad,1.985,2.117));
			paving = max(paving,band(pad,2.14,2.46));
			trim = max(trim,max(band(length(world.xz-vec2(96.,-370.67)),3.68,3.86),
								 band(length(world.xz-vec2(82.34,-333.99)),3.68,3.86)));
			c = mix(c,c*vec3(.62,.54,.51),paving);
			c = mix(c,vec3(.535,.433,.322),trim);
		} else {
			c = mix(c,vec3(.42,.36,.32),grout);
		}
		c *= grain(CELL_BRICK, buv / 0.9, dx / 0.9, dy / 0.9, 0.5);
		if (mode == 2) c = mix(c, white, band(ax, hw - 0.3, hw - 0.08));
		rough = 0.8;
	} else {
		// asphalt: gutters darker, wheel paths a little lighter, broad soft patches
		float edgef = UV2.y < 0.01 ? 1.0 : 1.0 - smoothstep(hw - 0.9, hw - 0.1, ax);
		c = mix(gutter, asphalt, edgef);
		float lane_w = mode == 4 ? 3.5 : hw / float(max(lanes, 1));
		float lane_pos = ax;
		if (surveyed) {
			int count = two_way ? marking % 10 : (shared_center ? 3 : (marking >= 9 ? marking - 7 : marking - 4));
			lane_w = (w - 0.6) / float(count);
			// Move each half of the paint in by half a lane where the
			// center lane closes. The asphalt itself retains its full width.
			lane_pos = across + hw - 0.3 + sign(across) * taper * 0.5 * lane_w;
		}
		float in_lane = mod(lane_pos, max(lane_w, 0.5)) / max(lane_w, 0.5);
		c = mix(c, worn, 0.4 * (1.0 - smoothstep(0.1, 0.35, abs(in_lane - 0.5))) * edgef * step(ax, mode == 4 ? 3.5 : hw));
		c *= 0.94 + 0.12 * patches;
		// photo grain: trail asphalt on cycleways (kind 9), else worn street asphalt with cracked patches where the noise is high
		vec2 auv = world.xz / 3.4;
		float sway = UV2.y < 0.01 ? 1.0 : 0.94 + 0.12 * vnoise(vec2(UV.x / 40.0, w * 1.7 + code));  // subtle per-stretch tint variation
		if (int(look.a) == 9) {
			c *= grain(CELL_TRAIL_ASPHALT, auv, wdx / 3.4, wdy / 3.4, 0.8);
		} else {
			float crack = smoothstep(0.55, 0.75, vnoise(world.xz * 0.045));
			float road_grain = viaduct ? 0.18 : 0.8;
			float g = grain(CELL_ASPHALT, auv, wdx / 3.4, wdy / 3.4, road_grain);
			if (crack > 0.01) {
				g = mix(g, grain(CELL_ASPHALT_CRACK, auv * 0.8 + 0.37, wdx / 3.4 * 0.8, wdy / 3.4 * 0.8, road_grain), crack);
			}
			c *= g;
		}
		c *= sway;
		float paint = 0.0;
		vec3 pc = white;
		if (mode == 1) {  // continental crosswalk: 0.6 m bars along the traffic, 0.6 m apart along the walk
			paint = dashes_aa(UV.x - 0.3, 0.6, 1.2, along_aa) * band_aa(across, 0.12 - hw, hw - 0.12, across_aa);
		} else if (code > 0.5) {
			float cl = float(center);
			if (mode == 4 || code > 1.5 && cl < 0.5 && w >= 5.5) {
				cl = 2.0;
			}
			float yl = 0.0;
			float median_side = marking >= 9 ? -across : across;
			// Positive across is left of the way. An extra forward lane
			// shifts the opposing-traffic boundary half a lane to the left.
			float split = marking >= 30 ? -0.5 * lane_w : (marking >= 20 ? 0.5 * lane_w : 0.0);
			if (shared_center) {
				// Two-way center lane. Each boundary is solid on the travel
				// side and broken on the inside (MUTCD Fig. 3B-7).
				float d = ax - 0.5 * lane_w * (1.0 - taper);
				yl = clamp(band_aa(d, 0.06, 0.18, across_aa) +
					band_aa(d, -0.18, -0.06, across_aa) * dashes_aa(UV.x, 3.048, 12.192, along_aa), 0.0, 1.0);
			} else if (two_way) {
				float d = across - split * (1.0 - taper);
				yl = clamp(band_aa(d, 0.08, 0.2, across_aa) + band_aa(d, -0.2, -0.08, across_aa), 0.0, 1.0);
			} else if (surveyed) {
				yl = band_aa(median_side, hw - 0.36, hw - 0.24, across_aa);
			} else if (divided) {
				// UV.y = 1 faces the median. The two lanes travel together.
				yl = band_aa(across, hw - 0.47, hw - 0.33, across_aa);
			} else if (cl > 1.5) {
				// Add each stripe's pixel coverage: max loses half the paint
				// when both yellow lines fall inside the same distant pixel.
				yl = clamp(band_aa(across, 0.08, 0.2, across_aa) + band_aa(across, -0.2, -0.08, across_aa), 0.0, 1.0);
			} else if (cl > 0.5) {
				yl = band(across, -0.06, 0.06) * dashes_aa(UV.x, 3.048, 12.192, along_aa);
			}
			paint = yl;
			pc = yellow;
			float wl = 0.0;
			if (surveyed && (divided || two_way)) {
				// Nearest interior lane boundary, excluding the two shoulders.
				float divider = clamp(floor(lane_pos / lane_w + 0.5) * lane_w, lane_w, w - 0.6 - lane_w);
				wl = band_aa(two_way ? -ax - taper * 0.5 * lane_w : median_side, -hw + 0.24, -hw + 0.36, across_aa);
				// The yellow boundary (both boundaries for a shared turn
				// lane) replaces the white divider at that lane index.
				float boundary = divider + 0.3 - hw;
				if (!two_way || (abs(boundary - split) > 0.75 * lane_w &&
						(taper < 0.5 || abs(boundary) > lane_w))) {
					wl = max(wl, band_aa(lane_pos - divider, -0.06, 0.06, across_aa) * dashes_aa(UV.x, 3.048, 12.192, along_aa));
				}
			} else if (divided) {
				wl = max(band_aa(across, -hw + 0.33, -hw + 0.47, across_aa),
					band_aa(across, -0.075, 0.075, across_aa) * dashes_aa(UV.x, 3.048, 12.192, along_aa));
			} else if (mode == 4) {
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
					wl = band_aa(ax, hw * 0.5 - 0.06, hw * 0.5 + 0.06, across_aa) * dashes_aa(UV.x, 3.048, 12.192, along_aa);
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
	} else if (mode == 2 || mode == 6) {
		snow_mask = 0.6 + 0.25 * patches;
	} else {
		float edge_snow = smoothstep(hw - 2.0, hw - 0.15, ax);
		snow_mask = mix(0.12, 0.95, edge_snow) * (0.8 + 0.2 * patches);
	}
	ALBEDO = mix(c, vec3(0.92, 0.94, 0.97), clamp(snow * snow_mask * 1.25, 0.0, 1.0));
	ROUGHNESS = mix(rough, 0.16, wet);
	SPECULAR = mix(0.35, 0.6, wet);
}
