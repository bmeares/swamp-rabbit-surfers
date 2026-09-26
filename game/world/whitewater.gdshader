// Falls Park whitewater sheets (Codex `whitewater`, UV V along the flow): the RGBA mask scrolls down V at
// ~2 m/s (0.25 V/s for ~8 m sheets) in two layers at different speeds, alpha-blended over the water, lit
// (with backlight: the sun through thin water), flattened toward white with crisp edges (stylised).
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float scroll = 0.25;
uniform float whiten = 0.6;    // polish round: softer, thinner sheets (the falls read as ledges and pools)
uniform float opacity = 0.55;

void fragment() {
	vec2 uv = UV + vec2(0.0, -TIME * scroll);
	vec2 uv2 = UV * vec2(1.0, 1.3) + vec2(0.31, -TIME * scroll * 1.45);
	vec4 a = texture(albedo_tex, uv);
	vec4 b = texture(albedo_tex, uv2);
	vec3 c = mix(a.rgb, b.rgb, 0.4);
	ALBEDO = mix(c, vec3(0.86, 0.89, 0.9), whiten);

	ALPHA = smoothstep(0.5, 0.6, max(a.a, b.a * 0.85)) * opacity;  // crisp-edged, sparser sheets
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	vec3 orm = texture(orm_tex, uv).rgb;
	ROUGHNESS = max(orm.g, 0.45);
	AO = orm.r;
	BACKLIGHT = vec3(0.2);
}
