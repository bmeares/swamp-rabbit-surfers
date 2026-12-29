shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
varying vec3 scene_position;
varying float up;

void vertex() {
	scene_position = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	up = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	vec3 paint = COLOR.rgb;
	ROUGHNESS = .81;
	if (COLOR.a < .3) {
		EMISSION = paint * (night * 3.8 + .04);
	} else if (COLOR.a < .8) {
		// Shallow water over dark aggregate. The short ripples travel
		// downhill towards Laurens Street. Avoid sampling the screen.
		vec2 p = scene_position.xz - vec2(164.,-716.);
		float u = dot(p, vec2(.961,.276));
		float v = dot(p, vec2(-.276,.961));
		float flow = sin(u * 8. + TIME * 3. + sin(v * 16.)) * .5
			+ sin(v * 20. - TIME * 1.7 + sin(u * 11.)) * .5;
		float sky = pow(1. - max(0., dot(NORMAL, VIEW)), 3.);
		paint = mix(paint * (.74 + flow * .24), vec3(.49,.76,.84), .52 * sky);
		paint += vec3(.42,.58,.57) * smoothstep(.77, .985, flow);
		EMISSION = paint * vec3(.09,.23,.27) * night;
		ROUGHNESS = .23;
	} else {
		paint = mix(paint,vec3(.83,.82,.82),smoothstep(.43,.96,up)*weather_snow*.83);
	}
	ALBEDO = paint;
}
