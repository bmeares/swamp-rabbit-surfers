shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

// Snow on the additional paths and walls. The riverbed and rocks include
// weather in their opaque finish (reedy_granite.gdshader).
global uniform float weather_snow;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float up = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, 0.0, 1.0);
	float grain = fract(sin(dot(floor(world_pos.xz * 0.45), vec2(12.9898, 78.233))) * 43758.5453);
	ALBEDO = vec3(0.9, 0.92, 0.96);
	ROUGHNESS = 0.96;
	ALPHA = clamp(weather_snow, 0.0, 1.0) * smoothstep(0.28, 0.78, up) * (0.55 + 0.2 * grain);
}
