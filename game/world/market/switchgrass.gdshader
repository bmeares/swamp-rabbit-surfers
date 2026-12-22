// One wind field for the whole riverbank. Roots keep their surveyed grade.
// UV.x is flexibility. Only the tips move.
shader_type spatial;
render_mode cull_disabled;
global uniform vec2 interact_wind;
global uniform float weather_snow;
global uniform float weather_wetness;
varying float tip;
void vertex(){
	tip = UV.x;
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xz;
	float breeze = sin(dot(p, vec2(.433, .161)) + TIME * 1.54)
		+ .35 * sin(dot(p, vec2(.769, -.359)) + TIME * 2.43);
	vec2 push = clamp(interact_wind, vec2(-1.), vec2(1.)) * .035;
	VERTEX.xz += tip * (vec2(.052,.02) + push) * breeze;
}
void fragment(){
	vec3 c = COLOR.rgb * (1. - weather_wetness*.15);
	ALBEDO = mix(c, vec3(.818,.828,.824), weather_snow * (.38 + .55*tip));
	ROUGHNESS = .9 - weather_wetness * .17;
	SPECULAR = .12;
	BACKLIGHT = ALBEDO * .32;
}
