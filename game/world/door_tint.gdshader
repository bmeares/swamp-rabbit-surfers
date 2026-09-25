// Codex townhouse doors: albedo = mix(base, selected * base / default, mask.r); the per-unit colour ratio
// (selected / default, both linear) arrives per instance in INSTANCE_CUSTOM.rgb.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D mask_tex : filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
varying vec3 ratio;

void vertex() {
	ratio = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	ALBEDO = mix(base, base * ratio, texture(mask_tex, UV).r);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = 0.6;
}
