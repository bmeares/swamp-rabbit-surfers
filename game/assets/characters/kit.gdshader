// b40 CHAR: the stylised low-poly character kit (blender/characters/build_kit.py). One shared material for every
// kit body; the per-person colours are instance uniforms, so a resident is one draw call (content.gd merges the
// chosen parts into one skinned mesh).
// COLOR = authored albedo; UV.x * 8 = tint channel (0 none, 1 outfit, 2 skin, 3 hair, 4 accent); UV.y = baked shade.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

instance uniform vec4 outfit_tint : source_color = vec4(1.0);
instance uniform float outfit_replace = 0.0;  // 1: the outfit channel takes outfit_tint as its colour (NPC outfit_colour)
instance uniform vec4 skin_tint : source_color = vec4(1.0);
instance uniform vec4 hair_tint : source_color = vec4(1.0);
instance uniform float hair_lift = 0.0;       // light hair: brows / under-shade lifted toward the hair colour
instance uniform vec4 accent_tint : source_color = vec4(1.0);
instance uniform float accent_replace = 0.0;

#include "res://sunday/expression.gdshaderinc"

void fragment() {
	int ch = int(UV.x * 8.0 + 0.5);
	vec3 c = COLOR.rgb;
	float shade = UV.y;
	if (UV.x>1.5) {
		// The wardrobe faces use their owner's skin tone. Named residents have
		// their palette baked in. The rest of the kit keeps its original UV masks.
		vec3 skin = UV.x>11.5 ? skin_tint.rgb : c;
		c = expression(skin,UV,COLOR.a,TIME,0.);
		shade = 1.;
	} else if (UV.x>.54 && UV.x<1.08 && UV.y>0.8) {
		vec2 fabric = UV*32.;
		vec2 aa = max(fwidth(fabric),vec2(.01));
		vec2 pattern = smoothstep(.5-aa*.5,.5+aa*.5,abs(fract(fabric)-.5)*2.);
		pattern = mix(pattern,vec2(.5),smoothstep(.25,.7,aa));
		c = mix(vec3(.08,.27,.54),vec3(.62,.84,.92),.5*(pattern.x+pattern.y));
		shade = 1.;
	} else if (ch == 1) {
		c = mix(c * outfit_tint.rgb, outfit_tint.rgb, outfit_replace);
	} else if (ch == 2) {
		c *= skin_tint.rgb;
	} else if (ch == 3) {
		c = mix(c, vec3(1.0), hair_lift) * hair_tint.rgb;
		shade = mix(shade, 1.0, hair_lift * 0.5);
	} else if (ch == 4) {
		c = mix(c * accent_tint.rgb, accent_tint.rgb, accent_replace);
	}
	ALBEDO = c * shade;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	// a soft rim so silhouettes separate from foliage at distance (Short Hike style)
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = ALBEDO * rim * 0.12;
	// Diffuse bounce from a warm path keeps features legible in the
	// shadow of a cycling helmet, especially on the deeper skin tones.
	if (UV.x>11.5 || ch==2) {
		float fill = 1. - smoothstep(.04,.41,skin_tint.r);
		EMISSION += ALBEDO * (.055+.255*fill) * vec3(1.,.91,.84);
	}
}
