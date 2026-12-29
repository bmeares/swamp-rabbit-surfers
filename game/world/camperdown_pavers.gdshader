shader_type spatial;
render_mode cull_disabled;
#include "res://world/paving.gdshaderinc"
global uniform float weather_snow;
global uniform float night;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float variation(vec2 id) {
	vec3 p = fract(id.xyx * vec3(.1031,.1030,.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x+p.y)*p.z);
}

void fragment() {
	// The planted terrace follows CAMP. The event floor and its charcoal
	// runner turn with the mural building and continue west to the stairs.
	vec2 delta = world.xz - vec2(97.,-157.);
	vec2 grove = vec2(dot(delta,vec2(.996,.087)),dot(delta,vec2(-.087,.996)));
	vec2 event = world.xz - vec2(92.,-134.);
	vec2 court = vec2(dot(event,vec2(.936,.352)),dot(event,vec2(-.352,.936)));
	vec2 walk = world.xz - vec2(34.,-128.);
	vec2 path = vec2(dot(walk,vec2(.94354,.33125)),dot(walk,vec2(-.33125,.94354)));
	vec2 width = fwidth(grove);
	vec2 paving = court.y < -5. ? grove : court;
	vec2 footprint = max(fwidth(court),width);
	float runner = band_aa(grove.x,-7.95,-6.05, width.x);
	float walk_band = band_aa(court.y,9.2,11.1,footprint.y);
	vec2 size = vec2(.63,.15);
	vec3 brick = bond_joints(paving/size,footprint/size,vec2(.009,.033));
	float noise = mix(variation(brick.xy),.5,smoothstep(.05,.24,footprint.y));
	vec3 slab = vec3(.6,.58,.53) * (.81+.28*noise);
	if (abs(grove.x)<5.75 && abs(grove.y)<15.9) {
		// Warm wood-look planks, grouped in long courses between tree pits.
		vec2 plank = vec2(1.45,.21);
		brick = bond_joints(grove/plank,width/plank,vec2(.005,.027));
		noise = mix(variation(brick.xy),.5,smoothstep(.07,.3,width.y));
		slab = mix(vec3(.24,.135,.087),vec3(.46,.32,.22),noise);
	} else if ((abs(grove.y)>15.9 && grove.y<21.) || (grove.x>5.75 && grove.y<16.)) {
		// Scattered dark rectangular inserts in the white plank paving.
		slab = mix(vec3(.095,.108,.12),vec3(.67,.65,.6),smoothstep(.10,.44,noise));
	} else if (grove.y<15.9) {
		slab = mix(slab,vec3(.105,.115,.12),runner);
	} else {
		slab = mix(slab,vec3(.115,.13,.14),walk_band);
	}
	if (world.x < 76. && abs(path.y)<4.02) {
		vec2 tile = vec2(.54,1.33);
		brick = bond_joints(path/tile,footprint/tile,vec2(.009,.006));
		slab = mix(vec3(.44,.425,.38),vec3(.14,.15,.15),smoothstep(3.45,3.51,abs(path.y)));
	}
	slab *= 1.-.43*brick.z;
	ALBEDO = mix(slab,vec3(.84,.84,.85),weather_snow*.87);
	ROUGHNESS = .91;
	// Warm spill from the mast, plus blue light beside the stair screen.
	vec2 mast = world.xz-vec2(85.2,-121.);
	float pool = max(0.,1.-dot(mast,mast)*.012);
	float blue = band_aa(path.x,4.6,12.16,footprint.x)*max(0.,1.-abs(path.y+3.8)*.8);
	EMISSION = slab*night*(vec3(.082,.067,.061) + vec3(.21,.135,.082)*pool*pool + vec3(.018,.18,.42)*blue*blue);
}
