// The Main Street lamp with its flower basket. The same paint as ironwork.gdshader (UV.x lamplight, UV.y polish), and one
// thing more: the basket hangs at the height of the camera behind a walker and has no collider, so the lens goes through
// it. It draws itself up to its hook while the lens is within an arm's length, instead of filling the picture with leaves.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
const vec3 BASKET = vec3(.68, 2.78, 0.);  // its middle, in the lamp's own space
const vec3 HOOK = vec3(.68, 3.27, 0.);
varying float upward;
void vertex() {
	upward = (MODEL_NORMAL_MATRIX*NORMAL).y;
	if (VERTEX.x > .13 && VERTEX.y > 2.2 && VERTEX.y < 3.24) {
		float lens = distance((MODEL_MATRIX * vec4(BASKET, 1.)).xyz, CAMERA_POSITION_WORLD);
		VERTEX = mix(HOOK, VERTEX, smoothstep(1.05, 1.75, lens));
	}
}
void fragment() {
	float snow = smoothstep(.43,.96,upward)*weather_snow;
	ALBEDO = mix(COLOR.rgb,vec3(.83,.82,.82),snow*.86);
	ROUGHNESS = .89-.42*UV.y;
	SPECULAR = .2+.21*UV.y;
	EMISSION = UV.x * vec3(1.,.61,.25)*(.06 + 2.6*night);
}
