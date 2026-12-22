// All finishes are opaque. UV.x is lamplight, UV.y is polish or the
// finish index. Fine lines fade with pixel footprint on the moving bike.
shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
global uniform float weather_wetness;
varying float upward;
varying vec3 local;

float fleck(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(.1031, .11369, .13787));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	local = VERTEX;
	upward = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	vec3 paint = COLOR.rgb;
	float kind = floor(UV.y + .5);
	float polish = UV.y > 1.5 ? 0. : UV.y;
	float snow = smoothstep(.37,.94,upward) * weather_snow;
	float rain = weather_wetness * (1. - snow);
	vec2 p = UV2;
	float span = clamp(length(fwidth(p)),.001,.3);
	float detail = 1. - smoothstep(.025,.16,span);
	vec3 glow = UV.x * vec3(1.,.62,.29) * (.06 + 2.4 * night);
	if (kind == 2.) {
		// Random ashlar with rocked faces, staggered beds and pale mortar.
		vec2 block = p / vec2(.54,.242);
		block.x += fleck(vec2(floor(block.y),2.)) * 1.81;
		vec2 cell = floor(block);
		vec2 q = fract(block);
		vec2 edge = min(q,1.-q) * vec2(.54,.242);
		float grain = fleck(floor(p * 34.));
		float cut = min(edge.x,edge.y) + (grain-.5)*.015;
		float joint = 1.-smoothstep(.003-span*.42,.014+span*.6,cut);
		vec3 stone = mix(vec3(.68,.64,.64),vec3(1.26,1.25,1.19),fleck(cell));
		stone.b += .19*(fleck(cell.yx+29.)-.5);
		stone *= .90 + .15*q.y + (grain-.5)*.19;
		paint *= mix(vec3(.94),mix(stone,vec3(.54,.47,.39),joint),detail);
		if (local.x < -1.5 && local.z > -3.2 && length(local.xz)<6.82) {
			float angle = atan(local.z,local.x);
			float s = sin(angle*10.);
			float pool = 1./(1.+6.*s*s+2.7*(local.y-2.36)*(local.y-2.36));
			glow += vec3(.92,.39,.085)*pool*(.049+.82*night);
		}
	} else if (kind == 3. || kind == 5. || kind == 8.) {
		// Scored concrete on the Reedy crossing and the two terraces.
		vec2 tile = abs(fract(p / vec2(2.625,2.2))-.5);
		float score = (.5-max(tile.x,tile.y)) * 2.2;
		float grain = fleck(floor(p*45.)) - .5;
		float line = 1.-smoothstep(.002-span*.28,.008+span*.44,score);
		paint *= 1. + detail*(.104*grain-.33*line);
		if (kind == 8.) {
			// Shade beneath the three-metre cantilever, warm sconce
			// light on the paving and a narrow scored granite border.
			float r = length(p);
			paint *= .59+.41*smoothstep(6.43,10.8,r);
			float glow_edge = 1.-smoothstep(.04,2.36,abs(r-7.07));
			glow += vec3(.22,.103,.031)*glow_edge*night;
		}
		if (kind == 5.) {
			float r = length(p);
			float band = min(abs(r-7.88),abs(r-9.64));
			float seam = smoothstep(.09-span*.3,.12+span*.42,band);
			paint = mix(vec3(.44,.208,.091),paint,seam);
			paint *= .83+.17*smoothstep(0.,.85,abs(r-10.21));
		}
	} else if (kind == 4.) {
		// Board ends and grain follow the changing tangent of the walk.
		float f = fleck(floor(p*vec2(5.,97.))) - .5;
		float grain = sin(p.y*75. + .86*sin(5.*p.x+p.y*7.));
		paint *= 1. + detail*(.128*f+.038*grain);
	} else if (kind == 6.) {
		vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW,NORMAL);
		float sky = smoothstep(-.22,.24,reflected.y + .06*sin(14.*reflected.x));
		paint = mix(paint,vec3(.21,.41,.47),.46*sky);
		glow += vec3(.028,.063,.077)*sky*(1.-night) + vec3(.43,.19,.053)*night;
		polish = .79;
	} else if (kind == 7.) {
		// The open steel crown is illuminated green after dusk.
		glow += vec3(.055,.98,.39) * night * (1.19-.024*local.y);
		glow += vec3(.109,.133,.165) * (1.-night);
		polish = .55;
	}
	// The compatibility renderer shades directly in display space.
	if (OUTPUT_IS_SRGB) paint = pow(max(paint,vec3(0.)),vec3(.75));
	ALBEDO = mix(paint * (1.-rain*.16),vec3(.85,.84,.81),snow*.85);
	ROUGHNESS = .88-.38*polish-.21*rain;
	SPECULAR = .19+.22*polish+.12*rain;
	EMISSION = glow;
}
