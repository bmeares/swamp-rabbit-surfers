shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
#include "res://sunday/expression.gdshaderinc"
uniform float delight = 0.;
uniform bool portrait = false;
void fragment() {
	ALBEDO = expression(pow(COLOR.rgb,vec3(1.4)),UV,COLOR.a,portrait ? -1. : TIME,delight);
	ROUGHNESS = .94;
	EMISSION = ALBEDO * vec3(.092,.063,.047);
}
