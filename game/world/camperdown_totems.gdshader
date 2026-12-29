shader_type spatial;
render_mode cull_disabled;
uniform float night:hint_range(0.,1.)=0.;
varying vec4 tag;
void vertex() { tag = COLOR; }

void fragment() {
	// The warm riser strips and mast lanterns share the plaza's existing
	// night binding, including when loaded from the static detail cache.
	vec2 p = UV*vec2(12.,6.);
	vec2 width = fwidth(p);
	if (tag.a < .5) {
		ALBEDO = tag.rgb;
		EMISSION = tag.rgb*night*(tag.a<.2 ? 1.72 : .85);
	} else if (tag.a < .8) {
		// Irregular pinholes in the weathering steel of the grand stair.
		vec2 grid = UV*8.;
		vec2 id = floor(grid);
		vec3 seed = fract(id.xyx*vec3(.1031,.11369,.13787));
		seed += dot(seed,seed.yzx+19.19);
		vec2 offset = fract((seed.xx+seed.yz)*seed.zy);
		float hole = length(fract(grid)-.2-.6*offset);
		float aperture = 1.-smoothstep(.065,.16,hole);
		aperture *= 1.-smoothstep(.18,1.,max(width.x,width.y));
		ALBEDO = tag.rgb*(.8+.3*offset.y);
		EMISSION = vec3(.04,.54,1.)*aperture*night*3.8;
		ROUGHNESS = .64;
	} else {
		vec2 cell = fract(p)-.5;
		float dots = 1.-smoothstep(.18,.27,length(cell*vec2(1.,.8)));
		float weave = 1.-smoothstep(.16,.32,abs(sin(p.x*3.14159+p.y*2.8)));
		float pattern = mix(dots,weave,step(.5,fract(tag.g*3.)));
		pattern = mix(pattern,.19,smoothstep(.25,1.,max(width.x,width.y)));
		vec3 light = .52+.48*cos(vec3(0.,2.1,4.2)+tag.r*6.28+tag.g*2.3+TIME*.20);
		ALBEDO = mix(vec3(.19,.21,.22)+.18*light,vec3(.038,.053,.051),pattern);
		METALLIC = .56;
		ROUGHNESS = .34;
		EMISSION = light*(pattern*3.+.11)*night;
	}
}
