// Codex tree impostor (<species>_<age>_impostor.png/_normal.png/.json): 8 azimuth columns (45 deg steps,
// camera at (sin az, *, -cos az) in tree-local space, az 0 sees the front -Z, clockwise from above) x
// 2 rows (elevation 0 and 30 deg). A Y-axis billboard quad of frame_w x frame_h meters centred at
// center_h picks the nearest frame; the tree-local normal map is rotated by the instance transform.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_disable;  // linear, tree-local XYZ * .5 + .5
uniform float frame_w = 15.75;
uniform float frame_h = 31.5;
uniform float center_h = 10.0;
uniform float alpha_cut = 0.5;
uniform vec3 season_tint : source_color = vec3(1.0);
uniform float tint_mix = 0.0;
uniform float desat = 0.0;
uniform float variety = 0.0;          // b40: per-tree width / height / tone spread (canopy.gd sets 0.12 on canopy cards; 0 = the old look)
global uniform float weather_snow;          // weather/: same dusting as foliage_wind
varying flat vec2 frame;
varying float tone;
varying mat3 local_to_view;

void vertex() {
	// mesh: unit quad, VERTEX.x in [-0.5, 0.5], VERTEX.y in [-0.5, 0.5]
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 flat_dir = normalize(vec3(cam.x, 0.0, cam.z) + vec3(1e-4, 0.0, 0.0));
	vec3 right = vec3(-flat_dir.z, 0.0, flat_dir.x);
	vec3 o = MODEL_MATRIX[3].xyz;
	float h1 = fract(52.9829189 * fract(dot(o.xz, vec2(0.06711056, 0.00583715))));  // = canopy.gdshader
	float h2 = fract(52.9829189 * fract(dot(o.xz, vec2(0.00583715, 0.06711056)) + 0.37));
	tone = 1.0 + (h2 - 0.5) * variety * 1.4;
	float sw = 1.0 + (h1 - 0.5) * variety * 2.0;                // wider / narrower crown
	float sh = 1.0 + (h2 - 0.5) * variety;                      // taller / shorter (grows from the base)
	VERTEX = right * VERTEX.x * frame_w * sw + vec3(0.0, (center_h + VERTEX.y * frame_h) * sh, 0.0);
	NORMAL = flat_dir;
	float az = atan(cam.x, -cam.z);                      // 0 = camera on the front (-Z) side
	float col = mod(round(az / 0.7853982) + 8.0, 8.0);
	float el = atan(cam.y - center_h, length(cam.xz));
	frame = vec2(col, el > 0.2618 ? 1.0 : 0.0);          // switch rows at 15 deg
	local_to_view = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 f = clamp(UV, vec2(0.004), vec2(0.996));        // stay inside the frame (no neighbour bleed)
	vec2 uv = (frame + f) / vec2(8.0, 2.0);
	vec4 a = texture(albedo_tex, uv);
	if (a.a < alpha_cut) { discard; }
	float lum = dot(a.rgb, vec3(0.3, 0.59, 0.11));
	vec3 c = mix(a.rgb, season_tint * lum * 2.2, tint_mix);
	ALBEDO = mix(c, vec3(lum), desat) * tone;
	vec3 n = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	NORMAL = normalize(local_to_view * n);
	ALBEDO = mix(ALBEDO, vec3(0.9, 0.92, 0.96), weather_snow * smoothstep(0.2, 0.7, n.y) * 0.75);
	ROUGHNESS = 0.9;
}
