shader_type spatial;
uniform float night:hint_range(0.0,1.0)=0.0;
varying vec3 tag;
void vertex(){tag=COLOR.rgb;}
void fragment(){
 vec2 p=UV*vec2(14.0,6.0);
 vec2 cell=fract(p)-.5;
 float dots=1.0-smoothstep(.17,.24,length(cell*vec2(1.0,.8)));
 float weave=1.0-smoothstep(.09,.15,abs(sin(p.x*3.14159+p.y*2.8)));
 float pattern=mix(dots,weave,step(.5,fract(tag.g*3.0)));
 vec3 light=.55+.45*cos(vec3(0.0,2.1,4.2)+tag.r*6.28+tag.g*5.0+TIME*.20);
 ALBEDO=mix(vec3(.43,.48,.47),vec3(.10,.15,.15),pattern);
 METALLIC=.75; ROUGHNESS=.3;
 EMISSION=light*pattern*night*2.8;
}
