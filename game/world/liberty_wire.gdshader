// Cables and rods of the Liberty Bridge: strips of two triangles that turn to the camera. A strip is never thinner than about one
// pixel; what is thinner in reality fades by its true cover instead, with soft edges, so nothing sparkles.
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled;
global uniform float night;
varying vec3 side_v;
varying vec3 front_v;
varying float off;       // metres from the middle of the cable
varying float reach;     // and of the strip's edge
varying float radius;

float pixel(float away, float focal, float height) { return max(abs(away), .02) * 2. / (abs(focal) * height); }      // metres in one pixel

void vertex() {
	vec3 c = (MODELVIEW_MATRIX * vec4(VERTEX, 1.)).xyz;
	vec3 along = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
	side_v = normalize(cross(along, c));
	front_v = normalize(-c - along * dot(-c, along));
	float px = pixel(c.z, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y);
	radius = UV.y * .1;
	reach = max(radius, px * .5) + px * .5;
	off = (UV.x * 2. - 1.) * reach;
	VERTEX = c + side_v * off;
	NORMAL = front_v;
}

void fragment() {
	float px = pixel(VERTEX.z, PROJECTION_MATRIX[1][1], VIEWPORT_SIZE.y);
	float x = clamp(off / reach, -.98, .98);
	NORMAL = normalize(side_v * x + front_v * sqrt(1. - x * x));      // reads as a round cable up close
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.)).y;
	ALBEDO = COLOR.rgb * COLOR.rgb * mix(.42, 1., smoothstep(-.7, .5, up));      // dark from below against the sky, pale from above
	EMISSION = COLOR.rgb * COLOR.rgb * vec3(1., .955, .89) * COLOR.a * smoothstep(.12, .62, night);
	ROUGHNESS = .6;
	SPECULAR = .3;
	ALPHA = clamp((max(radius, px * .5) + px * .5 - abs(off)) / px, 0., 1.) * min(1., radius * 2. / px);
}
