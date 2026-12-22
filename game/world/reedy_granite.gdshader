// Greenville's split granite ledges and their grassy banks. One opaque pass
// for the rock, its wet line, the Terrain3D lawn and weather-driven snow.
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
global uniform float weather_snow;
uniform bool use_lawn = false;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lawn_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 lawn_tint = vec3(1.0);
varying vec3 p;
varying vec3 wp;

float grain(vec2 v) {
	vec3 q = fract(vec3(v.xyx)*vec3(.11369,.13787,.09987));
	q += dot(q,q.yzx+19.19);
	return fract((q.x+q.z)*q.y);
}
float cloud(vec2 v) {
	vec2 i=floor(v), f=fract(v);
	f = f*f*(3.-2.*f);
	return mix(mix(grain(i),grain(i+vec2(1,0)),f.x),
		mix(grain(i+vec2(0,1)),grain(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	p=VERTEX;
	wp=(MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
void fragment() {
	vec3 n=normalize((INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz);
	float up=clamp(n.y,0.,1.);
	vec2 st=p.xz+vec2(.8,.45)*p.y;
	float large=cloud(st*.87);
	float small=cloud(st*4.1);
	float edge=cloud(st*1.74+large*vec2(.47,.09));
	float s=large*.54+edge*.28+small*.18;
	// Broad upper faces weather tan. The vertical faces under an overhang
	// stay darker and catch spray from the lips of the three cascades.
	float line=p.z<4.? -10.14+.021*p.z : mix(-10.06,-5.14,smoothstep(4.,25.,p.z));
	float wet=1.-smoothstep(.03,.88,p.y-line+.17*(s-.55));
	float slope=smoothstep(.18,.9,up);
	vec3 plane=mix(vec3(.121,.073,.052),vec3(.369,.242,.155),smoothstep(.19,.84,s));
	vec3 rock=mix(vec3(.072,.052,.046),plane,.22+.78*slope);
	float fissure=abs(fract(dot(p,vec3(.105,1.57,.173))+.14*small+.17*large)-.5);
	rock*=1.-(.15+.24*(1.-slope))*(1.-smoothstep(.0,.044,fissure));
	rock += vec3(.052,.046,.035)*smoothstep(.66,.86,small)*edge;
	float moss=smoothstep(.57,.76,cloud(st*.73+12.)*.67+.33*small);
	rock=mix(rock,vec3(.103,.157,.039),moss*wet*(1.-.55*slope));
	rock*=1.-wet*(.44-.14*slope);
	float grass=0.;
	if(use_lawn) {
		vec3 base=texture(atlas,UV).rgb;
		grass=smoothstep(.008,.044,base.g-max(base.r,base.b))*smoothstep(.34,.81,up);
		vec3 turf=texture(lawn_tex,wp.xz*.08).rgb*lawn_tint;
		rock=mix(rock,turf*mix(.83,1.08,large),grass);
	}
	float dust=clamp(weather_snow,0.,1.)*smoothstep(.26,.8,up)*(.70+.26*large);
	ALBEDO=mix(rock,vec3(.9,.92,.96),dust);
	ROUGHNESS=mix(.89,.42,wet*(1.-grass)*(1.-dust));
	SPECULAR=.23;
}
