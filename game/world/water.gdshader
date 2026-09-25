// Reedy River + lakes: tinted, glossy, two scrolling noise normal maps. No reflection probes (SSR on High+).
shader_type spatial;
render_mode cull_disabled;

uniform vec3 deep : source_color = vec3(0.10, 0.24, 0.26);
uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 flow = vec2(0.03, 0.015);
// Falls Park (Codex falls_park_foam.json): foam faces use the glTF atlas cell column 0, row 3; their UV
// remaps into falls_park_foam.png; the foam mask's alpha (soft, broken) is hashed over the water.
uniform bool use_foam = false;
uniform sampler2D foam_tex : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;  // world position: tiles match across meshes
	vec3 n1 = texture(ripples, w.xz * 0.05 + flow * TIME).rgb;
	vec3 n2 = texture(ripples, w.xz * 0.11 - flow.yx * TIME * 1.3).rgb;
	NORMAL_MAP = normalize(n1 + n2 - 1.0) * 0.5 + 0.5;
	ALBEDO = deep;
	ROUGHNESS = 0.08;
	if (use_foam && floor(UV.x * 4.0) == 0.0 && floor(UV.y * 4.0) == 3.0) {
		vec2 tuv = clamp((UV - vec2(0.0025, 0.7525)) / 0.245, vec2(0.0), vec2(1.0));
		vec4 f = texture(foam_tex, tuv);
		float h = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233)) + TIME) * 43758.5453);
		float a = f.a * (0.75 + 0.25 * sin(TIME * 3.0 + w.x * 0.7));  // varying, softly pulsing coverage
		if (a > h) {  // alpha-hashed foam: water shows through the broken edges
			ALBEDO = mix(vec3(0.86, 0.92, 0.95), f.rgb, 0.5);
			ROUGHNESS = 0.4;
			NORMAL_MAP = vec3(0.5, 0.5, 1.0);
		}
	}
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
