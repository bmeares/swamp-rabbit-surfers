shader_type spatial;
render_mode cull_disabled;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 vec2 p=vec2(dot(world.xz,vec2(.936,.352)),dot(world.xz,vec2(.352,-.936)));
 vec2 grid=vec2(p.x/.16+mod(floor(p.y/.72),2.0)*.5,p.y/.72);
 vec2 cell=fract(grid); vec2 aa=max(fwidth(grid),vec2(.002));
 float face=smoothstep(.018,.018+aa.x,cell.x)*smoothstep(.009,.009+aa.y,cell.y);
 float stripe=step(1.1,mod(p.x+55.0,14.0));
 vec3 slab=mix(vec3(.17,.19,.19),vec3(.65,.65,.60),stripe);
 float check=mod(floor(p.x/.48)+floor(p.y/.48),2.0);
 if(world.x>100.0 && world.z < -164.0) slab=mix(vec3(.29,.31,.31),vec3(.71,.70,.65),check);
 ALBEDO=mix(slab*.77,slab,face);
 ROUGHNESS=.91;
}
