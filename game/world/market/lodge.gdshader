// Grand Bohemian. One vertex-painted facade & skyline draw, warm rooms after dark.
// UV.y tags glass (2), coursed stone (3), shingle siding (4), pitched roof
// shingles (5), or the finish of rail and trim. UV.x carries a per-room light
// so entire rows do not blink.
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
	vec3 nn=normalize(n);
	vec2 p=vec2(abs(nn.x)>abs(nn.z) ? w.z:w.x,w.y);
	vec2 dx=max(fwidth(p),vec2(.001));
	float layer=UV.y;
	float gloss=.1+.35*min(1.,layer);
	vec3 light=vec3(0.);
	if(layer>4.5){
		// Weathered architectural cedar/slate roof shingles along each pitched slope.
		float hlen=length(nn.xz);
		vec2 rp;
		if(hlen>.08){
			vec2 horiz=vec2(-nn.z,nn.x)/hlen;
			rp=vec2(dot(w.xz,horiz),w.y/max(.36,hlen));
		}else{
			rp=w.xz;
		}
		vec2 rdx=max(fwidth(rp),vec2(.001));
		vec2 cell=vec2(.56,.34);
		float row=floor(rp.y/cell.y);
		rp.x+=cell.x*(.5*mod(row,2.)+.22*block(vec2(row,1.37)));
		vec2 unit=rp/cell;
		vec2 border=(.5-abs(fract(unit)-.5))*cell;
		float grain=block(floor(unit));
		float lod=1.-smoothstep(.045,.22,max(rdx.x,rdx.y));
		float joint_x=1.-smoothstep(.0,.020+rdx.x*.3,border.x);
		float joint_y=1.-smoothstep(.0,.028+rdx.y*.3,border.y);
		col*=1.+(grain-.5)*.30*lod;
		col=mix(col,col*.54,lod*max(joint_x*.58,joint_y));
		col*=1.-.15*lod*pow(fract(unit.y),3.);
		gloss=.05;
	}else if(layer>2.5){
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
		float edge=1.-abs(dot(toward,nn));
		float sky=.09+.25*smoothstep(-.25,.6,-toward.y)+.31*edge;
		col=mix(col,vec3(.57,.74,.77),sky*(1.-night));
		float room=smoothstep(.03,.61,night)*UV.x;
		col*=1.-.59*night;
		light=vec3(1.,.515,.177)*room*.87;
	}else{
		light=vec3(1.,.56,.218)*UV.x*(.13+night*2.5);
	}
	ALBEDO=mix(col,vec3(.85,.84,.8),smoothstep(.56,.97,nn.y)*weather_snow);
	SPECULAR=.21+.28*gloss;
	ROUGHNESS=.89-.71*gloss;
	EMISSION=light;
}
