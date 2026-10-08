// b40 HERO: Liberty Bridge at night. An additive overlay on liberty_bridge.glb's mesh, set only while dark
// (world_builder._liberty_glow_tick): the deck's LED handrail light washes up the steel cables and the mast, brightest
// at the deck and fading with height, so the bridge reads as a glowing curve over the falls (Bennett's DJI / photos).
// The steel atlas cell (liberty_bridge_layout.json "steel" = cell 3,0) only; paint / concrete stay dark.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

global uniform float night;
uniform vec3 glow : source_color = vec3(1.0, 0.86, 0.66);
uniform float energy = 0.55;
uniform float deck_y = 1.0;   // mesh-local deck height (the fixtures sit at 0.98-1.1)
uniform float falloff = 7.0;  // m: the wash fades over this height
varying float h;

void vertex() {
	h = VERTEX.y;
}

void fragment() {
	vec2 cell = floor(UV * 4.0);
	float steel = (cell.x > 2.5 && cell.y < 0.5) ? 1.0 : 0.0;
	float up = h - deck_y;
	float wash = up > 0.0 ? exp(-up / falloff) * 0.85 + 0.15 : smoothstep(-3.0, 0.0, up) * 0.6;
	ALBEDO = glow * energy * wash * steel * clamp(night, 0.0, 1.0);
}
