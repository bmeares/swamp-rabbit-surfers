extends RefCounted
# Mike's chalkboard on the sidewalk beside his door. After her first delivery a new pizza is drawn on it: one good tomato
# (Walt Pruitt's, content/first_door.gd) and lots of cheese, and the bicycle it left on. It stays there for good. Pictures
# only: Mike is a real person, and nobody writes new words for him.
const GEAR = preload("res://player/gear_visuals.gd")
const AT := Vector2(141.02, -598.75)   # in front of the flower box, between the door and the window
const FACE := Vector2(0.394, -0.919)   # to the street, like the shop itself
const WOOD := Color("a9703c")
const SLATE := Color("2f3a36")
const TOMATO := Color("d93a26")
const LEAF := Color("6f9a48")
const CRUST := Color("c98a45")
const CHEESE := Color("f2c14e")
const CHALK := Color("ece7da")

# Its front looks along +Z.
static func build() -> Node3D:
	var easel := Node3D.new()
	easel.name = "MikesBoard"
	for lean in [-12.0, 12.0]:
		var leaf := Node3D.new()
		leaf.position = Vector3(0, 1.16, 0)
		leaf.rotation_degrees.x = lean
		easel.add_child(leaf)
		GEAR.box(leaf, Vector3(0.62, 1.04, 0.018), Vector3(0, -0.55, 0), SLATE)
		for x in [-0.32, 0.32]: GEAR.box(leaf, Vector3(0.045, 1.18, 0.034), Vector3(x, -0.58, 0), WOOD)
		for y in [-0.022, -1.07]: GEAR.box(leaf, Vector3(0.64, 0.045, 0.034), Vector3(0, y, 0), WOOD)
	var front: Node3D = easel.get_child(0)
	_disc(front, 0.086, Vector3(-0.155, -0.245, 0.012), TOMATO)
	for turn in [-62.0, 0.0, 62.0]:
		GEAR.box(front, Vector3(0.022, 0.066, 0.004), Vector3(-0.155, -0.168, 0.016) + Vector3(0, 0.022, 0).rotated(Vector3.BACK, deg_to_rad(turn)), LEAF, Vector3(0, 0, turn))
	_bicycle(front, Vector3(0.115, -0.285, 0.013))
	var pizza := Vector3(0, -0.70, 0)
	_disc(front, 0.235, pizza + Vector3(0, 0, 0.012), CRUST)
	_disc(front, 0.200, pizza + Vector3(0, 0, 0.016), CHEESE)
	for cut in [0.0, 60.0, 120.0]: GEAR.box(front, Vector3(0.42, 0.009, 0.004), pizza + Vector3(0, 0, 0.020), CRUST, Vector3(0, 0, cut))
	for i in 6: _disc(front, 0.036, pizza + Vector3(0.125, 0, 0.020).rotated(Vector3.BACK, deg_to_rad(30.0 + i * 60.0)), TOMATO)
	for part in easel.find_children("*", "GeometryInstance3D", true, false):
		part.visibility_range_end = 60.0
		part.visibility_range_end_margin = 6.0
	return easel

# A few strokes of chalk. `at` is the ground under its pedals.
static func _bicycle(on: Node3D, at: Vector3):
	var back := Vector2(-0.082, 0.056)
	var fore := Vector2(0.082, 0.056)
	var pedals := Vector2(-0.012, 0.050)
	var saddle := Vector2(-0.042, 0.130)
	var neck := Vector2(0.052, 0.128)
	var tyre := TorusMesh.new()
	tyre.inner_radius = 0.049
	tyre.outer_radius = 0.058
	tyre.rings = 24
	tyre.ring_segments = 4
	var chalk := StandardMaterial3D.new()
	chalk.albedo_color = CHALK
	for hub: Vector2 in [back, fore]:
		var wheel := MeshInstance3D.new()
		wheel.mesh = tyre
		wheel.material_override = chalk
		wheel.position = at + Vector3(hub.x, hub.y, 0)
		wheel.rotation_degrees.x = 90
		wheel.scale.y = 0.35
		on.add_child(wheel)
	for line in [[back, pedals], [back, saddle], [pedals, saddle], [saddle, neck], [pedals, neck], [fore, Vector2(0.046, 0.152)],
			[Vector2(0.046, 0.152), Vector2(0.080, 0.158)], [saddle + Vector2(-0.022, 0.006), saddle + Vector2(0.016, 0.006)]]:
		var way: Vector2 = line[1] - line[0]
		var mid: Vector2 = (line[0] + line[1]) * 0.5
		GEAR.box(on, Vector3(way.length() + 0.006, 0.0085, 0.004), at + Vector3(mid.x, mid.y, 0), CHALK, Vector3(0, 0, rad_to_deg(way.angle())))

static func _disc(on: Node3D, r: float, at: Vector3, color: Color):
	GEAR.cyl(on, r, r, 0.004, at, color, Vector3(90, 0, 0), 0.0, 28)
