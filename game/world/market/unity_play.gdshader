// The equipment atlas in assets-src/geometry.py has 16 material swatches.
// Keep the authored mounds, timber structures, nets and accessible swings.
// Refinish them to match the bright green slides beside the central walk.
shader_type spatial;
render_mode cull_disabled;
global uniform float weather_snow;
uniform bool splash = false;
varying vec3 local;
varying vec3 pigment;
varying float polish;
varying float grain;

float turf(vec2 p){
	vec2 a=(p+vec2(5.,0.))/vec2(5.8,6.5);
	vec2 b=(p-vec2(7.,4.))/vec2(4.5,5.);
	float slope=3.7*exp(-dot(a,a))+2.25*exp(-dot(b,b));
	vec2 edge=vec2(18.,14.)-abs(p);
	return slope*clamp(min(edge.x,edge.y)/3.,0.,1.);
}
void vertex(){
	local=VERTEX;
	int tile=int(floor(UV.x*4.))+int(floor(UV.y*4.))*4;
	polish=.25;
	grain=0.;
	pigment=vec3(.19,.225,.17);
	if(splash){
		if(tile==5){
			pigment=vec3(.58,.554,.415);
			polish=.63;
			grain=.33;
		}else if(tile==7){
			float blend=.5+.5*cos(VERTEX.x*1.25+VERTEX.z*.6);
			pigment=mix(vec3(.34,.29,.246),vec3(.66,.57,.44),blend);
			grain=.56;
		}else{
			pigment=tile==3?vec3(.16,.19,.19):vec3(.073,.082,.07);
			polish=.94;
		}
	}else{
		float h=turf(local.xz);
		float foot=local.y-h;
		bool ground=abs(foot)<.018;
		if(ground){
			// Lift only the thin turf skin out of the underlying terrain.
			VERTEX.y+=.039;
			float slope=smoothstep(.3,2.98,h);
			pigment=mix(vec3(.16,.39,.061),vec3(.265,.54,.094),slope);
			if(tile==14){pigment=mix(vec3(.019,.185,.328),vec3(.041,.337,.513),smoothstep(-16.,-5.,local.x));}
			grain=.63;
		}else if(tile==14||tile==6){
			float light=.56+.44*sin(local.x*5.+local.y*.9+local.z*3.);
			pigment=mix(vec3(.23,.095,.033),vec3(.57,.312,.147),light);
			if(local.y>(local.x>3.?5.09:6.54)){
				pigment=vec3(.546,.294,.105);
				grain=.34;
			}
		}else if(tile==9){
			float shoulder=smoothstep(.94,2.,local.y);
			pigment=mix(vec3(.133,.348,.063),vec3(.233,.539,.057),shoulder);
			if(local.x>-3.&&local.x<3.)pigment=vec3(.25,.52,.074);
			if(local.z>9.||local.x<-8.)pigment=vec3(.071,.339,.532);
			polish=.78;
		}else if(tile==0){
			pigment=local.y>2.?vec3(.028,.161,.074):vec3(.65,.274,.073);
			polish=.58;
		}else if(tile==2){
			pigment=vec3(.10,.077,.052);
		}else if(tile==3){
			pigment=vec3(.097,.165,.137);
			polish=.8;
		}else if(tile==7){
			pigment=vec3(.852,.711,.458);
		}else if(tile==13||tile==10){
			pigment=tile==13?vec3(.69,.11,.039):vec3(.961,.589,.135);
		}
	}
}
void fragment(){
	vec3 v=fract(vec3(local.xzx*25.)*vec3(.1031,.112,.08));
	v+=dot(v,v.yzx+33.42);
	float mottling=fract((v.x+v.y)*v.z)-.5;
	float edge=1.-smoothstep(.05,.19,length(fwidth(local)));
	vec3 paint=pigment*(1.+.26*mottling*grain*edge);
	vec3 up=NORMAL*mat3(VIEW_MATRIX);
	ALBEDO=mix(paint,vec3(.876,.871,.75),.8*weather_snow*smoothstep(.38,.83,up.y));
	ROUGHNESS=.92-.67*polish;
	SPECULAR=.18+.39*polish;
}
