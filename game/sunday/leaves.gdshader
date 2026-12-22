shader_type spatial;
render_mode cull_disabled;
varying float lift;
void vertex() {
	vec3 p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	lift = clamp(VERTEX.y*.57+.57,0.,1.);
	VERTEX.x += .036*sin(TIME*1.6+p.x+p.z)*lift;
}
void fragment() {
	ALBEDO = COLOR.rgb * mix(vec3(.49,.64,.68),vec3(1.13,1.05,.74),lift);
	ROUGHNESS = .86;
	SPECULAR = .12;
	BACKLIGHT = ALBEDO * .53;
}
