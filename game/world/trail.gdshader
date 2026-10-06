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
#include "res://world/surface_atlas.gdshaderinc"
const int CELL_TRAIL_ASPHALT = 6;  // photo grain (surface_atlas.png; world-space tiling like road.gdshader)

uniform int mode = 0;
uniform vec2 falls_park_ring[128];
uniform int falls_park_count = 0;
uniform vec3 asphalt : source_color = vec3(0.3, 0.31, 0.325);
uniform vec3 worn : source_color = vec3(0.39, 0.395, 0.4);
uniform vec3 edge_dark : source_color = vec3(0.22, 0.225, 0.235);
uniform vec3 yellow : source_color = vec3(0.93, 0.72, 0.16);
uniform vec3 white : source_color = vec3(0.9, 0.9, 0.86);
uniform vec3 shoulder : source_color = vec3(0.56, 0.5, 0.42);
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

// 1 inside [a, b] with a one-pixel soft edge (box filtered so far lines fade instead of shimmering)
float band(float x, float a, float b) {
	float aa = max(fwidth(x), 1e-4);
	return clamp((min(x - a, b - x)) / aa + 0.5, 0.0, 1.0) * clamp((b - a) / aa, 0.0, 1.0);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wdx = dFdx(world.xz);  // gradients for the photo grain, taken outside every branch
	vec2 wdy = dFdy(world.xz);
	float wet = clamp(weather_wetness, 0.0, 1.0);
	float snow = clamp(weather_snow, 0.0, 1.0);
	float w = max(UV2.y, 0.5);
	float across = (UV.y - 0.5) * w;
	float ax = abs(across);
	float hw = w * 0.5;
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
		c = shoulder * (0.9 + 0.2 * patches);
		c *= mix(vec3(1.0), tint, 0.55 * smoothstep(0.35, 0.75, vnoise(world.xz * 0.8)));
		c = mix(c, c * 0.6, wet);
		c = mix(c, vec3(0.9, 0.92, 0.95), snow * 0.85);
		rough = mix(0.95, 0.4, wet);
	} else {
		// asphalt: darker toward the edges, lighter where wheels and feet wear the centre of each lane
		float edge = 1.0 - smoothstep(hw - 0.7, hw - 0.05, ax);
		c = mix(edge_dark, asphalt, edge);
		c = mix(c, worn, 0.55 * (1.0 - smoothstep(0.15, hw * 0.7, abs(ax - hw * 0.45))) * edge);
		c *= 0.95 + 0.1 * patches;  // broad soft resurfacing patches, no grain
		c *= mix(1.0, clamp(atlas_detail(CELL_TRAIL_ASPHALT, world.xz / 3.4, wdx / 3.4, wdy / 3.4), 0.55, 1.6), 0.8);
		float marks = step(0.5, UV2.x);
		float dash = band(mod(UV.x, period_m), 0.0, dash_m);
		float centre = band(across, -line_w * 0.5, line_w * 0.5) * dash * marks;
		float edges = band(ax, hw - 0.22, hw - 0.12) * marks;
		c = mix(c, yellow * (0.9 + 0.1 * patches), centre * 0.95);
		c = mix(c, white, edges * 0.85);
		c = mix(c, c * 0.62, wet);
		c = mix(c, vec3(0.88, 0.9, 0.94), snow * 0.8 * (1.0 - edge * 0.35));
		rough = mix(0.9, 0.18, wet);
	}
	bool in_park = false;
	for (int i=0,j=falls_park_count-1;i<falls_park_count;j=i,i++) {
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
		float joint=1.0-smoothstep(0.012,0.045,min(mod(UV.x,4.0),4.0-mod(UV.x,4.0)));
		c=mix(vec3(0.66,0.68,0.67)*(0.97+0.06*patches),vec3(0.43),joint*.3);
		c=mix(c,c*.72,wet); rough=mix(.96,.55,wet);
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = mix(0.35, 0.6, wet);
}
