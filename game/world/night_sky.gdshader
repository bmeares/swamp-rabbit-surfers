// Night / late-twilight sky (env.gd swaps it in when the sun is below -4 deg; PhysicalSky above that).
// Twilight gradient with a warm glow toward the set sun, stars + Milky Way (procedural, or Codex's
// equirect panorama in star_tex when use_tex), and a moon disk lit for its phase (0 new, 0.5 full).
shader_type sky;

uniform vec3 sun_dir = vec3(0.0, -0.3, -1.0);
uniform vec3 moon_dir = vec3(0.0, 0.5, 1.0);
uniform float phase = 0.5;
uniform float stars = 1.0;        // 0 while the sun is above -6 deg
uniform float twilight = 0.0;     // 1 at -4 deg, 0 by -18 deg
uniform vec3 zenith : source_color = vec3(0.01, 0.015, 0.04);
uniform vec3 horizon : source_color = vec3(0.03, 0.04, 0.08);
uniform vec3 glow : source_color = vec3(0.9, 0.45, 0.2);
uniform bool use_tex = false;
uniform bool draw_moon = true;   // false when Codex's moon disk mesh is in the scene
uniform sampler2D star_tex : source_color, filter_linear_mipmap;

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(horizon, zenith, sqrt(up));
	vec2 sh = normalize(sun_dir.xz + vec2(1e-5));
	float toward = max(dot(normalize(d.xz + vec2(1e-5)), sh), 0.0);
	c += glow * pow(toward, 4.0) * exp(-up * 7.0) * twilight;
	vec3 st;
	if (use_tex) {
		st = texture(star_tex, vec2(atan(d.x, -d.z) / 6.2831853 + 0.5, acos(clamp(d.y, -1.0, 1.0)) / 3.14159265)).rgb;
	} else {
		vec3 cell = floor(d * 260.0);
		float h = hash(cell);
		float star = step(0.9965, h) * (0.55 + 0.45 * sin(TIME * (1.5 + h * 3.0) + h * 91.0));
		vec3 band_n = normalize(vec3(0.35, 0.55, 0.76));
		float mw = exp(-pow(dot(d, band_n), 2.0) * 22.0) * (0.55 + 0.45 * hash(floor(d * 70.0)));
		st = vec3(0.9, 0.93, 1.0) * star * (0.6 + 0.8 * fract(h * 13.0)) + vec3(0.55, 0.6, 0.8) * mw * 0.12;
	}
	c += st * stars * smoothstep(-0.02, 0.12, d.y);
	float md = dot(d, moon_dir);
	float r = 0.022;  // ~1.3 deg: larger than life, reads on screen
	if (draw_moon && md > cos(r)) {
		vec3 t1 = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0001)));
		vec3 t2 = cross(t1, moon_dir);
		vec2 q = vec2(dot(d, t1), dot(d, t2)) / sin(r);
		vec3 n = vec3(q, sqrt(max(0.0, 1.0 - dot(q, q))));
		float a = phase * 6.2831853;
		float lit = max(dot(n, vec3(sin(a), 0.0, -cos(a))), 0.0);
		c = mix(c, vec3(0.95, 0.95, 0.9) * (0.05 + 1.4 * lit), smoothstep(1.0, 0.92, length(q)));
	}
	COLOR = c;
}
