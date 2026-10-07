// Codex NPCs: COLOR_0 masks tint the shared npc_atlas, never used as albedo themselves:
// albedo *= mix(1, outfit_tint, R); *= mix(1, skin_tint, G); *= mix(1, hair_tint, B). v2a bodies only
// carry the R mask, so content.gd leaves skin/hair tints white for them.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform vec3 outfit_tint : source_color = vec3(1.0);
uniform vec3 skin_tint : source_color = vec3(1.0);
uniform vec3 hair_tint : source_color = vec3(1.0);

// Business jackets/trousers use fixed blue atlas swatches, outside COLOR.r.
uniform bool suit_recolour = false;
// b39 CAST: light hair (Steve, Knox, white-haired seniors). The hair-masked atlas swatches are greys (brows 0.44-0.55,
// the fringe underside 0.8 lavender) and only multiply by hair_tint, so white hair kept dark-grey brows under a grey
// fringe band, which read as glasses at stage distance. content.gd raises those swatches toward white by hair_lift
// (0 for dark hair: unchanged).
uniform float hair_lift = 0.0;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	if (suit_recolour && dot(COLOR.rgb, vec3(1.0)) < 0.05 && c.b > c.r * 1.1 && c.b > c.g * 1.1) {
		c = outfit_tint * (0.72 + 0.28 * clamp(c.b * 5.0, 0.0, 1.0));
	}
	c = mix(c, vec3(1.0), hair_lift * COLOR.b);
	c *= mix(vec3(1.0), outfit_tint, COLOR.r);
	c *= mix(vec3(1.0), skin_tint, COLOR.g);
	c *= mix(vec3(1.0), hair_tint, COLOR.b);
	ALBEDO = c;
	vec3 orm = texture(orm_tex, UV).rgb;
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
}
