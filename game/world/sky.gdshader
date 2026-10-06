// The one sky for day, golden hour, twilight and night, the same on Forward+ and Mobile (env.gd drives every
// uniform from the sun elevation, season and weather; it replaced PhysicalSky + night_sky, whose haze and
// auto exposure differed per renderer). Art direction (DESIGN.md: Firewatch, Sable, A Short Hike): a painted
// three-stop gradient horizon -> band -> zenith, a warm glow round the sun, the sun disk, simple soft cloud
// shapes (one low-frequency tiling noise on a cloud plane, soft-edged blobs in two tones: sunlit tops, shaded
// bellies, a rim toward the sun), a few long cirrus strokes, and after dark stars + Milky Way (Codex panorama
// or procedural) and the moon disk (off when the Codex moon mesh is in the scene). Colours are sRGB.
shader_type sky;

uniform float sky_time = 0.0; // Updated at 4 Hz, instead of dirtying radiance every frame.
uniform vec3 sun_dir = vec3(0.0, 0.3, -1.0);
uniform vec3 moon_dir = vec3(0.0, 0.5, 1.0);
uniform vec3 zenith : source_color = vec3(0.24, 0.44, 0.78);
uniform vec3 horizon : source_color = vec3(0.72, 0.8, 0.9);
uniform vec3 band : source_color = vec3(0.5, 0.64, 0.86);   // the painted middle of the gradient
uniform vec3 ground : source_color = vec3(0.35, 0.36, 0.34);
uniform float sky_energy = 1.0;
uniform float haze_k = 5.0;               // horizon band falloff: larger = thinner band
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);
uniform float sun_disk = 40.0;            // disk radiance multiplier (0 when set / at night)
uniform vec3 glow : source_color = vec3(1.0, 0.75, 0.5);
uniform float glow_energy = 0.4;          // forward scatter around the sun
uniform sampler2D cloud_tex : filter_linear_mipmap, repeat_enable;
uniform bool use_clouds = false;
uniform float cover = 0.3;                // 0 clear .. 1 overcast
uniform float cloud_scale = 0.14;
uniform vec2 wind = vec2(0.0035, 0.0012); // texture units per second
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_dark : source_color = vec3(0.55, 0.6, 0.7);
uniform float cloud_energy = 1.0;
uniform float cirrus = 0.35;
uniform float stars = 0.0;
uniform float phase = 0.5;
uniform bool use_tex = false;
uniform bool draw_moon = true;
uniform sampler2D star_tex : source_color, filter_linear_mipmap;
uniform float north_vista = 0.0; // fades in as the camera reaches Travelers Rest

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float fbm2(vec2 uv) {  // mostly the big shapes: simple silhouettes, little detail
	return texture(cloud_tex, uv).r * 0.82 + texture(cloud_tex, uv * 2.3 + vec2(0.37, 0.61)).r * 0.18;
}

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	float hz = exp(-up * haze_k);
	float t = 1.0 - hz;
	vec3 c = mix(mix(horizon, band, smoothstep(0.0, 0.45, t)), zenith, smoothstep(0.4, 1.0, t));
	float mu = dot(d, normalize(sun_dir));
	float fw = max(mu, 0.0);
	float scatter = pow(fw, 5.0) * 0.55 + pow(fw, 48.0) * 1.2;
	c += glow * glow_energy * scatter * (0.35 + 0.65 * hz);
	c *= sky_energy;
	// below the horizon: the haze colour fading to a dim ground (only reflections and the far rim see it)
	float below = smoothstep(0.0, 0.2, -d.y);
	c = mix(c, ground * sky_energy * 0.6, below);

	float dens = 0.0;
	if (use_clouds && d.y > 0.005) {
		vec2 p = d.xz / (d.y + 0.1);          // a flat cloud deck: compresses toward the horizon
		vec2 t = wind * sky_time;
		vec2 uv = p * cloud_scale + t;
		float n = fbm2(uv);
		float thr = 1.0 - cover;
		dens = smoothstep(thr, thr + 0.09, n);
		vec2 sd = normalize(sun_dir.xz + vec2(1e-5)) * 0.03;
		float n2 = fbm2(uv + sd);
		float lit = smoothstep(-0.015, 0.02, n - n2 + 0.004);             // two tones: lit top, shaded belly
		float belly = smoothstep(thr + 0.04, thr + 0.3, n);                // thick cores a touch darker
		vec3 cc = mix(cloud_dark, cloud_lit, lit * (1.0 - 0.35 * belly) + 0.12) * cloud_energy;
		float rim = dens * (1.0 - dens) * 4.0;
		cc += sun_color * glow_energy * pow(fw, 4.0) * rim * 1.5;          // rim light toward the sun
		// cirrus: a higher, stretched, thin layer
		vec2 q = d.xz / (d.y + 0.05);
		vec2 cq = vec2(q.x * 0.9 + q.y * 0.4, q.y * 0.9 - q.x * 0.4);
		float ci = texture(cloud_tex, vec2(cq.x * 0.025, cq.y * 0.16) + t * 1.6).r;
		float cs = smoothstep(0.6, 0.72, ci) * cirrus * 0.7 * (1.0 - cover);
		float fade = smoothstep(0.0, 0.12, d.y);
		vec3 hazed = mix(cc, c, hz * 0.55);      // far clouds sink into the horizon haze
		c = mix(c, mix(cloud_lit * cloud_energy, c, 0.35), cs * fade);
		c = mix(c, hazed, dens * fade);
		dens *= fade;
	}

	vec3 st;
	if (use_tex) {
		st = texture(star_tex, vec2(atan(d.x, -d.z) / 6.2831853 + 0.5, acos(clamp(d.y, -1.0, 1.0)) / 3.14159265)).rgb;
	} else {
		vec3 cell = floor(d * 260.0);
		float h = hash(cell);
		float star = step(0.9965, h) * (0.55 + 0.45 * sin(sky_time * (1.5 + h * 3.0) + h * 91.0));
		vec3 band_n = normalize(vec3(0.35, 0.55, 0.76));
		float mw = exp(-pow(dot(d, band_n), 2.0) * 22.0) * (0.55 + 0.45 * hash(floor(d * 70.0)));
		st = vec3(0.9, 0.93, 1.0) * star * (0.6 + 0.8 * fract(h * 13.0)) + vec3(0.55, 0.6, 0.8) * mw * 0.12;
	}
	c += st * stars * smoothstep(-0.02, 0.12, d.y) * (1.0 - dens);
	if (sun_disk > 0.0 && !AT_CUBEMAP_PASS) {
		float disk = smoothstep(0.99985, 0.99992, mu) * (1.0 - dens * 0.9);
		c += sun_color * sun_disk * disk;
	}
	float md = dot(d, moon_dir);
	float r = 0.022;
	if (draw_moon && md > cos(r)) {
		vec3 t1 = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0001)));
		vec3 t2 = cross(t1, moon_dir);
		vec2 q = vec2(dot(d, t1), dot(d, t2)) / sin(r);
		vec3 n = vec3(q, sqrt(max(0.0, 1.0 - dot(q, q))));
		float a = phase * 6.2831853;
		float lit = max(dot(n, vec3(sin(a), 0.0, -cos(a))), 0.0);
		c = mix(c, vec3(0.95, 0.95, 0.9) * (0.05 + 1.4 * lit), smoothstep(1.0, 0.92, length(q)) * (1.0 - dens));
	}
	// The Blue Ridge is tens of kilometres away: a camera-locked sky silhouette
	// stays behind trees/terrain and never suffers the world-geometry far clip.
	if (north_vista > 0.001 && !AT_CUBEMAP_PASS && d.z < -0.35 && d.y < 0.27 && d.y > -0.08) {
		float az = atan(d.x, -d.z);
		float span = 1.0 - smoothstep(0.55, 0.88, abs(az));
		float table = 0.039 * (smoothstep(0.05, 0.09, az) - smoothstep(0.29, 0.34, az));
		float caesars = 0.034 * (smoothstep(-0.46, -0.39, az) - smoothstep(-0.24, -0.17, az));
		float glassy = 0.036 * exp(-pow((az + 0.06) / 0.058, 2.0));
		float profile = table + caesars + glassy;
		float peak = 0.007 * sin(az * 10.0) + 0.003 * sin(az * 34.0 + 1.3);
		float daylight = clamp(sun_dir.y * 4.0 + 0.32, 0.11, 1.0);
		float far_h = 0.187 + profile * 0.72 + peak * 0.65;
		float mid_h = 0.151 + profile + peak;
		float front_h = 0.101 + profile * 0.55 + peak * 0.75;
		float far_a = (1.0 - smoothstep(far_h - 0.0015, far_h + 0.0015, d.y)) * span;
		float mid_a = (1.0 - smoothstep(mid_h - 0.0015, mid_h + 0.0015, d.y)) * span;
		float front_a = (1.0 - smoothstep(front_h - 0.0015, front_h + 0.0015, d.y)) * span;
		c = mix(c, vec3(0.52, 0.63, 0.68) * daylight, far_a * north_vista);
		c = mix(c, vec3(0.35, 0.49, 0.54) * daylight, mid_a * north_vista);
		c = mix(c, vec3(0.25, 0.39, 0.38) * daylight, front_a * north_vista);
	}
	COLOR = c;
}
