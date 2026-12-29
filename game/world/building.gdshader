shader_type spatial;
render_mode cull_disabled;
global uniform float night;
#include "res://world/night_windows.gdshaderinc"

// Every plain building of the city: the downtown blocks without a model of their own and the boxes from map outlines.
// The mesh is only walls and a roof; doors, windows, shutters, awnings, balconies and cornices are painted here, a little
// set back or proud of the wall along the sight line, so a flat box looks built from the bike and from the air.
// Per vertex: COLOR = the wall colour, UV = (floor(wall length m) + building seed, metres along the wall),
// UV2 = (base y, top y). Seed, height and colour choose the kind of house (see "style"), so it is the same near and far.
// Everything is box-filtered (cover()) and fades to its average before it gets smaller than a pixel: no shimmer, no
// texture. Lit windows sit on the same grid as the drawn ones (night_windows.gdshaderinc) and stay lit all evening.

uniform vec3 glass_col : source_color = vec3(0.15, 0.24, 0.28);
uniform vec3 sky_col : source_color = vec3(0.50, 0.64, 0.68);
uniform vec3 trim_col : source_color = vec3(0.96, 0.89, 0.77);
uniform float lit_share = 0.36;
uniform float night_energy = 1.7;
// Street-facing wall normal (xz) and pavement height for a frontage uphill of the block's base.
uniform vec3 frontage_grade = vec3(0.0);

varying flat vec2 wall_id;   // seed, wall length or negative corridor face code
varying flat vec4 grid;      // bay width, number of bays, bays per house or shop, facing
varying flat vec4 tall;      // ground floor, storey, wall height, bend of an arch
varying flat vec4 pane;      // half width, half height, centre above the floor, half distance of a pair
varying flat vec4 coat;      // wall colour, size of the courses (packed)
varying flat vec4 coat2;     // the neighbour's colour in a row of shops, style + how dark the joints are
varying flat vec4 wood;      // joinery colour, 1 / camera distance to the wall plane
varying vec4 at;             // metres along the wall, metres above grade, then the camera's foot point in the same measure

// style: 0 masonry, 1 shops, 2 cottage, 3 slab with ribbons, 4 balconies, 5 workshop, 6 slab with tall strips, 7 fluted tower, 9 roof, 10 underside

// How much of a pixel lies on the inner side of an edge: d = metres outside it, i = 1 / pixel size.
float cover(float d, float i) {
	return clamp(0.5 - d * i, 0.0, 1.0);
}

#include "res://world/corridor_fronts.gdshaderinc"

float courses(float wide, float high) {
	return floor(wide * 50.0 + 0.5) + high * 0.05;
}

void vertex() {
	wall_id = vec2(fract(UV.x), floor(UV.x));
	float seed = wall_id.x;
	float L = max(wall_id.y, 1.0);
	// Only new survey shells carry both a use code and a 12-bit style seed.
	bool graded = false;
	if (COLOR.a > 0.12 && COLOR.a < 0.88 && fract(seed * 4096.0) == 0.0) {
		graded = UV.y <= -1.0;
		wall_id.y = -corridor_face(floor(COLOR.a * 255.0 + 0.5), NORMAL.xz);
	}
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float base_y = UV2.x;
	if (dot(NORMAL.xz, frontage_grade.xy) > .98 && UV2.y > frontage_grade.z) {
		base_y = max(base_y, frontage_grade.z);
	}
	float H = UV2.y - base_y;
	// Survey walls keep the full height for bay selection (foot.gd).
	// UV2 holds vertex height above the local sill and full wall height.
	// Negative along-wall UV marks this layout, leaving old tiles valid.
	if (graded) {
		base_y = wpos.y - UV2.x;
		H = UV2.y;
	}
	float part = max(-H, 0.0);              // foot.gd: 1 plinth, 2 hedge, 3 flower bed, 4 doorstep, 5 walk
	H = part > 0.0 ? 9.0 : H;
	vec4 r = fract(seed * vec4(7.13, 13.37, 31.7, 53.9));
	vec3 c = COLOR.rgb;
	bool brick = c.r - c.g > 0.15;
	bool cool = c.b > c.r + 0.03;
	bool grey = !cool && abs(c.r - c.b) < 0.1;
	vec3 base = c * c;
	vec3 other = base;
	if (grey) {
		vec3 tint = r.z < 0.3 ? vec3(0.82, 0.94, 0.66) : (r.z < 0.55 ? vec3(0.66, 0.85, 0.79) : (r.z < 0.85 ? vec3(1.04, 0.88, 0.64) : vec3(0.98, 0.70, 0.60)));
		base *= tint;
		other = base * vec3(1.05, 0.90, 0.72);
	} else if (cool) {
		base *= r.z < 0.4 ? vec3(1.80, 1.24, 0.80) : (r.z < 0.7 ? vec3(1.32, 1.20, 0.82) : vec3(1.22, 1.22, 0.98));
	} else if (brick) {
		base *= vec3(0.72, 0.50, 0.42) * (0.88 + 0.24 * r.z);
		other = r.w < 0.5 ? vec3(0.58, 0.47, 0.32) : vec3(0.26, 0.37, 0.31);
	} else {
		base *= vec3(0.90, 0.88, 0.84);
		other = r.w < 0.5 ? vec3(0.36, 0.42, 0.29) : vec3(0.36, 0.078, 0.030);
	}
	// which kind of building
	bool shed = H < 4.8;
	bool low = H < 7.7;
	bool modern = cool || (grey && c.g < 0.85 && H > 11.5 && r.x > 0.45);
	bool workshop = low && !shed && ((grey && c.g < 0.85) ? r.x > 0.35 : r.x > 0.86);
	bool cottage = low && !workshop && (shed || r.x < 0.6);
	bool flats = !modern && H > 10.0 && r.x > 0.66;
	bool shop = !cottage && !workshop && !modern && !flats && r.w < 0.7;
	if (graded) { H = UV2.x < 0.0 ? UV2.x + UV2.y : UV2.x; }
	bool pairs = r.y > 0.55;
	float bay = pairs ? 3.1 : 2.3;
	vec4 p = pairs ? vec4(0.5, 1.02, 1.92, 0.6) : vec4(0.56, 1.02, 1.92, 0.0);
	float ground = 4.0;
	float storey = 3.5;
	float over = 0.95;                      // what the cornice needs
	float unit = shop ? (pairs ? 2.0 : 3.0) : 5.0;
	float style = shop ? 1.0 : 0.0;
	float joint = 0.70;
	float size = courses(4.0, 12.0);
	if (cottage) {
		ground = 3.1; storey = 2.95; over = 0.35; bay = 2.7; unit = 4.0;
		p = vec4(0.48, 0.74, 1.62, 0.0); style = 2.0;
		if (!brick) { size = courses(0.04, 5.5); joint = 0.74; }
	} else if (workshop) {
		ground = H; storey = H; bay = 3.6; p = vec4(1.15, H * 0.5 - 1.3, H * 0.5 - 0.2, 0.0); style = 5.0; unit = 3.0;
	} else if (modern) {
		ground = 4.3; storey = 3.7; over = 1.0; unit = 5.0;
		size = courses(0.62, 0.54); joint = 0.86;
		if (r.y < 0.5) { bay = 3.3; p = vec4(1.6, 0.85, 1.95, 0.0); style = 3.0; }
		else { bay = 1.9; p = vec4(0.6, 1.2, 1.85, 0.0); style = 6.0; }
	} else if (flats) {
		storey = 3.25; bay = 3.7; p = vec4(0.5, 0.98, 1.85, 0.56); style = 4.0; unit = 3.0;
	}
	// Keep the entrance grid shared with foot.gd while changing the openings.
	if (wall_id.y == -5.0 || wall_id.y == -13.0) {
		p = vec4(bay * 0.5 - 0.19, 0.86, 1.93, 0.0);
	} else if (wall_id.y == -6.0 || wall_id.y == -14.0) {
		p = vec4(0.62, 1.37, 2.05, 0.0);
	}
	if (!brick && style != 2.0) { joint = mix(joint, 1.0, 0.45); }   // painted brick
	// whole floors: up to 18 m the storeys stretch a little so that they fill the wall
	if (!workshop) {
		float f = max(floor((H - over - ground) / storey + 0.5), 0.0);
		float k = H < 18.0 ? clamp((H - over) / (ground + f * storey), 0.84, 1.2) : 1.0;
		ground *= k; storey *= k; p.y *= k; p.z *= k;
	}
	// whole bays; rows of shops in whole shops
	float even = L > 12.0 ? L - mod(L, 2.0) : L;
	float n = floor((even - 0.2) / bay);
	// Center the entrance in five bays on the uphill frontage. In four it
	// falls half behind the neighboring restaurant's modeled shopfront.
	if (!graded && base_y > UV2.x && n == 4.0) { n = 5.0; }
	bool rollup = graded && (wall_id.y == -2.0 || wall_id.y == -10.0);
	if ((style == 1.0 || rollup) && n >= unit) { n = floor(n / unit + 0.5) * unit; }
	if (L < 4.0 && (graded ? UV2.y : H) > 14.0) { n = 0.0; }
	unit = min(unit, max(n, 1.0));
	bay = (even - 0.1) / max(n, 1.0);
	float start = L > 12.0 ? 0.8 : 0.3;
	// Keep the last doorstep on the wall. Match foot.gd at the step.
	if (graded && mod(n - 1.0, unit) == floor(unit * .5) && (n - .5) * bay + start + .85 > L) { start = .1; }
	if (style == 3.0) { p.x = bay * 0.5 - 0.05; }
	if (style == 5.0) { p.x = min(p.x, bay * 0.5 - 0.4); }
	grid = vec4(bay, n, unit, floor(NORMAL.x * 16.0 + 0.5) * 29.0 + floor(NORMAL.z * 16.0 + 0.5) * 5.0);
	tall = vec4(ground, storey, H, brick && style < 6.0 && (r.z < 0.55 || style == 5.0) ? 0.2 / (p.x * p.x) : 0.0);
	if (wall_id.y == -6.0 || wall_id.y == -14.0) { tall.w = 1.48; }
	pane = p;
	float j = fract(r.y * 7.0);
	wood = vec4(j < 0.38 ? vec3(0.018, 0.080, 0.082) : (j < 0.66 ? vec3(0.018, 0.062, 0.040) : (j < 0.84 && !brick ? vec3(0.17, 0.040, 0.026) : vec3(0.024, 0.050, 0.088))), 0.0);
	if (modern) { wood.rgb = j < 0.4 ? vec3(0.090, 0.066, 0.046) : (j < 0.7 ? vec3(0.066, 0.086, 0.070) : vec3(0.046, 0.076, 0.082)); }
	coat = vec4(base, size);
	coat2 = vec4(other, style + joint * 0.99);
	if (abs(NORMAL.y) > 0.5) {
		// roofs: sand, clay, plum brown, sage or taupe; shingle courses on the slopes, wide sheets on the flat
		float flat_roof = step(0.96, abs(NORMAL.y));
		vec3 tone = r.y < 0.3 ? vec3(0.50, 0.40, 0.27) : (r.y < 0.46 ? vec3(0.35, 0.19, 0.125) : (r.y < 0.68 ? vec3(0.25, 0.15, 0.12) : (r.y < 0.84 ? vec3(0.25, 0.29, 0.21) : vec3(0.38, 0.29, 0.21))));
		coat = vec4(tone * (0.85 + 0.3 * r.z), flat_roof > 0.5 ? courses(0.04, 0.42) : courses(3.0, 4.2));
		coat2.w = (NORMAL.y > 0.0 ? 9.0 : 10.0) + (flat_roof > 0.5 ? 0.86 : 0.62);
		vec2 down = flat_roof > 0.5 ? vec2(0.0, 1.0) : normalize(NORMAL.xz);
		float steep = flat_roof > 0.5 ? dot(wpos.xz, down) : wpos.y / sqrt(1.0 - NORMAL.y * NORMAL.y);
		at = vec4(dot(wpos.xz, vec2(-down.y, down.x)), steep, 0.0, 0.0);
	} else {
		vec3 d = CAMERA_POSITION_WORLD - wpos;
		vec2 fn = normalize(NORMAL.xz);
		float up = wpos.y - base_y;
		float along = (graded ? -1.0 - UV.y : UV.y) - start;
		at = vec4(along, up, along + dot(d.xz, vec2(-fn.y, fn.x)), up + d.y);
		wood.w = 1.0 / max(abs(dot(d.xz, fn)), 0.3);
		// build_downtown.canal_tower encodes a negative face ID and distance in bays.
		if (UV.x < -1.0) {
			coat2.w = 7.99;
			at.xz += vec2(start);
		}
	}
	if (part > 0.0) {
		at = vec4(UV.y, wpos.y - UV2.x, wpos.x, wpos.z);
		bool leaves = part > 1.5 && part < 3.5;
		coat = vec4(leaves ? mix(vec3(0.085, 0.175, 0.060), vec3(0.125, 0.215, 0.065), r.z) : vec3(0.52, 0.45, 0.35), courses(1.6, 3.4));
		coat2.w = 10.0 + part + 0.7;        // style 11 .. 15
		tall.w = NORMAL.y;
		if (leaves) { NORMAL = normalize(NORMAL + vec3(0.0, 0.45, 0.0)); }
	}
}

float tuft(vec2 p) {                        // little round leaf bunches: 1 in the middle of one, 0 between them
	vec2 i = floor(p);
	vec2 f = fract(p);
	float best = 0.0;
	for (int k = 0; k < 4; k++) {
		vec2 o = vec2(float(k % 2), float(k / 2)) - step(f, vec2(0.5)) ;
		vec2 h = fract(sin(vec2(dot(i + o, vec2(12.99, 78.23)), dot(i + o, vec2(39.35, 11.14)))) * 43758.5);
		best = max(best, (0.7 + 0.3 * h.y) * (1.0 - (1.15 + 0.7 * h.x) * length((o + 0.08 + 0.84 * h.yx - f) * vec2(0.85, 1.1))));
	}
	return best;
}

void fragment() {
	float seed = wall_id.x;
	float style = floor(coat2.w);
	vec2 px = max(fwidth(at.xy), vec2(1e-4));
	vec2 ip = 1.0 / px;
	// courses: bricks, boards, stone panels, shingles, roofing sheets; gone before they get thinner than a few pixels
	vec2 size = vec2(floor(coat.w) * 0.02, fract(coat.w) * 20.0);
	vec2 bw = px * size;
	float near = clamp(1.5 - 2.5 * max(bw.x, bw.y), 0.0, 1.0);
	float grain = 0.97;
	if (near > 0.0) {
		if (style == 0.0 && at.y < tall.x) { size *= vec2(0.3, 0.17); }   // the stone ground floor: big blocks
		vec2 b = at.xy * size;
		b.x += 0.5 * mod(floor(b.y), 2.0);
		vec2 f = fract(b);
		vec2 e = min(f, 1.0 - f) / size;
		float joint = max(cover(e.x - 0.008, ip.x), cover(e.y - 0.008, ip.y));
		vec2 id = fract(floor(b) * vec2(0.1231, 0.2847));
		id += dot(id, id + 45.32);
		float dark = 1.0 - fract(coat2.w);
		float lap = style == 2.0 || style > 8.5 ? f.y - 0.5 : 0.0;          // boards and shingles lie over each other
		grain = mix(grain, 1.0 + dark * ((fract(id.x * id.y) - 0.5) * 0.6 - joint + lap * 0.5), near);
	}
	if (style > 10.5) {                      // the foot of a block (foot.gd)
		bool leaves = style > 11.5 && style < 13.5;
		vec3 c = coat.rgb;
		if (leaves) {
			float seen = clamp(1.6 - 9.0 * max(px.x, px.y), 0.0, 1.0);
			vec2 p = abs(tall.w) > 0.7 ? at.zw : vec2(at.x, at.y);
			float t = seen > 0.0 ? max(tuft(p * 4.6 + 0.35 * sin(p.yx * 3.1)), 0.8 * tuft(p.yx * 7.7 + 5.3)) : 0.4;
			float big = sin(at.x * 1.7 + seed * 50.0) * sin(at.x * 0.63 + 2.0);
			c *= (0.55 + 0.65 * smoothstep(0.0, 0.65, at.y)) * (1.0 + 0.12 * big) * mix(1.0, 0.70 + 0.72 * t, seen);
			c += vec3(0.05, 0.055, 0.008) * smoothstep(0.35, 0.8, t) * seen;
			if (style > 12.5) {
				// flowers: warm colors that change from one stretch to the next
				vec2 i = floor(p * 4.3);
				float dot_ = fract(sin(dot(i, vec2(12.99, 78.23))) * 43758.5);
				float kind = fract(floor(at.x / 6.0) * 0.618 + seed * 9.0);
				vec3 bloom = kind < 0.35 ? vec3(0.80, 0.42, 0.07) : (kind < 0.65 ? vec3(0.74, 0.60, 0.42) : vec3(0.66, 0.13, 0.11));
				float open = (1.0 - smoothstep(0.24, 0.34, length(fract(p * 4.3) - 0.5))) * step(0.42, dot_) * smoothstep(0.08, 0.2, at.y);
				c = mix(c, bloom * (0.8 + 0.4 * dot_), mix(0.26, open, seen));
			}
		} else if (style > 14.5) {
			// a walk of big pale slabs, a joint every 1.5 m
			float slab = fract(floor(at.x / 1.5) * 0.618 + seed * 7.0);
			float joint = cover(abs(fract(at.x / 1.5) - 0.5) * -1.5 + 0.75 - 0.02, ip.x);
			c = vec3(0.56, 0.49, 0.39) * (0.93 + 0.10 * slab) * (tall.w > 0.5 ? 1.0 : 0.8);
			c *= 1.0 + 0.05 * sin(at.z * 2.3 + sin(at.w * 1.9)) * sin(at.w * 2.7);
			c *= 1.0 - 0.32 * joint * step(0.5, tall.w);
		} else {
			c *= grain * (tall.w > 0.5 ? 1.12 : 0.92);
		}
		ALBEDO = c;
		ROUGHNESS = 0.95;
		SPECULAR = 0.25;
	} else if (style == 7.0) {
		// 101 N Main. The limestone piers run straight past the dark spandrels.
		// Put the glass a little behind the edge, so the reveals turn with the rider.
		float crown = tall.z - at.y;
		float band = cover(4.95 - crown, ip.y) * cover(-at.y, ip.y);
		vec2 scale = vec2(1.0, 12.0 / (tall.z - 4.95));
		vec2 cell = at.xy * scale;
		vec2 footprint = px * scale;
		vec2 f = fract(cell) - 0.5;
		float fine = 1.0 - smoothstep(0.25, 0.85, max(footprint.x, footprint.y));
		float opening = cover(abs(f.x) - 0.225, ip.x);
		float reveal = clamp((at.x - at.z) * wood.w * 0.115, -0.3, 0.3);
		float pane_x = max(abs(f.x), abs(f.x + reveal));
		float pane_y = cover(abs(f.y) - 0.275, 1.0 / footprint.y);
		float glass = cover(pane_x - 0.193, ip.x) * pane_y;
		vec3 stone = mix(vec3(0.69, 0.64, 0.56), vec3(0.96, 0.91, 0.82), clamp(at.y / tall.z, 0.0, 1.0));
		float rim = cover(abs(abs(f.x) - 0.25) - 0.024, ip.x);
		vec3 pier = stone * (1.0 + 0.11 * rim * fine);
		vec3 sky = mix(vec3(0.037, 0.080, 0.126), vec3(0.125, 0.205, 0.285),
			clamp(0.5 + f.y * 1.25 + (at.y - at.w) * wood.w * 0.45, 0.0, 1.0));
		sky *= 0.84 + 0.32 * fract(dot(floor(cell), vec2(0.618, 0.377)) + seed);
		vec3 slot = vec3(0.017, 0.025, 0.040);
		vec3 facade = mix(pier, slot, opening) + (sky - slot) * glass;
		facade = mix(mix(stone, vec3(0.047, 0.074, 0.106), 0.45), facade, fine);
		// Broad plain cap, recessed shadow line and a slender projecting lip.
		float shadow = cover(abs(crown - 4.52) - 0.40, ip.y);
		float lip = cover(abs(crown - 4.67) - 0.11, ip.y);
		vec3 cap = mix(stone, slot, shadow) + lip * stone * 0.62;
		ALBEDO = mix(cap, facade, band);
		if (night > 0.0) {
			vec3 room = nw_cell(floor(cell) + vec2(41.0 * wall_id.y, 0.0), seed, lit_share);
			EMISSION = mix(nw_avg(lit_share) * 0.21, room * glass, fine) * night_energy * band;
		}
		ROUGHNESS = 0.89 - 0.45 * band * mix(0.21, glass, fine);
		SPECULAR = 0.25;
	} else if (style > 8.5) {
		float cloud = sin(at.x * 0.31 + seed * 40.0) * sin(at.y * 0.23 + seed * 17.0);
		ALBEDO = coat.rgb * grain * (1.0 + 0.10 * cloud) * (style > 9.5 ? vec3(0.42, 0.36, 0.42) : vec3(1.0));
		ROUGHNESS = 0.95;
	} else {
		float x = at.x;
		float h = at.y;
		float shade = 1.0;
		vec2 s = clamp((at.xy - at.zw) * wood.w, vec2(-2.5), vec2(2.5));   // the sight line: metres sideways and up per metre of depth
		// which bay, which floor, which house of the row
		bool street = h < tall.x;
		float ib = 1.0 / grid.x;
		float u = x * ib;
		float col = floor(u);
		float ir = 1.0 / (street ? tall.x : tall.y);
		float row = street ? -1.0 : floor((h - tall.x) * ir);
		float fl = street ? 0.0 : tall.x + row * tall.y;
		float unit = floor(col / grid.z);
		float who = fract(unit * 0.618 + seed * 17.0);
		float dice = fract(dot(vec3(col, row, grid.w), vec3(0.618, 0.377, 0.131)) + seed * 41.0);
		float far = clamp(max(px.x * ib, px.y * ir) * 4.2 - 0.5, 0.0, 1.0);
		float fine = clamp(1.4 - max(px.x, px.y) * 20.0, 0.0, 1.0);
		bool modern = style == 3.0 || style == 6.0;
		bool shop = street && style == 1.0;
		bool door = street && col - unit * grid.z == floor(grid.z * 0.5);
		bool deck = style == 4.0 && !street && fract((col + floor(seed * 16.0)) * 0.5) > 0.25;
		// its opening
		vec4 o = pane;
		float bend = (who < 0.7 || style > 1.5 || wall_id.y == -6.0 || wall_id.y == -14.0) && !door && !shop ? tall.w : 0.0;
		if (shop) { o = vec4(grid.x * 0.5 - 0.2, tall.x * 0.5 - 0.88, tall.x * 0.5 - 0.27, 0.0); }
		if (deck) { o.y = 1.22; o.z = 1.32; }
		if (door) { o = vec4(style == 5.0 ? 1.25 : 0.56, 1.36, 1.36, 0.0); }
		float has = u > 0.0 && u < grid.y && fl + o.z + o.y + 0.6 < tall.z ? 1.0 : 0.0;
		vec2 q = vec2((u - col - 0.5) * grid.x, h - fl - o.z);
		float a = abs(q.x) - o.w;
		float side = a - o.x;
		float y = abs(q.y + (q.y > 0.0 ? bend * a * a : 0.0)) - o.y;
		float opening = cover(abs(a) - o.x, ip.x) * cover(y, ip.y) * has;

		// What a pixel holds: joinery paint (and how bright), pale stone, glass; "shade" is the painted shadow on all of it.
		float edge = modern ? 0.03 : 0.09;
		float stone = cover(side - edge, ip.x) * cover(y - edge, ip.y);
		float ledge = modern ? 0.0 : cover(side - 0.16, ip.x) * cover(abs(y - 0.09) - 0.1, ip.y);
		stone = max(stone, ledge) * has;
		shade += ledge * (q.y > 0.0 ? 1.0 : -1.0) * (y - 0.09) * 1.3;
		float paint = 0.0;
		float bright = 2.0;
		if (style == 6.0) { paint = cover(side - 0.05, ip.x) * has; bright = 1.6; }
		if (style == 2.0 && !door) {
			paint = cover(abs(side - 0.29) - 0.19, ip.x) * cover(abs(q.y) - o.y, ip.y) * has;
			bright = 1.5 + 0.6 * fract(h * 11.0) * fine;
		}
		shade *= 1.0 - 0.28 * has * cover(side - 0.16, ip.x) * clamp(1.0 - abs(y - 0.30) * 6.0, 0.0, 1.0);

		// the glass is set back in the wall
		vec2 k = q + s * (shop ? 0.3 : 0.16);
		float ka = abs(k.x) - o.w;
		vec2 in_ = vec2(abs(ka) - o.x, abs(k.y + (k.y > 0.0 ? bend * ka * ka : 0.0)) - o.y);
		float sash = cover(in_.x, ip.x) * cover(in_.y, ip.y) * opening;
		float glass = cover(in_.x + 0.06, ip.x) * cover(in_.y + 0.06, ip.y) * opening;
		vec2 grille = style == 5.0 ? vec2(1.9) : vec2(0.75, shop ? 0.0 : 0.75);
		vec2 g = abs(fract(vec2(ka, k.y) * grille + 0.5) - 0.5) - 0.024 * grille;
		glass *= 1.0 - max(cover(g.x, ip.x / grille.x), cover(g.y, ip.y / max(grille.y, 0.01))) * (0.4 + 0.6 * fine);
		shade *= 1.0 - (opening - sash) * (k.y > 0.0 ? 0.62 : 0.3);
		float dark_frame = who > 0.45 && !modern && !shop && style != 5.0 ? 0.0 : 1.0;
		paint = mix(paint, 1.0, sash * dark_frame);
		stone *= 1.0 - sash * dark_frame;

		// what one sees in it: sky, a band of light, an amber blind or curtains
		float up = k.y * (1.0 - far);
		float glint = cover(abs(k.x + 0.5 * k.y - 0.1) - 0.1, ip.x) * fine;
		vec3 gl = mix(glass_col, sky_col, clamp((modern ? 0.22 : 0.09) + 0.10 * up + 0.13 * glint, 0.0, 1.0));
		bool sides = style == 2.0 || dice < 0.6;
		float cloth = sides ? cover(0.29 - 0.07 * k.y - abs(ka), ip.x) : cover(o.y - k.y - 0.2 - 0.9 * fract(dice * 7.0), ip.y);
		cloth = shop || modern && sides || style == 5.0 || dice < 0.42 ? 0.0 : cloth;
		cloth = mix(cloth, 0.3, far);
		gl = mix(gl, sides ? vec3(0.66, 0.50, 0.30) : vec3(0.58, 0.29, 0.10), cloth * 0.85);

		// the wall itself
		vec3 joinery = who > 0.62 && style == 1.0 ? (wood.r > 0.1 ? vec3(0.018, 0.070, 0.066) : vec3(0.17, 0.040, 0.026)) : wood.rgb;
		vec3 wallc = style == 1.0 && who > 0.5 ? coat2.rgb : coat.rgb;
		if (street && style == 0.0) { wallc = vec3(0.60, 0.50, 0.36); }
		shade *= 0.92 + 0.16 * fract(who * 7.0);
		shade *= 1.0 - 0.25 * cover(h - 0.45, ip.y);
		vec3 pale = trim_col;

		if (door) {
			vec2 hole = shop ? vec2(0.33, 0.72) : vec2(0.26, 0.34);
			float leaf = cover(k.y - 0.78, ip.y) * sash;
			glass *= 1.0 - leaf * (1.0 - cover(abs(k.x) - hole.x, ip.x) * cover(abs(k.y - (shop ? -0.12 : 0.24)) - hole.y, ip.y));
			paint = max(paint, leaf);
			stone *= 1.0 - leaf;
			bright = 2.8;
		}
		// far away a window is only its share of the wall
		float share = 4.0 * (o.x + o.w) * o.y * ib * ir * has;
		stone = mix(stone, share * 0.5, far);
		glass = mix(glass, share * 0.68, far);

		// a course over the ground floor, a pale strip between two houses of a row
		stone = max(stone, style == 5.0 || tall.z < tall.x + 1.0 ? 0.0 : cover(abs(h - tall.x + 0.1) - 0.11, ip.y));
		bool classic = style < 2.0 || style == 4.0;
		float attic = tall.x + floor((tall.z - 0.9 - tall.x) / tall.y) * tall.y;
		stone = max(stone, classic ? cover(abs(h - attic) - 0.05, ip.y) : 0.0);
		float lit = 0.0;
		float room_shade = 1.0;
		if (style == 1.0) {
			float wide = grid.z * grid.x * 0.5;
			float mid = x - (unit + 0.5) * grid.z * grid.x;
			float border = wide - abs(mid);
			if (!street) {
				stone = max(stone, who * 3.0 - floor(who * 3.0) > 0.35 ? cover(abs(border - 0.14) - 0.12, ip.x) : 0.0);
			} else {
				// the shop front: painted wood, brass lines, a sign board, a warm room behind the glass
				float hb = abs(h - tall.x + 0.52);
				float board = cover(hb - 0.3, ip.y);
				paint = 1.0 - stone * step(tall.x - 0.25, h);
				bright = mix(mix(h < 0.5 ? 0.6 : 0.8, 1.35, max(sash, cover(max(side, y) - 0.1, ip.x) * has)), 1.0, board);
				pale = h > tall.x - 0.21 ? pale : vec3(0.62, 0.38, 0.13);
				stone = h > tall.x - 0.21 ? stone : max(cover(abs(hb - 0.24) - 0.02, ip.y), cover(abs(max(side, y) - 0.1) - 0.018, ip.y) * has) * fine;
				vec2 b = q + s * 1.4;
				vec2 lamp = vec2(abs(fract(b.x * 0.6 + who) - 0.5) * 1.67, b.y - 0.42);
				lit = clamp(1.6 - length(lamp) * 10.0, 0.0, 1.0) * fine;
				float cell = floor(b.x * 5.0);
				float jar = fract(cell * 0.618 + who);
				float up_ = b.y + (b.y > -0.12 ? 0.12 : 0.72);                 // metres above the nearest shelf
				float goods = cover(abs(up_ - 0.12) - 0.05 - 0.09 * jar, ip.y) * step(0.3, jar) * cover((abs(fract(b.x * 5.0) - 0.5) - 0.38) * 0.2, ip.x) * step(-0.72, b.y) * step(b.y, 0.3) * fine;
				float shelf = cover(abs(up_) - 0.03, ip.y) * step(b.y, 0.1);
				gl = mix(gl, vec3(0.26, 0.13, 0.055), 0.45 * (1.0 - glint));
				gl = mix(gl, vec3(0.42, 0.22 + 0.2 * fract(jar * 3.7), 0.10 + 0.16 * fract(jar * 5.3)), max(goods, shelf) * 0.7);
				room_shade = 1.0 - 0.55 * max(goods, shelf);
				gl += vec3(0.75, 0.42, 0.15) * lit;
				if (who > 0.25) {
					// the awning: a slope of canvas from the wall to 0.62 m in front of it, then a scalloped edge
					float top = tall.x - 0.86;
					float dk = 0.62 - s.y;
					dk = abs(dk) < 0.05 ? 0.05 : dk;
					float dd = clamp((top - h) / dk, 0.0, 1.0);
					float ax = mid - s.x * dd;
					float slope = cover(abs(h - top + dk * 0.5) - abs(dk) * 0.5, ip.y);
					float edge_y = h - s.y - top + 0.72;
					float frill = cover(abs(edge_y - 0.03 * abs(sin(ax * 7.0))) - 0.11, ip.y);
					float canvas = max(slope, frill) * cover(abs(ax) - wide + 0.2, ip.x);
					float stripe = who * 5.0 - floor(who * 5.0) > 0.35 ? clamp(sin(ax * 7.0) * 0.14 * ip.x + 0.5, 0.0, 1.0) : 0.0;
					shade *= 1.0 - 0.45 * clamp((h - 1.0) * 0.5, 0.0, 1.0) * step(h, top);
					shade = mix(shade, dk < 0.0 && slope > frill ? 0.45 : (frill > slope ? 0.84 : 1.0), canvas);
					bright = mix(bright, 2.2, canvas);
					stone = mix(stone, stripe, canvas);
					pale = canvas > 0.5 ? trim_col : pale;
					paint = 1.0;
					glass *= 1.0 - canvas;
				}
			}
			shade *= 1.0 - 0.5 * cover(border - 0.03, ip.x);
		}
		if (style == 4.0) {
			// balconies: the same sight line, met 0.9 m in front of the wall
			vec2 b = vec2(x, h - tall.x) - s * 0.9;
			float bc = floor(b.x * ib);
			float br = floor((b.y + 2.1) * ir);
			vec2 d = vec2(b.x - (bc + 0.5) * grid.x, b.y - br * tall.y);
			bool on = !street && bc >= 0.0 && bc < grid.y && br >= 0.0 && tall.x + (br + 0.75) * tall.y + 0.6 < tall.z && fract((bc + floor(seed * 16.0)) * 0.5) > 0.25;
			float wide = on ? cover(abs(d.x) - 1.5, ip.x) : 0.0;
			float lower = tall.x + br * tall.y - 0.2 - h;            // below the slab, on the wall
			shade *= 1.0 - wide * (lower > 0.0 ? clamp(0.45 - 0.35 * lower, 0.0, 1.0) : (d.y < -0.2 ? 0.72 : 0.0));
			float slab = cover(abs(d.y + 0.1) - 0.12, ip.y) * wide;
			float bars = mix(0.4, cover(abs(fract(d.x * 7.0) - 0.5) - 0.17, ip.x * 0.143), fine);
			float rail = max(cover(abs(d.y - 1.0) - 0.045, ip.y), cover(abs(d.y - 0.5) - 0.5, ip.y) * bars) * wide;
			glass *= 1.0 - max(rail, slab);
			stone = max(stone, slab);
			shade = mix(shade, 0.09, rail);
			shade = mix(shade, 1.0, slab);
		}

		// the cornice stands 0.35 m proud: from below its underside shows
		float t2 = tall.z > 2.0 ? tall.z - h : 9.0;
		float deep = modern || style == 2.0 ? 0.24 : 0.4;
		float cap = cover(t2 - deep + 0.35 * s.y, ip.y);
		float soffit = cover(t2 - deep, ip.y);
		float tooth = modern || style == 2.0 ? 0.0 : cover((abs(fract(at.x * 1.75) - 0.5) - 0.25) * 0.57, ip.x) * cover(abs(t2 - deep - 0.13) - 0.1, ip.y);
		shade *= 1.0 - 0.38 * clamp(1.0 - (t2 - deep) * 1.4, 0.0, 1.0);
		pale = style == 1.0 && who < 0.3 && t2 < deep + 0.3 ? joinery * 1.6 : pale;
		stone = max(stone, max(tooth, soffit));
		shade = mix(mix(shade, 0.36, soffit), 1.0, cap);
		glass *= 1.0 - soffit;

		// painted light: cool and dim at the pavement, warm at the eaves
		vec3 wash = mix(vec3(0.66, 0.62, 0.70), vec3(1.10, 1.05, 0.98), clamp(h / max(tall.z, 0.1) * 0.8 + 0.35, 0.0, 1.0));
		vec3 c = mix(wallc * grain, joinery * bright, paint);
		c = mix(c, pale, stone) * wash * shade;
		c = mix(c, gl, glass);
		if (fine > 0.0 && !door && !shop && (style == 2.0 ? dice > 0.45 : style == 1.0 && who > 0.25 && who < 0.75)) {
			// a flower box on the sill
			vec2 b = vec2(q.x, q.y + o.y) - s * 0.2;
			float along = cover(abs(b.x) - o.x - o.w - 0.06, ip.x) * has * fine;
			float bud = fract(b.x * 4.6 + 0.5) - 0.5;
			float tint = fract(floor(b.x * 4.6 + 0.5) * 0.414 + dice * 5.0);
			float flower = cover(length(vec2(bud * 0.217, b.y - 0.12)) - 0.085, ip.y);
			float leaves = cover(abs(b.y - 0.04) - 0.09, ip.y);
			float tub = cover(abs(b.y + 0.15) - 0.13, ip.y);
			vec3 f = mix(vec3(0.40, 0.15, 0.07), vec3(0.09, 0.20, 0.05), leaves);
			f = mix(f, vec3(0.86, 0.16 + 0.60 * tint, tint > 0.6 ? 0.55 : 0.10), flower);
			along *= max(tub, max(leaves, flower));
			c = mix(c, f * wash, along);
			glass *= 1.0 - along;
		}
		vec3 lights = vec3(0.0);
		if (door && !shop && fine > 0.0) {
			// two lanterns beside a door and a little roof over it
			vec2 l = vec2(side - 0.30, q.y - 0.42);
			float lamp = cover(abs(l.x) - 0.08, ip.x) * cover(abs(l.y) - 0.16, ip.y) * has * fine;
			float pane_ = cover(abs(l.x) - 0.045, ip.x) * cover(abs(l.y) - 0.10, ip.y) * lamp;
			c = mix(c, vec3(0.045, 0.040, 0.042), lamp);
			c = mix(c, vec3(0.80, 0.58, 0.28) * wash, pane_);
			vec2 b = q - s * 0.55;
			float front = cover(abs(b.x) - o.x - 0.34, ip.x) * cover(abs(b.y - o.y - 0.28) - 0.07, ip.y);
			float roof = cover(min(abs(b.x), abs(q.x)) - o.x - 0.34, ip.x) * cover(min(abs(b.y - o.y - 0.28), abs(q.y - o.y - 0.28)) - 0.07, ip.y) * has;
			c *= 1.0 - 0.4 * cover(side - 0.34, ip.x) * has * clamp(1.0 - (o.y + 0.28 - q.y) * 0.8, 0.0, 1.0) * step(q.y, o.y + 0.28);
			c = mix(c, trim_col * wash * (0.45 + 0.55 * front), roof);
			glass *= 1.0 - roof;
			float halo = max(1.0 - dot(l, l) * 0.8, 0.0);
			lights = nw_avg(0.5) * night_energy * step(0.35, dice) * (pane_ * 4.0 + halo * halo * 0.35 * has);
		}
		if (night > 0.0) {
			vec2 plane_cell = vec2(grid.w, 0.0);
			vec3 room = nw_cell(vec2(col, row) + plane_cell, seed, lit_share) * clamp(0.9 + 0.2 * up, 0.0, 1.1) * (1.0 - 0.45 * cloth);
			if (shop) { room = nw_cell(vec2(floor(seed * 64.0), unit), seed * 3.1, 0.7) * clamp(0.6 + 0.3 * up, 0.0, 1.1) * room_shade + lit * nw_avg(0.5); }
			lights += mix(room, nw_avg(shop ? 0.5 : lit_share), far) * glass * night_energy;
		}
		if (wall_id.y < 0.0) {
			corridor_front(-wall_id.y, seed, grid, tall, at.xy, ip, c, lights);
		}
		ALBEDO = c;
		EMISSION = lights;
		ROUGHNESS = 0.88 - 0.43 * glass;
		SPECULAR = 0.29;
	}
}
