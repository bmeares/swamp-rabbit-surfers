shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;
void fragment(){
	float r = length(UV-.5);
	ALBEDO = vec3(.054,.03,.038);
	ALPHA = (1.-smoothstep(.0,.5,r))*.39;
}
