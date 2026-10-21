// Night windows overlay for the KIT buildings (storefront / house / mill MultiMeshes and the odd StandardMaterial
// downtown mesh): world_builder attaches it as material_overlay only while `night` > 0. Box / downtown buildings on
// building.gdshader light their own drawn windows instead (b33) and no longer get this pass.
//
// b33 rewrite (Bennett: "the lights in windows are flickering and static-noise filled"). Causes found in the old one:
//  - the seed was UV.x * 17: on the kits UV.x is the texture coordinate, interpolated across every face, so the
//    "per window" hash changed every pixel -> static that crawled as the camera moved;
//  - it was also seeded by INSTANCE_ID, which changes when a kit moves between LOD tiers (a different MultiMesh), so
//    the lit pattern re-rolled as you walked;
//  - the window grid ran on world x / z picked by the dominant world axis of a derivative normal: walls near 45 deg
//    (much of the street grid) flipped axis pixel by pixel, and big world coordinates made the derivative normal noisy;
//  - sin(big) * 43758 hash, imprecise on mobile / Metal GPUs;
//  - the additive pass could z-fight its own base surface (different shader, no invariance).
// Now: the grid runs in the kit's own (instance-local, scale-corrected) space, where its walls are axis-aligned and the
// numbers are small; the seed comes from the instance's position (stable across LOD tiers); the lit state is one hash
// per window cell (night_windows.gdshaderinc); the pass is pulled 0.05% toward the camera in view space so it can never
// fight the facade; panes are box-filtered and fade to the average glow once cells are a few pixels.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled, skip_vertex_transform;

global uniform float night;
#include "res://world/night_windows.gdshaderinc"
uniform float lit_share = 0.6;
uniform float energy = 1.6;
varying flat vec3 face_normal;
varying vec3 lpos;          // instance-local position in metres (scale applied), small numbers
varying flat float seed;    // per building, from where it stands

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	lpos = VERTEX * sc;
	face_normal = NORMAL;
	vec2 o = mod(floor(MODEL_MATRIX[3].xz * 0.5), 1024.0);
	seed = nw_hash(vec3(o, 7.0));
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.9995;  // view space, a hair toward the camera
}

// integral of a unit-period pulse that is 1 on [a, b] from 0 to x
float ipulse(float x, float a, float b) {
	return floor(x) * (b - a) + clamp(fract(x), a, b) - a;
}

// fraction of the footprint [x - w/2, x + w/2] inside the pulse
float fpulse(float x, float w, float a, float b) {
	w = max(w, 1e-4);
	return (ipulse(x + 0.5 * w, a, b) - ipulse(x - 0.5 * w, a, b)) / w;
}

void fragment() {
	vec3 fn = normalize(face_normal);
	if (night <= 0.0 || abs(fn.y) > 0.3) {
		discard;
	}
	bool xwall = abs(fn.x) > abs(fn.z);
	float along = xwall ? lpos.z : lpos.x;
	float face = (xwall ? 0.0 : 2.0) + (dot(fn.xz, vec2(1.0)) > 0.0 ? 1.0 : 0.0);  // which of the 4 walls
	vec2 g = vec2(along / 3.0, lpos.y / 3.2);
	vec2 w = fwidth(g);
	float cov = fpulse(g.x, w.x, 0.25, 0.75) * fpulse(g.y, w.y, 0.3, 0.78);
	float far = smoothstep(0.09, 0.30, max(w.x, w.y));   // cells under ~8 px: average (complete by ~3 px: no speckle while moving)
	vec3 cell = nw_pixel(g, w, vec2(0.25, 0.3), vec2(0.75, 0.78), vec2(face * 97.0, 0.0), seed, lit_share) * nw_interior(fract(g), far);
	vec2 pf = (fract(g) - vec2(0.25, 0.3)) / vec2(0.5, 0.48);  // pane-local 0..1: sashes (b33 QA: framed, not a slab)
	float bars = nw_bars(pf, w / vec2(0.5, 0.48));
	// b33 QA: blend_mix, not blend_add. Added on top of a lamp-lit facade the amber washed out to cream; now a lit pane
	// replaces the wall with warm glass (alpha = how far this window has switched on), so it reads as lit glass.
	float lum = max(cell.r, max(cell.g, cell.b));
	float on = clamp(lum / (0.6 * NW_GAIN), 0.0, 1.0);
	vec3 near_c = cell / max(on, 1e-3);
	vec3 far_c = vec3(1.0, 0.56, 0.25) * NW_GAIN * 0.8;
	float far_a = 0.24 * lit_share * clamp((night - 0.1) / 0.62, 0.0, 1.0);  // 0.24 = window area share of a cell
	ALBEDO = mix(near_c, far_c, far) * energy;
	ALPHA = mix(on * bars, far_a, far);
}
