shader_type spatial;
render_mode cull_disabled;
varying vec3 local;
void vertex() { local = VERTEX; }
void fragment() {
 vec3 base = COLOR.rgb;
 bool roof = base.b > base.r;
 if (roof) {
  vec2 tile = vec2(local.z * 3.3 + mod(floor(local.x * 5.0),2.0)*.5,local.x*5.0);
  vec2 edge = abs(fract(tile)-.5);
  float joint = smoothstep(.45,.49,max(edge.x,edge.y));
  ALBEDO = base * mix(1.05,.48,joint);
 } else {
  float grain = sin(local.y*2.0+sin(local.x*28.0+local.z*7.0)*2.0)*.04 + sin(local.x*95.0+local.z*23.0)*.035;
  ALBEDO = base * (.9 + grain);
 }
 ROUGHNESS = .92;
}
