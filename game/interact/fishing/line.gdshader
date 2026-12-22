// The line between the tip of the rod and the float: a strip that always shows its broad side, never thinner than a pixel.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never, specular_disabled;
instance uniform vec3 start = vec3(0.);
instance uniform vec3 end = vec3(0., 0., 1.);
instance uniform float sag = 0.;

void vertex() {
	float s = UV.x;
	vec3 at = mix(start, end, s);
	at.y -= sag * 4. * s * (1. - s);
	vec3 along = end - start;
	along.y -= sag * 4. * (1. - 2. * s);
	vec3 look = (MODEL_MATRIX * vec4(at, 1.)).xyz - CAMERA_POSITION_WORLD;
	float wide = max(.0026, length(look) * .00082);
	VERTEX = at + normalize(cross(along, look) + vec3(0., 1e-5, 0.)) * (UV.y - .5) * 2. * wide;
	NORMAL = vec3(0., 1., 0.);
}

void fragment() {
	ALBEDO = vec3(.95, .93, .86);
	ALPHA = .82;
	ROUGHNESS = 1.;
}
