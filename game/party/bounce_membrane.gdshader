shader_type spatial;
render_mode cull_disabled;
uniform vec4 fabric_color : source_color = vec4(.12,.29,.29,1.0);
uniform sampler2D weave : source_color, filter_linear_mipmap;
uniform float radius = 9.0;
uniform float pulse_age = 10.0;
uniform float motion_scale = 1.0;
void vertex() {
 float edge = length(VERTEX.xz) / max(radius,.1);
 float spring = sin(max(pulse_age,0.0) * 20.0) * exp(-max(pulse_age,0.0) * 7.0);
 VERTEX.y -= .27 * spring * (1.0 - smoothstep(.35,1.0,edge)) * motion_scale;
}
void fragment() {
 vec3 thread = texture(weave,UV * 3.0).rgb;
 ALBEDO = fabric_color.rgb * mix(vec3(.91),thread,.27);
 ROUGHNESS = .94;
}
