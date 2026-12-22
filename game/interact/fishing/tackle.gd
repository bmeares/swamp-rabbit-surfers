extends Node3D
# What one person has in the water: the rod, the line, the float, the rings it makes, the shadow that comes for it, and
# whatever hangs on the hook. It only draws; session.gd says what happens. Everything is built once, before anybody casts,
# and moved every drawn frame.
const ROD_M := 1.9
const FLOAT_M := .155
const RINGS := 7
const RING_S := 1.5
const LIFT := .028           # m the flat things lie above the water
static var _kit := {}        # name -> Mesh
static var _coat: ShaderMaterial
static var _wood: ShaderMaterial
static var _dark: ShaderMaterial

var rod := MeshInstance3D.new()
var line := thread_mesh()
var bob := MeshInstance3D.new()
var shade := MeshInstance3D.new()
var fish := MeshInstance3D.new()
var reel_turn := 0.0
var _rings: Array[MeshInstance3D] = []
var _ages := PackedFloat32Array()
var _secs := PackedFloat32Array()
var _next := 0
var _bend := 0.0
var _way := Vector3.BACK

# All models of the kit, read once (fishing.gd, while the loading picture is up).
static func prepare():
	if not _kit.is_empty(): return
	var scene: Node = load("res://interact/fishing/art/fish.glb").instantiate()
	for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false): _kit[String(m.name)] = m.mesh
	scene.free()
	_coat = ShaderMaterial.new()
	_coat.shader = preload("res://interact/fishing/fish.gdshader")
	_coat.set_shader_parameter("sheet", load("res://interact/fishing/art/fish_paint.png"))
	_wood = ShaderMaterial.new()
	_wood.shader = preload("res://interact/fishing/rod.gdshader")
	_dark = ShaderMaterial.new()
	_dark.shader = preload("res://interact/fishing/shadow.gdshader")
	_dark.render_priority = 1

static func model(id: String) -> Mesh:
	prepare()
	return _kit.get(id)

static func coat() -> ShaderMaterial:
	prepare()
	return _coat

# One thing out of the kit, for the fence, the scrapbook and the wall.
static func piece(id: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = id
	m.mesh = model(id)
	m.material_override = _wood if id == "rod" else _coat
	return m

func _init():
	prepare()
	name = "Tackle"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	rod.mesh = _kit.rod
	rod.material_override = _wood
	bob.mesh = _kit.float
	bob.material_override = _coat
	bob.scale = Vector3.ONE * FLOAT_M
	fish.material_override = _coat
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE
	shade.mesh = sheet
	shade.material_override = _dark
	var ripple := ShaderMaterial.new()
	ripple.shader = preload("res://interact/fishing/ring.gdshader")
	ripple.render_priority = 2
	for i in RINGS:
		var r := MeshInstance3D.new()
		r.mesh = sheet
		r.material_override = ripple
		_rings.append(r)
		_ages.append(1.0)
		_secs.append(RING_S)
	for m: MeshInstance3D in [rod, line, bob, shade, fish] + _rings:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if m in [rod, fish] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)

static func thread_mesh() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if not _kit.has("line"): _kit.line = _strip(28)
	m.mesh = _kit.line
	m.material_override = ShaderMaterial.new()
	m.material_override.shader = preload("res://interact/fishing/line.gdshader")
	m.material_override.render_priority = 3
	m.custom_aabb = AABB(Vector3.ONE * -16.0, Vector3.ONE * 32.0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

static func _strip(n: int) -> ArrayMesh:
	var at := PackedVector3Array(); var uv := PackedVector2Array(); var idx := PackedInt32Array()
	for i in n + 1:
		for k in 2:
			uv.append(Vector2(i / float(n), k))
			at.append(Vector3(i / float(n), k, 0))
		if i < n: idx.append_array([i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 3, i * 2 + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# --- rod and line -------------------------------------------------------------------------------------------------------------
# base: the butt, along: where the tip points, up: the side the reel does not hang on.
func hold(base: Vector3, along: Vector3, up := Vector3.UP):
	var y := along.normalized()
	var z := -(up - y * up.dot(y)).normalized()
	rod.global_transform = Transform3D(Basis(y.cross(z), y, z), base)

# amount: m at the tip; toward: a direction in the world, the part of it across the rod counts.
func pull(amount: float, toward: Vector3):
	var y := rod.global_basis.y
	var across := toward - y * toward.dot(y)
	_way = (rod.global_basis.inverse() * across).normalized() if across.length() > .01 else Vector3.BACK
	_bend = amount
	rod.set_instance_shader_parameter("bend", amount)
	rod.set_instance_shader_parameter("way", _way)

func tip() -> Vector3: return tip_of(rod, _bend, _way)

# The same curve as in rod.gdshader.
static func tip_of(which: Node3D, bend: float, way: Vector3) -> Vector3:
	return which.global_transform * (Vector3(0, ROD_M - .55 * bend * bend, .012) + way * bend)

func thread(to: Vector3, sag: float):
	var from := tip()
	line.global_position = from
	line.set_instance_shader_parameter("start", Vector3.ZERO)
	line.set_instance_shader_parameter("end", to - from)
	line.set_instance_shader_parameter("sag", sag)

# --- on the water ---------------------------------------------------------------------------------------------------------------
func ring(at: Vector3, size: float, strength := 1.0, secs := RING_S):
	var r := _rings[_next]
	r.global_position = at + Vector3.UP * (LIFT + .004 * _next)
	r.scale = Vector3(size, 1, size)
	r.set_instance_shader_parameter("strength", strength)
	r.set_instance_shader_parameter("age", 0.0)
	r.visible = true
	_ages[_next] = 0.0
	_secs[_next] = secs
	_next = (_next + 1) % RINGS

# heading: where its nose points.
func swim(at: Vector3, heading: Vector3, long: float, fade: float, beat: float, swing := .10):
	shade.visible = fade > .01
	if not shade.visible: return
	var x := -Vector3(heading.x, 0, heading.z).normalized()     # the picture runs from the nose to the tail
	shade.global_transform = Transform3D(Basis(x * long, Vector3.UP, x.cross(Vector3.UP) * long * .62), at + Vector3.UP * (LIFT - .008))
	shade.set_instance_shader_parameter("fade", fade)
	shade.set_instance_shader_parameter("beat", beat)
	shade.set_instance_shader_parameter("swing", swing)

func dusk(night: float):
	_dark.set_shader_parameter("night", night)

func hang(id: String):
	fish.mesh = _kit.get(id)
	fish.set_instance_shader_parameter("beat", 0.0)

func tick(dt: float):
	for i in RINGS:
		if _ages[i] >= 1.0: continue
		_ages[i] = minf(1.0, _ages[i] + dt / _secs[i])
		_rings[i].set_instance_shader_parameter("age", _ages[i])
		if _ages[i] >= 1.0: _rings[i].visible = false

func away():
	for m: MeshInstance3D in [rod, line, bob, shade, fish] + _rings: m.visible = false
	_ages.fill(1.0)
