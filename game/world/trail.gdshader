// Swamp Rabbit Trail placeholder until Codex's material set: asphalt with a dashed yellow center line
// (2 m dash, 2 m gap, 0.1 m wide) and solid white edge lines. UV: U = meters along, V = 0..1 across.
shader_type spatial;

uniform float width_m = 4.0;
uniform vec3 asphalt : source_color = vec3(0.22, 0.23, 0.24);
uniform vec3 yellow : source_color = vec3(0.95, 0.75, 0.15);
uniform vec3 white : source_color = vec3(0.92, 0.92, 0.9);

void fragment() {
	float across = (UV.y - 0.5) * width_m;          // meters from the centerline
	float aa = fwidth(across) + 1e-4;
	float center = 1.0 - smoothstep(0.05 - aa, 0.05 + aa, abs(across));
	float dash = step(fract(UV.x / 4.0), 0.5);      // 2 m on, 2 m off
	float edge = smoothstep(width_m * 0.5 - 0.25 - aa, width_m * 0.5 - 0.25 + aa, abs(across))
		* (1.0 - smoothstep(width_m * 0.5 - 0.12 - aa, width_m * 0.5 - 0.12 + aa, abs(across)));
	vec3 c = mix(asphalt, yellow, center * dash);
	ALBEDO = mix(c, white, edge);
	ROUGHNESS = 0.85;
}
