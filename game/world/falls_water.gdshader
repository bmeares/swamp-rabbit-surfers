// Falls Park water (Codex falls_park.glb `water`): flow along the park's -Z at ~1.5 m/s on the drops and
// ~0.3 m/s in the reaches (steepness from the surface normal), tannin brown-green by depth (DEPTH_TEXTURE),
// refraction of the riverbed (SCREEN_TEXTURE), sky reflection from SSR; foam cell as in water.gdshader.
shader_type spatial;
render_mode cull_disabled, depth_draw_always;

uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture;
uniform vec3 flow_dir = vec3(0.0, 0.0, -1.0);      // world direction of the park's -Z
uniform vec3 shallow : source_color = vec3(0.40, 0.36, 0.20);
uniform vec3 deep : source_color = vec3(0.10, 0.12, 0.07);
uniform float drop_speed = 1.5;
uniform float reach_speed = 0.3;
uniform bool use_foam = false;
uniform sampler2D foam_tex : source_color, filter_linear_mipmap, repeat_disable;
varying float steep;
varying vec3 wpos;

void vertex() {
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	steep = smoothstep(0.95, 0.6, n.y);  // 0 flat reach .. 1 on the drops
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float spd = mix(reach_speed, drop_speed, steep);
	vec2 f = normalize(flow_dir.xz) * spd * TIME;
	vec3 n1 = texture(ripples, wpos.xz * 0.12 - f * 0.12).rgb;
	vec3 n2 = texture(ripples, wpos.xz * 0.27 - f * 0.27 * 1.3 + vec2(0.37, 0.11)).rgb;
	vec3 nm = normalize(n1 + n2 - 1.0);
	NORMAL_MAP = nm * 0.5 + 0.5;
	float z_scene = texture(depth_tex, SCREEN_UV).r;
	vec4 wp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z_scene, 1.0);
	float thickness = clamp(-VERTEX.z - (-wp.z / wp.w), 0.0, 20.0);  // metres of water along the view ray
	float absorb = 1.0 - exp(-thickness * 0.6);
	vec3 bed = texture(screen_tex, SCREEN_UV + nm.xy * 0.015).rgb;
	vec3 col = mix(shallow, deep, absorb);
	ALBEDO = mix(bed * shallow * 1.6, col, clamp(absorb + 0.25, 0.0, 1.0));
	ROUGHNESS = mix(0.05, 0.2, steep);
	SPECULAR = 0.6;
	ALPHA = 1.0;
	if (use_foam && floor(UV.x * 4.0) == 0.0 && floor(UV.y * 4.0) == 3.0) {
		vec2 tuv = clamp((UV - vec2(0.0025, 0.7525)) / 0.245, vec2(0.0), vec2(1.0));
		vec4 fm = texture(foam_tex, tuv);
		float h = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233)) + TIME) * 43758.5453);
		if (fm.a * (0.75 + 0.25 * sin(TIME * 3.0 + wpos.x * 0.7)) > h) {
			ALBEDO = mix(vec3(0.86, 0.92, 0.95), fm.rgb, 0.5);
			ROUGHNESS = 0.4;
			NORMAL_MAP = vec3(0.5, 0.5, 1.0);
		}
	}
}
