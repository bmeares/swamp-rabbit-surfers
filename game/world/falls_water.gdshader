// The three stepped Reedy cascades share one opaque water surface.
// Soft, broken ripples cross the pool. Narrow channels accelerate into
// long ribbons on each drop. No scene reads or transparent sorting.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D ripples : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 flow_dir = vec3(0.0, 0.0, -1.0);      // world direction of the park's -Z
global uniform float night;
uniform vec3 shallow : source_color = vec3(0.3, 0.46, 0.4);
uniform vec3 deep : source_color = vec3(0.1, 0.3, 0.3);       // pools: teal
uniform vec3 sheet : source_color = vec3(0.24, 0.3, 0.26);    // thin water over the granite on the drops: tea over grey-brown
uniform vec3 foam_col : source_color = vec3(0.86, 0.89, 0.9);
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
	// The three DEM-aligned lips fall 0.7-1.4 m over 3 m. Their normals remain
	// mostly upright, so a near-vertical-only threshold leaves them dark.
	float grade = sqrt(max(0.0, 1.0 - fn.y * fn.y)) / max(0.15, abs(fn.y));
	float steep = smoothstep(0.08, 0.24, grade);  // 0 flat reach .. 1 on the lips
	vec2 fd = normalize(flow_dir.xz);
	vec2 fp = vec2(-fd.y, fd.x);
	float spd = mix(reach_speed, drop_speed, steep);
	vec2 f = fd * spd * TIME;
	vec3 n1 = texture(ripples, wpos.xz * 0.12 - f * 0.12).rgb;
	vec3 n2 = texture(ripples, wpos.xz * 0.27 - f * 0.27 * 1.3 + vec2(0.37, 0.11)).rgb;
	vec3 nm = normalize(n1 + n2 - 1.0);
	float across = dot(wpos.xz,fp);
	float along = dot(wpos.xz,fd)-wpos.y*1.4;
	float v = along - TIME*spd;
	// Ripples are broken up across the flow. Long vertical contours on a
	// flat pool read as mesh seams from the overlook or Liberty Bridge.
	float patch = fbm(vec2(across*.137,along*.25-TIME*.083)+3.7);
	float fine = vnoise(vec2(across*7.2+along*.8,v*2.15));
	float swell = vnoise(vec2(across*.92,v*2.2)+vec2(patch*2.4,.81*patch));
	float race = vnoise(vec2(across*2.1+patch*.9,v*.59));
	float thread = vnoise(vec2(across*10.6+.24*race,v*1.35));
	float plume = smoothstep(.21,.76,.42*race+.31*thread+.27*patch);
	float white = steep*(.26+.73*plume);
	float broken = (1.-smoothstep(.013,.092,abs(swell-.53)))*smoothstep(.57,.79,race);
	float foam = clamp(white+(1.-steep)*broken*.52,0.,1.);
	vec3 water=mix(deep,shallow,smoothstep(.21,.86,patch));
	water = mix(water,sheet,steep*.75);
	float fresnel = pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),3.);
	water += vec3(.068,.12,.16)*fresnel*(.55+.45*swell);
	ALBEDO = mix(water,foam_col*(.83+.17*fine),foam);
	float sparkle = smoothstep(.83,.98,swell)*smoothstep(.71,.88,fine);
	EMISSION = (vec3(1.,.90,.65)*sparkle*1.7 + foam_col*foam*.18)*(1.-night);
	ROUGHNESS = mix(.39,.71,foam);
	SPECULAR = .32;
	NORMAL_MAP = mix(nm*.5+.5,vec3(.5+(fine-.5)*.22,.5,1.),foam);
	NORMAL_MAP_DEPTH = mix(.48,.34,steep);
	BACKLIGHT = foam_col*foam*.14;
	if (use_foam && floor(UV.x * 4.0) == 0.0 && floor(UV.y * 4.0) == 3.0) {
		vec2 tuv = clamp((UV - vec2(0.0025, 0.7525)) / 0.245, vec2(0.0), vec2(1.0));
		vec4 fm = texture(foam_tex, tuv);
		float cov = fm.a * (0.75 + 0.25 * sin(TIME * 3.0 + wpos.x * 0.7));
		float k = smoothstep(0.5, 0.56, cov * (0.7 + 0.6 * fine));   // crisp foam, no per-pixel hash noise
		ALBEDO = mix(ALBEDO, foam_col, k);
		ROUGHNESS = mix(ROUGHNESS, 0.5, k);
	}
}
