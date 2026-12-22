// Café yard. Keep the stone flecks in metres across pad boundaries.
// UV.x selects asphalt, gravel, mulch, or the concrete café walk.
shader_type spatial;
render_mode cull_disabled;
global uniform float weather_wetness;
global uniform float weather_snow;
varying vec2 yard;

float chip(vec2 id) {
	vec3 p=fract(id.xyx*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float stain(vec2 at) {
	vec2 p=floor(at);
	vec2 f=fract(at);
	f=f*f*(3.0-2.0*f);
	return mix(mix(chip(p),chip(p+vec2(1.,0.)),f.x),
			   mix(chip(p+vec2(0.,1.)),chip(p+vec2(1.)),f.x),f.y);
}
void vertex() {
	yard=VERTEX.xz;
}
void fragment() {
	vec3 tint=COLOR.rgb;
	float material_id=round(UV.x);
	float damp=weather_wetness;
	if (material_id>0.) {
		bool walk=material_id==5.;
		bool bark=material_id==4.;
		bool lot=material_id<=2.;
		vec2 p=vec2(yard.x*.82+yard.y*.57,yard.y*.82-yard.x*.57);
		float wash=stain(p*.57)+.48*stain(p*2.3)-.74;
		tint*=1.+wash*(walk?.083:.19);
		vec2 gravel=p*(bark?vec2(6.,17.):vec2(lot||walk?13.:8.));
		vec2 pix=fwidth(gravel);
		float resolution=1.-smoothstep(.41,1.2,max(pix.x,pix.y));
		float grit=chip(floor(gravel));
		vec2 f=fract(gravel)-.5+.34*(vec2(grit,fract(grit*12.95))-.5);
		float mark=(1.-smoothstep(.02,.09,dot(f,f)))*resolution;
		tint*=1.+(grit-.495)*mark*(walk?.25:lot?.53:.82);
		tint+=vec3(.034,.022,.009)*max(0.,wash);
		// Lightly faded tire tracks along the two busiest aisles.
		if (lot) {
			float y=min(abs(yard.y+19.53),abs(yard.y-35.62));
			float tire=min(min(y,abs(yard.x+23.21)),abs(yard.x-18.7));
			tint*=1.-.064*(1.-smoothstep(.1,.62,abs(tire-.79)))*(.78+wash);
		}
		damp*=clamp(.89+wash*.64,.44,1.);
	}
	ALBEDO=mix(tint*(1.-.24*damp),vec3(.83,.82,.82),weather_snow*.79);
	ROUGHNESS=.954-.49*damp;
	SPECULAR=.23+.16*damp;
}
