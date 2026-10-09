shader_type spatial;
render_mode cull_disabled;
uniform vec4 wall_color : source_color = vec4(.44,.24,.21,1.0);
uniform vec4 roof_color : source_color = vec4(.72,.70,.65,1.0);
varying vec3 world;
varying vec3 local_normal;
void vertex(){local_normal=NORMAL;world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 vec3 n=normalize(cross(dFdx(world),dFdy(world)));
 float along=abs(n.x)>abs(n.z)?world.z:world.x;
 vec2 metres=vec2(along,world.y-14.795);
 vec2 bay=fract(metres/vec2(3.0,3.3));
 vec2 d=abs(bay-.5);
 float pane=step(d.x,.24)*step(d.y,.29)*step(3.0,metres.y);
 float frame=step(d.x,.265)*step(d.y,.315)*step(3.0,metres.y);
 vec3 masonry=mix(wall_color.rgb,vec3(.85,.81,.72),frame);
 masonry=mix(masonry,vec3(.15,.23,.27),pane);
 ALBEDO = mix(masonry,roof_color.rgb,smoothstep(.4,.8,abs(local_normal.y)));
 ROUGHNESS=.88;
}
