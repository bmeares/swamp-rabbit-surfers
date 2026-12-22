// One opaque pass. Local coordinates hold the coursing against the slope.
// UV.x is lamp strength, UV.y selects the finish or the degree of polish.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
global uniform float weather_wetness;
uniform sampler2D signs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 p;
varying vec3 face;

void vertex() {
	p = VERTEX;
	face = NORMAL;
}

float grain(vec2 ij) {
	vec3 h = fract(ij.xyx * vec3(.1031,.103,.0973));
	h += dot(h,h.yzx + 31.72);
	return fract((h.x + h.y)*h.z);
}

vec3 blocks(vec3 base,vec2 coord, float kind, float px) {
	bool brick = kind > 3.5;
	bool paving = kind > 2.5 && !brick;
	vec2 size = brick ? vec2(.284,.11) : (paving ? vec2(.86,.58) : vec2(.514,.265));
	vec2 s = coord/size;
	if (!brick) {
		s += (paving?.059:.022)*sin(s.yx*2.+sin(s.xy*1.1));
		s += .016*sin(s.yx*6.62+cos(s.xy*4.32));
	}
	s.x += brick ? .5*mod(floor(s.y),2.) : grain(vec2(floor(s.y),2.7))*2.;
	if (!brick) s.x *= .77+.52*grain(vec2(floor(s.y),.1));
	vec2 inset = (.5-abs(fract(s)-.5))*size;
	float gap = brick?.0043:.009;
	float d = min(inset.x,inset.y);
	float joint = 1.-smoothstep(gap-px*.53,gap+px*.53,d);
	float speckle = grain(floor(coord*49.))-.5;
	float r = grain(floor(s));
	vec3 tint = base * (.735 + .50*r+.072*speckle);
	tint.gb *= .91+grain(floor(s)+9.1)*.19;
	tint *= 1.-.21*exp(-d*34.)+.17*exp(-abs(inset.y-gap-.012)*86.);
	vec3 mortar = brick ? vec3(.41,.273,.167) : base*(paving?.64:.38);
	return mix(mix(tint,mortar,joint),base,smoothstep(.025,.136,px));
}

void fragment() {
	float kind = UV.y;
	float glow = UV.x;
	float finish = kind<=1. ? kind : .04;
	vec3 col = COLOR.rgb;
	vec3 n = normalize(face);
	vec2 coord = abs(n.y)>.65 ? p.xz : vec2(dot(p.xz,vec2(n.z,-n.x)),p.y);
	vec2 footprint = fwidth(coord);
	float px = max(.001,max(footprint.x,footprint.y));
	vec3 light = vec3(1.,.552,.192)*glow*(.16+night*2.34);
	if (kind>1.5 && kind<4.5) {
		col = blocks(col,coord,kind,px);
		if (kind<2.5) {
			col *= .76+.24*smoothstep(.04,1.01,p.y);
			float sconce = abs(mod(p.x+4.,3.25)-1.625);
			float spill = .094/(.17+sconce*sconce+.27*pow(abs(p.y-1.94),2.));
			light += vec3(1.,.365,.078)*night*(.057+spill)*(1.-smoothstep(.24,.7,abs(p.z)));
		}
		if (kind>2.5 && kind<3.5 && p.y<.1) {
			float cover = (1.-smoothstep(2.84,4.4,p.z))*(1.-smoothstep(6.34,7.6,abs(p.x)));
			col *= 1.-.28*cover;
			light += vec3(.24,.087,.024)*night*cover;
		}
	} else if (kind>5.5 && kind<6.5) {
		col = texture(signs,UV2).rgb;
		light = col*vec3(1.,.77,.52)*(.21+night*glow);
	} else if (kind>6.5 && kind<7.5) {
		// Baked pools of light from the valance bulbs.
		col *= .94+.06*sin(19.*p.x+3.*p.z);
		light = col*vec3(.63,.235,.087)*night;
	} else if (kind>7.5 && kind<8.5) {
		col *= .93+.066*sin(p.y*47.+sin(coord.x*2.45)+sin(p.y*12.));
	}
	float exposure = smoothstep(.47,.97,n.y);
	if (p.z<3.41 && p.y<2.82 && abs(p.x)<6.7) exposure = 0.;
	ALBEDO = mix(col,vec3(.85,.838,.805),weather_snow*exposure*.867);
	EMISSION = light;
	ROUGHNESS = .872-.397*finish-.21*weather_wetness*exposure;
	SPECULAR = .17+.305*finish;
}
