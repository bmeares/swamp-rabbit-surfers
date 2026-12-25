shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Calm golden-afternoon Reedy River pool below the falls (and vertical waterfall cascade when vertical_fall > 0.5).
uniform vec3 deep : source_color = vec3(0.08, 0.30, 0.35);
uniform vec3 shallow : source_color = vec3(0.24, 0.55, 0.52);
uniform vec3 sunlit : source_color = vec3(0.76, 0.68, 0.45);
uniform vec3 foam : source_color = vec3(0.98, 0.96, 0.89);
uniform vec2 flow = vec2(0.0, 0.48);
uniform float foaminess = 0.55;
uniform float waterfall_z = -13.5;
uniform float vertical_fall = 0.0;

varying vec3 at;
varying vec3 wnrm;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float wash(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (vertical_fall > 0.5) {
		// Cascading waterfall whitewater flowing downward
		vec2 uv = vec2(at.x * 0.9, at.y * 0.55 + TIME * 2.8);
		float streak = wash(vec2(uv.x * 2.2, uv.y * 0.65));
		float detail = wash(vec2(uv.x * 4.5 + streak, uv.y * 1.6));
		float white = smoothstep(0.28, 0.78, streak * 0.65 + detail * 0.5);
		vec3 base = mix(shallow, foam, clamp(white + 0.22, 0.0, 1.0));
		ALBEDO = base;
		ROUGHNESS = mix(0.22, 0.78, white);
		SPECULAR = 0.55;
		EMISSION = base * 0.12;
	} else {
		// Calm river pool with gentle ripples, warm late-afternoon sheen, and plunge-pool foam near the falls
		vec2 p = at.xz - flow * TIME;
		float w1 = wash(p * 0.36 + wash(p * 0.75 + TIME * 0.04) * 1.25);
		float w2 = wash(p * 0.85 - flow * TIME * 0.35 + vec2(5.2, 2.7));
		float band = smoothstep(0.032, 0.0, abs(fract(w1 * 2.7 + TIME * 0.045) - 0.5) - 0.011);

		// Deeper water near the middle, warmer jade closer to the banks and falls
		float radial = smoothstep(4.0, 22.0, length(at.xz * vec2(0.82, 1.05)));
		vec3 c = mix(deep, shallow, clamp(smoothstep(0.18, 0.86, w1) * 0.8 + radial * 0.25, 0.0, 1.0));

		// Golden late-afternoon sparkle bands on gentle wave crests
		float glint = smoothstep(0.72, 0.94, w1 * 0.55 + w2 * 0.55);
		c = mix(c, sunlit, glint * 0.26);

		// Plunge-pool froth near the waterfall in the back
		float falls_dist = smoothstep(4.5, 0.0, abs(at.z - waterfall_z)) * smoothstep(9.0, 2.0, abs(at.x));
		float falls_foam = falls_dist * smoothstep(0.32, 0.72, wash(vec2(at.x * 0.7, at.z * 0.9 - TIME * 1.1)));

		// Gentle surface foam lines
		float f = band * smoothstep(1.0 - foaminess, 1.12, wash(p * 0.22 + 7.1)) * 0.75;
		f = clamp(f + falls_foam * 0.95, 0.0, 1.0);

		ALBEDO = mix(c, foam, f * 0.85);
		ROUGHNESS = mix(0.16, 0.82, f);
		SPECULAR = 0.58;
		EMISSION = c * 0.08 + sunlit * glint * 0.05;
	}
}
