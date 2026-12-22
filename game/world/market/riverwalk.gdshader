// South Main underpass. Concrete field, red brick ribbon and inlaid circle
// from D03. UV is ground distance along and across the pull-off in metres.
shader_type spatial;
render_mode cull_back;
global uniform float weather_wetness;

float fleck(vec2 p) {
	vec3 k=fract(vec3(p.xyx)*vec3(.1031,.117,.0973));
	k+=dot(k,k.yzx+31.7);
	return fract((k.x+k.y)*k.z);
}
float band(vec2 p, float aa) {
	vec2 unit=p/vec2(.107,.224);
	vec2 d=abs(fract(unit)-.5);
	float bevel=smoothstep(.003,.012+aa,min(.107*(.5-d.x),.224*(.5-d.y)));
	float tint=.86+fleck(floor(unit))*.21;
	return mix(.88,tint*bevel,1.-smoothstep(.016,.111,aa));
}
void fragment(){
	vec2 q=UV;
	float aa=clamp(length(fwidth(q)),.002,.16);
	float radius=length(q-vec2(-.52,.28));
	float edge=max(abs(q.x)-5.595,q.y-3.645);
	float score=abs(fract(q.x/2.8)-.5);
	float cut=1.-smoothstep(.001,.004+aa*.24,score);
	float grit=1.+(fleck(floor(q*54.))-.5)*.085*(1.-smoothstep(.013,.094,aa));
	vec3 cement=vec3(.575,.491,.383)*(grit-.119*cut);
	float circle=abs(radius-1.73);
	bool roundel=circle<.138;
	float trim=min(min(abs(edge),circle),abs(abs(q.x)-3.936));
	float mask=1.-smoothstep(.103-aa*.33,.117+aa*.33,trim);
	float along=roundel ? atan(q.y-.28,q.x+.52)*1.73 : (q.y-3.49>abs(q.x)-5.595 ? q.x : q.y);
	float red=band(vec2(along,trim),aa);
	vec3 brick=mix(vec3(.504,.375,.281),vec3(.382,.108,.051),red);
	vec3 col=mix(cement,brick,mask);
	float counter=length((q-vec2(-.74,2.59))*vec2(.724,1.53));
	float racks=length((q-vec2(2.4,2.29))*vec2(.492,1.1));
	col*=.765+.235*smoothstep(.163,1.09,min(counter,racks));
	ALBEDO=col*(1.-weather_wetness*.12);
	ROUGHNESS=.9-weather_wetness*.29;
	SPECULAR=.205;
}
