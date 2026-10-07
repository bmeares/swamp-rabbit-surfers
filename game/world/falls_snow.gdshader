shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

// Overlay on falls_park.glb's terrain and ledges: the weather's snow dusting. b39: also the lawn's painted texture on the
// terrain's flat grass atlas cells (the banks below the Liberty Bridge were one flat olive, faceted, beside Terrain3D's
// painted lawn): where the glb's own albedo (atlas, at UV) is a grass green, the overlay lays terrain.gd's lawn layer at
// Terrain3D's uv scale, tinted like the terrain (world_builder._terrain_snow). The overlay pass already ran every frame.
global uniform float weather_snow;
uniform bool use_lawn = false;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lawn_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 lawn_tint = vec3(1.0);
uniform float lawn_uv = 0.08;
uniform float lawn_mix = 0.8;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float up = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, 0.0, 1.0);
	float grain = fract(sin(dot(floor(world_pos.xz * 0.45), vec2(12.9898, 78.233))) * 43758.5453);
	float dust = clamp(weather_snow, 0.0, 1.0) * smoothstep(0.28, 0.78, up) * (0.55 + 0.2 * grain);
	vec3 col = vec3(0.9, 0.92, 0.96);
	float a = dust;
	if (use_lawn) {
		vec3 base = texture(atlas, UV).rgb;
		float green = smoothstep(0.015, 0.06, base.g - max(base.r, base.b)) * smoothstep(0.2, 0.45, up);
		vec3 lawn = texture(lawn_tex, world_pos.xz * lawn_uv).rgb * lawn_tint;
		float g = green * lawn_mix * (1.0 - dust);
		col = (lawn * g + col * dust) / max(g + dust, 0.0001);
		a = max(g, dust);
	}
	ALBEDO = col;
	ROUGHNESS = 0.96;
	ALPHA = a;
}
