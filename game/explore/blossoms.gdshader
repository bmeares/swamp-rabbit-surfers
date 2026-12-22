// Flowers of the trail (explore/trail_finds.gd, tools/bake_outings.gd): they sway, they bend where somebody rides through
// (the field of interact/field.gd), and the blossoms she has picked are gone. CUSTOM0 is the middle of a blossom and when its
// turn comes, 0 to 1 along the patch; -1 for everything green.
shader_type spatial;
render_mode cull_disabled;
uniform float picked = 0.0;       // 0 all there, 1 all gone
uniform bool from_behind = false; // she came from the other end
global uniform sampler2D interact_disturb;
global uniform vec2 interact_disturb_origin;
global uniform float interact_disturb_size;
global uniform vec2 interact_wind;
global uniform float weather_snow;

void vertex() {
	if (picked > 0.0 && CUSTOM0.w >= 0.0) {
		float mine = from_behind ? 1.0 - CUSTOM0.w : CUSTOM0.w;
		float k = clamp((picked * 1.3 - mine) * 4.0, 0.0, 1.0);
		VERTEX = mix(CUSTOM0.xyz, VERTEX, (1.0 + 0.5 * sin(min(k * 2.0, 1.0) * PI)) * (1.0 - smoothstep(0.35, 1.0, k)));
	}
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float high = max(VERTEX.y, 0.0);
	float blows = length(interact_wind);
	vec2 wind = blows > 0.001 ? interact_wind / blows : vec2(0.8, 0.6);
	float t = TIME * 2.0 + dot(at.xz, vec2(1.7, 1.1));
	vec2 push = wind * (sin(t) * 0.7 + sin(t * 2.7) * 0.3) * clamp(blows, 0.5, 2.0) * 0.075 * high;
	vec2 uv = (at.xz - interact_disturb_origin) / max(interact_disturb_size, 0.001);
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
		push += textureLod(interact_disturb, uv, 0.0).rg * high * 0.8;
	}
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push.x, -0.35 * length(push), push.y, 0.0)).xyz;
}

void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	ALBEDO = mix(c, vec3(0.9, 0.92, 0.96), weather_snow * smoothstep(0.45, 0.9, up) * 0.6);
	BACKLIGHT = c * 0.18;
	ROUGHNESS = 0.72;
	SPECULAR = 0.3;
}
