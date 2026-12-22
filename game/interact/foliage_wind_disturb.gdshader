// game/world/foliage_wind.gdshader + the Interact disturbance field and gusting global wind.
// Same uniforms as the original (world_builder._wind_mat / apply_season set them unchanged), plus
// `flatten` (0 trees and bushes: bend away from the push; 1 groundcover: lay down and spring back as
// the field decays). The globals are registered by the Interact autoload (game/interact/field.gd).
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform float alpha_cut = 0.5;
// Detailed tree sprays repeat the botanical atlas so leaves retain a believable scale.
uniform float leaf_tiles = 1.0;
// Coverage at distance (the crowns thinned to twigs at 90-130 m and popped to the full impostor): the mips average the
// leaf alpha down, so the cut rises with the mip level instead (alpha x (1 + mip x mip_scale), Golus' mip-scaled
// alpha test). 0 turns it off.
uniform float mip_scale = 0.25;
float _mip_level(vec2 uv, vec2 size) {
	vec2 dx = dFdx(uv * size);
	vec2 dy = dFdy(uv * size);
	return max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
}
uniform float sway_m = 0.25;          // outer-leaf displacement at weight 1
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float gust_hz = 0.35;
uniform vec3 season_tint : source_color = vec3(1.0);
uniform float tint_mix = 0.0;
uniform float desat = 0.0;
uniform float thin = 0.0;
uniform float flatten = 0.0;
uniform bool meadow = false;
uniform bool dormant = false;
uniform float bend_m = 0.6;           // tree/bush tip displacement at a full-strength push
global uniform sampler2D interact_disturb;       // RG = push XZ (-1..1), 64 x 64 over 48 m
global uniform vec2 interact_disturb_origin;     // world XZ of texel (0, 0)
global uniform float interact_disturb_size;
global uniform vec2 interact_wind;               // XZ, length = strength (1 = the old fixed sway)
global uniform float weather_snow;          // weather/: light snow dusting on upward faces
varying float leaf;
varying float stem_weight;

void vertex() {
	float w = meadow ? UV.x : COLOR.r;
	if (meadow) {
		// Use the same variation for every vertex of a plant.
		float tone = fract(dot(MODEL_MATRIX[3].xz, vec2(0.1382, 0.3227)));
		COLOR.rgb *= mix(vec3(0.84, 0.94, 0.92), vec3(1.14, 1.06, 0.94), tone);
		if (dormant) {
			VERTEX.y *= mix(0.48, 0.68, tone);
		}
	}
	leaf = smoothstep(0.25, 0.45, w);
	stem_weight = w;
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * gust_hz * 6.2831853 + dot(base.xz, vec2(0.13, 0.07));
	float s = sin(t) * 0.7 + sin(t * 2.7 + VERTEX.y) * 0.3;
	float ws = length(interact_wind);
	vec2 wd = ws > 0.001 ? interact_wind / ws : normalize(wind_dir);
	float amp = ws > 0.001 ? ws : 1.0;
	// sway scales with the gust; strong gusts also add a steady lean downwind
	vec3 push = vec3(wd.x, 0.0, wd.y) * (s * amp + max(amp - 1.0, 0.0) * 0.6) * sway_m * mix(w, 1.0, flatten * 0.5);
	vec2 uv = (wp.xz - interact_disturb_origin) / max(interact_disturb_size, 0.001);
	vec2 d = vec2(0.0);
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
		d = textureLod(interact_disturb, uv, 0.0).rg;
	}
	float h = max(wp.y - base.y, 0.0);                  // height above the instance root
	float tip = mix(w * bend_m, min(h, 0.9), flatten);   // trees: by wind weight; grass: by height
	push += vec3(d.x, 0.0, d.y) * tip;
	push.y -= flatten * length(d) * h * 0.75;           // grass lies down under feet and wheels
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
}

void fragment() {
	vec2 botanical_uv = UV;
	if (meadow) {
		if (dormant && UV.y > 0.5) { discard; }
		float lum = dot(COLOR.rgb, vec3(0.30, 0.59, 0.11));
		vec3 blades = mix(COLOR.rgb, season_tint * lum * 2.2, tint_mix);
		ALBEDO = mix(mix(blades, vec3(lum), desat), COLOR.rgb, UV.y);
		ALBEDO *= mix(0.78, 1.03, smoothstep(0.0, 0.5, stem_weight));
	} else {
		if (leaf_tiles > 1.0 && leaf > 0.5) {
			vec2 cell = floor(UV * 4.0);
			vec2 spray = fract(fract(UV * 4.0) * leaf_tiles);
			botanical_uv = (cell + mix(vec2(0.012), vec2(0.988), spray)) / 4.0;
		}
		vec4 a = texture(albedo_tex, botanical_uv);
		if (a.a * (1.0 + _mip_level(UV * (leaf > 0.5 ? leaf_tiles : 1.0), vec2(textureSize(albedo_tex, 0))) * mip_scale) < alpha_cut) { discard; }
		if (thin > 0.0 && leaf > 0.5 && fract(sin(dot(floor(UV * 256.0), vec2(12.9898, 78.233))) * 43758.5453) < thin) { discard; }
		float lum = dot(a.rgb, vec3(0.3, 0.59, 0.11));
		vec3 c = mix(a.rgb, season_tint * lum * 2.2, tint_mix * leaf);
		ALBEDO = mix(c, vec3(lum), desat * leaf);
		ALBEDO *= mix(1.0, mix(0.74, 1.04, smoothstep(0.0, 0.75, stem_weight)), flatten);
	}
	BACKLIGHT = ALBEDO * 0.12 * flatten;
	SPECULAR = mix(0.5, 0.2, flatten);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	ALBEDO = mix(ALBEDO, vec3(0.9, 0.92, 0.96), weather_snow * smoothstep(0.2, 0.7, up) * 0.75);
	if (meadow) {
		AO = mix(0.78, 1.0, smoothstep(0.0, 0.4, stem_weight));
		ROUGHNESS = 0.9;
		METALLIC = 0.0;
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	} else {
		vec3 orm = texture(orm_tex, botanical_uv).rgb;
		AO = orm.r;
		ROUGHNESS = orm.g;
		METALLIC = orm.b;
		NORMAL_MAP = texture(normal_tex, botanical_uv).rgb;
	}
}
