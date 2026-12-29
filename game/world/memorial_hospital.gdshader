// One opaque surface. UV is metres right and down from each parapet.
// UV2 is bay width and storey height. A negative width marks tall glazing.
shader_type spatial;
render_mode cull_disabled;
#include "res://world/paving.gdshaderinc"
global uniform float night;

void fragment() {
	vec3 paint = COLOR.rgb * mix(COLOR.rgb,vec3(1.),.68);
	vec3 sky = vec3(0.);
	vec2 size = max(abs(UV2),vec2(.01));
	vec2 aa = max(fwidth(UV),vec2(.0001));
	float glass = 0.;
	float light = 0.;
	if (UV2.y < 0.) {
		// Faded stall stripes on the flanking parking decks.
		vec2 border = min(UV,size-UV);
		float row = dashes_aa(UV.y-3.,10.,17.,aa.y);
		float stripe = dashes_aa(UV.x,.115,2.8,aa.x)*row;
		paint = mix(paint,vec3(.88,.84,.71),stripe*smoothstep(1.,2.,min(border.x,border.y)));
	} else if (UV2.y > 0.) {
		vec2 scale = vec2(.32,.115);
		vec3 brick = bond_joints(UV/scale, aa/scale, vec2(.053,.095));
		float detail = 1.-smoothstep(.03,.13,max(aa.x,aa.y));
		float variation = fract(dot(brick.xy,vec2(.327,.612)))-.5;
		paint *= 1. + detail*(variation*.105 - brick.z*.22);
		if (UV2.x != 0.) {
			bool tall = UV2.x < 0.;
			bool deck = UV2.y < 3.3;
			vec2 edge = vec2(deck ? .23 : .5,tall ? .04 : (deck ? .61 : .81));
			float bay = dashes_aa(UV.x-edge.x,size.x-2.*edge.x,size.x,aa.x);
			float floor_band = dashes_aa(UV.y-edge.y,size.y-2.*edge.y,size.y,aa.y);
			glass = bay*floor_band*band_aa(UV.y,.94,60.,aa.y);
			vec2 id = floor(UV/size);
			float seed = fract(dot(id,vec2(.711,.399)));
			float mullion = dashes_aa(UV.x+.045,.09,size.x*.25,aa.x);
			vec3 ray = (INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz;
			vec3 pane = mix(vec3(.025,.052,.09),vec3(.095,.183,.245),smoothstep(-.23,.46,ray.y));
			float blind = dashes_aa(UV.y-edge.y,.18+.48*seed,size.y,aa.y);
			pane *= (.65+.55*seed)*(1.-.64*mullion);
			pane += vec3(.092,.081,.064)*blind*(1.-mullion);
			if (!deck) sky = pane*vec3(.15,.65,1.22)*glass;
			paint = mix(paint,deck ? vec3(.08,.073,.069) : pane,glass);
			light = deck ? 0. : glass*(1.-mullion)*smoothstep(.54,.71,seed);
		}
	}
	ALBEDO = paint;
	ROUGHNESS = mix(.83,.48,glass);
	SPECULAR = .16;
	EMISSION = sky*(1.-night)+vec3(.71,.44,.23)*light*smoothstep(.18,.82,night);
	// Vertex alpha marks the downlights and the automatic doors.
	if (COLOR.a < .5) EMISSION = paint*(.54+1.25*night);
	else if (COLOR.a < .8) EMISSION = vec3(.47,.31,.16)*night;
}
