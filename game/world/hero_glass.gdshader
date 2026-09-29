// Falls Tower (Bank of America tower, Camperdown) facade: procedural curtain wall, brick podium and precast, cheap
// (no textures). Mesh from assets-src/downtown/v3_hero_facades.py (style "curtain"):
//   COLOR.r = section (0 brick podium, .25 blue-green shaft, .5 mechanical band, .75 upper glass block, .9 crown screen),
//   COLOR.g = per-wall seed, COLOR.b = 1 for solid precast trim (piers, bands, cornice); UV = (metres along the wall,
//   metres up from the tower base). Glass: dark blue-green tint + fake sky reflection (fresnel-weighted horizon/zenith
//   gradient brightening with height) on top of the scene's own specular; windows lit warm at night (global `night`).
shader_type spatial;
render_mode cull_disabled;

global uniform float night;
uniform vec3 glass_col : source_color = vec3(0.09, 0.27, 0.36);
uniform vec3 glass_upper : source_color = vec3(0.17, 0.42, 0.52);
uniform vec3 spandrel_col : source_color = vec3(0.10, 0.17, 0.20);
uniform vec3 precast_col : source_color = vec3(0.80, 0.80, 0.77);
uniform vec3 brick_col : source_color = vec3(0.42, 0.17, 0.12);
uniform vec3 sky_horizon : source_color = vec3(0.72, 0.84, 0.93);
uniform vec3 sky_zenith : source_color = vec3(0.24, 0.45, 0.80);
uniform float lit_share = 0.55;

float ipulse(float x, float a, float b) {
	return floor(x) * (b - a) + clamp(fract(x), a, b) - a;
}
float fpulse(float x, float w, float a, float b) {
	w = max(w, 1e-4);
	return (ipulse(x + 0.5 * w, a, b) - ipulse(x - 0.5 * w, a, b)) / w;
}
float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float sec = COLOR.r;
	float seed = COLOR.g;
	float along = UV.x;
	float h = UV.y;
	vec3 albedo = precast_col;
	vec3 emit = vec3(0.0);
	float glass_amt = 0.0;   // how much of this pixel is window glass (drives the reflection)
	if (COLOR.b > 0.5) {
		albedo = precast_col * (0.93 + 0.07 * hash(vec2(floor(wpos.x + wpos.z), floor(wpos.y * 0.5))));
	} else if (sec > 0.85) {
		float lv = fpulse(h / 0.35, fwidth(h / 0.35), 0.0, 0.55);
		albedo = mix(precast_col * 0.9, vec3(0.30, 0.32, 0.33), lv);
	} else if (sec < 0.1) {
		// podium: ground-floor storefront band, brick above with punched windows and a precast surround
		vec2 w2 = vec2(fwidth(along), fwidth(h));
		float far = smoothstep(0.25, 0.9, max(w2.x, w2.y));
		if (h < 4.6) {
			float gu = along / 2.4;
			float glassy = fpulse(gu, fwidth(gu), 0.04, 0.96) * fpulse(h, w2.y, 0.55, 4.05);
			glassy = mix(glassy, 0.7, far);
			albedo = mix(precast_col * 0.85, glass_col * 0.8, glassy);
			glass_amt = glassy;
			emit = vec3(1.0, 0.72, 0.42) * glassy * night * (0.5 + 0.8 * hash(vec2(floor(gu), seed * 31.0)));
		} else {
			float fl = floor((h - 4.6) / 4.85);
			vec2 bp = vec2(along / 0.22, h / 0.075);
			float row = floor(bp.y);
			float bx = fract(bp.x + 0.5 * mod(row, 2.0));
			vec2 bw = fwidth(bp);
			float mortar = 1.0 - fpulse(bx, bw.x, 0.03, 1.0) * fpulse(fract(bp.y), bw.y, 0.14, 1.0);
			mortar = mix(mortar, 0.16, far);
			float bv = hash(vec2(floor(bp.x + 0.5 * mod(row, 2.0)), row + seed * 9.0));
			vec3 br = brick_col * (0.78 + 0.5 * bv);
			albedo = mix(br, vec3(0.62, 0.59, 0.54), mortar);
			float gu = along / 3.0;
			float fv = (h - 4.6) / 4.85 - fl;
			float win = fpulse(gu, fwidth(gu), 0.22, 0.78) * fpulse(fv, fwidth(fv), 0.28, 0.84);
			float surround = fpulse(gu, fwidth(gu), 0.17, 0.83) * fpulse(fv, fwidth(fv), 0.22, 0.88) - win;
			win = mix(win, 0.3, far);
			albedo = mix(albedo, precast_col, clamp(surround, 0.0, 1.0));
			albedo = mix(albedo, glass_col, win);
			glass_amt = win;
			float lit = step(1.0 - lit_share, hash(vec2(floor(gu) + seed * 57.0, fl)));
			emit = vec3(1.0, 0.74, 0.44) * win * lit * night;
		}
	} else if (sec > 0.4 && sec < 0.6) {
		// mechanical band: light precast with louvres
		float lv = fpulse(h / 0.42, fwidth(h / 0.42), 0.0, 0.45);
		albedo = mix(precast_col * 0.95, vec3(0.42, 0.45, 0.46), lv * 0.8);
	} else {
		// curtain wall: 3.0 m bays, 3.9 m floors; spandrel below the vision glass, thin white mullions and transoms
		bool upper = sec > 0.6;
		float base_h = upper ? 50.5 : 19.5;
		float gu = along / 3.0;
		float gv = (h - base_h) / 3.9;
		vec2 gw = vec2(fwidth(gu), fwidth(gv));
		float far = smoothstep(0.2, 0.7, max(gw.x, gw.y));
		float lo = upper ? 0.14 : 0.30;
		float fl = floor(gv);
		float pane = fpulse(gu, gw.x, 0.05, 0.95) * fpulse(gv, gw.y, lo, 0.95);
		float zone = fpulse(gv, gw.y, lo, 1.0);
		pane = mix(pane, 0.9 * (0.95 - lo), far);
		zone = mix(zone, 1.0 - lo, far);
		vec3 spandrel = (upper && mod(fl, 2.0) < 0.5) ? precast_col * 0.95 : spandrel_col * 1.3;
		vec3 frame = vec3(0.86, 0.88, 0.88);
		float pv = hash(vec2(floor(gu) + seed * 41.0, fl));
		vec3 gcol = (upper ? glass_upper : glass_col) * (0.85 + 0.35 * pv);
		albedo = mix(mix(spandrel, frame, zone), gcol, pane);
		glass_amt = pane;
		float lit = step(1.0 - lit_share * 0.8, hash(vec2(floor(gu) * 1.7 + seed * 91.0, fl + 3.0)));
		emit = vec3(1.0, 0.78, 0.5) * pane * lit * night * 0.9;
	}
	// fake sky reflection on the glass: fresnel weight, horizon->zenith by the reflected direction, brighter higher up
	vec3 vn = normalize(NORMAL);
	float fres = pow(1.0 - clamp(dot(vn, normalize(VIEW)), 0.0, 1.0), 3.0);
	vec3 rv = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, vn), 0.0)).xyz;
	float ry = clamp(rv.y, 0.0, 1.0);
	vec3 sky = mix(sky_horizon, sky_zenith, smoothstep(0.0, 0.7, ry));
	sky *= mix(0.75, 1.15, clamp(wpos.y / 110.0, 0.0, 1.0)) * (1.0 - 0.9 * night);
	albedo = mix(albedo, sky, glass_amt * (0.22 + 0.55 * fres));
	ALBEDO = albedo;
	EMISSION = emit;
	ROUGHNESS = mix(0.85, 0.12, glass_amt);
	SPECULAR = mix(0.4, 0.9, glass_amt);
	METALLIC = 0.0;
}
