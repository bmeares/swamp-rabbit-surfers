// Trim, brick, limestone, and weathered parking surfaces laid out in site metres.
// The mortar falls away before it shimmers in a moving or split-screen view.
shader_type spatial;
render_mode cull_disabled;
global uniform float weather_wetness;
global uniform float weather_snow;

float fleck(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(.1031, .11369, .13787));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x + p.y) * p.z);
}
void fragment() {
	vec3 base = COLOR.rgb;
	float kind = round(UV2.x);
	vec2 p = UV;
	vec2 footprint = fwidth(p);
	float span = max(footprint.x, footprint.y);
	float detail = 1. - smoothstep(.035, .175, span);
	if (kind > .5 && kind < 4.5) {
		bool brick = kind < 1.5;
		bool wide = kind > 2.5;
		vec2 tile = brick ? vec2(.326,.165) : wide ? vec2(1.794) : vec2(.849,.573);
		vec2 t = p / tile;
		if (!wide) t.x += mod(floor(t.y), 2.) * .5;
		vec2 joint = abs(fract(t) - .5);
		vec2 edge = (.5 - joint)*tile;
		float d = min(edge.x,edge.y);
		float bias = fleck(floor(t)) - .51;
		float fade = brick ? (1. - smoothstep(.023,.112,span)) : (1. - smoothstep(.067,.427,span));
		base *= 1. + fade*bias*(brick?.37:.142);
		float gap = brick?.006:.007;
		float line = 1. - smoothstep(-span*.41, gap + span*.64, d);
		base = mix(base, brick ? vec3(.58,.424,.29) : base*.47, line*fade*.77);
		float bevel = (1. - smoothstep(gap, gap + span + .009, d))*(1.-line);
		base *= 1.+.097*bevel*fade;
	}
	float grain = fleck(floor(p*39.77)) - .5;
	float pebble = fleck(floor(p*8.1)) - .5;
	base *= 1. + (kind > 4.5 ? .331 : .136)*detail*(grain + .56*pebble);
	float wet = weather_wetness*(1.-weather_snow);
	ALBEDO = mix(base * (1.-wet*.228), vec3(.91,.892,.863), weather_snow*.79);
	ROUGHNESS = .871 - wet*.448;
	SPECULAR = .175 + wet*.385;
}
