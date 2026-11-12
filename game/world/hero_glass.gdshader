// Falls Tower (Bank of America tower, Camperdown) facade: procedural curtain wall, brick podium and precast, cheap
// (no textures). Mesh from assets-src/downtown/v3_hero_facades.py (style "curtain"):
//   COLOR.r = section (0 brick podium, .25 blue-green shaft, .5 mechanical band, .75 upper glass block, .9 crown screen),
//   COLOR.g = per-wall seed, COLOR.b = 1 for solid precast trim (piers, bands, cornice); UV = (metres along the wall,
//   metres up from the tower base). Glass: dark blue-green tint + fake sky reflection (fresnel-weighted horizon/zenith
//   gradient brightening with height) on top of the scene's own specular; windows lit warm at night (global `night`).
// b33: the night lights use night_windows.gdshaderinc (one calm state per window, staggered switch-on at dusk) and fade
// to their average once the bays are a few pixels: the per-cell step() used to alias into sparkle at a distance.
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
#include "res://world/night_windows.gdshaderinc"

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
varying flat float wseed;   // b95: the per-face seed, uninterpolated (see building.gdshader wall_id)

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wseed = COLOR.g;
}

void fragment() {
	float sec = COLOR.r;
	float seed = wseed;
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
		float far = smoothstep(0.18, 0.62, max(w2.x, w2.y));
		if (h < 4.6) {
			float gu = along / 2.4;
			float glassy = fpulse(gu, fwidth(gu), 0.04, 0.96) * fpulse(h, w2.y, 0.55, 4.05);
			glassy = mix(glassy, 0.7, far);
			albedo = mix(precast_col * 0.85, glass_col * 0.8, glassy);
			glass_amt = glassy;
			vec3 shop = nw_cell(vec2(floor(gu), 1.0), seed * 31.0, 0.9) * 1.2;
			emit = mix(shop, nw_avg(0.9) * 1.2, far) * glassy;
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
			vec3 lit = nw_cell(vec2(floor(gu), fl), seed * 57.0, lit_share) * nw_interior(vec2(fract(gu), fv), far);
			emit = mix(lit * win, nw_avg(lit_share) * 0.3, far);
			win = mix(win, 0.3, far);
			albedo = mix(albedo, precast_col, clamp(surround, 0.0, 1.0));
			albedo = mix(albedo, glass_col, win);
			glass_amt = win;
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
		float far = smoothstep(0.14, 0.48, max(gw.x, gw.y));
		float lo = upper ? 0.14 : 0.30;
		float fl = floor(gv);
		float pane = fpulse(gu, gw.x, 0.05, 0.95) * fpulse(gv, gw.y, lo, 0.95);
		float zone = fpulse(gv, gw.y, lo, 1.0);
		vec3 lit = nw_cell(vec2(floor(gu), fl + 3.0), seed * 91.0, lit_share * 0.8) * nw_interior(fract(vec2(gu, gv)), far);
		emit = mix(lit * pane, nw_avg(lit_share * 0.8) * 0.9 * (0.95 - lo), far) * 0.9;
		pane = mix(pane, 0.9 * (0.95 - lo), far);
		zone = mix(zone, 1.0 - lo, far);
		vec3 spandrel = (upper && mod(fl, 2.0) < 0.5) ? precast_col * 0.95 : spandrel_col * 1.3;
		vec3 frame = vec3(0.86, 0.88, 0.88);
		float pv = hash(vec2(floor(gu) + seed * 41.0, fl));
		vec3 gcol = (upper ? glass_upper : glass_col) * mix(0.85 + 0.35 * pv, 1.02, far);
		albedo = mix(mix(spandrel, frame, zone), gcol, pane);
		glass_amt = pane;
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
