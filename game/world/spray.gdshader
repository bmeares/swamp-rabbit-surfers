// Falls Park spray / mist puffs (GPUParticles3D draw pass: a unit QuadMesh). Stylised (DESIGN.md "Art
// direction"): a few soft round puffs, a clean silhouette with a slightly lumpy edge, lit like the scene (so it glows in sun, goes blue-grey at dusk and dark at night, with
// backlight when looking toward the sun), faded in and out over the particle's life (INSTANCE_CUSTOM.y is the
// life fraction), and soft against the ground, rocks and water (depth fade, so no half-dome cut lines).
// A handful per plunge (world_builder: 6 per mist anchor).
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled;

uniform float opacity = 0.26;  // b40: 0.2 -> 0.26, the mist reads in the light
uniform float soft_m = 2.5;            // depth fade distance
uniform float near_fade_m = 1.5;       // fade out when the camera walks into a puff
uniform vec3 tint : source_color = vec3(0.94, 0.96, 0.98);
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying float life;
varying float seed;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	life = INSTANCE_CUSTOM.y;
	seed = fract(MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.61 + float(INSTANCE_ID) * 0.173);
}

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float lump = vnoise(vec2(atan(q.y, q.x) * 1.6 + seed * 17.0, TIME * 0.2)) - 0.5;  // a cloud-like rim
	float puff = 1.0 - smoothstep(0.55, 0.9, r + lump * 0.18);
	float fade = smoothstep(0.0, 0.2, life) * (1.0 - smoothstep(0.55, 1.0, life));
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 sp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float scene = -sp.z / sp.w;
	float soft = clamp((scene + VERTEX.z) / soft_m, 0.0, 1.0);
	float nearf = smoothstep(0.3, near_fade_m, -VERTEX.z);
	ALBEDO = tint;
	BACKLIGHT = tint * 0.9;  // b40: 0.6 -> 0.9, sun through the spray
	ALPHA = clamp(puff * fade * soft * nearf * opacity, 0.0, 1.0);
}
