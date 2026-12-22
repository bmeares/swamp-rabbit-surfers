// UV.x is warm light, UV.y selects the finish. One opaque draw per view.
shader_type spatial;
render_mode cull_back;
global uniform float night;
global uniform float weather_snow;
global uniform float weather_wetness;
uniform sampler2D signs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 local;
varying vec3 face;
varying vec3 sight;

void vertex() {
	local = VERTEX;
	face = NORMAL;
	sight = (CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX,1.)).xyz) * mat3(MODEL_MATRIX);
}

float seed_at(vec2 p) {
	vec3 t = fract(p.xyx*vec3(.182,.096,.169));
	t += dot(t,t.yzx+30.72);
	return fract(t.x*(t.y+t.z));
}

void fragment() {
	float kind = UV.y;
	vec3 base = COLOR.rgb;
	vec3 light = vec3(1.,.525,.167)*UV.x*(.075+night*2.2);
	float shine = min(kind,1.);
	vec2 p = abs(face.y)>.7 ? local.xz : vec2(abs(face.x)>.6 ? local.z : local.x, local.y);
	vec2 fw = fwidth(p);
	float px = max(.001,max(fw.x,fw.y));
	float fade = 1.-smoothstep(.035,.126,px);
	if (kind>9.5) {
		float stripe = fract(local.y*12.8);
		base *= 1.+fade*(.195-.43*stripe);
		shine = .17;
	} else if (kind>8.5) {
		vec3 view = normalize(sight);
		vec3 refl = reflect(-view,face);
		float k = dot(refl,vec3(.75,0.,.66));
		float trees = .18+.091*sin(27.*k)+.051*sin(63.*k)+.023*cos(173.*k);
		float sky = smoothstep(trees-.026-px,trees+.026+px,refl.y);
		float edge = 1.-abs(dot(view,face));
		base = mix(vec3(.019,.055,.059),vec3(.12,.25,.36),sky)*(1.-.56*night)+.15*edge*edge;
		float curtain = .75 + .22*sin(p.x*16.+k*4.);
		light = vec3(1.,.505,.156)*UV.x*(.07+night*.91)*curtain*(1.-edge*.47);
		shine = .77;
	} else if (kind>7.5) {
		float seam = abs(fract(local.x*2.)-.5);
		base *= 1.-.35*fade*(1.-smoothstep(.015,.04+px,seam));
		shine = .29;
	} else if (kind>5.5) {
		base = texture(signs,UV2).rgb;
		light = base*vec3(1.,.75,.46)*UV.x*(.22+night*1.125);
		shine = .06;
	} else if (kind>2.5) {
		bool stone = kind>3.5;
		vec2 unit = stone ? vec2(.68,.28) : vec2(.264,.111);
		vec2 cell = p/unit;
		cell.x += .5*mod(floor(cell.y),2.);
		vec2 dist = (.5-abs(fract(cell)-.5))*unit;
		float line = 1.-smoothstep(.002-px*.42,.008+px*.42,min(dist.x,dist.y));
		float tint = seed_at(floor(cell))-.5;
		base *= 1.+fade*(.294*tint+.092*seed_at(floor(p*36.))-.057);
		vec3 mortar = stone ? vec3(.167,.119,.085) : vec3(.64,.476,.37);
		base = mix(base,mortar,fade*line*.635);
		shine = .019;
	}
	// Soft pools at the entry lanterns, even on tiers without local lights.
	if (kind<5.5) {
		vec3 d = vec3(abs(local.x)-1.07,local.y-(local.z<0.?11.38:10.25),local.z-(local.z<0.?-3.1:6.13));
		light += night*base*vec3(1.,.45,.14)*.52/(.46+dot(d,d));
		if (abs(face.y)<.5) base *= 1.-.17*smoothstep(15.,15.48,local.y);
	}
	float snow = weather_snow*smoothstep(.51,.93,face.y);
	ALBEDO = mix(base*(1.-weather_wetness*.14),vec3(.887,.87,.826),.92*snow);
	ROUGHNESS = .93-.63*shine-weather_wetness*.11;
	SPECULAR = .14+.32*shine;
	EMISSION = light;
	// The GL renderer reads the baked linear vertex colours as sRGB.
	// The sign texture already has a source-colour conversion.
	if (OUTPUT_IS_SRGB && (kind<5.5 || kind>6.5)) {
		ALBEDO = sqrt(max(ALBEDO,vec3(0.)));
		EMISSION = mix(light,sqrt(max(light,vec3(0.))),.56);
	}
}
