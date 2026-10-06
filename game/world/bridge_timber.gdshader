shader_type spatial;
render_mode cull_disabled;

void fragment() {
	// Metre-based deck UVs. Filter plank joints to avoid distant shimmer.
	float along = UV.y / .24;
	float aa = max(fwidth(along), .001);
	float edge = min(fract(along), 1.0-fract(along));
	float joint = (1.0-smoothstep(.008,.008+aa,edge))*clamp(.08/aa,0.0,1.0);
	float grain = sin(UV.x*28.0+sin(UV.y*4.0))*0.025;
	ALBEDO = mix(vec3(.43,.36,.27)+grain,vec3(.23,.20,.16),joint*.65);
	ROUGHNESS = .94;
}
