// Architectural PBR shader for Nicholtown Community Center (112 Rebecca St, Greenville, SC).
// Reads linear vertex COLOR_0, metre-scaled UV, and surface material kind in UV2.x (extra in UV2.y).
shader_type spatial;
render_mode cull_disabled;

global uniform float night;
global uniform float weather_snow;
global uniform float weather_wetness;
global uniform vec2 interact_wind;

varying vec3 world_pos;
varying vec3 world_nrm;
varying flat int mat_kind;
varying float mat_extra;

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031, .113, .127));
	q += dot(q, q.yzx + 32.19);
	return fract((q.x + q.z) * q.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f *= f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	mat_kind = int(round(UV2.x));
	mat_extra = UV2.y;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (mat_kind == 4) {
		float sway = sin(dot(world_pos.xz, vec2(.47, .23)) + TIME * 1.65)
			+ 0.35 * sin(dot(world_pos.xz, vec2(.81, -.41)) + TIME * 2.55);
		VERTEX.xz += UV.x * UV.x * (vec2(.032, .016) + clamp(interact_wind, vec2(-1.0), vec2(1.0)) * .028) * sway;
	}
}

void fragment() {
	if (mat_kind == 4 && !FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 c = COLOR.rgb;
	vec2 px = max(fwidth(mat_kind == 1 ? world_pos.xz : UV), vec2(.0002));
	float fine = max(px.x, px.y);
	float rough = 0.86;
	float metal = 0.02;
	float spec = 0.30;
	vec3 glow = vec3(0.0);

	if (mat_kind == 0) {
		// Smooth architectural dark charcoal fascia, anodized aluminum mullions, steel rails
		float luma = dot(c, vec3(0.3, 0.6, 0.1));
		rough = mix(0.42, 0.62, smoothstep(0.08, 0.45, luma));
		metal = mix(0.28, 0.06, smoothstep(0.08, 0.45, luma));
		c *= 0.96 + 0.08 * vnoise(world_pos.xz * 2.2 + world_pos.y * 1.8);
	} else if (mat_kind == 1) {
		// Shredded dark bark mulch beds
		float lod = 1.0 - smoothstep(.02, .10, fine);
		vec2 p = world_pos.xz;
		vec2 a = vec2(p.x * .8 + p.y * .6, p.y * .8 - p.x * .6);
		vec2 b = vec2(p.x * .5 - p.y * .866, p.y * .5 + p.x * .866);
		float chips = hash21(floor(p * vec2(14.0, 42.0))) * .34
			+ hash21(floor(a * vec2(40.0, 13.0))) * .33
			+ hash21(floor(b * vec2(13.0, 38.0))) * .33;
		c *= .84 + .32 * vnoise(p * .65);
		c *= 1.0 + (chips - .5) * lod * .90;
		rough = 0.95;
	} else if (mat_kind == 2) {
		// Brushed concrete plaza, ADA ramp, walks, masonry base
		float bay_x = UV.x / 2.2;
		float bay_y = UV.y / 2.2;
		float jx = (.5 - abs(fract(bay_x) - .5)) * 2.2;
		float jy = (.5 - abs(fract(bay_y) - .5)) * 2.2;
		float joint = min(jx, jy);
		float lod = 1.0 - smoothstep(.02, .16, fine);
		c *= .96 + .06 * (hash21(floor(vec2(bay_x, bay_y))) - .5) + .06 * (vnoise(world_pos.xz * .75) - .5);
		c *= 1.0 - .26 * lod * (1.0 - smoothstep(.010, .022 + fine, joint));
		c *= 1.0 + .04 * (1.0 - smoothstep(.008, .04, fine)) * (hash21(floor(UV * vec2(12.0, 140.0))) - .5);
		rough = 0.87;
	} else if (mat_kind == 3) {
		// Light warm-gray horizontal fiber-cement lap siding (0.18 m board reveal)
		float course = UV.y / 0.18;
		float f = fract(course);
		float lod = 1.0 - smoothstep(.015, .09, px.y);
		float board_var = hash21(vec2(floor(course), floor(UV.x / 3.6))) - 0.5;
		float lap_shade = mix(0.84, 1.05, smoothstep(0.0, 0.22, f));
		float seam = 1.0 - 0.28 * (1.0 - smoothstep(0.0, 0.09 + px.y * 2.0, f));
		c *= mix(1.0, lap_shade * seam * (1.0 + board_var * 0.08), lod);
		rough = 0.84;
	} else if (mat_kind == 4) {
		// Ornamental plants, daylilies, salvia, foundation shrubs
		rough = 0.78;
		BACKLIGHT = c * 0.28;
	} else if (mat_kind == 5) {
		// Warm architectural lanterns, canopy downlights, night interior glow
		rough = 0.25;
		float boost = max(0.25, UV.x);
		glow = c * boost * (0.14 + 2.8 * night);
	} else if (mat_kind == 6) {
		// Running-bond multi-tone civic brick wainscot (Gym Wing)
		float row = floor(UV.y / 0.072);
		float bx = UV.x / 0.22 + 0.5 * mod(row, 2.0);
		float by = UV.y / 0.072;
		vec2 cell = floor(vec2(bx, by));
		vec2 f = fract(vec2(bx, by));
		float lod = 1.0 - smoothstep(.015, .08, fine);
		float mortar = step(0.06, f.x) * step(0.11, f.y);
		float bvar = hash21(cell + 13.7) - 0.5;
		vec3 brick_col = c * (0.94 + bvar * 0.28);
		vec3 mortar_col = vec3(0.42, 0.40, 0.36);
		c = mix(c, mix(mortar_col, brick_col, mortar), lod);
		rough = mix(0.92, 0.86, mortar);
	} else if (mat_kind == 7) {
		// Warm vertical cedar wood-slat cladding & Douglas-fir timber rafters/soffits
		float slat = UV.x / 0.14;
		float f = fract(slat);
		float lod = 1.0 - smoothstep(.01, .07, px.x);
		float plank_var = hash21(vec2(floor(slat), 4.3)) - 0.5;
		float grain = vnoise(vec2(UV.x * 26.0, UV.y * 2.2)) - 0.5;
		float groove = 1.0 - 0.34 * (1.0 - smoothstep(0.0, 0.10 + px.x * 3.0, min(f, 1.0 - f)));
		c *= mix(1.0, (1.0 + plank_var * 0.18 + grain * 0.14) * groove, lod);
		rough = 0.76;
	} else if (mat_kind == 8) {
		// Dark low-E storefront & clerestory glazing with Fresnel sky reflection + dusk interior warmth
		float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		float fresnel = pow(1.0 - ndv, 3.2);
		vec3 sky_refl = mix(vec3(0.16, 0.24, 0.34), vec3(0.04, 0.07, 0.12), night);
		vec3 warm_in = vec3(0.95, 0.68, 0.34) * (0.04 + 0.42 * night * max(0.35, mat_extra));
		c = mix(c * 0.85, sky_refl, 0.22 + 0.52 * fresnel) + warm_in;
		glow = warm_in * (0.35 + 0.9 * night);
		rough = 0.09;
		metal = 0.18;
		spec = 0.72;
	} else if (mat_kind == 9) {
		// Signature Nicholtown chartreuse/lime perforated geometric feature panel
		vec2 cell = fract(UV * 6.5) - 0.5;
		float hole = smoothstep(0.16, 0.24, length(cell));
		float diamond = smoothstep(0.28, 0.38, abs(cell.x) + abs(cell.y));
		float lod = 1.0 - smoothstep(.01, .06, fine);
		float pattern = mix(0.68, 1.04, hole * 0.65 + diamond * 0.35);
		c *= mix(1.0, pattern, lod);
		rough = 0.46;
		metal = 0.18;
	} else if (mat_kind == 10) {
		// Standing-seam / ribbed architectural metal wall & roof panels (0.36 m spacing)
		float rib = fract(UV.x / 0.36);
		float lod = 1.0 - smoothstep(.015, .09, px.x);
		float seam = 1.0 - 0.24 * (1.0 - smoothstep(0.0, 0.08 + px.x * 2.0, min(rib, 1.0 - rib)));
		c *= mix(1.0, seam * (0.97 + 0.06 * vnoise(UV * 1.4)), lod);
		rough = 0.46;
		metal = 0.28;
	} else if (mat_kind == 11) {
		// Crisp semi-gloss civic monument sign graphics (purple, green, white 3D lettering)
		rough = 0.34;
		metal = 0.04;
		glow = c * 0.18 * night;
	}

	float flat_up = smoothstep(0.55, 0.95, world_nrm.y);
	c *= 1.0 - weather_wetness * (mat_kind == 4 || mat_kind == 8 ? 0.08 : 0.22);
	float snow_amt = (mat_kind == 5 || mat_kind == 8 || mat_kind == 11) ? 0.0
		: (mat_kind == 4 ? 0.45 * smoothstep(0.2, 0.8, world_nrm.y) : 0.82 * flat_up);
	ALBEDO = mix(c, vec3(0.84, 0.85, 0.88), weather_snow * snow_amt);
	ROUGHNESS = mix(rough, 0.32, weather_wetness * flat_up * (mat_kind == 8 ? 0.0 : 0.75));
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = glow;
}
