// One opaque surface for Greenville Theatre. Local coordinates keep the
// brick coursing and the virtual room aligned as the building turns.
shader_type spatial;
render_mode cull_back;
global uniform float night;
global uniform float weather_snow;
uniform sampler2D playbills : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 place;
varying vec3 face;
varying vec3 sight;

void vertex() {
	place = VERTEX;
	face = NORMAL;
	sight = (CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz) * mat3(MODEL_MATRIX);
}

float fleck(vec2 tile) {
	vec3 p = fract(tile.xyx * vec3(.104, .115, .127));
	p += dot(p, p.yzx + 32.19);
	return fract((p.x + p.z) * p.y);
}

float bar(float d, float r, float aa) {
	return 1. - smoothstep(r - aa, r + aa, abs(d));
}

// Bronze doors, a gallery with rails and hanging lamps a few metres behind
// the glazing. All depths are distances along local -Z. The gallery slides
// behind the lights as the rider passes, with no transparent draw or lights.
vec3 foyer(vec3 eye, float pixel) {
	vec2 slope = -eye.xy / max(.14, eye.z);
	vec2 back = place.xy + slope * 6.2;
	float x = abs(back.x);
	float h = clamp((back.y - .55) / 8.95, 0., 1.);
	float zone = abs(mod(back.x + 2.075, 4.15) - 2.075);
	vec3 velvet = vec3(.155, .035, .019) * (.71 + .23 * sin(back.x * 17.));
	vec3 wall = mix(vec3(.25, .105, .043), vec3(.56, .309, .104), h);
	float door = bar(zone, 1.49, pixel) * bar(back.y - 1.96, 1.41, pixel);
	vec3 room = mix(wall, velvet, door);
	room *= 1. - .61 * bar(zone - 1.51, .083, pixel);
	room *= 1. - .41 * door * bar(zone, .062, pixel);
	// Light on the curved balcony front and its closely spaced uprights.
	vec2 rail = place.xy + slope * 4.66;
	float level = rail.y - 4.087 + min(.75, .012 * rail.x * rail.x);
	float metal = bar(level - .85, .044, pixel) + bar(level, .071, pixel);
	metal += bar(mod(rail.x, .386) - .193, .023, pixel) * bar(level - .44, .416, pixel);
	room = mix(room, vec3(.235, .112, .044), bar(level + .345, .32, pixel));
	room = mix(room, vec3(.044, .027, .023), clamp(metal, 0., 1.));
	room += vec3(.56, .28, .076) * bar(level + .173, .019, pixel);
	// The paired stairs seen through both end bays.
	vec2 stair = place.xy + slope * 3.1;
	float run = abs(stair.x) - 2.41;
	float step = stair.y - .64 - run * .726;
	float ends = smoothstep(-.1, .17, run);
	float baluster = bar(mod(run, .314) - .157, .019, pixel) * bar(step - .47, .46, pixel);
	room = mix(room, vec3(.052, .027, .014), ends * min(1., bar(step - .93, .068, pixel) + baluster));
	room = mix(room, vec3(.41, .208, .078), ends * bar(step + .19, .198, pixel));
	// Thin brass framing on the inner doors, amber sconces between them.
	float trim = bar(zone - 1.547, .028, pixel) * bar(back.y - 2., 1.49, pixel);
	trim += bar(back.y - 3.42, .037, pixel) * bar(zone, 1.565, pixel);
	room += vec3(.286, .124, .041) * trim;
	vec2 shade = vec2(zone - 2.075, back.y - 2.68);
	room += vec3(1., .447, .115) * (.021 / (.047 + dot(shade, shade))
		+ bar(shade.x, .091, pixel) * bar(shade.y, .171, pixel));
	room *= .57 + .43 * smoothstep(.42, 1.55, back.y);
	// Reflections of the gallery lights on the polished floor.
	float run_in = clamp((place.y - .55) / max(.05, -slope.y), 0., 6.2);
	float mirror = mod(place.x + slope.x * run_in + 1.34, 2.68) - 1.34;
	vec3 floor_light = vec3(.086, .047, .031) * (.6 + .098 * run_in);
	floor_light += vec3(.088, .045, .014) * bar(mirror, .264, .26);
	room = mix(floor_light, room, smoothstep(.46, .62, back.y));
	room = mix(room, vec3(.061, .036, .019), smoothstep(8.65, 9.34, back.y));
	room *= 1. - .72 * smoothstep(6.26, 10., x);
	// Brass pendants are closer to the glazing than the gallery.
	vec2 lamp = place.xy + slope * 1.87;
	vec2 d = vec2(mod(lamp.x + 1.34, 2.68) - 1.34, lamp.y - 5.96);
	float cable = bar(d.x, .019, pixel) * smoothstep(.18, .2, d.y);
	float cap = bar(d.x, .197, pixel) * bar(d.y - .249, .091, pixel);
	room *= 1. - .86 * max(cable, cap);
	float halo = .042 / (.052 + dot(d, d));
	float bulb = 1. - smoothstep(.161 - pixel, .169 + pixel, length(d * vec2(1., .672)));
	room += vec3(1., .54, .173) * (halo + 3.25 * bulb);
	return room;
}

void fragment() {
	float kind = UV.y;
	vec3 paint = COLOR.rgb;
	vec3 glow = UV.x * vec3(1., .55, .195) * (.078 + night * 2.29);
	float shine = min(1., kind);
	vec2 axis = abs(face.y) > .69 ? place.xz : vec2(abs(face.x) > abs(face.z) ? place.z : place.x, place.y);
	vec2 scale = max(vec2(.001), fwidth(axis));
	float px = max(scale.x, scale.y);
	float detail = 1. - smoothstep(.028, .114, px);
	if (kind > 9.5) {
		float seam = fract(axis.y * 7.05);
		paint *= 1. + detail * (.18 - .32 * seam - .36 * smoothstep(.71, .89, seam));
		shine = .39;
	} else if (kind > 8.5 || (kind > 1.5 && kind < 2.5)) {
		bool lobby = kind < 2.5;
		vec3 eye = normalize(sight);
		vec3 mirror = reflect(-eye, face);
		float across = dot(mirror, vec3(.818, 0., .479));
		float canopy = .17 + .076 * sin(across * 23.) - .046 * cos(across * 47.)
			+ .015 * sin(across * 157.) + .008 * sin(across * 322.);
		float blur = .016 + px * .27;
		float sky = smoothstep(canopy - blur, canopy + blur, mirror.y);
		float edge = 1. - abs(dot(eye, face));
		vec3 reflection = mix(vec3(.018, .05, .046), vec3(.096, .204, .257), sky);
		reflection += vec3(.127, .182, .204) * edge * edge;
		vec3 interior = vec3(.81, .378, .125) * UV.x;
		if (lobby) {
			// Real positions of the legs and soffit mirrored in each pane.
			vec2 column = place.xy + mirror.xy * (4.38 / max(.12, mirror.z));
			float opening = abs(mod(column.x, 4.572) - 2.286);
			float pier = bar(opening - .762, .169, .025 + px);
			pier *= bar(column.x, 12.42, .095) * bar(column.y - 5.1, 4.55, .094);
			float lintel = bar(column.y - 8.714, .19, px) * bar(opening, .72, px);
			reflection *= .49 + .51 * smoothstep(.51, 2.44, place.y);
			reflection *= 1. - .64 * smoothstep(8.4, 9.74, column.y);
			reflection += vec3(.073, .086, .078) * max(pier, lintel);
			reflection *= .84 + .23 * fleck(vec2(floor(place.x / 1.524), step(3.34, place.y)));
			interior = foyer(eye, clamp(px, .009, .128));
		} else {
			float band = smoothstep(5.27, 6.86, place.y);
			reflection *= (1. - .53 * band) * vec3(.8, .94, 1.);
			interior *= .48 + .55 * band;
			interior *= 1. - .26 * detail * bar(fract(place.y * 8.) - .5, .12, .16);
		}
		float tint = .94 - .56 * edge;
		paint = reflection * (1. - .57 * night);
		glow = interior * tint * (.091 + .358 * night);
		shine = .88;
	} else if (kind > 7.5) {
		float strip = abs(fract(place.x / 1.366) - .5);
		paint *= 1. - .155 * bar(strip, .011, px) * (1. - smoothstep(.03, .26, px));
		shine = .14;
	} else if (kind > 5.5) {
		vec3 print_ink = texture(playbills, UV2).rgb;
		paint = print_ink;
		if (kind > 6.5) {
			float letter = max(0., print_ink.b - .043);
			glow = vec3(.258, .577, 1.28) * letter * (.484 + night * 1.218);
		} else {
			glow = UV.x * print_ink * vec3(1., .823, .61) * (.47 + night * .84);
			paint *= .96 + .04 * sin(UV2.x * 52.);
		}
		shine = .03;
	} else if (kind > 4.5) {
		float line = min(abs(fract((place.x + .762) / 1.524) - .5), abs(fract(place.z / 2.27) - .5));
		paint *= 1. - .16 * bar(line, .004, px) * detail;
		shine = .04;
	} else if (kind > 3.5) {
		vec2 tile = axis / vec2(1.524, .973);
		vec2 d = .5 - abs(fract(tile) - .5);
		float joint = bar(min(d.x, d.y), .0046, px);
		paint *= 1. - .39 * detail * joint + (fleck(floor(tile)) - .5) * .076;
		shine = .15;
	} else if (kind > 2.5) {
		vec2 cell = axis / vec2(.287, .099);
		cell.x += .5 * mod(floor(cell.y), 2.);
		vec2 d = (.5 - abs(fract(cell) - .5)) * vec2(.287, .099);
		float seam = bar(min(d.x, d.y), .0057, .0027 + .38 * px);
		float tint = fleck(floor(cell));
		paint *= 1. + detail * ((tint - .5) * .275 - .087 * pow(fract(cell.y), 5.));
		paint = mix(paint, vec3(.62, .433, .272), .596 * detail * seam);
		paint *= .63 + .37 * smoothstep(.38, 1.163, place.y);
		paint *= 1. - .27 * smoothstep(7.1, 8.41, place.y) * step(place.y, 9.);
		if (place.y > 10.4) paint *= .77 + .23 * smoothstep(10.42, 12., place.y);
		shine = .015;
	}
	// An ochre glow on the inboard brick and soffit under the deep eave.
	// The floor remains shaded in the daytime on tiers without shadows.
	if (place.z > 29.8 && place.y < 9.72 && kind < 5.5) {
		float wash = smoothstep(29.8, 30., place.z) * (1. - smoothstep(34., 36.82, place.z));
		float lx = abs(mod(place.x + 2.286, 4.572) - 2.286);
		float pool = .026 + .361 / (1. + lx * lx * .957);
		if (kind > 2.5 && kind < 3.5) {
			float center = abs(abs(place.x) - 8.37);
			pool = .055 + .458 / (1. + center * center * .477);
		}
		glow += paint * vec3(1., .602, .285) * wash * pool * night;
		if (face.y > .89) paint *= 1. - wash * .29;
		float reach = abs(place.z - 34.45);
		if (place.y < .57 && place.y > .51 && face.y > .92) {
			float across = abs(mod(place.x, 4.572) - 2.286);
			vec2 d = vec2(max(0., abs(across - .762) - .155), max(0., reach - .34));
			float shadow = 1. - smoothstep(.01, .244, length(d));
			shadow += 1. - smoothstep(.04, .442, length(vec2(across, reach)));
			paint *= 1. - shadow * .41;
			glow *= 1. - shadow * .37;
		}
		if (kind < 1.5 && reach < .393 && place.y > .54 && abs(place.x) < 12.39) {
			float shade = .716 + .284 * smoothstep(.51, 1.14, place.y);
			shade *= 1. - .23 * smoothstep(8.12, 9.68, place.y);
			paint *= shade;
		}
	}
	float snow = smoothstep(.51, .96, face.y) * weather_snow;
	if (place.y < 9.77 && place.z < 35.67) snow = 0.;
	ALBEDO = mix(paint, vec3(.877, .851, .791), snow * .86);
	ROUGHNESS = .918 - .62 * shine;
	SPECULAR = .131 + .284 * shine;
	EMISSION = glow;
}
