// Scaled model details on the baked Court Square architecture. Stone reveals,
// overhangs, arches and canopies are solid. The sash profiles, louvers, etc.
// below are filtered on the surface so they remain quiet on the Deck.
shader_type spatial;
render_mode cull_disabled;

global uniform float night;
global uniform float greenville_hour;
varying vec3 world;
varying flat float finish;
varying flat float seed;
varying vec3 paint;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	finish = round(UV2.x * 16.);
	seed = UV2.y;
	// Matching the other downtown source meshes, vertex tints are sRGB.
	paint = COLOR.rgb * COLOR.rgb;
}

float stripe(float distance_to_centre, float half_width, float footprint) {
	float aa = max(.0005, footprint * .57);
	return (1. - smoothstep(half_width - aa, half_width + aa, abs(distance_to_centre))) * min(1., half_width * 2. / aa);
}

float hand(vec2 point, float turns, float reach, float half_width, float aa) {
	vec2 direction = vec2(sin(turns*TAU),-cos(turns*TAU));
	float t = clamp(dot(point,direction),-.078,reach);
	return stripe(length(point - direction*t),half_width,aa);
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL,0.)).xyz);
	vec2 p = vec2(dot(world.xz, vec2(n.z,-n.x)), world.y);
	vec2 pixel = max(fwidth(p),vec2(.0002));
	vec2 uv_pixel = max(fwidth(UV),vec2(.0002));
	vec3 surface = paint;
	vec3 glow = vec3(0.);
	float smoothness = 0.;
	float range = length(VERTEX);
	float near = 1. - smoothstep(18.,76.,range);
	if (finish == 2. || finish == 3.) {
		bool brick = finish == 2.;
		vec2 scale = brick ? vec2(.28,.102) : vec2(1.17,.48);
		vec2 block = p / scale;
		block.x += mod(floor(block.y), 2.) * .5;
		// Only the fraction of the pixel covered by mortar. Widening a joint to
		// a full pixel produced bright bands when a course was 3–4 pixels high.
		vec2 fp = pixel / scale;
		vec2 half_joint = brick ? vec2(.018,.045) : vec2(.005,.010);
		vec2 edge = .5 - abs(fract(block) - .5);
		vec2 line = clamp(.5 + (half_joint - edge) / fp, vec2(0.), min(vec2(1.), 2.*half_joint / fp));
		float detail = 1. - smoothstep(.13,.48,max(fp.x,fp.y));
		line = mix(2.*half_joint, line, detail);
		float joints = 1. - (1. - line.x)*(1. - line.y);
		float grain = fract(dot(floor(block),vec2(.6472136,.21783)));
		vec3 body = paint * (1. + (grain-.5)*.24*detail);
		vec3 grout = brick ? vec3(.39,.264,.164) : paint*.51;
		surface = mix(body,grout,.54*joints);
		// Shadows on the top and inside corners also show on Low.
		float recess = smoothstep(.0,.06,min(UV.x,1.-UV.x));
		surface *= .81 + .19*recess;
	} else if (finish == 4. || finish == 5. || finish == 10. || finish == 11.) {
		bool books = finish == 11.;
		bool shop = finish == 5. || books;
		bool arch = finish == 10.;
		vec2 edge = min(UV,1.-UV);
		float clear = 1.-smoothstep(.06,.26,max(uv_pixel.x,uv_pixel.y));
		float frame = 0.;
		float border = min(edge.x, edge.y * 1.4);
		if (arch) {
			vec2 xy = vec2(UV.x*2.-1.,1.-UV.y);
			float radius = length(xy);
			float spoke = sin(atan(xy.y,xy.x+.0001)*6.) * radius;
			frame = max(stripe(spoke,.041,uv_pixel.x*10.),stripe(radius-.66,.022,uv_pixel.y));
			frame = max(frame,1.-smoothstep(.17,.22,radius));
		} else {
			vec2 width = shop ? vec2(.022,.016) : vec2(.061,.042);
			vec2 glass = smoothstep(width-uv_pixel*.45,width+uv_pixel*.45,edge);
			frame = 1.-glass.x*glass.y;
			frame = max(frame,stripe(UV.y - (shop ? .26 : .48),shop ? .012 : .018,uv_pixel.y));
			frame = max(frame,stripe(UV.x-.5,shop ? .013 : .014,uv_pixel.x));
			if (shop) {
				frame = max(frame,stripe(abs(UV.x-.5)-.264,.01,uv_pixel.x));
			}
		}
		// Warm rooms alternate with cool blue reflections. A single value
		// per pane prevents different triangles switching on independently.
		float lit = smoothstep(seed*.95,seed*.95+.14,night * (shop ? 1.6 : .74));
		float curtain = smoothstep(.31,.42,abs(UV.x-.5) - (UV.y-.4)*.073);
		float shade = 1.-smoothstep(.0,.03,UV.y - .085 - seed*.28);
		vec3 mullion = shop ? vec3(.075,.049,.034) : vec3(.74,.625,.46);
		float trim = mix(shop ? .02 : .115,frame,clear);
		vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.)).xyz;
		vec3 sky = mix(vec3(.016,.029,.041),vec3(.117,.195,.29),smoothstep(-.06,.6,ray.y));
		float reflection = .22 + .37*(1.-abs(dot(NORMAL,VIEW)));
		vec3 pane = mix(paint*.44,sky,reflection) * (.63 + .54*seed);
		vec3 sun = mix(vec3(1.,.42,.115),vec3(1.,.77,.41),fract(seed*13.));
		vec3 interior = vec3(0.);
		if (shop) {
			// A recessed display behind the front glass. Its sightline moves
			// a few inches across the shop as the bicycle passes the door.
			vec2 along = vec2(n.z, -n.x);
			vec2 q = UV + vec2(dot(ray.xz, along)*.135, -ray.y*.105);
			float soft = max(max(uv_pixel.x, uv_pixel.y), .003);
			if (books) {
				vec2 rows = q * vec2(17., 7.);
				vec2 id = floor(rows);
				vec2 at = fract(rows);
				float dye = fract(dot(id, vec2(.732,.5283)) + seed);
				float spine = smoothstep(.08, .14, at.x)*smoothstep(.09+.29*fract(dye*4.), .43,at.y);
				vec3 cloth = mix(vec3(.036,.16,.167),vec3(.63,.178,.065),smoothstep(.31,.56,dye));
				cloth = mix(cloth, vec3(.756,.50,.18), step(.72,dye));
				interior = cloth * (.42+.42*night) * spine;
				interior += vec3(.23,.12,.061) * (1.-smoothstep(.0,.08,at.y));
				interior *= .93-smoothstep(.016,.048,soft)*.93;
			} else {
				// Gilt pendant shades, a backlit valance and a wooden dado.
				vec2 bulb = vec2(fract(q.x * 3. + .29), q.y);
				float light_y = .32 + .084 * seed;
				float spot = length((bulb - vec2(.5,light_y))*vec2(.42,1.));
				float lamp = 1.-smoothstep(.023, .028+soft,spot);
				float spill = 1.-smoothstep(.018,.16,spot);
				float board = smoothstep(.63,.65,q.y);
				float rack = stripe(q.y - .648,.016,uv_pixel.y);
				pane *= 1.-.39*board;
				interior = sun * (.015 + .07*board + .20*rack + lamp*1.64 + .18*spill);
				interior *= (.52+.72*night)*clear;
			}
		}
		if (!shop && !arch) {
			pane = mix(pane,vec3(.19,.158,.109),clear*max(curtain,shade)*.56);
		}
		pane *= .58+.42*smoothstep(.01,.14,border);
		surface = mix(pane,mullion,trim);
		float light = (shop ? .34 : .54) * lit + (shop ? .013 : .0);
		float relief = .64+.36*smoothstep(.0,.1,border);
		glow = (interior + sun * light * (.45+.55*UV.y)) * (1.-trim)*relief;
		smoothness = (1.-trim) * .48;
	} else if (finish == 13.) {
		// Ribbon windows reflect a continuous band of sky across each floor.
		vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW,NORMAL),0.)).xyz;
		float sheen = smoothstep(-.14,.60,ray.y);
		float shade = seed>.71 ? 1. - smoothstep(.34,.4,UV.y) : .0;
		surface = mix(vec3(.031,.042,.054),vec3(.129,.194,.241),sheen);
		surface = mix(surface,vec3(.18,.137,.099),shade*.73);
		surface *= (.68+.38*seed)*(.64+.36*smoothstep(.0,.24,UV.y));
		glow = vec3(.42,.245,.107)*smoothstep(.22,.8,night)*smoothstep(.57,.73,seed);
		smoothness = .54;
	} else if (finish == 14.) {
		vec2 q = UV-.5;
		float radius = length(q);
		float aa = max(uv_pixel.x,uv_pixel.y);
		float angle = atan(q.y,q.x+.0001);
		float ticks = stripe(sin(angle*6.)*radius,.093,aa*6.)*smoothstep(.331,.352,radius);
		float minute = hand(q,greenville_hour,.358,.014,aa);
		float hour = hand(q,greenville_hour/12.,.237,.024,aa);
		float pivot = 1.-smoothstep(.045,.059,radius);
		float ink = max(max(hour,minute),max(ticks,pivot));
		surface = mix(paint,vec3(.023,.016,.009),ink);
		glow = (1.-ink)*vec3(.92,.63,.32)*(.117+night*.63);
	} else if (finish == 15.) {
		float dist = length(UV-.5);
		float ripple = sin(dist*102.-TIME*4.6+sin(p.y+world.x*7.)*.6);
		float glint = smoothstep(.83,.99,ripple) * smoothstep(.18,.93,sin(world.z*12.+TIME*1.23));
		float splash = stripe(dist-.281,.015,uv_pixel.x);
		surface = paint * (.86+.18*ripple) + vec3(.55,.61,.48)*(glint*.53+splash*.34);
		smoothness = .63;
		glow = vec3(.022,.075,.066)*night;
	} else if (finish == 16.) {
		float glint = sin(32.*UV.x - TIME*10.1 + seed*TAU);
		surface = paint + .12*glint;
		glow = vec3(.12,.167,.18)*(.65+.34*glint);
		smoothness = .49;
	} else if (finish == 6.) {
		glow = vec3(1.,.57,.19) * (.24 + 2.65*night);
	} else if (finish == 7.) {
		glow = mix(vec3(.10,.028,.009), vec3(2.25,1.75,1.14), night);
	} else if (finish == 12.) {
		float flute = pow(abs(sin(UV.x * 3.141593)), .57);
		float joint = stripe(fract(world.y*1.66)-.5, .012, pixel.y*1.66);
		float detail = 1.-smoothstep(.27,.76,uv_pixel.x);
		surface *= mix(.90,1.012 - .213*flute - .24*joint,detail);
	} else if (finish == 9.) {
		vec2 v = vec2(UV.x+UV.y, UV.x-UV.y)*6.;
		vec2 k = abs(fract(v)-.5);
		float fret = seed > .9 ? stripe(fract(UV.x*9.)-.5,.14,uv_pixel.x*9.) : 1.-smoothstep(.04,.12,min(k.x,k.y));
		surface = mix(paint*.65,paint*1.82, mix(.27,fret,near));
	} else if (finish == 8.) {
		smoothness = .45;
	}
	ALBEDO = surface;
	EMISSION = glow;
	ROUGHNESS = .89 - smoothness;
	SPECULAR = .22 + .33*smoothness;
}
