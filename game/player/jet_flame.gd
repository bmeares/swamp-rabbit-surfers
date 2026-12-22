extends Node3D
# b52 JETFX: flames out of the jetpack's two nozzles. Built by gear_visuals.gd under the worn `jetpack` node, so it
# follows the back bone, pitches with the rider and goes away with a mode change. Reads player.jet_fire (synced, so
# online peers and co-op riders 2-4 burn too): 1 full thrust, ~0.4 level flight, ~0.2 descent, ~0.1 pilot, 0 landed /
# parked / cutscene. One shared ArrayMesh (2 nozzles x outer flame + white core, 728 tris) and one shared shader
# material = one draw call per rider; the node's Y/X scale ratio carries the throttle into the shader. Plus 12
# CPU embers while thrusting, and the b40 hop puff on ignition. No per-frame allocation.
const NOZZLES := [Vector3(-0.19, 0.01, 0.09), Vector3(0.19, 0.01, 0.09)]  # jetpack.glb nozzle centres (bottom, y ~0)
const SIDES := 14
# [t along the flame, radius]: round like a candle's. Length 0.8 m at full thrust.
const OUTER := [[0.0, 0.074], [0.1, 0.094], [0.22, 0.1], [0.4, 0.09], [0.6, 0.066], [0.8, 0.035], [0.93, 0.013], [1.0, 0.0]]
const CORE := [[0.0, 0.05], [0.12, 0.056], [0.3, 0.053], [0.5, 0.042], [0.7, 0.026], [0.88, 0.01], [1.0, 0.0]]
const OUTER_LEN := 0.8
const CORE_LEN := 0.4
const PUFF = preload("res://player/hop_puff.gd")
static var _mesh: ArrayMesh
static var _ember_mesh: QuadMesh
static var _ember_ramp: Gradient

var player: Node3D
var level := 0.0       # eased jet_fire
var _kick := 0.0       # ignition overshoot
var flame: MeshInstance3D
var embers: CPUParticles3D

static func _shared():
	if _mesh: return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n: Vector3 in NOZZLES:
		_cone(st, n, OUTER, OUTER_LEN, 0.0)
		_cone(st, n, CORE, CORE_LEN, 1.0)
	_mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://player/jet_flame.gdshader")
	_mesh.surface_set_material(0, mat)
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	em.vertex_color_use_as_albedo = true
	em.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	em.disable_receive_shadows = true
	em.disable_fog = true
	em.albedo_texture = PUFF._soft_dot()
	_ember_mesh = QuadMesh.new()
	_ember_mesh.size = Vector2(0.07, 0.07)
	_ember_mesh.material = em
	_ember_ramp = Gradient.new()
	_ember_ramp.set_color(0, Color(1.0, 0.8, 0.3, 1.0))
	_ember_ramp.set_color(1, Color(0.95, 0.25, 0.05, 0.0))

# a flame hanging down (-Y) from the nozzle; UV.y = t, COLOR.r = core flag, NORMAL = outward (see the shader)
static func _cone(st: SurfaceTool, at: Vector3, rings: Array, length: float, core: float):
	for r in rings.size() - 1:
		var a0: Array = rings[r]
		var a1: Array = rings[r + 1]
		for i in SIDES:
			var u0 := float(i) / SIDES
			var u1 := float(i + 1) / SIDES
			var p00 := at + Vector3(cos(u0 * TAU) * a0[1], -a0[0] * length, sin(u0 * TAU) * a0[1])
			var p01 := at + Vector3(cos(u1 * TAU) * a0[1], -a0[0] * length, sin(u1 * TAU) * a0[1])
			var p10 := at + Vector3(cos(u0 * TAU) * a1[1], -a1[0] * length, sin(u0 * TAU) * a1[1])
			var p11 := at + Vector3(cos(u1 * TAU) * a1[1], -a1[0] * length, sin(u1 * TAU) * a1[1])
			for v in [[p00, u0, a0[0]], [p10, u0, a1[0]], [p01, u1, a0[0]], [p01, u1, a0[0]], [p10, u0, a1[0]], [p11, u1, a1[0]]]:
				st.set_color(Color(core, 0, 0))
				st.set_normal(Vector3(cos(v[1] * TAU), 0, sin(v[1] * TAU)))
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(v[0])

static func attach(p: Node3D, jetpack: Node3D) -> Node3D:
	_shared()
	var f := Node3D.new()
	f.set_script(load("res://player/jet_flame.gd"))
	f.name = "JetFlame"
	f.player = p
	jetpack.add_child(f)
	return f

func _ready():
	flame = MeshInstance3D.new()
	flame.name = "Flames"
	flame.mesh = _mesh
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.visibility_range_end = 150.0
	flame.custom_aabb = AABB(Vector3(-0.35, -1.2, -0.15), Vector3(0.7, 1.3, 0.5))  # wobble + overshoot
	flame.visible = false
	add_child(flame)
	embers = CPUParticles3D.new()
	embers.name = "Embers"
	embers.mesh = _ember_mesh
	embers.amount = 12
	embers.lifetime = 0.42
	embers.emitting = false
	embers.local_coords = false
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	embers.emission_points = PackedVector3Array([NOZZLES[0] + Vector3.DOWN * 0.2, NOZZLES[1] + Vector3.DOWN * 0.2])
	embers.direction = Vector3.DOWN
	embers.spread = 14.0
	embers.initial_velocity_min = 2.5
	embers.initial_velocity_max = 4.5
	embers.gravity = Vector3(0, -3.0, 0)
	embers.damping_min = 1.0
	embers.damping_max = 2.0
	embers.scale_amount_min = 0.5
	embers.scale_amount_max = 1.2
	embers.color_ramp = _ember_ramp
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	embers.visibility_range_end = 60.0
	add_child(embers)

func _process(dt: float):
	var target: float = 0.0
	if is_instance_valid(player) and player.mode == "jetpack" and not player.parked:
		target = player.jet_fire
	if target >= 0.9 and level < 0.5 and _kick <= 0.0:  # ignition: a short overshoot and a puff
		_kick = 0.35
		if level < 0.2 and player.visible and is_visible_in_tree():
			PUFF.spawn(player, global_transform * Vector3(0, -0.25, 0.09), 0.45)
	_kick = maxf(0.0, _kick - dt * 1.6)
	level = move_toward(level, target, dt * (9.0 if target > level else 5.0))
	var on := level > 0.02
	if flame.visible != on: flame.visible = on
	if on:
		var f := level + _kick
		var w := 0.7 + 0.3 * minf(f, 1.0)
		flame.scale = Vector3(w, f, w)  # shader heat = Y / X
	var burn := level > 0.7 and is_visible_in_tree()
	if embers.emitting != burn: embers.emitting = burn
