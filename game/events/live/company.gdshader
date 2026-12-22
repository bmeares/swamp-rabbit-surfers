// One opaque surface per pose. UV and UV2 retain the painted colour when a
// MultiMesh supplies a shirt colour. INSTANCE_ID only varies the distant cast.
shader_type spatial;
render_mode diffuse_lambert_wrap, cull_disabled, specular_disabled;

uniform bool batched_palette = false;
uniform float motion = 0.0;
uniform float tempo = 96.0;
uniform float song_seconds = -1.;
uniform float seated = 0.0;
varying vec3 ink;
const vec3 COMPLEXION[6] = vec3[6](vec3(.78,.42,.245),vec3(.375,.151,.073),
	vec3(.86,.53,.317),vec3(.63,.31,.156),vec3(.222,.088,.049),vec3(.943,.608,.405));
const vec3 HAIR[4] = vec3[4](vec3(.069,.032,.024),vec3(.219,.084,.037),vec3(.043,.025,.023),vec3(.516,.263,.075));

void vertex() {
	float role = floor(UV.x + .01);
	ink = vec3(UV2, UV.y);
	if (batched_palette) {
		int seed = INSTANCE_ID * 31;
		if (seated > .5) {
			seed = (INSTANCE_ID + INSTANCE_ID/7 + (INSTANCE_ID/72)*3) % 6;
			// Half of the stand wears team caps. The others have a fringe
			// and bun in their own hair colour. Fold unused faces inside.
			if (role == 7.) ink = HAIR[(seed+1)%4];
			if ((role == 6. && seed%2!=0) || (role == 7. && seed%2==0)) VERTEX = vec3(0.,.951,0.);
		}
		if (role == 1.) ink *= COLOR.rgb*COLOR.rgb;
		if (role == 2.) ink *= COMPLEXION[seed%6];
		if (role == 3.) ink *= HAIR[(seed/5)%4];
	}
	float offset = dot(MODEL_MATRIX[3].xz, vec2(.84,1.71));
	float clock = song_seconds < 0. ? TIME : song_seconds;
	float beat = clock * (tempo*.1047197551);
	if ((role == 8. || role == 11.) && INSTANCE_CUSTOM.w > .35 && INSTANCE_CUSTOM.w < .65) {
		ink = INSTANCE_CUSTOM.rgb * (role == 8. ? 1. : .627);
	}
	if (role == 10.) {
		float blink = 1. - smoothstep(.012,.094,abs(mod(clock+offset,4.41)-2.205));
		VERTEX.y -= (COLOR.a-.5) * .224 * blink;
	}
	float y = VERTEX.y + seated*.51;
	// The movement vanishes at the sole, or at the seat of a chair.
	float sway = smoothstep(.54,1.57,y)*motion;
	VERTEX.x += .033 * sway * sin(beat*.5 + offset*.207);
	VERTEX.y -= (.5+.5*sin(beat+offset*.103))*.032*sway;
	VERTEX.z -= .016*sway*sin(beat*.25+offset);
	float arm = smoothstep(.10,.32,-VERTEX.z);
	if (role == 4.) {
		// Alternate hands over the low and high keys.
		VERTEX.y -= arm * (.013 + .026*cos(beat + (VERTEX.x < 0. ? 0. : 3.14)));
		VERTEX.x += arm * .047 * sin(beat*.5);
	}
	if (role == 9.) VERTEX.y -= .085*arm*sin(beat);
	if (role == 5.) VERTEX.z -= .047*motion*sin(beat*2.);
	if (OUTPUT_IS_SRGB) ink = sqrt(ink);
}
void fragment() {
	ALBEDO = ink;
	ROUGHNESS = .89;
}
