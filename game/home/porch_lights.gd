extends MeshInstance3D
# The string of lights on her porch in December: along the edge of the roof in small swags, and around the two posts by the
# steps. One mesh of painted glass bulbs; they are on by day as well, and after dark the whole porch lives from them.
const KIT = preload("res://home/decor_kit.gd")
const POSTS := [1.0, 3.05]               # the posts by the steps, lot-local x
const EDGE := Vector3(3.46, 2.93, 5.05)  # the end of the porch roof's front edge
const TOP := 2.86                        # on a post, over the lot
const FOOT := 1.32
const TINTS := ["ffbe4a", "f0402f", "ffbe4a", "3fae4d", "ffbe4a", "4a86e0"]
const WIRE := Color("2f4a36")

var _glass := ShaderMaterial.new()
var _n := 0

func _init():
	name = "PorchLights"
	visibility_range_end = 130.0
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	var k := KIT.new()
	for i in 8: _swag(k, Vector3(lerpf(-EDGE.x, EDGE.x, i / 8.0), EDGE.y, EDGE.z), Vector3(lerpf(-EDGE.x, EDGE.x, (i + 1) / 8.0), EDGE.y, EDGE.z), 4, .085)
	for x: float in POSTS: _wind(k, x)
	var built: Node3D = k.finish()
	mesh = built.get_node("Mesh").mesh
	built.free()
	_glass.shader = _shader()
	mesh.surface_set_material(mesh.get_surface_count() - 1, _glass)
	glow(0.0)

# night 0..1
func glow(night: float):
	_glass.set_shader_parameter("shine", lerpf(.6, 2.6, night))

func _swag(k, a: Vector3, b: Vector3, bulbs: int, sag: float):
	var before := a
	var steps := bulbs * 2
	for i in range(1, steps + 1):
		var u := float(i) / steps
		var at := a.lerp(b, u) + Vector3.DOWN * sag * 4.0 * u * (1.0 - u)
		_wire(k, before, at)
		if i % 2 == 1: _bulb(k, at, Vector3.DOWN)
		before = at

func _wind(k, x: float):
	var before := Vector3.INF
	for i in 40:
		var u := i / 39.0
		var turn := u * TAU * 4.0
		var out := Vector3(cos(turn), 0, sin(turn))
		var at := Vector3(x, lerpf(TOP, FOOT, u), 4.5) + out * .118
		if before.is_finite(): _wire(k, before, at)
		if i % 4 == 2: _bulb(k, at, (out + Vector3.DOWN * .5).normalized())
		before = at

func _wire(k, a: Vector3, b: Vector3):
	k.cyl((a + b) * .5, .0055, a.distance_to(b), WIRE, 4, 0, Basis(Quaternion(Vector3.UP, (b - a).normalized())))

func _bulb(k, at: Vector3, way: Vector3):
	var basis := Basis(Quaternion(Vector3.UP, way)) if way != Vector3.DOWN else Basis(Vector3.RIGHT, PI)
	k.cyl(at + way * .012, .016, .026, WIRE.darkened(.2), 6, 0, basis)
	k.orb(at + way * .058, .038, Color(TINTS[_n % TINTS.size()]), Vector3(1, 1.35, 1), 1, basis, 9, 6)
	_n += 1

static func _shader() -> Shader:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
uniform float shine = 1.;
void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float slow = .90 + .10 * sin(TIME * 1.1 + dot(tint, vec3(5.1, 3.7, 2.3)));   // each color breathes a little by itself
	float middle = pow(clamp(dot(NORMAL, VIEW), 0., 1.), 1.5);
	ALBEDO = tint;
	ROUGHNESS = .25;
	EMISSION = mix(tint, vec3(1., .9, .7), .16 * middle) * shine * slow * mix(.5, 1., middle);
}
"""
	return shader
