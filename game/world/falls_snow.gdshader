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
// b40 HERO: wet granite on falls_core.glb's ledges: darker and glossy within ~1 m above the water (mesh-local water level
// along the flow, read off the glb's `water` mesh) and in the spray of the drops (local z 4..24)
uniform bool use_wet = false;
varying vec3 world_pos;
varying vec3 local_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_pos = VERTEX;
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
	float rough = 0.96;
	if (use_wet) {
		float z = local_pos.z;
		float wy = z < 4.0 ? -10.93 + (z + 40.0) * 0.0175 : (z < 24.0 ? mix(-10.15, -5.2, (z - 4.0) / 20.0) : -5.1 + (z - 24.0) * 0.0125);
		float above = local_pos.y - wy;
		float wet = (1.0 - smoothstep(0.05, 1.1, above)) * step(-0.6, above);
		wet = max(wet, 0.45 * smoothstep(2.0, 6.0, z) * (1.0 - smoothstep(22.0, 27.0, z)) * (1.0 - smoothstep(1.0, 4.0, above)));
		wet *= 1.0 - dust;
		col = mix(vec3(0.16, 0.15, 0.14), col, dust / max(dust + wet * 0.6, 0.0001));
		a = max(a, wet * 0.6);
		rough = mix(0.96, 0.3, wet);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	ALPHA = a;
}
