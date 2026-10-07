// b39: near parked cars (world_builder._parked_emit): the Codex ambient vehicle LOD1 meshes in a MultiMesh, painted per
// instance. Same look as crowd/car_paint.gdshader (albedo *= mix(1, paint / default, mask.r), lamp cells glow at night),
// with the paint taken from the MultiMesh instance colour instead of a per-material uniform.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform sampler2D paint_mask : hint_default_black, filter_linear;
uniform vec3 paint_default : source_color = vec3(0.5);
uniform float emission_strength = 1.2;
global uniform float night;
varying vec3 paint;

void vertex() {
	paint = COLOR.rgb;
}

void fragment() {
	float m = texture(paint_mask, UV).r;
	// instance colours arrive as raw (sRGB-encoded) Color values; paint_default (source_color) is linear
	vec3 pl = mix(paint / 12.92, pow((paint + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), paint));
	ALBEDO = texture(albedo_tex, UV).rgb * mix(vec3(1.0), pl / max(paint_default, vec3(0.001)), m);
	vec3 orm = texture(orm_tex, UV).rgb;
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	EMISSION = texture(emission_tex, UV).rgb * emission_strength * night;
}
