// Codex storefront sign / awning (catalog schema 2): the shared 4x8-cell signs atlas; each MultiMesh
// instance shifts UV by INSTANCE_CUSTOM (rg = sign offset, ba = awning offset, relative to the mesh's
// default cell). Signs: unlit, their emission mask glows at night. Awnings: lit fabric, no emission.
shader_type spatial;
render_mode cull_disabled;

global uniform float night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D emissive : source_color, filter_linear_mipmap;
uniform bool is_sign = true;
uniform bool garden = false;
varying vec2 off;
varying vec3 fabric;
const vec3 CLOTH[6] = vec3[6](
	vec3(.025,.195,.143), vec3(.044,.187,.303), vec3(.667,.133,.063),
	vec3(.84,.395,.05), vec3(.03,.325,.294), vec3(.056,.114,.144));

void vertex() {
	off = is_sign ? INSTANCE_CUSTOM.rg : INSTANCE_CUSTOM.ba;
	// UV offsets still encode the six canopy colours in atlas cells 24..29.
	int swatch = clamp(int(round(off.x * 4.0 + off.y * 32.0)), 0, 5);
	fabric = mix(CLOTH[swatch], COLOR.rgb, COLOR.a);
}

void fragment() {
	vec2 uv = UV + off;
	vec3 c = garden ? fabric : texture(atlas, uv).rgb;
	if (is_sign) {
		ALBEDO = c * 0.25;
		EMISSION = c * 0.75 + texture(emissive, uv).rgb * night * 3.0;  // reads as unlit by day, glows at night
		ROUGHNESS = 0.6;
	} else {
		ALBEDO = c;
		ROUGHNESS = 0.85;
		SPECULAR = 0.19;
	}
}
