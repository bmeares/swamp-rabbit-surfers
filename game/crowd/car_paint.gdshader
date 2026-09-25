// Codex ambient vehicles (ambient_vehicle_catalog.json): albedo *= mix(1, selected / default, mask.r) in
// linear; lamp cells of the emissive atlas glow at night (global `night`, project.godot shader_globals).
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform sampler2D paint_mask : hint_default_black, filter_linear;
uniform vec3 paint : source_color = vec3(0.5);
uniform vec3 paint_default : source_color = vec3(0.5);
uniform float emission_strength = 2.0;
global uniform float night;

void fragment() {
	float m = texture(paint_mask, UV).r;
	ALBEDO = texture(albedo_tex, UV).rgb * mix(vec3(1.0), paint / max(paint_default, vec3(0.001)), m);
	vec3 orm = texture(orm_tex, UV).rgb;
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	EMISSION = texture(emission_tex, UV).rgb * emission_strength * night;
}
