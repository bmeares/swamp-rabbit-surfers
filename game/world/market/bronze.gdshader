// A shared opaque material for cast bronze, stone, the inset pavers and
// raised gold lettering. UV.x selects the cast and UV.y the polished edges.
shader_type spatial;
render_mode cull_disabled;
global uniform float weather_snow;
varying vec3 local;
varying float up;
void vertex() {
	local = VERTEX;
	up = (MODEL_NORMAL_MATRIX * NORMAL).y;
}
void fragment() {
	vec3 n = normalize(NORMAL);
	float wear = pow(1.0 - clamp(dot(n, VIEW), 0., 1.), 3.);
	float cast = UV.x;
	float patina = clamp((.38-up)*.49 + .11*sin(local.y*29.+local.x*17.),0.,.42)*cast;
	vec3 base = mix(COLOR.rgb,vec3(.049,.098,.08),patina);
	float glint = clamp(up*.54 + wear*.37,0.,1.)*cast;
	vec3 colour = mix(base,vec3(.385,.205,.075),glint*.345);
	float snow = smoothstep(.57,.981,up)*weather_snow;
	ALBEDO = mix(colour,vec3(.83,.82,.82),snow*.88);
	METALLIC = (cast*.46 + UV.y*.12)*(1.-snow);
	SPECULAR = .28 + UV.y*.44;
	ROUGHNESS = .814-.368*UV.y-.15*glint;
	EMISSION = (colour*.135 + vec3(.086,.061,.023)*wear)*cast*(1.-snow);
}
