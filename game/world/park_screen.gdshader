shader_type spatial;
render_mode unshaded, cull_back;
// Original quiet sports animation; no external video or network dependency.
void fragment() {
 vec2 uv=UV;
 vec3 field=mix(vec3(.09,.28,.19),vec3(.13,.36,.24),step(.5,fract(uv.x*10.0)));
 float border=step(.04,uv.x)*step(uv.x,.96)*step(.08,uv.y)*step(uv.y,.92);
 float edge=step(.945,uv.x)+step(uv.x,.055)+step(.905,uv.y)+step(uv.y,.095);
 float middle=1.0-smoothstep(.002,.006,abs(uv.x-.5));
 float ring=1.0-smoothstep(.002,.007,abs(length((uv-.5)*vec2(1.0,.5625))-.09));
 vec2 ball=vec2(.5+.32*sin(TIME*.29),.5+.23*sin(TIME*.41));
 float dot=1.0-smoothstep(.007,.012,length((uv-ball)*vec2(1.0,.5625)));
 ALBEDO=mix(vec3(.025,.065,.06),field,border);
 ALBEDO=mix(ALBEDO,vec3(.78,.85,.7),clamp(max(max(edge*border,middle),ring),0.0,.7));
 ALBEDO=mix(ALBEDO,vec3(1.0,.91,.67),dot);
}
