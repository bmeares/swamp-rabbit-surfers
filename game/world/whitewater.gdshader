// Falls Park whitewater sheets (Codex `whitewater`, UV V along the flow): the RGBA mask scrolls down V at
// ~2 m/s (0.25 V/s for ~8 m sheets), alpha-blended over the water, lit, own normal/ORM maps.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float scroll = 0.25;

void fragment() {
	vec2 uv = UV + vec2(0.0, -TIME * scroll);
	vec2 uv2 = UV * vec2(1.0, 1.3) + vec2(0.31, -TIME * scroll * 1.35);
	vec4 a = texture(albedo_tex, uv);
	vec4 b = texture(albedo_tex, uv2);
	ALBEDO = mix(a.rgb, b.rgb, 0.4);
	ALPHA = clamp(max(a.a, b.a * 0.8), 0.0, 1.0);
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	vec3 orm = texture(orm_tex, uv).rgb;
	ROUGHNESS = orm.g;
	AO = orm.r;
}
