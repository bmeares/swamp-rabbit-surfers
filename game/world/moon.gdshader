// Codex moon disk (sky/moon.glb, XY disk facing +Z): billboarded, unlit, phase-shaded from the normal map
// (already a hemisphere, disk space z toward the viewer): a = phase * 2 pi, sun in disk space
// (sin a, 0, -cos a); phase 0 new, 0.5 full. No baked terminator.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : filter_linear_mipmap;
uniform float phase = 0.5;
uniform float energy = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	if (a.a < 0.5) { discard; }
	vec3 n = normalize(texture(normal_tex, UV).rgb * 2.0 - 1.0);
	float t = phase * 6.2831853;
	float lit = max(dot(n, vec3(sin(t), 0.0, -cos(t))), 0.0);
	ALBEDO = a.rgb * (0.03 + 1.25 * lit) * energy;
}
