shader_type spatial;
render_mode cull_disabled;
global uniform float night;
global uniform float weather_snow;
varying vec3 local;
varying float upward;

void vertex() {
	local = VERTEX;
	upward = (MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	float snow = smoothstep(.43,.96,upward)*weather_snow;
	vec3 steel = COLOR.rgb;
	ROUGHNESS = .89-.42*UV.y;
	SPECULAR = .2+.21*UV.y;
	EMISSION = max(0.,UV.x)*vec3(1.,.61,.25)*(.06+2.6*night);
	if (UV.x < -.5) {
		// Thin crossed wires, filtered to an average at a distance. The
		// folds, outside edges and lamps are geometry in the same draw.
		float v = local.z+.093*local.x+.00464*local.x*local.x;
		vec2 weave = vec2(local.x+v*.35,local.x-v*.35) * 19.;
		vec2 footprint = fwidth(weave);
		vec2 thread = max(vec2(0.),1.-footprint)*cos(weave*6.2831853);
		steel *= .92 + .2*(thread.x+thread.y);
		steel *= .84 + .16*abs(dot(NORMAL,VIEW));
		METALLIC = .28;
		EMISSION = steel * (.14+.24*night) + vec3(.039,.03,.022)*night;
	} else {
		// Warm downlight on the chairs, cups and fittings below the canopy.
		EMISSION += steel * vec3(.21,.15,.092)*night*(.62+.38*upward);
	}
	ALBEDO = mix(steel,vec3(.83,.82,.82),snow*.86);
}
