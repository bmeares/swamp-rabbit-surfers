// b36 DISTRICT: lamp heads, the hotel crown, signs and the skybridge glow. Vertex colour = the surface; `glow` lights
// it up as the global `night` (world/env.gd) rises, so lamps read as off by day and warm at night.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
uniform vec3 glow : source_color = vec3(1.0, 0.72, 0.4);
uniform float energy = 1.4;
uniform float day_floor = 0.0;

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = glow * energy * max(day_floor, smoothstep(0.08, 0.6, night)) * COLOR.a;
	ROUGHNESS = 0.6;
}
