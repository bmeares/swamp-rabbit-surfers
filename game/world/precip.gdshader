// Rain and snow particles (weather.gd, GPUParticles3D draw pass: a unit QuadMesh). Each particle is a
// vertical-axis billboard stretched to `size` (x wide, y long: a motion streak, as a camera shutter sees a
// falling flake or drop), a soft capsule with no hard edge, faded in near the lens and out with distance so
// only the nearest few metres read (distant flakes against a grey sky looked like stars), dimmed at night.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

global uniform float night;
uniform vec2 size = vec2(0.018, 0.05);
uniform vec4 tint : source_color = vec4(0.92, 0.94, 0.97, 0.55);
uniform float fade_start = 5.0;
uniform float fade_end = 14.0;
uniform float after_dark = 0.12;   // how bright at night
uniform float room = 0.0;          // m: half the side of a cube round the eye that every flake stays in (it leaves on one side and
                                   // comes back on the other), so it also snows round somebody who rides. 0 = it falls where it was made
varying float dist;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	if (room > 0.0) at = CAMERA_POSITION_WORLD + mod(at - CAMERA_POSITION_WORLD + room, 2.0 * room) - room;
	vec3 c = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 right = cross(up, normalize(-c));
	right = length(right) < 1e-4 ? vec3(1.0, 0.0, 0.0) : normalize(right);
	float s = length(MODEL_MATRIX[0].xyz);   // the particle's scale
	vec3 v = c + (right * VERTEX.x * size.x + up * VERTEX.y * size.y) * s;
	dist = length(c);
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float body = 1.0 - smoothstep(0.35, 1.0, length(vec2(q.x, q.y * 0.8)));
	float a = body * smoothstep(0.4, 1.6, dist) * (1.0 - smoothstep(fade_start, fade_end, dist));
	ALBEDO = tint.rgb * mix(1.0, after_dark, night);
	ALPHA = clamp(tint.a * a, 0.0, 1.0);
}
