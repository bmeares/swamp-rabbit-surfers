shader_type spatial;
render_mode cull_disabled;

global uniform float weather_snow;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float up = abs(world_normal.y);
	float grain = sin(world_pos.x * 0.71 + world_pos.z * 0.39)
		* sin(world_pos.z * 0.47 - world_pos.x * 0.26);
	float mottled = clamp(0.94 + 0.08 * grain, 0.84, 1.03);
	float rock = 1.0 - smoothstep(0.38, 0.73, up);
	vec3 grass = vec3(0.13, 0.30, 0.08);
	vec3 stone = vec3(0.19, 0.23, 0.14);
	vec3 bank = mix(grass, stone, rock * 0.73) * mottled;
	float dust = clamp(weather_snow, 0.0, 1.0) * smoothstep(0.3, 0.8, up) * 0.72;
	ALBEDO = mix(bank, vec3(0.90, 0.92, 0.96), dust);
	ROUGHNESS = 0.98;
}
