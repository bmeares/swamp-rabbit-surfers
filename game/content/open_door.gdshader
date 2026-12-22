shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// A house door that stands open: a flat panel in front of the closed one, with the hall behind it worked out per pixel
// (content/first_door.gd). The leaf leans against the left wall; a lamp lights boards, wall and the doorway at the end.
uniform vec2 opening = vec2(0.94, 2.1);
uniform vec4 leaf : source_color = vec4(0.49, 0.16, 0.14, 1.0);
uniform float light = 1.0;

const vec3 ROOM = vec3(1.5, 2.5, 3.6);
const vec3 LAMP = vec3(0.12, 2.05, -1.7);

varying vec3 at;
varying vec3 eye;

void vertex() {
	at = VERTEX + vec3(0.0, opening.y * 0.5, 0.0);
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz + vec3(0.0, opening.y * 0.5, 0.0);
}

float box2(vec2 p, vec2 middle, vec2 half_size, float soft) {
	vec2 d = abs(p - middle) - half_size;
	return 1.0 - smoothstep(-soft, soft, max(d.x, d.y));
}

void fragment() {
	vec3 ray = normalize(at - eye);
	float left = -opening.x * 0.5;
	vec3 color;
	// the walls of the hall
	float tx = ((ray.x > 0.0 ? ROOM.x * 0.5 : -ROOM.x * 0.5) - at.x) / ray.x;
	float ty = ((ray.y > 0.0 ? ROOM.y : 0.0) - at.y) / ray.y;
	float tz = (-ROOM.z - at.z) / min(ray.z, -0.0001);
	tx = tx < 0.0 ? 1e6 : tx;
	ty = ty < 0.0 ? 1e6 : ty;
	float t = min(min(tx, ty), tz);
	vec3 p = at + ray * t;
	vec3 plaster = vec3(0.93, 0.80, 0.60);
	if (t == ty) {
		if (ray.y < 0.0) {
			float board = floor(p.x * 8.0);
			color = mix(vec3(0.50, 0.29, 0.15), vec3(0.62, 0.38, 0.20), fract(sin(board * 12.9) * 43.7));
			color *= 0.72 + 0.28 * smoothstep(0.0, 0.10, abs(fract(p.x * 8.0) - 0.5) * -1.0 + 0.5);
			color = mix(color, vec3(0.60, 0.20, 0.16), box2(p.xz, vec2(0.0, -1.7), vec2(0.36, 1.15), 0.01));
			color = mix(color, vec3(0.88, 0.70, 0.42), box2(p.xz, vec2(0.0, -1.7), vec2(0.30, 1.09), 0.01) - box2(p.xz, vec2(0.0, -1.7), vec2(0.27, 1.06), 0.01));
		} else color = plaster * 0.9;
	} else if (t == tz) {
		color = plaster;
		color = mix(color, vec3(0.90, 0.88, 0.80), box2(p.xy, vec2(-0.22, 1.02), vec2(0.45, 1.06), 0.008));
		color = mix(color, vec3(1.35, 1.02, 0.56), box2(p.xy, vec2(-0.22, 1.0), vec2(0.38, 1.0), 0.008));       // the kitchen, all lights on
		color = mix(color, vec3(0.42, 0.30, 0.22), box2(p.xy, vec2(-0.02, 0.42), vec2(0.18, 0.42), 0.008));      // and still full of boxes
		color = mix(color, vec3(0.62, 0.45, 0.28), box2(p.xy, vec2(-0.36, 0.26), vec2(0.17, 0.26), 0.008));
	} else {
		color = plaster * 0.96;
		if (p.y < 0.92) color = vec3(0.86, 0.84, 0.76) * (0.90 + 0.10 * smoothstep(0.02, 0.03, abs(fract(p.z * 2.2) - 0.5)));
		color = mix(color, vec3(0.45, 0.28, 0.16), box2(p.zy, vec2(-1.55, 1.55), vec2(0.26, 0.20), 0.006));
		color = mix(color, vec3(0.52, 0.66, 0.62), box2(p.zy, vec2(-1.55, 1.55), vec2(0.21, 0.15), 0.006));
	}
	float lit = 1.0 / (1.0 + 0.55 * dot(p - LAMP, p - LAMP));
	color *= 0.52 + 1.05 * lit;
	// the leaf, swung in against the left side
	float tl = (left + 0.03 - at.x) / ray.x;
	vec3 q = at + ray * tl;
	if (tl > 0.0 && tl < t && q.z > -opening.x && q.y < opening.y) {
		float panel = box2(vec2(q.z, q.y), vec2(-opening.x * 0.5, 0.52), vec2(opening.x * 0.33, 0.34), 0.012) + box2(vec2(q.z, q.y), vec2(-opening.x * 0.5, 1.42), vec2(opening.x * 0.33, 0.44), 0.012);
		color = leaf.rgb * (1.02 - 0.16 * panel) * (0.62 + 0.5 * lit);
		color = mix(color, vec3(0.95, 0.72, 0.34), 1.0 - smoothstep(0.028, 0.036, length(vec2(q.z + opening.x * 0.88, q.y - 1.0))));
	}
	// the frame keeps a soft shade at its edge
	vec2 rim = vec2(opening.x * 0.5 - abs(at.x), min(at.y + 0.02, opening.y - at.y));
	color *= 0.55 + 0.45 * smoothstep(0.0, 0.07, min(rim.x, rim.y));
	ALBEDO = color * light;
}
