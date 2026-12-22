// UV.y selects a material in the single baked surface. Coordinates are local
// so the lap siding, stone courses and roof slates follow the house rotation.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
uniform bool occupied = true;
varying vec3 local;
varying vec3 n;
varying vec3 eye;

void vertex() {
	local = VERTEX;
	n = NORMAL;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD,1.)).xyz - local;
}

float grain(vec2 p) {
	vec3 t = fract(vec3(p.xyx)*vec3(.137,.1137,.112));
	t += dot(t,t.yzx+19.17);
	return fract((t.x+t.y)*t.z);
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float gloss = clamp(UV.y,0.,1.);
	float lod = 1.-smoothstep(15.,44.,length(eye));
	vec2 panel = vec2(abs(n.x)>.6 ? local.z : local.x,local.y);
	vec3 glow = vec3(1.,.58,.22)*UV.x*(.145+night*2.4);
	if (UV.y>5.5) {
		// Diamond shingles with alternating clipped corners. Resolve detail
		// only when the camera is close enough to distinguish courses.
		vec2 eaves = abs(n.x)>.18 ? local.zx : local.xz;
		vec2 q = vec2(eaves.x/.285,local.y/.124);
		vec2 index = vec2(q.x+mod(floor(q.y),2.)*.5,q.y);
		vec2 f = fract(index);
		float seam = max(1.-smoothstep(.01,.08,f.x),1.-smoothstep(.015,.12,f.y));
		paint *= 1.+(grain(floor(index))-.5)*.33*lod-.28*lod*seam;
		gloss = .28;
	} else if (UV.y>4.5) {
		// Local fieldstone below the porch and red brick at the chimney.
		vec2 q = panel/vec2(.365,.145);
		q.x += .5*mod(floor(q.y),2.);
		vec2 seam = abs(fract(q)-.5);
		float mortar = max(smoothstep(.463,.50,seam.x),smoothstep(.43,.5,seam.y));
		paint = mix(paint*(1.+.28*lod*(grain(floor(q))-.5)),vec3(.50,.36,.24),.63*mortar*lod);
		gloss = .0;
	} else if (UV.y>3.5) {
		// Azure sky and tree line reflect at different depths. The drapes
		// are just behind the muntins, so their folds move with the eye.
		vec3 view = normalize(eye);
		vec3 reflected = reflect(-view,normalize(n));
		float shift = abs(n.x)>.6 ? reflected.z : reflected.x;
		float along = panel.x+3.6*shift;
		float skyline = .05+.055*sin(along*2.6)+.063*cos(along*1.1)+.024*sin(along*7.9);
		float sky = smoothstep(skyline-.025,skyline+.045,reflected.y);
		vec3 trees = mix(vec3(.012,.055,.055),vec3(.038,.15,.135),.5+.5*sin(along*1.3+local.y));
		vec3 glass = mix(trees,vec3(.124,.319,.362),sky);
		float center = abs(n.x)>.6 ? (panel.x> -1. ? .34 : -3.05) :
		    (local.z<0. ? sign(panel.x)*2.25 : (panel.x< -1. ? -2.04 : .26));
		float distance_in = abs(panel.x-center+.132*shift);
		float edge = .272+.065*cos((local.y-1.877)*4.);
		float curtain = UV.x<.92 ? smoothstep(edge-.01,edge+.008,distance_in)*lod : 0.;
		float folds = .23+.09*cos(81.*distance_in);
		paint = mix(glass,vec3(1.,.805,.5)*folds,curtain*.82);
		float sun = 1.-smoothstep(.001,.016,abs(local.y-.43*panel.x-.24*shift-2.04));
		paint += (.023*sun+.058*sky)*lod;
		glow = occupied ? vec3(1.,.504,.161)*UV.x*(.012+.95*night)*(1.-.43*curtain) : vec3(.0);
		gloss = .82;
	} else if (UV.y>2.5) {
		float band = fract((local.y-.6)/.171);
		float shade = .19*smoothstep(.66,1.,band);
		paint *= 1.-(shade+.085*(1.-smoothstep(.0,.09,band)))*lod;
		paint *= mix(1.,.79,smoothstep(2.91,3.5,local.y));
		gloss = .03;
	} else if (UV.y>1.5) {
		// Porch plank grain.
		float board = sin(local.x*56.+1.5*sin(local.z*6.)+2.7*sin(local.x*31.));
		paint *= 1.+.047*lod*board;
		gloss = .12;
	}
	float snow = smoothstep(.56,.98,n.y)*weather_snow;
	ALBEDO = mix(paint,vec3(.9,.88,.87),.91*snow);
	ROUGHNESS = .92-.48*gloss;
	SPECULAR = .16+.28*gloss;
	EMISSION = glow;
}
