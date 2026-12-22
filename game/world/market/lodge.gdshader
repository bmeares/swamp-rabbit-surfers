// Grand Bohemian. One vertex-painted facade draw, warm rooms after dark.
// UV.y tags glass (2), coursed stone (3), shingle siding (4), or the finish
// of rail and trim. UV.x carries a per-room light so entire rows do not blink.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
varying vec3 w;
varying vec3 n;
void vertex(){
	w = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	n = MODEL_NORMAL_MATRIX*NORMAL;
}
float block(vec2 p){
	vec3 k=fract(vec3(p.xyx)*vec3(.1031,.117,.0973));
	k+=dot(k,k.yzx+31.7);
	return fract((k.x+k.y)*k.z);
}
void fragment(){
	vec3 col=COLOR.rgb;
	vec2 p=vec2(abs(n.x)>abs(n.z) ? w.z:w.x,w.y);
	vec2 dx=max(fwidth(p),vec2(.001));
	float layer=UV.y;
	float gloss=.1+.35*min(1.,layer);
	vec3 light=vec3(0.);
	if(layer>2.5){
		bool wood=layer>3.5;
		vec2 cell=wood?vec2(1.27,.234):vec2(.64,.269);
		float row=floor(p.y/cell.y);
		p.x+=cell.x*block(vec2(row,.47));
		vec2 unit=p/cell;
		vec2 border=(.5-abs(fract(unit)-.5))*cell;
		float grain=block(floor(unit));
		float mortar=min(border.x,border.y);
		float lod=1.-smoothstep(.041,.19,max(dx.x,dx.y));
		float joint=1.-smoothstep(.0,.022+dx.x*.27,mortar);
		col*=1.+(grain-.5)*.26*lod;
		col=mix(col,wood?col*.48:col*.72,lod*joint);
		col*=1.-.11*lod*pow(fract(unit.y),4.);
		gloss=.02;
	}else if(layer>1.5){
		gloss=.82;
		vec3 toward=normalize(CAMERA_POSITION_WORLD-w);
		float edge=1.-abs(dot(toward,n));
		float sky=.09+.25*smoothstep(-.25,.6,-toward.y)+.31*edge;
		col=mix(col,vec3(.57,.74,.77),sky*(1.-night));
		float room=smoothstep(.03,.61,night)*UV.x;
		col*=1.-.59*night;
		light=vec3(1.,.515,.177)*room*.87;
	}else{
		light=vec3(1.,.56,.218)*UV.x*(.13+night*2.5);
	}
	ALBEDO=mix(col,vec3(.85,.84,.8),smoothstep(.56,.97,n.y)*weather_snow);
	SPECULAR=.21+.28*gloss;
	ROUGHNESS=.89-.71*gloss;
	EMISSION=light;
}
