// One opaque pass. UV travels from bank to bank and downstream. UV2.x
// selects quiet water, free fall or droplets. No screen or depth samples.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
varying vec3 p;
float grain(vec2 v) {
	vec3 q=fract(v.xyx*vec3(.11369,.13787,.09987));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.z)*q.y);
}
float current(vec2 x) {
	vec2 i=floor(x),t=fract(x);
	t=t*t*(3.-2.*t);
	return mix(mix(grain(i),grain(i+vec2(1,0)),t.x),
	           mix(grain(i+vec2(0,1)),grain(i+vec2(1,1)),t.x),t.y);
}
void vertex() {
	if(UV2.x>1.5) {
		float t=fract(UV.y+TIME*(.93+UV.x));
		VERTEX.y+=t*(1.-t)*UV2.y;
		VERTEX.z+=t*.355;
	}
	p=VERTEX;
}
void fragment() {
	vec3 tint;
	float gleam=0.;
	float foam=0.;
	if(UV2.x>1.5) {
		tint=vec3(.768,.924,.92);
		foam=1.;
	} else if(UV2.x>.5) {
		float t=UV.y;
		// The fall accelerates between shelves. Short, overlapping wisps
		// break apart as they reach the pool, catching light at the ridge.
		float fall=t*(2.92-.927*t)-TIME*1.493;
		float eddy=current(vec2(p.x*3.38,fall*2.47));
		float x=p.x+.093*(eddy-.5)+.043*sin(fall*8.+p.x*5.);
		float stria=current(vec2(x*10.,fall*3.28));
		float stream=current(vec2(x*3.25,fall*1.18));
		float fleck=current(vec2(x*21.,fall*7.67));
		float lip=1.-smoothstep(.0,.153,t);
		float plunge=smoothstep(.675,.98,t);
		float curl=1.-smoothstep(.01,.097,abs(t-.471+(eddy-.5)*.19));
		float white=.327*stria+.36*stream+.192*fleck+.121*eddy;
		foam=smoothstep(.294,.77,white+.097*curl+.123*lip+.21*plunge);
		gleam=smoothstep(.692,.916,fleck)*smoothstep(.537,.727,white+.11*curl+.079*plunge);
		tint=mix(vec3(.026,.237,.262),vec3(.833,.977,.949),foam);
		tint*=.89+.11*smoothstep(0.,.105,min(UV.x,1.-UV.x));
	} else {
		float edge=abs(UV.x*2.-1.);
		vec2 r=p.xz-vec2(0.,-.38)*TIME;
		float ripple=current(r*vec2(1.28,3.48));
		float wave=current(r*.823+vec2(.04,TIME*.19));
		float silver=current(r*vec2(3.31,11.)-vec2(0.,TIME*.73));
		float fresnel=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),3.);
		tint=mix(vec3(.021,.124,.135),vec3(.152,.383,.298),wave*.62+edge*.38);
		tint+=vec3(.068,.149,.17)*(fresnel*.8+.51*ripple);
		vec2 impact=(p.xz-vec2(.82,-40.71))*vec2(.54,.95);
		float radius=length(impact);
		float broken=mix(wave,silver,.79);
		float boil=1.-smoothstep(.76,2.48,radius+.75*(broken-.5));
		float ring=abs(fract(radius*.71+.33*ripple-TIME*.58)-.5);
		float swirl=(1.-smoothstep(.0,.063,ring))*(1.-smoothstep(1.5,4.46,radius));
		foam=(boil*(.51+.46*silver)+.56*swirl)*smoothstep(-42.49,-41.18,p.z);
		foam+=smoothstep(.925,1.,edge)*smoothstep(.41,.85,silver)*.56;
		foam+=.21*(1.-smoothstep(.018,.07,abs(ripple-.63)))*smoothstep(.57,.79,broken);
		gleam=smoothstep(.865,.973,silver)*smoothstep(.53,.861,wave);
		foam=clamp(foam,0.,1.);
		tint=mix(tint,vec3(.802,.955,.901),foam);
	}
	ALBEDO=OUTPUT_IS_SRGB?mix(tint,sqrt(tint),.59):tint;
	ROUGHNESS=mix(.345,.68,foam);
	SPECULAR=.284;
	EMISSION=(tint*foam*.176+vec3(1.,.94,.77)*gleam*.97)*(1.-night);
}
