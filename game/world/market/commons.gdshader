// Warm vertex pigments, filtered brick courses, standing seam metal, planks
// and reflective shop windows. One surface for a complete section of the row.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
varying vec3 place;
varying vec3 face;
varying vec3 sight;
void vertex() {
	place = VERTEX;
	face = NORMAL;
	sight = (CAMERA_POSITION_WORLD - (MODEL_MATRIX*vec4(VERTEX,1.)).xyz)*mat3(MODEL_MATRIX);
}
float fleck(vec2 tile) {
	vec3 p = fract(tile.xyx*vec3(.104,.115,.127));
	p += dot(p,p.yzx+32.19);
	return fract((p.x+p.z)*p.y);
}
void fragment(){
	vec3 pigment = COLOR.rgb;
	vec3 lights = vec3(1.,.527,.192)*UV.x*(.08+night*2.2);
	float kind = UV.y;
	float shine = clamp(kind,0.,1.);
	vec2 axis = abs(face.y)>.69 ? place.xz : vec2(abs(face.x)>abs(face.z)?place.z:place.x,place.y);
	vec2 scale = max(fwidth(axis),vec2(.0001));
	float lod = 1.-smoothstep(.038,.175,max(scale.x,scale.y));
	if(kind > 6.5) {
		float chip = fleck(floor(place.xz*14.));
		pigment *= 1.+(chip-.5)*lod*.16;
		shine = .04;
	} else if(kind>5.5) {
		vec2 unit=axis/vec2(.776,.477);
		unit.x+=.5*mod(floor(unit.y),2.);
		vec2 border=(.5-abs(fract(unit)-.5))*vec2(.776,.477);
		pigment *= 1.+(fleck(floor(unit))-.5)*lod*.12;
		pigment *= 1.-.23*lod*(1.-smoothstep(.0,.025,min(border.x,border.y)));
		shine = .12;
	} else if(kind > 4.5) {
		// Vertical folds in the later metal-clad warehouses.
		float fold = fract(axis.x/.273);
		float edge = smoothstep(.078,.157,fold)*(1.-smoothstep(.23,.33,fold));
		pigment *= 1.+lod*(.071-.246*edge);
		shine = .44;
	} else if(kind > 2.5) {
		bool wood = kind>3.5;
		vec2 tile = wood ? vec2(2.66,.182) : vec2(.465,.194);
		float course = floor(axis.y/tile.y);
		axis.x += tile.x*.5*mod(course,2.);
		vec2 c = axis/tile;
		vec2 edge = (.5-abs(fract(c)-.5))*tile;
		float seam = 1.-smoothstep(.0,.017+scale.x*.22,min(edge.x,edge.y));
		float variation = fleck(floor(c));
		pigment *= 1.+lod*(variation-.5)*.38;
		pigment = mix(pigment,wood?pigment*.39:vec3(.53,.374,.251),lod*seam*(wood?.96:.52));
		shine = .04;
	} else if(kind > 1.5) {
		// Glazing looks through to a recessed counter and shelves. The
		// steel mullions, display bikes and pendant bulbs are geometry.
		vec3 eye = normalize(sight);
		vec2 back = place.xy - eye.xy*(2.2/max(.32,abs(eye.z)));
		float room = fleck(vec2(floor(back.x*.33),floor(back.y*.26)));
		float beam = 1.-smoothstep(.008,.071,abs(fract(back.x*.32)-.5));
		float shelf = 1.-smoothstep(.024,.083,abs(fract(back.y*1.7)-.5));
		float sill = smoothstep(.96,1.56,abs(mod(back.y-7.25,3.92)-1.95));
		vec3 warm = vec3(.255,.118,.049)*(room*.56+.22);
		float sky = smoothstep(-.26,.15,reflect(-eye,face).y);
		vec3 reflected = mix(vec3(.049,.083,.062),vec3(.177,.268,.303),sky);
		float mix_glass = .24+.32*pow(1.-abs(eye.z),2.);
		vec3 inside = mix(pigment*.685,warm,sill);
		inside *= 1.-lod*.46*max(beam,sill*shelf);
		pigment = mix(inside,reflected,mix_glass*(1.-night*.61));
		float lamp = length(vec2(fract(back.x*.46)-.5,(back.y-10.34)*.51));
		float halo = max(0.,1.-lamp*3.45);
		lights = lights*(.22+.84*sill)+vec3(1.,.53,.18)*lod*(.35*halo*halo+.54*(1.-smoothstep(.034,.05,lamp)))*(.74+night);
		shine = .78;
	}
	ALBEDO = mix(pigment,vec3(.924,.877,.789),weather_snow*smoothstep(.52,.965,face.y)*.82);
	ROUGHNESS = .91-.57*shine;
	SPECULAR = .18+.25*shine;
	EMISSION = lights;
}
