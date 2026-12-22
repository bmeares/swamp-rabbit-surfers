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
	// MultiMesh colours are raw sRGB. Match the source_color uniforms in
	// both renderers and do the conversion only once per vertex.
	vec3 c = COLOR.rgb;
	paint = OUTPUT_IS_SRGB ? c : c * (c * (c * 0.305306 + 0.682171) + 0.012523);
}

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
