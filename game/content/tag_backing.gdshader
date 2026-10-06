// Backing card for in-world labels (content.gd style_tag): a rounded warm-brown card behind the text, billboarded
// like the Label3D, sized per instance to the text plus padding, a thin gold inner edge, faded with the text.
// b36: depth_draw_always so the DOF far blur (env.gd) does not smear tags seen against the sky.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_disabled, shadows_disabled, fog_disabled;

instance uniform vec2 size = vec2(1.0, 0.3);
instance uniform float fade = 0.0;
uniform vec4 fill : source_color = vec4(0.13, 0.085, 0.055, 0.74);
uniform vec4 edge : source_color = vec4(0.88, 0.68, 0.42, 0.42);

varying vec2 v_m;

void vertex() {
	v_m = VERTEX.xy * size;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	VERTEX.xy *= size;
	VERTEX.z -= 0.01;  // just behind the text
}

void fragment() {
	float r = min(size.y * 0.5, 0.09);
	vec2 q = abs(v_m) - (size * 0.5 - vec2(r));
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
	float aa = max(fwidth(d), 0.0005);
	float a = 1.0 - smoothstep(-aa, aa, d);
	float rim = 1.0 - smoothstep(0.0, aa * 1.5, abs(d + 0.018));
	ALBEDO = mix(fill.rgb, edge.rgb, rim * edge.a);
	ALPHA = a * fill.a * fade;
	if (ALPHA < 0.02) discard;  // b36: the card writes depth (DOF blur fix), so its clear corners must not
}
