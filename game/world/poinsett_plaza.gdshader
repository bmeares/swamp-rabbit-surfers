shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
varying vec3 local_p;
varying float up;

void vertex() {
	local_p = VERTEX;
	up = abs(NORMAL.y);
}

float line_at(vec2 p, float thickness) {
	vec2 d = abs(fract(p+.5)-.5);
	vec2 aa = max(fwidth(p)*.6,vec2(.0001));
	vec2 s = 1.-smoothstep(vec2(thickness)-aa,vec2(thickness)+aa,d);
	return max(s.x,s.y);
}

void fragment() {
	vec3 paint = COLOR.rgb;
	ROUGHNESS = .81;
	if (COLOR.a < .16) {
		// Light granite pavers and radial tree wells occupy the same grid.
		vec2 p = local_p.xz - vec2(5.54,10.1);
		vec2 slab = p/vec2(.59,.38);
		float shade = fract(dot(floor(slab),vec2(.137,.541)));
		paint *= .927 + shade*.119;
		float band = line_at(p/vec2(2.36,2.28),.061);
		paint = mix(paint,vec3(.295,.304,.316),band);
		paint *= 1. - .245*line_at(slab,.012) * (1.-smoothstep(.12,.4,length(fwidth(slab))));
		paint = mix(paint,vec3(.868,.876,.9),weather_snow*.85);
	} else if (COLOR.a < .28) {
		vec2 q = UV-.5;
		float angle = dot(q,q) > .000001 ? atan(q.y,q.x) : 0.;
		float ribs = line_at(vec2(length(q)*13.5,angle*7.64),.148);
		paint *= .45+smoothstep(.21,.29,(length(q)*1.5))*ribs*1.11;
		ROUGHNESS = .48;
	} else if (COLOR.a < .43) {
		float shine = .5+.5*sin(TIME*11.+local_p.y*43.);
		paint += vec3(.34*shine);
		EMISSION = paint*.12;
		ROUGHNESS = .17;
	} else if (COLOR.a < .62) {
		vec3 reflection = reflect(-VIEW,NORMAL);
		float horizon = smoothstep(-.2,.5,(INV_VIEW_MATRIX * vec4(reflection,0.)).y);
		paint *= mix(vec3(.62,.66,.59),vec3(.99,1.,1.08),horizon);
		METALLIC = .46;
		ROUGHNESS = .3;
	} else if (COLOR.a < .83) {
		EMISSION = paint*(night*3.25);
	} else {
		if (COLOR.a < .95) {
			// Small flecks on the boxwood fade into the solid crown at a distance.
			vec3 p = local_p*23.;
			vec3 h = fract(floor(p)*vec3(.1031,.1030,.0973));
			h += dot(h,h.yxz+33.33);
			float fleck = fract((h.x+h.y)*h.z)-.5;
			paint *= 1.+.49*fleck*(1.-smoothstep(.42,1.5,length(fwidth(p))));
		}
		paint = mix(paint,vec3(.833,.856,.86),weather_snow*up*.75);
	}
	ALBEDO = paint;
}
