// Petals, leaves and the mass of the planting share an opaque pass.
// UV.x weights the breeze. UV.y distinguishes the big leaf clusters.
shader_type spatial;
render_mode cull_disabled;
global uniform vec2 interact_wind;
global uniform float weather_snow;
global uniform float weather_wetness;
varying vec3 rest;
varying vec3 flowers;
vec4 hash4(vec4 p) {
	p=fract(p*.1031);
	p*=p+33.33;
	return fract(p*(p+p));
}
float dapple(vec3 p) {
	vec3 i=floor(p);
	vec3 u=fract(p);
	u=u*u*(3.-2.*u);
	vec4 a=dot(i,vec3(1.,37.,113.))+vec4(0.,1.,37.,38.);
	vec4 t=mix(hash4(a),hash4(a+113.),u.z);
	vec2 row=mix(t.xz,t.yw,u.x);
	return mix(row.x,row.y,u.y);
}
void vertex() {
	rest=VERTEX;
	flowers=vec3(0.);
	if (UV.y>1.5) {
		if (UV.y<2.5) flowers=vec3(.957,.066,.13);
		else if (UV.y<3.5) flowers=vec3(.96,.269,.411);
		else if (UV.y<4.5) flowers=vec3(.984,.939,.71);
		else if (UV.y<5.5) flowers=vec3(.993,.543,.053);
		else if (UV.y<6.5) flowers=vec3(.48,.292,.871);
		else flowers=vec3(.965,.218,.076);
	}
	vec2 x=VERTEX.xz;
	float gust=sin(dot(x,vec2(.423,.172))+TIME*1.54)+.36*sin(dot(x,vec2(.736,-.41))+TIME*2.47);
	VERTEX.xz+=UV.x*(vec2(.057,.023)+clamp(interact_wind,vec2(-1.),vec2(1.))*.034)*gust;
}
void fragment() {
	vec3 c=COLOR.rgb;
	float up=(INV_VIEW_MATRIX*vec4(NORMAL,0.)).y;
	if(UV.y>.5) {
		// Overlapping scales of colour give the impression of individual
		// leaves at arm's length. The pattern stays put in the wind.
		vec3 p=rest*vec3(8.7,10.66,8.3);
		float near=1.-smoothstep(.24,1.25,length(fwidth(p)));
		float cluster=dapple(p*.49);
		float leaf=dapple(p*1.63);
		c*=1.+near*((cluster-.5)*.298+(leaf-.5)*.37);
		c+=vec3(.056,.075,.021)*near*leaf*max(up+.28,0.);
		if(UV.y>1.5) {
			float dotting=smoothstep(.65,.78,leaf*.641+cluster*.359);
			float bloom=dotting*smoothstep(-.28,.62,up)*(.24+.76*near);
			c=mix(c,flowers,bloom);
		}
		c*=.96+.16*up;
	}
	c*=1.-weather_wetness*.136;
	c=mix(c,vec3(.817,.843,.834),weather_snow*(.33+.51*smoothstep(-.31,.83,up)));
	if(OUTPUT_IS_SRGB) c=sqrt(max(c,vec3(0.)));
	ALBEDO=c;
	ROUGHNESS=.868-weather_wetness*.16;
	SPECULAR=.143;
	BACKLIGHT=c*.34;
	RIM=.194;
	RIM_TINT=.817;
}
