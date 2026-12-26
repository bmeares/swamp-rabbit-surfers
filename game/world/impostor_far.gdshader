// b32 far field (world/far_field.gd): world/impostor.gdshader for every card family of a tile in one MultiMesh (one draw
// instead of one per species). The families' atlases are layers of two texture arrays; INSTANCE_CUSTOM.r picks the layer,
// and the per-family framing / season tint come from uniform arrays that far_field.gd copies from the families' own
// impostor materials (so apply_season and seasonal atlases carry over). Same 8 x 2 frame layout as impostor.gdshader.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2DArray normal_arr : filter_linear_mipmap, repeat_disable;
uniform vec4 frames[16];   // frame_w, frame_h, center_h, alpha_cut
uniform vec4 tints[16];    // season_tint rgb, tint_mix
uniform float desats[16];
uniform float variety = 0.0;  // copied from the single-family material
global uniform float weather_snow;
varying flat vec2 frame;
varying flat vec4 tint;
varying mat3 local_to_view;
varying flat int layer;
varying float tone;

void vertex() {
	layer = clamp(int(INSTANCE_CUSTOM.r + 0.5), 0, 15);
	vec4 fr = frames[layer];
	// far_field packs sRGB Colors into a plain vec4 array. Match the single
	// card's source_color conversion or crowns pale at the tile boundary.
	tint = tints[layer];
	if (!OUTPUT_IS_SRGB) {
		tint.rgb = mix(pow((tint.rgb + 0.055) / 1.055, vec3(2.4)),
				tint.rgb / 12.92, lessThanEqual(tint.rgb, vec3(0.04045)));
	}
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 flat_dir = normalize(vec3(cam.x, 0.0, cam.z) + vec3(1e-4, 0.0, 0.0));
	vec3 right = vec3(-flat_dir.z, 0.0, flat_dir.x);
	vec3 o = MODEL_MATRIX[3].xyz;
	float h1 = fract(52.9829189 * fract(dot(o.xz, vec2(0.06711056, 0.00583715))));  // = canopy.gdshader
	float h2 = fract(52.9829189 * fract(dot(o.xz, vec2(0.00583715, 0.06711056)) + 0.37));
	tone = 1.0 + (h2 - 0.5) * variety * 1.4;
	VERTEX = right * VERTEX.x * fr.x * (1.0 + (h1 - 0.5) * variety * 2.0) + vec3(0.0, (fr.z + VERTEX.y * fr.y) * (1.0 + (h2 - 0.5) * variety), 0.0);
	NORMAL = flat_dir;
	float az = atan(cam.x, -cam.z);
	float col = mod(round(az / 0.7853982) + 8.0, 8.0);
	float el = atan(cam.y - fr.z, length(cam.xz));
	frame = vec2(col, el > 0.2618 ? 1.0 : 0.0);
	local_to_view = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 f = clamp(UV, vec2(0.004), vec2(0.996));
	vec3 uv = vec3((frame + f) / vec2(8.0, 2.0), float(layer));
	vec4 a = texture(albedo_arr, uv);
	if (a.a < frames[layer].w) { discard; }
	float lum = dot(a.rgb, vec3(0.3, 0.59, 0.11));
	vec3 c = mix(a.rgb, tint.rgb * lum * 2.2, tint.a);
	ALBEDO = mix(c, vec3(lum), desats[layer]) * tone;
	vec3 n = texture(normal_arr, uv).rgb * 2.0 - 1.0;
	NORMAL = normalize(local_to_view * n);
	ALBEDO = mix(ALBEDO, vec3(0.9, 0.92, 0.96), weather_snow * smoothstep(0.2, 0.7, n.y) * 0.75);
	ROUGHNESS = 0.9;
}
