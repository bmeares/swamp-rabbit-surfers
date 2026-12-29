shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
#include "res://world/paving.gdshaderinc"
global uniform float weather_snow;
// UV: bays along the row, metres from its axis. UV2: first tree pit (in bays), number of pits (negative: lines lean back).
void vertex() {
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * vec4(eye.xyz * 0.9985, 1.0);  // same pixels, just in front of the asphalt
}
void fragment() {
	vec2 aa = fwidth(UV);
	float side = dashes_aa(UV.x + 0.085, 0.04, 1.0, aa.x) + dashes_aa(UV.x - 0.045, 0.04, 1.0, aa.x);
	float ends = dashes_aa(UV.x + 0.085, 0.17, 1.0, aa.x) * band_aa(UV.y, 5.38, 5.5, aa.y);
	float line = max(max(side, ends), band_aa(UV.y, -0.06, 0.06, aa.y));
	float wear = 0.26 * (1.0 - smoothstep(4.2, 5.5, UV.y));  // parked bays are darker than the aisles
	float along = (UV.x - UV2.x) * 3.12 + sign(UV2.y) * 0.577 * UV.y;
	float pit = clamp(floor(along / 9.6 + 0.5), 0.0, max(abs(UV2.y) - 1.0, 0.0)) * 9.6;
	if (abs(UV2.y) > 0.1 && abs(UV2.y) < 0.5) wear = 0.0;
	if (abs(UV2.y) > 0.5 && abs(along - pit) + UV.y < 1.65) { line = 0.0; wear = 0.0; }  // nothing over the planting
	line = min(line, 1.0) * 0.9;
	wear *= (1.0 - line);
	ALPHA = line + wear;
	ALBEDO = mix(vec3(0.045), COLOR.rgb, line / max(ALPHA, 0.001));
	ALPHA *= (1.0 - 0.9 * weather_snow) * (1.0 - smoothstep(380.0, 440.0, length(VERTEX)));  // gone before the tiles end (450 m on phones)
	ROUGHNESS = 0.8;
}
