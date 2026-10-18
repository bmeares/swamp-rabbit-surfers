shader_type spatial;
render_mode cull_disabled;
void fragment(){
 // Running-bond brick, pale stone edge bands and transverse event-street bands.
 vec2 p=UV;
 bool border=abs(p.y)>4.0 && abs(p.y)<4.18;
 bool cross_band=mod(p.x,22.0)<.32;
 float row=floor(p.y/.14);
 vec2 cells=vec2(p.x/.29+mod(row,2.0)*.5,p.y/.14);
 vec2 cell=fract(cells);
 vec2 aa=max(fwidth(cells),vec2(.002));
 float face=smoothstep(.028,.028+aa.x,cell.x)*smoothstep(.045,.045+aa.y,cell.y);
 float variation=fract(sin(dot(floor(cells),vec2(12.9898,78.233)))*43758.5453);
 vec3 brick=mix(vec3(.37,.22,.16),vec3(.58,.36,.25),variation);
 vec3 col=mix(vec3(.34,.30,.25),brick,face);
 float fade=1.0-smoothstep(.3,.85,max(aa.x,aa.y));
 col=mix(vec3(.47,.30,.22),col,fade);
 ALBEDO=border || cross_band ? vec3(.63,.60,.52) : col;
 ROUGHNESS=.94;
}
