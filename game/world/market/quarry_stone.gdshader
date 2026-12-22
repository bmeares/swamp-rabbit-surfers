// UV.y distinguishes the edge of cut stone, natural granite and the picnic weave.
// The same vertex pigments carry all the fieldstone and cast-iron silhouettes.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_wetness;
global uniform float weather_snow;
varying vec3 p;
varying vec3 face;
void vertex() {
	p = VERTEX;
	face = NORMAL;
}
float fleck(vec2 v) {
	vec3 q=fract(v.xyx*vec3(.11369,.13787,.09987));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.z)*q.y);
}
float drift(vec2 p0) {
	vec2 i=floor(p0),f=fract(p0);
	f=f*f*(3.-2.*f);
	return mix(mix(fleck(i),fleck(i+vec2(1,0)),f.x),
	           mix(fleck(i+vec2(0,1)),fleck(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	vec3 c=COLOR.rgb;
	float kind=UV.y;
	float light=UV.x;
	float polish=clamp(kind,0.,1.);
	float up=clamp(face.y,0.,1.);
	float wet=weather_wetness;
	vec2 st=p.xz+vec2(.57,.96)*p.y;
	float step_m=max(length(fwidth(st)),.001);
	float near=1.-smoothstep(.055,.25,step_m);
	if (kind>5.5) {
		// Warp and weft of the red checked picnic cloth.
		vec2 cloth=mat2(vec2(.949,.315),vec2(-.315,.949))*p.xz*5.22;
		vec2 w=abs(fract(cloth)-.5);
		vec2 line=smoothstep(vec2(.239-step_m),vec2(.262+step_m),w);
		float thread=(line.x+line.y)*.5;
		c=mix(vec3(.93,.776,.525),c,mix(.53,thread,near));
		polish=.02;
	} else if (kind>2.5) {
		float variance=drift(st*1.54);
		float grit=fleck(floor(st*37.));
		float fracture=drift(st*5.81);
		float streak=abs(fract(dot(p,vec3(.13,1.48,-.133))+.23*variance+.086*fracture)-.5);
		c*=.83+.27*variance+.084*fracture+near*(grit-.5)*.135;
		c*=1.-near*(.16-.091*up)*(1.-smoothstep(.018,.047,streak));
		if(kind<3.5) {
			// Fieldstone with damp pockets sheltered by the ledge.
			float moss=smoothstep(.51,.805,.72*variance+.28*fracture);
			c=mix(c,vec3(.113,.182,.045)*(.76+fracture*.39),moss*(.36+.625*up));
			wet=max(wet,light);
		} else if (kind>4.5) {
			// Joints continue around the abutments, beneath the coping.
			vec2 d=vec2(abs(face.x)>abs(face.z)?p.z:p.x,p.y)/vec2(.61,.235);
			d.x+=fleck(vec2(floor(d.y),.3))*1.36;
			vec2 v=(.5-abs(fract(d)-.5))*vec2(.61,.235);
			c*=1.+near*(fleck(floor(d))-.5)*.29;
			c*=1.-near*.26*(1.-smoothstep(.002,.016+step_m*.25,min(v.x,v.y)));
		}
		polish=.05;
		light=0.;
	}
	float snow=weather_snow*smoothstep(.44,.89,up);
	c=mix(c*(1.-.164*wet),vec3(.89,.866,.845),snow*.86);
	ALBEDO=OUTPUT_IS_SRGB?sqrt(max(c,vec3(0.))):c;
	ROUGHNESS=.913-.425*polish-.289*wet;
	SPECULAR=.173+.25*polish+.15*wet;
	EMISSION=vec3(1.,.594,.228)*light*(.069+night*2.73);
}
