shader_type spatial;
render_mode cull_disabled;
#include "res://world/paving.gdshaderinc"
void fragment(){
 // Running-bond brick, pale stone edge bands and transverse event-street bands.
 vec2 p=UV;
 vec2 pixel=fwidth(p);
 float border=band_aa(abs(p.y),4.0,4.18,pixel.y);
 float cross_band=dashes_aa(p.x,.32,22.0,pixel.x);
 vec2 size=vec2(.29,.14);
 vec2 aa=pixel/size;
 vec3 bond=bond_joints(p/size,aa,vec2(.028,.045));
 // The original street alternates two rows. Keep each brick's old tint.
 vec2 id=bond.xy-vec2(floor(bond.y*.5),0.0);
 float variation=fract(sin(dot(id,vec2(12.9898,78.233)))*43758.5453);
 vec3 brick=mix(vec3(.37,.22,.16),vec3(.58,.36,.25),variation);
 vec3 col=mix(brick,vec3(.34,.30,.25),bond.z);
 float fade=1.0-smoothstep(.3,.85,max(aa.x,aa.y));
 col=mix(vec3(.47,.30,.22),col,fade);
 ALBEDO=mix(col,vec3(.63,.60,.52),mix(border,1.0,cross_band));
 ROUGHNESS=.94;
}
