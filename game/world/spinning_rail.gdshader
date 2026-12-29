shader_type spatial;
#include "res://world/paving.gdshaderinc"
global uniform float weather_snow;

// One opaque ribbon in metres. Filter the timber spacing across the pixel
// footprint so a distant line settles to its average instead of sparkling.
void fragment() {
	vec2 aa = fwidth(UV);
	float across = abs(UV.y);
	float ties = dashes_aa(UV.x, .23, .61, aa.x) * band_aa(across, -.1, 1.31, aa.y);
	float web = band_aa(across, .61, .87, aa.y);
	float crown = band_aa(across, .68, .8, aa.y);
	vec2 stone = floor(UV * 9.);
	float speckle = fract(52.982 * fract(dot(stone, vec2(.06711, .00584))));
	float grain = (speckle-.5) * (1.-smoothstep(.06,.27,max(aa.x,aa.y)));
	vec3 rock = vec3(.31,.288,.265) * (1.+.56*grain-.36*smoothstep(1.5,2.05,across));
	vec3 wood = vec3(.116,.078,.059);
	vec3 bed = mix(rock, wood, ties);
	vec3 iron = mix(bed, vec3(.063,.044,.036), web);
	ALBEDO = mix(mix(iron,vec3(.42,.425,.41),crown),vec3(.83,.84,.86),weather_snow*.75);
	ROUGHNESS = .94 - .54*crown;
}
