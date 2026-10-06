// v2 foliage (Codex, ASSET_SPEC.md): vertex color RED = wind weight (0 trunk, 1 outer leaves), used only
// for sway, never as albedo (the glb's own albedo/normal/ORM maps give the color). Leaf cards are
// double-sided with alpha scissor from the albedo alpha. Instance position de-phases neighbours.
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
// seasons (world_builder.apply_season): leaves (wind weight > ~0.35) recolored toward season_tint by
// luminance, desaturated, and thinned by a hashed discard (winter deciduous: bare-ish crowns)
uniform vec3 season_tint : source_color = vec3(1.0);
uniform float tint_mix = 0.0;
uniform float desat = 0.0;
uniform float thin = 0.0;
global uniform float weather_snow;          // weather/: light snow dusting on upward faces
varying float leaf;

void vertex() {
	float w = COLOR.r;
	leaf = smoothstep(0.25, 0.45, w);
	vec3 base = MODEL_MATRIX[3].xyz;
	float t = TIME * gust_hz * 6.2831853 + dot(base.xz, vec2(0.13, 0.07));
	float s = sin(t) * 0.7 + sin(t * 2.7 + VERTEX.y) * 0.3;
	vec3 push = vec3(wind_dir.x, 0.0, wind_dir.y) * s * sway_m * w;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
}

void fragment() {
	vec2 botanical_uv = UV;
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
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	ALBEDO = mix(ALBEDO, vec3(0.9, 0.92, 0.96), weather_snow * smoothstep(0.2, 0.7, up) * 0.75);
	vec3 orm = texture(orm_tex, botanical_uv).rgb;
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_tex, botanical_uv).rgb;
}
