// Full-city foliage. The mesh encoding, wind and lens clearance use the
// same contract as canopy.gdshader so baked tiles can share their geometry.
shader_type spatial;
// The crowns are closed skins and a bunch of leaves round the lens steps aside, so no inside is ever seen: backs stay culled.
render_mode cull_back;

uniform sampler2D leaf_print : filter_linear_mipmap, repeat_enable;
uniform vec3 leaf_color : source_color = vec3(0.31, 0.48, 0.21);
uniform vec3 leaf_color2 : source_color = vec3(0.42, 0.56, 0.24);
uniform vec3 bloom_color : source_color = vec3(0.85, 0.4, 0.55);
uniform float bloom = 0.0;
uniform float bloom_far = 0.22;      // how much blossom a flowering clump shows from far away
uniform vec3 bark_color : source_color = vec3(0.35, 0.29, 0.24);
// Close detail fades before the full-tree/LOD1 handoff; no alpha or added geometry.
uniform float bark_detail = 0.16;
uniform float bark_peel = 0.0;
varying vec3 detail_pos;
varying vec3 object_normal;
uniform float top_light = 0.35;      // tops brighter / warmer, undersides darker (the A Short Hike puff read)
uniform float ao_strength = 0.75;
uniform float leaf_roughness = 0.85;
uniform float backlight = 0.35;      // sun through the crown edges at golden hour
uniform float rim = 0.35;            // soft light-coloured rim (Godot RIM: tinted by each light, so it glows warm at golden hour)
uniform float thin = 0.0;
uniform float shrink = 0.0;
uniform float variety = 0.12;
uniform float sway_m = 0.25;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float gust_hz = 0.35;
uniform float bend_m = 0.6;
// b40 CAMTUNE: camera clearance. Leaf blobs whose centre is near the lens, or near the sight line from the lens to the
// rider, shrink smoothly to their centres (the `thin` collapse), so the follow cam sees through a crown instead of
// dipping under it. Vertex only: no discard and no blending, so the material stays opaque (hidden-surface removal on
// the tile GPUs). Off in the directional (orthographic) and omni (90 deg cube) shadow passes, so the shade stays.
// camera/canopy.gd sets clear_on / clear_len on every canopy material (world/canopy.gd mats) when they change.
uniform float clear_on = 0.0;        // 0 off, 1 on (the follow cam is the current camera)
uniform float clear_near = 4.2;      // m round the lens
uniform float clear_ray = 2.4;       // m round the sight line
uniform float clear_len = 6.0;       // m from the lens along the view (the follow cam's arm, to the rider)
uniform float wood_near = 3.4;       // m round the lens, trunks and limbs
uniform float wood_ray = 1.15;       // m round the sight line, trunks and limbs
global uniform sampler2D interact_disturb;
global uniform vec2 interact_disturb_origin;
global uniform float interact_disturb_size;
global uniform vec2 interact_wind;
global uniform float weather_snow;
varying float leafv;
varying float aov;
varying float varv;
varying float bloomv;

void vertex() {
	detail_pos = VERTEX;
	object_normal = NORMAL;
	float w = COLOR.r;
	leafv = COLOR.b;
	aov = COLOR.g;
	vec3 base = MODEL_MATRIX[3].xyz;
	float ih = fract(sin(dot(base.xz, vec2(12.9898, 78.233))) * 43758.5453);
	varv = mix(COLOR.a,ih,.53);
	float bh = fract(COLOR.a * 7.31 + ih * 3.7);
	bloomv = bloom > 0.0 && bh < bloom ? leafv : 0.0;  // zero bloom never flowers, including hash == 0
	// per-tree width / height spread, identical to world/impostor.gdshader's `variety` (the tiers hand over without a jump) and to
	// world/wildlife.gd _grown(): birds sit on the limbs, so the processor and every graphics card must come to the same numbers
	float h1 = fract(52.9829189 * fract(dot(base.xz, vec2(0.06711056, 0.00583715))));
	float h2 = fract(52.9829189 * fract(dot(base.xz, vec2(0.00583715, 0.06711056)) + 0.37));
	vec3 vs = vec3(1.0 + (h1 - 0.5) * variety * 2.0, 1.0 + (h2 - 0.5) * variety, 1.0 + (h1 - 0.5) * variety * 2.0);
	if (leafv > 0.5) {
		vec3 bc = vec3(UV.x, UV.y, UV2.x);
		// All the sprays on one fork have a common pivot and season seed.
		float group = UV2.y > 0.0 ? fract(UV2.y+ih*.671) : bh;
		float k = group < thin ? 0.0 : 1.0 - shrink;
		// Deciduous trees have forked terminal twigs. Let them carry the
		// silhouette in winter. Conifers, magnolias and shrubs keep their leaves.
		if (UV2.y > 0.0 && thin > .45) k = 0.0;
		if (clear_on > 0.0 && PROJECTION_MATRIX[3][3] < 0.5 && abs(PROJECTION_MATRIX[1][1] - 1.0) > 0.002) {
			vec3 rel = (MODEL_MATRIX * vec4(bc * vs, 1.0)).xyz - CAMERA_POSITION_WORLD;
			// Clear a view through the next few metres of trail as well as
			// the rider. Raising the distant end gently parts overhanging
			// foliage above the vanishing point. Leave the trunk in place.
			vec3 direction = -INV_VIEW_MATRIX[2].xyz;
			float along = clamp(dot(rel, direction), 0.0, clear_len + 2.4);
			vec3 overhead = direction * along;
			overhead.y += 1.52 * smoothstep(0.0, 3.0, along);
			float f = max(1.0 - smoothstep(clear_near * .51, clear_near, length(rel)),
					1.0 - smoothstep(clear_ray * .42, clear_ray, length(rel - overhead)));
			k *= 1.0 - f * clear_on;
		}
		if (PROJECTION_MATRIX[3][3] < 0.5) {   // any lens inside a bunch of leaves (a cutscene's): that bunch steps aside
			vec3 lens = (MODEL_MATRIX * vec4(bc * vs, 1.0)).xyz - CAMERA_POSITION_WORLD;
			k *= smoothstep(1.4, 2.8, length(lens));
		}
		// Slightly scalloped edges, flattened as the crown spreads outward.
		vec3 local = VERTEX - bc;
		float tuft = sin(9.2*VERTEX.x+3.0*VERTEX.z)*cos(7.8*VERTEX.y-5.1*VERTEX.z);
		VERTEX = bc + local*vec3(.982,.956,.982)*k*(1.0+.046*tuft);
		// a slow per-puff breathing so the crown never looks frozen
		VERTEX += NORMAL * sin(TIME * 1.3 + COLOR.a * 6.2831853) * 0.035 * w * k;
	} else if (clear_on > 0.0 && PROJECTION_MATRIX[3][3] < 0.5 && abs(PROJECTION_MATRIX[1][1] - 1.0) > 0.002) {
		// Trunks and limbs make way as the leaves do: every ring of bark knows the middle of its limb (UV, UV2.x) and shrinks
		// to it, so the wood right at the lens or between the lens and the rider thins away. No discard, no blending. Heights
		// count less than widths: a trunk goes as a whole column. What stands beyond the rider always stays.
		vec3 axis = vec3(UV.x, UV.y, UV2.x);
		vec3 rel = (MODEL_MATRIX * vec4(axis * vs, 1.0)).xyz - CAMERA_POSITION_WORLD;
		vec3 view = -INV_VIEW_MATRIX[2].xyz;
		vec3 off = rel - view * clamp(dot(rel, view), 0.0, max(clear_len - 1.0, 0.0));
		off.y *= 0.25;
		rel.y *= 0.25;
		float f = max(1.0 - smoothstep(wood_near * 0.55, wood_near, length(rel)), 1.0 - smoothstep(wood_ray * 0.5, wood_ray, length(off)));
		VERTEX = mix(VERTEX, axis, f * clear_on);
	}
	VERTEX *= vs;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * gust_hz * 6.2831853 + dot(base.xz, vec2(0.13, 0.07));
	float s = sin(t) * 0.7 + sin(t * 2.7 + VERTEX.y) * 0.3;
	float ws = length(interact_wind);
	vec2 wd = ws > 0.001 ? interact_wind / ws : normalize(wind_dir);
	float amp = ws > 0.001 ? ws : 1.0;
	vec3 push = vec3(wd.x, 0.0, wd.y) * (s * amp + max(amp - 1.0, 0.0) * 0.6) * sway_m * w;
	vec2 uv = (wp.xz - interact_disturb_origin) / max(interact_disturb_size, 0.001);
	vec2 d = vec2(0.0);
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
		d = textureLod(interact_disturb, uv, 0.0).rg;
	}
	push += vec3(d.x, 0.0, d.y) * w * bend_m;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
}

void fragment() {
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float u = up * 0.5 + 0.5;
	float close_detail = 1.0 - smoothstep(18.0, 53.0, length(VERTEX));
	// Tree-local coordinates keep bark and clustered foliage fixed during sway.
	vec3 grain_pos = detail_pos * vec3(17.0, 23.0, 19.0);
	float grain_filter = 1.0 - smoothstep(0.5, 1.6, max(length(dFdx(grain_pos)), length(dFdy(grain_pos))));
	vec3 c;
	if (leafv > 0.5) {
		float far_soft = 1.0 - close_detail;
		// Soften coarse LOD1 facet lighting beyond ~45 m without extra geometry or texture taps.
		vec3 up_view = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		NORMAL = normalize(mix(NORMAL, up_view, far_soft * 0.24));
		c = mix(leaf_color, leaf_color2, varv);
		// Project on all three faces so the print never streaks along a limb.
		vec3 weight = object_normal * object_normal;
		weight *= weight;
		weight /= max(.001, dot(weight, vec3(1.0)));
		vec3 p = detail_pos*.23;
		vec3 print_a = texture(leaf_print,p.yz).rgb*weight.x
			+ texture(leaf_print,p.xz).rgb*weight.y + texture(leaf_print,p.xy).rgb*weight.z;
		float dapples = texture(leaf_print,vec2(p.x+.61*p.y,p.z-.54*p.y)*.45).r;
		float paint = .74*print_a.r + .26*dapples;
		float edge = smoothstep(.63,.87,paint + .14*up);
		c *= (.81 + .32*varv)*(1.0 - top_light*.63 + top_light*u);
		c *= mix(1.0,aov,ao_strength);
		c *= mix(1.0,.49+paint*1.10+.16*print_a.b,mix(0.32, 1.0, close_detail));
		c += close_detail * edge * vec3(.063,.055,.009);
		// Only small groups of flowers take on the blossom colour up close.
		float flowers = mix(bloom_far, smoothstep(.10,.46,print_a.g),close_detail);
		c = mix(c,bloom_color*(.76+.39*u),bloomv*flowers);
		BACKLIGHT = c * backlight;
		RIM = rim;
		RIM_TINT = 0.6;
		ROUGHNESS = leaf_roughness;
	} else {
		c = bark_color * (0.6 + 0.4 * aov) * (0.92 + 0.16 * varv);
		if (close_detail > 0.0 && grain_filter > 0.0) {
			float grooves = sin(detail_pos.x * 43.0 + sin(detail_pos.z * 31.0) + detail_pos.y * 1.7);
			float peel = sin(detail_pos.y * 26.0 + sin(detail_pos.x * 11.0 + detail_pos.z * 13.0));
			c *= 1.0 + mix(grooves, peel, bark_peel) * bark_detail * grain_filter * close_detail;
		}
		ROUGHNESS = 0.95;
	}
	ALBEDO = mix(c, vec3(0.9, 0.92, 0.96), weather_snow * smoothstep(0.2, 0.7, up) * 0.75);
	SPECULAR = leafv > 0.5 ? mix(0.08, 0.3, close_detail) : 0.3;
	AO = mix(1.0, aov, 0.5);
}
