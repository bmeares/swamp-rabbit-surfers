// One opaque material for the mill, office and lantern. The second UV
// set holds a sash's local coordinates, or distance around an arch.
shader_type spatial;
render_mode cull_back;
global uniform float night;
global uniform float weather_wetness;
global uniform float weather_snow;
uniform sampler2D signs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 position;
varying vec3 face;
varying vec3 eye;

void vertex() {
	position = VERTEX;
	face = NORMAL;
	eye = (CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX,1.)).xyz) * mat3(MODEL_MATRIX);
}

float noise_at(vec2 p) {
	vec3 v = fract(p.xyx * vec3(.1153,.1071,.1317));
	v += dot(v, v.yzx + 17.37);
	return fract((v.x + v.z) * v.y);
}

float line(float d,float r,float feather) {
	return 1. - smoothstep(r-feather,r+feather,abs(d));
}

// Terracotta, soft lime mortar and irregular burnt headers. The radial
// head bricks share the same colour range but run across the course.
vec3 masonry(vec3 base,vec2 p,float px,vec2 polar,bool stone,bool radial) {
	vec2 size = stone ? vec2(.654,.278) : vec2(.254,.094);
	vec2 t = p / size;
	t.x += .5*mod(floor(t.y),2.);
	if (radial) {
		size = vec2(.093,.207);
		// Three concentric courses surround each round office sash.
		float ring = floor(polar.y);
		t = vec2(polar.x*(1.+.157*ring)/.093+.5*ring,polar.y);
	}
	vec2 inset = (.5-abs(fract(t)-.5))*size;
	float dist = min(inset.x,inset.y);
	float gap = stone ? .008 : .0048;
	float joint = line(dist,gap,.0015+px*.44);
	float fade = 1.-smoothstep(.032,.115,px);
	float brick = noise_at(floor(t));
	float burn = smoothstep(.85,.98,brick);
	float tooth = noise_at(floor(p*53.7))-.5;
	vec3 tile = base*(.805+brick*.319+tooth*.147);
	tile.gb *= .804+noise_at(floor(t)+7.3)*.348;
	tile = mix(tile,vec3(.119,.039,.034),burn*(stone?.13:.582));
	tile *= .922+.145*smoothstep(.09,.26,fract(t.y));
	tile *= 1.+.12*line(inset.y-gap,.006,.005+px*.51);
	vec3 lime = stone ? vec3(.151,.092,.077) : vec3(.488,.352,.239);
	vec3 average = mix(base,lime,stone?.02:.043);
	vec3 clay = mix(average,mix(tile,lime,joint*(radial?.637:.506)),fade);
	// Larger, continuous patches of kiln colour survive as the joints fade.
	float wash = sin(p.x*.883+sin(p.y*1.116)) * cos(p.y*1.361+sin(p.x*1.43));
	return clay*(1.+.074*wash);
}

// The loft seen through each pane. Beams, cross braces and a brass pendant
// sit at different depths. The reflection slides past them as the rider turns.
vec3 interior(vec2 pane,vec2 slope,float px,float light) {
	vec2 rear = pane-slope*vec2(2.06,1.035);
	float height = clamp(rear.y,.0,1.);
	float stud = abs(fract(rear.x*.57+light*.981)-.5);
	float beam = line(stud,.026,px)+line(height-.829,.047,px);
	beam += line(stud-.52*abs(height-.59),.021,px)*smoothstep(.46,.64,height);
	vec3 wall = mix(vec3(.31,.103,.043),vec3(.98,.508,.186),height);
	wall *= .8+.25*noise_at(vec2(floor(rear.x*.57+.12),floor(rear.y)));
	wall *= 1.-.54*min(1.,beam);
	wall = mix(wall,vec3(.21,.063,.021),smoothstep(.91,1.16,rear.y));
	wall *= .48+.52*smoothstep(-.04,.18,rear.y);
	vec2 lamp = pane-slope*vec2(.837,.455);
	vec2 d = vec2(fract((lamp.x+.46+light*.275)*.76)-.5,lamp.y-.643);
	float wire = line(d.x,.005,px)*smoothstep(.051,.059,d.y);
	float shade = line(d.x,.068-.19*d.y,px)*line(d.y-.026,.03,px);
	wall *= 1.-.73*min(1.,wire+shade);
	float bulb = line(length(d*vec2(.66,1.)),.026,px);
	float pool = .0051/(.0065+dot(d,d));
	vec3 room = wall+vec3(1.,.698,.241)*(bulb*2.05+pool);
	// A few part-drawn linen shades sit just behind the first sash.
	float length_y = .554*step(.66,light)*step(light,.788)+.206*step(.412,light)*step(light,.525);
	float hem = pane.y-.016*slope.y+length_y-1.;
	float shade_mask = smoothstep(-px,px,hem)*step(.1,length_y);
	return mix(room,vec3(.452,.234,.116)*(1.-.51*line(hem,.014,px)),shade_mask);
}

void fragment() {
	float kind = UV.y;
	float strength = UV.x;
	float finish = clamp(kind,0.,1.);
	vec3 base = COLOR.rgb;
	vec3 light = strength*vec3(1.,.525,.158)*(.131+night*2.02);
	vec3 n = normalize(face);
	vec2 facade = vec2(dot(position.xz,vec2(n.z,-n.x)),position.y);
	vec2 p = abs(n.y)>.65 ? position.xz : facade;
	vec2 diff = fwidth(p);
	float px = max(.001,max(diff.x,diff.y));
	float fine = 1.-smoothstep(.039,.223,px);
	if (kind>12.5) {
		// Burgundy coleus with chartreuse margins on each folded leaf.
		float edge = abs(UV2.x)+abs(UV2.y);
		float vein = line(UV2.x,.036,.093);
		float fringe = smoothstep(.659,.94,edge+.047*sin(UV2.y*27.));
		base = mix(base,vec3(.472,.491,.054),max(vein*.38,fringe*.89));
		base *= .744+.249*UV2.y+.231*edge;
		finish = .171;
	} else if (kind > 11.5 || (kind > 1.5 && kind < 3.5)) {
		base = masonry(base,p,px,UV2,kind>11.5,kind<2.5);
		float floor_y = clamp(8.85 + position.x*.091-position.z*.061,3.11,8.88);
		if (position.x < -33.) floor_y = 4.82;
		float contact = .69+.31*smoothstep(floor_y-.04,floor_y+1.29,position.y);
		float edge = position.z>9.43 ? 16.16 : 14.56;
		if (position.x < -34. && position.z < -3.4) edge = 12.79;
		if (position.x>2.3 && position.z<1.18) edge = 23.69;
		float eave = line(position.y-edge+.155,.19,.461);
		base *= contact*(1.-eave*.32);
		// Local amber pools, including the river door and tower sconces.
		vec2 dist = vec2(abs(abs(position.x+14.158)-1.271),position.y-9.68);
		float glow = .126/(.68+dot(dist,dist)+abs(position.z+3.34));
		dist = vec2(abs(abs(position.z-23.802)-1.262),position.y-6.595);
		glow += .14/(.69+dot(dist,dist)+abs(position.x+24.672));
		dist = vec2(abs(abs(position.x-5.16)-1.55),position.y-11.02);
		glow += .123/(.68+dot(dist,dist)+abs(position.z+3.34));
		light = vec3(.98,.398,.127)*night*glow;
		finish = .018;
	} else if (kind>10.5) {
		float vent = fract(position.y*7.5);
		base *= .83+fine*(.323-.72*vent);
		light *= .49*line(vent-.31,.21,.065);
		finish = .38;
	} else if ((kind>7.5 && kind<8.5) || kind>9.5) {
		bool slate = kind>9.5;
		vec2 unit = p/vec2(slate?.368:.621,slate?.233:2.31);
		if (slate) unit.x += .5*mod(floor(unit.y),2.);
		vec2 d = .5-abs(fract(unit)-.5);
		float score = line(min(d.x,d.y),.013,px*.62);
		float tile = noise_at(floor(unit))-.5;
		base *= 1. + fine*(tile*.138-score*.23);
		finish = slate?.18:.403;
	} else if (kind>5.5 && kind<6.5) {
		base = texture(signs,UV2).rgb;
		light = base*vec3(1.,.72,.43)*(.113+night*strength*1.47);
		finish = .254;
	} else if (kind>3.5) {
		bool office = kind<4.5;
		bool entry = kind>4.5 && kind<5.5;
		bool monitor = kind>6.5 && kind<7.5;
		vec3 view = normalize(eye);
		vec3 reflected = reflect(-view,n);
		float angle = dot(reflected,vec3(.718,0.,.698));
		float tree = .091+.079*sin(angle*19.7)+.039*sin(angle*43.9)+.012*cos(angle*119.);
		float sky = smoothstep(tree-.032-px*.31,tree+.032+px*.31,reflected.y);
		float edge = 1.-abs(dot(view,n));
		vec3 reflection = mix(vec3(.018,.06,.056),vec3(.147,.292,.346),sky);
		reflection *= .768+.142*UV2.y+.18*strength;
		reflection += edge*edge*vec3(.149,.183,.199);
		float aa = clamp(px*.34,.002,.074);
		float frame = line(UV2.x-.5,.015,aa);
		if (!entry) frame = max(frame,line(UV2.y-.542,.012,aa*.68));
		if (monitor) frame = max(frame,line(fract(UV2.x*4.+.5)-.5,.036,aa*2.));
		if (entry) frame = max(frame,line(UV2.y-.14,.024,aa));
		float depth = min(min(UV2.x,1.-UV2.x),min(UV2.y,1.-UV2.y)*1.43);
		frame = max(frame,line(depth,monitor?.036:.043,aa));
		float reveal = .58+.42*smoothstep(.037,.167,depth);
		float room_factor = (1.-.58*edge)*strength;
		vec2 slope = vec2(dot(view.xz,vec2(n.z,-n.x)),view.y)/max(.235,dot(view,n));
		base = reflection*(1.-.51*night)*reveal;
		base = mix(base,office ? vec3(.016,.052,.038) : vec3(.014,.024,.024),frame);
		light = interior(UV2,slope,aa,strength)*room_factor*(.119+night*1.26)*(1.-frame)*reveal;
		finish = .819-.47*frame;
	}
	float snow = weather_snow*smoothstep(.49,.94,n.y);
	float rain = (1.-snow)*weather_wetness;
	ALBEDO = mix(base*(1.-rain*.128),vec3(.901,.875,.813),snow*.924);
	ROUGHNESS = .926-finish*.664-rain*.112;
	SPECULAR = .121+.346*finish+.088*rain;
	EMISSION = light;
	// Vertex colours were baked in linear space. The compatibility
	// renderer expects sRGB, and already converts the printed signs.
	if (OUTPUT_IS_SRGB && (kind<5.5 || kind>6.5)) {
		ALBEDO = sqrt(max(ALBEDO,vec3(0.)));
		EMISSION = mix(light,sqrt(max(light,vec3(0.))),.56);
	}
}
