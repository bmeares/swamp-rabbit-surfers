shader_type spatial;
render_mode cull_disabled;  // b47 GEOMETRY: hero skin walls wound inward were culled from the street (the massing showed)
varying vec3 world;
varying vec3 tint;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;tint=COLOR.rgb;}
void fragment(){
 vec3 n=normalize(cross(dFdx(world),dFdy(world)));
 float along=abs(n.x)>abs(n.z)?world.z:world.x;
 vec2 p=vec2(along,world.y);
 vec3 col=tint;
 // Facade vertices preserve the authored glass/stone/brick colours. Cool blue
 // panes get a reflective finish; mortar stays on warm masonry only.
 bool glass=tint.b>tint.r+.035 && tint.g>tint.r+.02;
 bool brick=tint.r>tint.g*1.25 && tint.r>tint.b*1.2;
 if(brick){
  float row=floor(p.y/.075);
  vec2 cell=fract(vec2(p.x/.23+mod(row,2.0)*.5,p.y/.075));
  vec2 aa=max(fwidth(vec2(p.x/.23,p.y/.075)),vec2(.001));
  float body=smoothstep(.025,.025+aa.x,cell.x)*smoothstep(.045,.045+aa.y,cell.y);
  vec3 mortar=vec3(.57,.50,.43);
  float detail=1.0-smoothstep(.35,.85,max(aa.x,aa.y));
  col=mix(mix(tint,mortar,.10),mix(mortar,tint,body),detail);
 }else if(!glass && min(tint.r,min(tint.g,tint.b))>.55){
  vec2 cell=fract(p/vec2(1.2,.45));
  vec2 aa=max(fwidth(p/vec2(1.2,.45)),vec2(.001));
  float body=smoothstep(.005,.005+aa.x,cell.x)*smoothstep(.008,.008+aa.y,cell.y);
  float detail=1.0-smoothstep(.35,.85,max(aa.x,aa.y));
  col*=mix(.98,mix(.87,1.0,body),detail);
 }
 ALBEDO=col;
 ROUGHNESS=glass ? .26 : .88;
 SPECULAR=glass ? .65 : .28;
}
