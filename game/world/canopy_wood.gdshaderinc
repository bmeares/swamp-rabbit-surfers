// Shared by the base and painted canopies. Only the bare winter crown
// needs a minimum projected width. Its tapered, three-sided twigs can
// otherwise fall between samples even at 2x MSAA. Work in tree space
// around each ring's own center and leave the trunk and shadow passes alone.
vec3 canopy_wood(vec3 p, vec3 axis, vec3 growth, mat4 model, mat4 model_view,
		mat4 projection, vec2 viewport, vec3 eye, vec3 view) {
	if (projection[3][3] > 0.5 || abs(abs(projection[1][1]) - 1.0) < 0.002) {
		return p;
	}
	if (thin > 0.45) {
		float depth = -(model_view * vec4(axis * growth, 1.0)).z;
		float scale = length(model[0].xyz) * growth.x;
		float pixel = 2.0 * depth / max(1.0, viewport.y * abs(projection[1][1]) * scale);
		vec3 radial = p - axis;
		// The middle tier has fewer forks and tapers to a point. Give its
		// branches a little more coverage as they approach the card.
		float radius = min(mix(0.82, 1.18, smoothstep(35.0, 90.0, depth)) * pixel, 0.17);
		p = axis + radial * max(1.0, radius / max(length(radial), 0.001));
	}
	// Apply camera clearance last so a widened limb can still disappear
	// completely between the rider and lens. A trunk clears as one column.
	if (clear_on > 0.0) {
		vec3 rel = (model * vec4(axis * growth, 1.0)).xyz - eye;
		vec3 off = rel - view * clamp(dot(rel, view), 0.0, max(clear_len - 1.0, 0.0));
		off.y *= 0.25;
		rel.y *= 0.25;
		float f = max(1.0 - smoothstep(wood_near * 0.55, wood_near, length(rel)),
				1.0 - smoothstep(wood_ray * 0.5, wood_ray, length(off)));
		p = mix(p, axis, f * clear_on);
	}
	return p;
}
