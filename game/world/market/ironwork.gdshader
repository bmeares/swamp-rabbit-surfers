// Opaque, shared by every street basket, planter and lantern. UV.x carries
// the lamplight mask and UV.y the brass and enamel polish.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
varying float upward;
void vertex() {
	upward = (MODEL_NORMAL_MATRIX*NORMAL).y;
}
void fragment() {
	float snow = smoothstep(.43,.96,upward)*weather_snow;
	ALBEDO = mix(COLOR.rgb,vec3(.83,.82,.82),snow*.86);
	ROUGHNESS = .89-.42*UV.y;
	SPECULAR = .2+.21*UV.y;
	EMISSION = UV.x * vec3(1.,.61,.25)*(.06 + 2.6*night);
}
