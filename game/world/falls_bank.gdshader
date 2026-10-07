shader_type spatial;
render_mode cull_disabled;

// b39: the Falls Park banks were one flat olive colour beside Terrain3D's painted lawn (a visible seam and faceted
// slopes below the Liberty Bridge). With use_tex (falls_district.gd sets it when terrain.gd's painted layers exist) the
// bank samples the same lawn / rock layers at Terrain3D's uv scales, tinted by world_builder._terrain_snow exactly as the
// terrain layers are (season + snow); rock on steep faces is projected on the two vertical planes.
global uniform float weather_snow;
uniform bool use_tex = false;
uniform sampler2D lawn_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 lawn_tint = vec3(1.0);
uniform vec3 rock_tint = vec3(1.0);
uniform float lawn_uv = 0.08;
uniform float rock_uv = 0.06;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float up = abs(world_normal.y);
	float rock = 1.0 - smoothstep(0.38, 0.73, up);
	vec3 bank;
	if (use_tex) {
		vec3 grass = texture(lawn_tex, world_pos.xz * lawn_uv).rgb * lawn_tint;
		float wx = abs(world_normal.x) / max(abs(world_normal.x) + abs(world_normal.z), 0.001);
		vec3 stone = mix(texture(rock_tex, world_pos.zy * rock_uv).rgb, texture(rock_tex, world_pos.xy * rock_uv).rgb, 1.0 - wx) * rock_tint;
		bank = mix(grass, stone, rock * 0.85);
	} else {
		float grain = sin(world_pos.x * 0.71 + world_pos.z * 0.39)
			* sin(world_pos.z * 0.47 - world_pos.x * 0.26);
		float mottled = clamp(0.94 + 0.08 * grain, 0.84, 1.03);
		vec3 grass = vec3(0.13, 0.30, 0.08);
		vec3 stone = vec3(0.19, 0.23, 0.14);
		bank = mix(grass, stone, rock * 0.73) * mottled;
	}
	float dust = use_tex ? 0.0 : clamp(weather_snow, 0.0, 1.0) * smoothstep(0.3, 0.8, up) * 0.72;  // the tints carry the snow
	ALBEDO = mix(bank, vec3(0.90, 0.92, 0.96), dust);
	ROUGHNESS = 0.98;
}
