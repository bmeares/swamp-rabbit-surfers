shader_type spatial;
render_mode cull_back, shadows_disabled;
// A front door that opens a hand's breadth (content/doorstep_things.gd). One quad hangs just in front of the closed door, before
// its knob, and shows per pixel what is behind it: the leaf swinging in on its left hinge, and past its edge the hall with the
// lamp on. What lies beside the frame is left to the house itself. Closed it looks like the door it covers: the same rails,
// panels, panes and knob as in the house models (assets/v2/buildings/house_*.glb), in the same place.
// x: to the right of whoever stands before it, y: up from the sill, z: out of the house, 0 at the leaf.
uniform vec3 paint : source_color = vec3(0.45, 0.16, 0.10);
uniform float ajar = 0.0;      // rad
uniform float lamp = 0.0;      // 0 to 1, seen through the pane as well
global uniform float night;
const float HALF = 0.55;
const float TALL = 2.27;
const float FRAME = 0.05;      // the frame stands out this far
varying vec3 at;
varying vec3 eye;

void vertex() {
	at = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float inside(vec2 p, vec2 middle, vec2 half_size) {
	vec2 d = abs(p - middle) - half_size;
	return 1.0 - smoothstep(-0.004, 0.004, max(d.x, d.y));
}

// m: on the leaf, x from its middle. rgb and, in a, how much of it is glass.
vec4 leaf(vec2 m) {
	vec2 both = vec2(abs(m.x), m.y);
	vec3 color = paint;
	color = mix(color, paint * 2.3, inside(m, vec2(0.0, 1.185), vec2(0.31, 0.024)));
	color *= 1.0 - 0.62 * inside(m, vec2(0.0, 1.685), vec2(0.44, 0.465));
	for (int i = 0; i < 2; i++) {      // four panels
		float low = float(i) * 0.53;
		color *= 1.0 - 0.62 * inside(both, vec2(0.22, 0.365 + low), vec2(0.19, 0.235));
		color = mix(color, paint * 2.8, inside(both, vec2(0.225, 0.170 + low), vec2(0.155, 0.014)));
		color = mix(color, paint * 1.9, inside(both, vec2(0.225, 0.385 + low), vec2(0.155, 0.185)));
	}
	float bars = max(inside(m, vec2(0.0, 1.84), vec2(0.4, 0.028)), inside(both, vec2(0.128, 1.685), vec2(0.022, 0.42)));
	color = mix(color, paint, inside(m, vec2(0.0, 1.685), vec2(0.38, 0.415)));
	float glass = inside(m, vec2(0.0, 1.685), vec2(0.38, 0.415)) * (1.0 - bars);
	color = mix(color, mix(vec3(0.020, 0.036, 0.056), vec3(0.075, 0.130, 0.190), smoothstep(1.35, 2.05, m.y)), glass);
	float curtain = max(inside(m, vec2(0.0, 1.75), vec2(0.4, 0.016)), inside(m, vec2(0.0, 1.685), vec2(0.018, 0.42)));
	color = mix(color, vec3(0.50, 0.46, 0.38), glass * curtain);
	color = mix(color, vec3(0.020, 0.018, 0.022), inside(m, vec2(0.450, 1.015), vec2(0.038, 0.140)));
	color = mix(color, vec3(0.62, 0.30, 0.06), inside(m, vec2(0.455, 1.020), vec2(0.045, 0.047)));
	return vec4(color, glass * (1.0 - 0.35 * curtain));
}

void fragment() {
	vec3 ray = normalize(at - eye);
	vec3 p = at + ray * (FRAME - at.z) / ray.z;
	if (abs(p.x) > HALF || p.y < 0.0 || p.y > TALL) discard;
	float s = sin(ajar);
	float c = cos(ajar);
	vec3 face = vec3(s, 0.0, c);
	float far = (dot(vec3(-HALF, 0.0, 0.0), face) - dot(p, face)) / dot(ray, face);
	vec3 q = p + ray * far;
	float along = dot(q.xz - vec2(-HALF, 0.0), vec2(c, -s)) - HALF;
	float bright = mix(1.0, 0.6, night);      // the picture is exposed longer at night (env.gd)
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
	if (far > -0.01 && abs(along) < HALF + 0.001) {
		vec4 door = leaf(vec2(along, q.y));
		ALBEDO = door.rgb;
		EMISSION = vec3(1.0, 0.66, 0.30) * door.a * max(lamp, 0.65 * night) * (0.35 + 0.35 * (1.0 - abs(q.y - 1.7))) * bright;
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(face, 0.0)).xyz);
	} else {
		// boards, a wall and the lamp behind the door
		vec3 room = p + ray * (ray.y < -0.001 ? min(-p.y / ray.y, (-2.6 - p.z) / ray.z) : (-2.6 - p.z) / ray.z);
		vec3 warm = room.y < 0.02 ? vec3(0.42, 0.22, 0.10) * (0.85 + 0.15 * step(0.5, fract(room.x * 7.0))) : vec3(0.95, 0.68, 0.38);
		warm *= 0.55 + 1.1 / (1.0 + 1.4 * dot(room - vec3(0.5, 1.7, -2.2), room - vec3(0.5, 1.7, -2.2)));
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		EMISSION = warm * (0.15 + 0.85 * lamp) * bright;
	}
}
