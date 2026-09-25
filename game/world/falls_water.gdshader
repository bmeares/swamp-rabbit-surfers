// Falls Park water (Codex falls_park.glb `water`), stylised like water.gdshader (DESIGN.md "Art direction":
// flat colour, foam lines). Reaches: a flat saturated tannin-teal by thickness (DEPTH_TEXTURE), crisp foam
// lines where the water thins over rocks and banks, sun sparkles. Drops (steepness from the face normal, so no
// sawtooth at the lips): white water as crisp flow-stretched streaks racing downhill, ~70% cover with the dark
// water between. No SCREEN_TEXTURE (flat colour needs no refraction, and Mobile's screen copy logged
// "Index p_mipmap = 1 is out of bounds"). Foam cell as in water.gdshader (Codex falls_park_foam.png).
shader_type spatial;
render_mode cull_disabled, depth_draw_always;

uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture;
uniform vec3 flow_dir = vec3(0.0, 0.0, -1.0);      // world direction of the park's -Z
global uniform float night;
uniform vec3 shallow : source_color = vec3(0.34, 0.5, 0.4);
uniform vec3 deep : source_color = vec3(0.1, 0.26, 0.26);
uniform vec3 foam_col : source_color = vec3(0.93, 0.95, 0.96);
uniform float drop_speed = 2.2;
uniform float reach_speed = 0.35;
uniform bool use_foam = false;
uniform sampler2D foam_tex : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 wpos;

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

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.1 + 3.7) * 0.3 + vnoise(p * 4.3 + 7.1) * 0.15;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 fn = normalize(cross(dFdx(wpos), dFdy(wpos)));   // the face normal: no sawtooth where drops meet reaches
	float steep = smoothstep(0.95, 0.55, abs(fn.y));      // 0 flat reach .. 1 on the drops
	vec2 fd = normalize(flow_dir.xz);
	vec2 fp = vec2(-fd.y, fd.x);
	float spd = mix(reach_speed, drop_speed, steep);
	vec2 f = fd * spd * TIME;
	vec3 n1 = texture(ripples, wpos.xz * 0.12 - f * 0.12).rgb;
	vec3 n2 = texture(ripples, wpos.xz * 0.27 - f * 0.27 * 1.3 + vec2(0.37, 0.11)).rgb;
	vec3 nm = normalize(n1 + n2 - 1.0);
	// thickness of water along the view ray
	float z_scene = texture(depth_tex, SCREEN_UV).r;
	vec4 wp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z_scene, 1.0);
	float thickness = clamp(-VERTEX.z - (-wp.z / wp.w), 0.0, 20.0);
	float absorb = 1.0 - exp(-thickness * 0.45);
	vec3 water = mix(shallow, deep, clamp(absorb * 1.1, 0.0, 1.0));
	// white water: streak coordinates across (u) and along/down (v) the flow
	float across = dot(wpos.xz, fp);
	float along = dot(wpos.xz, fd) - wpos.y * 1.4;   // downstream and downhill both advance: no per-triangle kinks
	float v = along - TIME * spd;
	float streak = fbm(vec2(across * 3.2, v * 0.22));
	float fine = fbm(vec2(across * 9.0 + 11.0, v * 0.7));
	float churn = fbm(vec2(across * 0.7, along * 0.7) + TIME * vec2(0.13, -0.21));
	float lace = (1.0 - smoothstep(0.07, 0.1, thickness)) * (1.0 - steep);  // crisp line where water thins
	float amount = clamp(steep * 0.9 + lace * 0.8 + (1.0 - steep) * smoothstep(0.62, 0.8, churn) * 0.3, 0.0, 1.0);
	float t0 = mix(1.05, 0.32, amount);                                // drops ~70% foam, reaches clear
	float foam = smoothstep(t0, t0 + 0.05, streak * 0.7 + fine * 0.3) * amount;  // crisp-edged streaks
	foam = max(foam, lace);
	ALBEDO = mix(water, foam_col * (0.84 + 0.12 * fine), foam);
	vec2 g = wpos.xz * 1.6 + fd * TIME * spd * 1.6;
	float hsh = h21(floor(g) + floor(TIME * 1.5 + h21(floor(g)) * 3.0));
	float glint = step(0.975, hsh) * (1.0 - smoothstep(0.12, 0.22, length(fract(g) - 0.5))) * (1.0 - steep);
	EMISSION = vec3(1.0, 0.97, 0.9) * glint * 1.6 * (1.0 - night) * (1.0 - foam);
	ROUGHNESS = mix(0.22, 0.6, foam);
	SPECULAR = 0.5;
	NORMAL_MAP = mix(nm * 0.5 + 0.5, vec3(0.5 + (fine - 0.5) * 0.3, 0.5, 1.0), foam);
	NORMAL_MAP_DEPTH = mix(1.0, 0.6, steep);
	BACKLIGHT = foam_col * foam * 0.35;   // sun through thin white water
	ALPHA = 1.0;
	if (use_foam && floor(UV.x * 4.0) == 0.0 && floor(UV.y * 4.0) == 3.0) {
		vec2 tuv = clamp((UV - vec2(0.0025, 0.7525)) / 0.245, vec2(0.0), vec2(1.0));
		vec4 fm = texture(foam_tex, tuv);
		float cov = fm.a * (0.75 + 0.25 * sin(TIME * 3.0 + wpos.x * 0.7));
		float k = smoothstep(0.5, 0.56, cov * (0.7 + 0.6 * fine));   // crisp foam, no per-pixel hash noise
		ALBEDO = mix(ALBEDO, foam_col, k);
		ROUGHNESS = mix(ROUGHNESS, 0.5, k);
	}
}
