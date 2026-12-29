// County survey additions share the city's opaque wall shader and night lighting.
// Packed COLOR.a = 32 * use + road direction in thirty-seconds of a turn.
// Face codes 9..14 are the corresponding side and service elevations.
float corridor_face(float tag, vec2 normal_xz) {
	float angle = mod(tag, 32.0) * 0.19634954;
	float facing = dot(normal_xz, vec2(cos(angle), sin(angle)));
	return floor(tag / 32.0) + (facing < 0.55 ? 8.0 : 0.0);
}

void corridor_front(float face, float seed, vec4 bays, vec4 levels, vec2 pos, vec2 ip,
		inout vec3 paint, inout vec3 light) {
	float use_id = mod(face, 8.0);
	bool front = face < 8.0;
	float up = pos.y;
	float below = levels.z - up;
	float unit = bays.x * bays.z;
	float u = fract(pos.x / unit);
	float edge = min(u, 1.0 - u) * unit;
	float detail = smoothstep(1.0, 5.0, min(ip.x, ip.y));
	float pick = fract(seed * 13.37);
	vec3 trim = pick < 0.35 ? vec3(0.024, 0.078, 0.095) :
			(pick < 0.68 ? vec3(0.28, 0.068, 0.036) : vec3(0.050, 0.063, 0.070));
	if (use_id == 1.0) {
		// Laurens and Wade Hampton: continuous fascia over separately framed
		// storefronts, brick piers, simple block and coping around the back.
		if (!front) {
			float joint = cover(abs(fract(up * 4.7) - 0.5) - 0.045, ip.y * 0.21);
			paint = mix(trim, vec3(0.50, 0.42, 0.32) * (0.9 - 0.16 * detail * joint),
					cover(0.24 - below, ip.y));
			float service = cover(abs(pos.x - bays.x * floor(bays.y * 0.5)) - 0.68, ip.x)
					* cover(up - 2.64, ip.y) * step(2.0, bays.y);
			paint = mix(paint, trim * 1.6, service);
			light = vec3(0.0);
		} else {
			float band = cover(abs(up - levels.x + 0.38) - 0.45, ip.y);
			float pier = cover(edge - 0.22, ip.x) * cover(up - levels.x + 0.78, ip.y);
			vec3 brick = vec3(0.30, 0.11, 0.065) * (0.91 + detail * 0.17 * fract(up * 11.0));
			paint = mix(mix(paint, trim, band), brick, pier);
			light *= 1.0 - max(pier, band);
		}
	} else if (use_id == 2.0) {
		// Panel siding, clerestory strip and recessed roll-up doors.
		float rib = cover(abs(fract(pos.x * 3.0) - 0.5) - 0.07, ip.x / 3.0);
		float high = cover(abs(below - 1.35) - 0.42, ip.y)
				* cover(abs(fract(pos.x / bays.x) - 0.5) - 0.4, ip.x * bays.x);
		float door = cover(abs(u - 0.5) * unit - 1.85, ip.x) * cover(up - 3.8, ip.y) * step(4.0, unit);
		// Keep the next repeating bay off the end of the wall.
		door *= step(0.0, pos.x) * step(pos.x, bays.x * bays.y) * cover(-up, ip.y);
		float slat = cover(abs(fract(up * 6.0) - 0.5) - 0.09, ip.y / 6.0);
		vec3 siding = mix(vec3(0.39, 0.40, 0.36), vec3(0.49, 0.42, 0.32), pick);
		siding *= 0.93 - 0.2 * rib * detail;
		siding = mix(siding, vec3(0.23, 0.22, 0.20), cover(up, ip.y));
		siding = mix(siding, trim, cover(below - 0.36, ip.y));
		paint = mix(mix(siding, vec3(0.081, 0.130, 0.145), high), vec3(0.20, 0.22, 0.23) * (1.0 - slat * detail * 0.48), door);
		light *= high * (1.0 - door);
	} else if (use_id == 3.0) {
		// Tinted office glazing between deep spandrels.
		float band = cover(abs(up - levels.x) - 0.32, ip.y);
		paint = mix(paint, trim, band);
		light *= 1.0 - band;
	} else if (use_id == 4.0) {
		// Alternating sections of garden apartments share a masonry base.
		float panel = step(0.5, fract(pos.x / (2.0 * unit))) * cover(levels.x - up, ip.y);
		paint *= mix(vec3(1.0), vec3(0.8, 0.89, 0.90), panel);
	} else {
		// School wings have pale lintel bands. Churches have brick buttresses.
		float accent = use_id == 5.0 ? cover(abs(up - levels.x + 0.12) - 0.14, ip.y)
				: cover(edge - 0.29, ip.x) * cover(0.27 - below, ip.y);
		paint = mix(paint, use_id == 5.0 ? vec3(0.63, 0.54, 0.41) : vec3(0.28, 0.10, 0.06), accent);
		light *= 1.0 - accent;
	}
}
