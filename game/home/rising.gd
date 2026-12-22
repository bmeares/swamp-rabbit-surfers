extends MeshInstance3D
# A small heart over the cat, a small note over the piano: rises, sways and is gone.
const FEEL = preload("res://player/feel_prefs.gd")
const SECS := 1.7
static var _looks := {}
var _t := 0.0
var _from := Vector3.ZERO
var _sway := randf() * TAU

static func rise(parent: Node3D, at: Vector3, shape: String, tint: Color) -> void:
	var one := new()
	one._from = at
	one.position = at
	one.mesh = _look(shape)
	one.cast_shadow = SHADOW_CASTING_SETTING_OFF
	one.set_instance_shader_parameter("tint", tint)
	one.scale = Vector3.ONE * .01
	parent.add_child(one)

func _process(dt: float):
	_t += dt
	if _t >= SECS:
		queue_free()
		return
	var u := _t / SECS
	var away := .06 if FEEL.reduce_motion() else .42
	position = _from + Vector3(.05 * sin(_sway + _t * 3.1), away * (1.0 - (1.0 - u) * (1.0 - u)), 0)
	scale = Vector3.ONE * smoothstep(0.0, .16, u)
	set_instance_shader_parameter("clear", 1.0 - smoothstep(.62, 1.0, u))

static func _look(shape: String) -> QuadMesh:
	if _looks.has(shape): return _looks[shape]
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
instance uniform vec4 tint : source_color = vec4(1.);
instance uniform float clear = 1.;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz),0.,0.,0.), vec4(0.,length(MODEL_MATRIX[1].xyz),0.,0.), vec4(0.,0.,1.,0.), vec4(0.,0.,0.,1.));
}
float shape(vec2 p) {
	%s
}
void fragment() {
	vec2 p = (UV - .5) * vec2(2.4, -2.4);
	float d = shape(p);
	float aa = fwidth(d);
	float rim = 1. - smoothstep(.13 - aa, .13 + aa, d);
	ALBEDO = mix(vec3(1., .96, .88), tint.rgb, 1. - smoothstep(-aa, aa, d));
	ALPHA = rim * clear;
}
""" % ("p.y += .12; p.x = abs(p.x); return p.y + p.x > 1. ? sqrt(dot(p - vec2(.25,.75), p - vec2(.25,.75))) - sqrt(2.) / 4. : sqrt(min(dot(p - vec2(0.,1.), p - vec2(0.,1.)), dot(p - .5 * max(p.x + p.y, 0.), p - .5 * max(p.x + p.y, 0.)))) * sign(p.x - p.y);"
		if shape == "heart" else
		"vec2 h = p - vec2(-.24, -.52); h = mat2(vec2(.92,.39), vec2(-.39,.92)) * h; float head = (length(h / vec2(.30,.22)) - 1.) * .22; vec2 s = abs(p - vec2(.02,.08)) - vec2(.045,.60); float stem = max(s.x, s.y); vec2 f = abs(mat2(vec2(.86,-.5), vec2(.5,.86)) * (p - vec2(.20,.52))) - vec2(.22,.07); return min(head, min(stem, max(f.x, f.y)));")
	var material := ShaderMaterial.new()
	material.shader = shader
	var quad := QuadMesh.new()
	quad.size = Vector2(.20, .20)
	quad.material = material
	_looks[shape] = quad
	return quad
