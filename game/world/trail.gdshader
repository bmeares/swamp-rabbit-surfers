// Prisma Health Swamp Rabbit Trail, stylised (DESIGN.md art direction: flat colour, no photo noise).
// mode 0, the 4 m trail ribbon: dark grey asphalt, lighter worn centre, darker edges, broad soft patches; a dashed
// yellow centre line in the MUTCD 1:3 ratio (10 ft dash, 30 ft gap, 4 in wide) and thin white edge lines.
//   UV.x = metres along the line, UV.y = 0..1 across; UV2.x = 1 markings / 0 plain (junction and join patches),
//   UV2.y = ribbon width in m.
// mode 1, a painted mile code on the asphalt ("G385" = Green Line mile 38.5): UV 0..1 over the label (u left to right,
//   v top to bottom as the reader sees it), UV2.x = the number, UV2.y = the letter's glyph (10 G, 11 B);
//   glyphs from world/trail_glyphs.png ("0123456789GB", tools/trail_paint.py).
// mode 2, the shoulder: a narrow band of crushed stone between the asphalt and the grass (seasonal tint).
shader_type spatial;
render_mode cull_back;
#include "res://world/paving.gdshaderinc"
#include "res://world/surface_atlas.gdshaderinc"
const int CELL_TRAIL_ASPHALT = 6;  // photo grain (surface_atlas.png; world-space tiling like road.gdshader)

uniform int mode = 0;
uniform vec2 falls_park_ring[128];
uniform int falls_park_count = 0;
uniform int falls_park_split = 0;  // b47: > 0: a second ring (RiverPlace) starts at this index
uniform vec3 asphalt : source_color = vec3(0.35, 0.39, 0.39);
uniform vec3 worn : source_color = vec3(0.49, 0.49, 0.45);
uniform vec3 edge_dark : source_color = vec3(0.21, 0.28, 0.30);
uniform vec3 yellow : source_color = vec3(1.0, 0.81, 0.29);
uniform vec3 white : source_color = vec3(1.0, 0.95, 0.84);
uniform sampler2D lawn_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float lawn_uv = 0.25;
uniform vec3 lawn_tint = vec3(1.0);
uniform bool use_lawn = false;
uniform vec3 shoulder : source_color = vec3(0.69, 0.60, 0.47);
uniform vec3 tint : source_color = vec3(1.0);   // world_builder.apply_season: fall leaf colour on the shoulder
uniform float dash_m = 3.048;                  // 10 ft
uniform float period_m = 12.192;               // 10 ft dash + 30 ft gap
uniform float line_w = 0.1;                    // 4 in
uniform sampler2D glyphs : source_color, filter_linear_mipmap, repeat_disable;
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

// b47 (Bennett: "brick in Falls Park at the fork that goes near Passerelle"): the SRT on the west bank from the S Main
// bridge's south face, past Larkin's / the game's Passerelle spot, to the fork at the Liberty Bridge's west landing is
// herringbone red brick (Bennett's photo PXL_20230627_204315556 + SC RFA z20 aerial; build/b47/falls_trail_refs). The
// trail ribbon's centre line there (world.json trail 28), brick within SRT_BRICK_HW of it.
const int SRT_BRICK_N = 12;
const vec2 SRT_BRICK[12] = {vec2(-18.7, -7.4), vec2(-16.0, -3.8), vec2(-12.6, 5.5), vec2(-7.8, 12.1), vec2(-4.3, 19.4),
	vec2(-4.1, 27.6), vec2(-4.7, 31.7), vec2(-7.0, 39.6), vec2(-10.7, 46.9), vec2(-13.2, 50.3), vec2(-20.9, 58.4), vec2(-24.0, 64.5)};
const float SRT_BRICK_HW = 4.5;
float srt_brick_d(vec2 p) {
	float d = 1e9;
	for (int i = 0; i < SRT_BRICK_N - 1; i++) {
		vec2 a = SRT_BRICK[i];
		vec2 ab = SRT_BRICK[i + 1] - a;
		float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
		d = min(d, length(p - a - ab * t));
	}
	return d;
}

// Mayberry Park Trail and the loop off Auro's northeast landing are warm
// concrete (city trail lines, OSM surface tags and the SC aerial). Cut the
// shared junction patches at the asphalt's edge, 2 m from the SRT axes.
float auro_across(vec2 p) {
	if (p.y < -681. || p.y > -624.) return -100.;
	if (p.x < -1061. && dot(p - vec2(-1139.4,-637.7), vec2(.794,-.608)) >= 0.) {
		vec2 fork = p - vec2(-1073.2,-668.7);
		return max(dot(fork, vec2(-.691905,.721988)), dot(fork, vec2(-.685064,.728483)));
	}
	if (p.x < -1012. || p.x > -970. || p.y > -641.) return -100.;
	vec2 bend = p - vec2(-976.9,-656.8);
	return min(dot(p - vec2(-996.2,-670.2), vec2(-.5547,.83205)),
		min(dot(bend, vec2(-.601964,.798523)), dot(bend, vec2(-.662574,.748997))));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wdx = dFdx(world.xz);  // gradients for the photo grain, taken outside every branch
	vec2 wdy = dFdy(world.xz);
	float wet = clamp(weather_wetness, 0.0, 1.0);
	// Unity Park is mostly unstriped asphalt, with softer gravel margins.
	float unity = 1.0 - smoothstep(258., 306., distance(world.xz,vec2(-992.,-633.)));
	float snow = clamp(weather_snow, 0.0, 1.0);
	float w = max(UV2.y, 0.5);
	float across = (UV.y - 0.5) * w;
	float along_aa = fwidth(UV.x);
	float across_aa = fwidth(across);
	float ax = abs(across);
	float hw = w * 0.5;
	float auro = mode == 0 && unity > .0 ? auro_across(world.xz) : -100.;
	// Carry the worn asphalt continuously across the plain junction fans.
	if (UV2.x < .5 && abs(auro) < 3.) ax = abs(auro);
	float patches = vnoise(world.xz * 0.11) * 0.6 + vnoise(world.xz * 0.37) * 0.4;
	vec3 c;
	float rough;
	if (mode == 1) {  // painted mile code
		int n = int(UV2.x + 0.5);  // integer digits: pow() is not exact on every GPU (Metal: 330 read as "G320")
		int digits = n >= 1000 ? 4 : (n >= 100 ? 3 : (n >= 10 ? 2 : 1));
		float chars = float(digits + 1);
		int k = min(int(UV.x * chars), digits);
		float g = floor(UV2.y + 0.5);
		if (k > 0) {
			int p = 1;
			for (int i = 0; i < digits - k; i++) {
				p *= 10;
			}
			g = float((n / p) % 10);
		}
		vec2 guv = vec2((g + fract(UV.x * chars)) / 12.0, UV.y);
		float a = texture(glyphs, guv).a;
		a *= 0.82 + 0.18 * vnoise(world.xz * 6.0);  // worn paint
		c = mix(white, vec3(0.8), snow * 0.5);
		rough = mix(0.7, 0.3, wet);
		ALPHA = a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
	} else if (mode == 2) {  // shoulder
		// Fine crushed granite mottles between the wheel path and the verge.
		float grit = vnoise(world.xz * 13.5);
		float near_grit = 1.0 - smoothstep(0.22, 0.92, length(fwidth(world.xz)) * 13.5);
		c = shoulder * (0.86 + 0.28 * patches + 0.27 * (grit - 0.5) * near_grit);
		c *= mix(vec3(1.0), tint, 0.55 * smoothstep(0.35, 0.75, vnoise(world.xz * 0.8)));
		// UV2.x selects the outer edge of this shoulder, left or right.
		float bank = UV2.x < 0.0 ? 1.0 - UV.y : UV.y;
		float break_up = (patches - 0.5)*0.41 + (grit - 0.5)*0.34*near_grit;
		float verge = smoothstep(0.23-unity*0.16, 0.97-unity*0.37, bank + break_up);
		vec3 turf = use_lawn ? texture(lawn_tex, world.xz*lawn_uv).rgb*lawn_tint : vec3(.20,.28,.07);
		c = mix(c * mix(1.0, 0.69, unity), turf, verge);
		c = mix(c, c * 0.6, wet);
		c = mix(c, vec3(0.9, 0.92, 0.95), snow * 0.85);
		rough = mix(0.95, 0.4, wet);
	} else {
		// asphalt: darker toward the edges, lighter where wheels and feet wear the centre of each lane
		float edge = 1.0 - smoothstep(hw - 0.7, hw - 0.05, ax);
		c = mix(edge_dark, asphalt, edge);
		c = mix(c, worn, 0.55 * (1.0 - smoothstep(0.15, hw * 0.7, abs(ax - hw * 0.45))) * edge);
		c *= 0.95 + 0.1 * patches;  // broad soft resurfacing patches, no grain
		c *= mix(1.0, clamp(atlas_detail(CELL_TRAIL_ASPHALT, world.xz / 3.4, wdx / 3.4, wdy / 3.4), 0.66, 1.4), mix(0.54, 0.32, unity));
		c = mix(c,vec3(.208,.193,.174) * (0.95 + 0.10*patches),unity*.45);
		float marks = step(0.5, UV2.x) * (1.0-unity);
		float dash = dashes_aa(UV.x, dash_m, period_m, along_aa);
		float centre = band_aa(across, -line_w * 0.5, line_w * 0.5, across_aa) * dash * marks;
		float edges = band_aa(ax, hw - 0.22, hw - 0.12, across_aa) * marks;
		c = mix(c, yellow * (0.9 + 0.1 * patches), centre * 0.95);
		c = mix(c, white, edges * 0.85);
		c = mix(c, c * 0.62, wet);
		c = mix(c, vec3(0.88, 0.9, 0.94), snow * 0.8 * (1.0 - edge * 0.35));
		rough = mix(0.9, 0.18, wet);
	}
	bool in_park = false;
	// b47: two rings in one array (world_builder _surf): [0, split) Falls Park, [split, count) the RiverPlace strip.
	int n0 = falls_park_split > 0 ? min(falls_park_split, falls_park_count) : falls_park_count;
	for (int i=0,j=n0-1;i<n0;j=i,i++) {
		vec2 a=falls_park_ring[i], b=falls_park_ring[j];
		if ((a.y>world.z)!=(b.y>world.z) && world.x<(b.x-a.x)*(world.z-a.y)/(b.y-a.y)+a.x) in_park=!in_park;
	}
	for (int i=n0,j=falls_park_count-1;i<falls_park_count;j=i,i++) {
		vec2 a=falls_park_ring[i], b=falls_park_ring[j];
		if ((a.y>world.z)!=(b.y>world.z) && world.x<(b.x-a.x)*(world.z-a.y)/(b.y-a.y)+a.x) in_park=!in_park;
	}
	// b37 (Bennett: "the trail under the Main St bridge must be concrete, not asphalt"): the SRT and the Falls Park Trail pass
	// under S Main St's arch (terrain.gd S_MAIN_SOUTH / NORTH, S_MAIN_ARCH 50..140 m, deck half width 22 m, abutments 6 m):
	// the paving is concrete from abutment to abutment and across the deck, like the rest of Falls Park.
	vec2 sm_rel = world.xz - vec2(34.0, -125.0);
	vec2 sm_dir = normalize(vec2(-113.0, 152.0));
	float sm_along = dot(sm_rel, sm_dir);
	float sm_across = abs(sm_rel.x * sm_dir.y - sm_rel.y * sm_dir.x);
	bool under_arch = sm_along > 44.0 && sm_along < 146.0 && sm_across < 26.0;
	if (mode==0 && (in_park || under_arch)) {
		float joint = dashes_aa(UV.x + 0.0285, 0.057, 4.0, along_aa);
		c=mix(vec3(0.66,0.68,0.67)*(0.97+0.06*patches),vec3(0.43),joint*.3);
		c=mix(c,c*.72,wet); rough=mix(.96,.55,wet);
	}
	// Warm saw-cut panels at Spinks and Auro. Use the bridge axes for
	// spacing across corners and junction patches, where trail UVs restart.
	if (mode == 0 && unity > .0) {
		bool west = world.z < -725.;
		vec2 axis = west ? vec2(.64812, -.76154) : vec2(.87631,-.48175);
		vec2 delta = world.xz - (west ? vec2(-1162.6,-786.1) : vec2(-1033.9,-644.9));
		float end = abs(dot(delta,axis)) - (west ? 17. : 25.5);
		float lateral = abs(dot(delta,vec2(-axis.y,axis.x)));
		bool landing = end >= -.85 && end < 8. && lateral < 4.;
		if (landing || auro > 2.05) {
			float grout = abs(fract((end + 1.)*.5) - .5)*2.;
			float dist = min(grout, abs(lateral - 1.93));
			// Follow the curved walk's own stationing. Leave the junction
			// fans plain where these UVs start over.
			if (!landing) dist = UV2.x > .5 ? abs(fract(UV.x / 2.4) - .5)*2.4 : 1.;
			float pixel = max(.008, length(wdx) + length(wdy));
			float join = (1. - smoothstep(.004,.014+pixel*.45,dist)) * (1.-smoothstep(.04,.24,pixel));
			vec3 concrete = (landing ? vec3(.59,.453,.315) : vec3(.73,.66,.55)) * (.951+.093*patches);
			concrete *= mix(1.,clamp(atlas_detail(CELL_TRAIL_ASPHALT,world.xz/3.,wdx/3.,wdy/3.),.65,1.45),.129);
			concrete *= (1.-wet*.32) * (1.-join*.36);
			c = mix(concrete,vec3(.88,.9,.94),snow*.81);
			rough = mix(.93,.47,wet);
		}
	}
	if (mode == 0 && world.x > -30.0 && world.x < 2.0 && world.z > -13.0 && world.z < 70.0 && srt_brick_d(world.xz) < SRT_BRICK_HW) {  // b47: the brick SRT past Larkin's (SRT_BRICK)
		vec2 hq = vec2(UV.x + across, UV.x - across) * 0.7071 / 0.11;  // 45-degree herringbone, 11 cm bricks
		float aa = max(along_aa, across_aa) / 0.11;
		vec3 hb = herringbone(hq, aa);
		vec3 b0 = pow(mix(vec3(0.55, 0.27, 0.2), vec3(0.64, 0.36, 0.26), mix(hash(hb.xy), 0.5, smoothstep(0.18, 0.65, aa))), vec3(2.2)) * (0.92 + 0.12 * patches);
		b0 *= mix(1.0, clamp(atlas_detail(0, world.xz / 0.9, wdx / 0.9, wdy / 0.9), 0.55, 1.6), 0.45);
		b0 = mix(b0, pow(vec3(0.45, 0.4, 0.36), vec3(2.2)), hb.z * 0.8);
		b0 = mix(b0, b0 * 0.78, band_aa(ax, hw - 0.3, hw + 0.1, across_aa));  // soldier-course edging
		c = mix(b0, b0 * 0.62, wet);
		c = mix(c, vec3(0.88, 0.9, 0.94), snow * 0.7);
		rough = mix(0.85, 0.3, wet);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = mix(0.35, 0.6, wet);
}
