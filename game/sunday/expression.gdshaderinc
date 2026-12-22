// Local coordinates in metres on the unscaled face. A printed design follows
// the cheeks as the head turns. Derivatives keep the fine lines clean on Deck.
float ink_mask(float d, float aa) {
	return 1.0-smoothstep(-aa,aa,d);
}
float oval(vec2 p, vec2 r, float aa) {
	return ink_mask((length(p/r)-1.)*min(r.x,r.y),aa);
}
vec3 expression(vec3 skin, vec2 xy, float front, float clock, float delight) {
	float id = floor(xy.x+.5)-2.;
	vec2 p = vec2(xy.x-id-2.,xy.y);
	vec2 q = vec2(abs(p.x),p.y);
	float aa = clamp(fwidth(p.y)*.68,.0013,.012);
	// 0 Mike, 1 Steve, 2 Shannon, 3 Mary, 4 Tina, 5 Knox, 6 Shanna,
	// 7 Cameron, 8 Ty, 9 Calin, 10-13 wardrobe, 14 Sunday cyclist.
	bool bearded = id==0. || id==13.;
	bool lashes = id==2. || id==3. || id==4. || id==6. || id==7. || id==14.;
	bool broad = id==1. || id==5. || id==8. || id==9. || bearded;
	float spread = id==6. ? .129 : (id==4. || id==8. ? .142 : .136);
	float contrast = 1. - smoothstep(.062,.26,skin.r);
	vec3 cocoa = mix(vec3(.039,.016,.021), vec3(.008,.003,.006),contrast);
	vec3 face = skin;
	// A soft flush with no raised discs or hard edges.
	vec2 blush = (q-vec2(.196,-.099))/vec2(.085,.043);
	face = mix(face,skin*vec3(1.03,.47,.48)+vec3(.053,.008,.012),
		exp(-dot(blush,blush))*(broad ? .36 : .65));
	if (id==3. || id==12. || id==14.) {
		float dots = min(length(q-vec2(.168,-.092)),min(length(q-vec2(.207,-.085)), length(q-vec2(.191,-.109))));
		face = mix(face,vec3(.24,.072,.037),.67*ink_mask(dots-.006,aa));
	}
	// Tiny, low contrast nose shadow beneath a rounded bridge.
	face *= vec3(1.)-vec3(.12,.25,.28)*oval(p+vec2(.0,.093),vec2(.021,.010),aa+.005);
	float cycle = mod(clock+.843*id,3.6+.17*mod(id,5.));
	float closed = clock<0. ? 0. : 1.-smoothstep(.017,.102,abs(cycle-.84));
	closed = max(closed,delight);
	float y = broad ? -.026 : -.037;
	vec2 e = q-vec2(spread,y);
	float h = mix(broad ? .042 : .051,.005,closed);
	float w = broad ? .032 : .033;
	e.y += closed*mix(1.,-1.,delight)*(.009-.013*pow(min(abs(e.x)/w,1.),2.));
	e.y += .0016*sin(id)*e.x/w;
	float eye = oval(e,vec2(w,h),aa);
	vec3 chocolate = mix(cocoa,mix(vec3(.148,.054,.026),vec3(.037,.014,.009),contrast),smoothstep(.004,.044,-e.y));
	face = mix(face,chocolate,eye);
	if (lashes) {
		float flick = abs(e.y-(.017+.48*(e.x-.026))) + max(0.,abs(e.x-.035)-.011);
		face = mix(face,cocoa,ink_mask(flick-.005,aa)*(1.-closed));
	}
	// A single pin of reflected sky in each eye.
	vec2 glint = vec2(p.x-sign(p.x)*spread+.009,e.y-.018);
	face = mix(face,vec3(1.,.935,.787),ink_mask(length(glint)-.009,aa)*(1.-closed)*eye);
	float u = (q.x-spread)/.057;
	float brow_height = (broad ? .093 : .109) + .006*cos(id) + p.x*.029*sin(id);
	float arch = q.y-y-brow_height+.012*u*u+.002*u;
	float brow = length(vec2(max(abs(u)-.79,0.)*.057,arch))-(broad ? .012 : .008);
	face = mix(face,mix(cocoa,skin,.092),ink_mask(brow,aa));
	if (id==9.) {
		float m = (q.x-.035)/.042;
		float moustache = length(vec2(m,(q.y+.115+.009*m)/.017));
		face = mix(face,cocoa,ink_mask((moustache-1.)*.017,aa));
	}
	// Ink smile. No teeth or floating lips. The ends taper into the cheeks.
	float half_width = id==8. || id==7. ? .078 : (id==1. || id==9. ? .052 : .064);
	float t = p.x/(half_width+.011*delight);
	float dip = id==8. || id==2. || id==5. ? .036 : .026;
	float mouth_y = id==9. ? -.178 : -.156;
	float arc = p.y-mouth_y-dip*t*t-.004*t*cos(id*1.5);
	float smile = length(vec2(max(abs(t)-.93,0.)*half_width,arc))-(.009-.003*min(abs(t),1.));
	if (bearded) {
		float edge = p.y+.185-.125*pow(min(q.x/.28,1.),2.);
		float beard = ink_mask(edge,.013)*smoothstep(.058,.117,length((p+vec2(.0,.158))*vec2(1.,1.63)));
		face = mix(face,vec3(.085,.036,.024),beard);
	}
	face = mix(face,mix(vec3(.108,.022,.026),vec3(.02,.004,.008),contrast),ink_mask(smile,aa));
	return mix(skin,face,front);
}
