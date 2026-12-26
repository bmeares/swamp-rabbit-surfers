shader_type spatial;
render_mode cull_disabled;
#include "res://world/paving.gdshaderinc"
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 vec2 p=vec2(dot(world.xz,vec2(.936,.352)),dot(world.xz,vec2(.352,-.936)));
 vec2 aa=fwidth(p);
 vec2 size=vec2(.16,.72);
 float joint=bond_joints(p/size,aa/size,vec2(.018,.009)).z;
 float stripe=1.0-dashes_aa(p.x+55.0,1.1,14.0,aa.x);
 vec3 slab=mix(vec3(.17,.19,.19),vec3(.65,.65,.60),stripe);
 if(world.x>100.0 && world.z < -164.0) {
  float column=dashes_aa(p.x,.48,.96,aa.x);
  float row=dashes_aa(p.y,.48,.96,aa.y);
  slab=mix(vec3(.29,.31,.31),vec3(.71,.70,.65),mix(column,1.0-column,row));
 }
 ALBEDO=slab*(1.0-.23*joint);
 ROUGHNESS=.91;
}
