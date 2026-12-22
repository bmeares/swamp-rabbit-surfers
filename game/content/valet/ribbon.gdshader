// Ribbon by the yard: tied to a saddle, held up in a hand, or the bow she rides home with.
// COLOR.r says how freely a point hangs; the knot holds still.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "res://content/valet/ribbon.gdshaderinc"
instance uniform vec4 ground : source_color = vec4(.78, .22, .16, 1.);
instance uniform vec4 mark : source_color = vec4(1., .94, .8, 1.);
instance uniform int pattern = 0;
instance uniform float wind = 1.;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0., 0., 0., 1.)).xyz;
	float t = TIME * 2.7 + dot(at, vec3(1.7, 0., 2.3));
	float free = COLOR.r * wind;
	VERTEX += vec3(sin(t + UV.x * .9) * .018, 0., cos(t * .83 + UV.x * 1.2) * .026) * free;
}

void fragment() {
	float soft = clamp(fwidth(UV.x) * .9, .02, .3);
	ALBEDO = ribbon_color(UV, pattern, ground.rgb, mark.rgb, soft);
	ROUGHNESS = .62;
	SPECULAR = .3;
	EMISSION = ALBEDO * .10;       // it catches the eye even in the shade of the bridge
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
