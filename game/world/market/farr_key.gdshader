// The same key is instanced eight times. The floor tile stays flush and
// the suspended chimes swing in time with their own note.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
varying vec3 pigment;
varying float pulse;
void vertex(){
	float t=INSTANCE_CUSTOM.x;
	float ring = (1.-t)*(1.-t);
	float hit = sin(min(1.,t*3.4)*3.14159);
	pulse=ring;
	if(UV.x>0.5){
		VERTEX.z += .115*ring*sin(t*19.)*max(0.,2.25-VERTEX.y);
	} else {
		VERTEX.y += .04*hit;
	}
	pigment = mix(vec3(.93,.80,.59),COLOR.rgb,UV.y);
}
void fragment(){
	ALBEDO = mix(pigment,vec3(.96,.88,.74),pulse*.56+weather_snow*.2);
	ROUGHNESS = mix(.78,.32,UV.x);
	METALLIC = UV.x*.25;
	EMISSION = pigment*(.14*night+1.03*pulse);
}
