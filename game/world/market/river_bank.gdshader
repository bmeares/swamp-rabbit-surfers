// Soft margins on the Reedy. Rock and lawn share one opaque ribbon.
shader_type spatial;
render_mode cull_disabled;
global uniform float weather_wetness;
global uniform float weather_snow;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lawn_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float lawn_uv = 0.25;
uniform vec3 lawn_tint = vec3(1.0);
uniform bool use_lawn = false;
varying vec2 at;
varying float elevation;

void vertex() {
	vec3 pos = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	at = pos.xz;
	elevation = pos.y;
}

void fragment() {
	float unity = 1.0-smoothstep(258.,306.,distance(at,vec2(-992.,-633.)));
	vec3 turf = use_lawn ? texture(lawn_tex,at*lawn_uv).rgb*lawn_tint : vec3(.21,.28,.079);
	vec3 strand = texture(rock, at * .387).rgb;
	// A broken fringe of moss reduces the contrast between the gravel
	// bed and the larger, individually modeled stones.
	float chips = dot(strand,vec3(.3,.6,.1));
	float border = abs(UV.y*2.0 - 1.0);
	float clumps = texture(lawn_tex,at*.232).g;
	float break_up = (chips-.26)*.45 + (clumps-.22)*1.61;
	float moss = smoothstep(.18,.97,border + break_up + .35*unity);
	moss = mix(.03+unity*.12,1.,moss);
	vec3 sand = vec3(.36,.258,.174);
	vec3 cobble = mix(strand, sand, .42);
	// On the level reach opposite the Commons, a damp line of visible
	// river rock follows the actual height of the lawn above the water.
	vec2 edge = abs(at - vec2(-1084., -692.)) - vec2(78., 71.);
	float commons = 1. - smoothstep(0., 24., max(edge.x,edge.y));
	float height = elevation - 1.79 + break_up*.75;
	float slope = smoothstep(.27, 1.43, height);
	float damp = (1. - smoothstep(.08,.51,height)) * commons;
	moss = mix(moss, slope, commons);
	vec3 color = mix(cobble, turf*mix(.76,1.,moss), moss);
	color *= mix(vec3(1.), vec3(.54,.59,.64),damp);
	color *= 1.-weather_wetness*.32;
	ALBEDO = mix(color,vec3(.86,.89,.92),weather_snow*.74);
	ROUGHNESS = mix(.94,.44,weather_wetness);
	SPECULAR = .18;
}
