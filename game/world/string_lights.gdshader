// b40 HERO: Main St tree lights (world_builder._string_lights_build): one camera-facing round warm-white bulb per
// MultiMesh instance with a soft halo and a slow, gentle per-bulb shimmer. Unshaded and additive: no light, no shadow.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

global uniform float night;
uniform vec3 bulb : source_color = vec3(1.0, 0.82, 0.55);
uniform float energy = 1.3;
varying float seed;

void vertex() {
	seed = fract(sin(dot(MODEL_MATRIX[3].xz + vec2(float(INSTANCE_ID) * 0.37, 0.0), vec2(12.9898, 78.233))) * 43758.5453);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.08, 0.26, r);
	float halo = pow(1.0 - smoothstep(0.15, 0.95, r), 2.0) * 0.3;
	float shimmer = 0.8 + 0.2 * sin(TIME * (0.6 + seed) + seed * 40.0);
	ALBEDO = bulb * energy * (core + halo) * shimmer * clamp(night * 1.5, 0.0, 1.0);
}
