shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The Reedy, drawn as calm bands of color with foam lines that run along `flow`.
uniform vec3 deep : source_color = vec3(.10, .36, .40);
uniform vec3 light : source_color = vec3(.30, .62, .60);
uniform vec3 foam : source_color = vec3(.95, .98, .93);
uniform vec2 flow = vec2(0., .6);
uniform float foaminess = .5;
varying vec3 at;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float wash(vec2 p) { vec2 i = floor(p), f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz; }
void fragment() {
	vec2 p = at.xz - flow * TIME;
	float m = wash(p * .45 + wash(p * .9) * 1.4);
	float ring = smoothstep(.03, .0, abs(fract(m * 3. + TIME * .05) - .5) - .012);
	vec3 c = mix(deep, light, smoothstep(.2, .9, m));
	float f = ring * smoothstep(1. - foaminess, 1.1, wash(p * .23 + 7.));
	ALBEDO = mix(c, foam, f * .8);
	ROUGHNESS = mix(.18, .8, f); SPECULAR = .5;
	EMISSION = c * .06;
}
