extends Node3D
# Lightweight procedural beds; identical location, rules and rewards in Three.js.
const RULES = preload("res://content/community_rules.gd")
const DATA = "res://data/community.json"
const SAYS := {"plant": "F to plant %s", "water": "F to water the %s", "grow": "The %s are coming up. Take a little ride.", "harvest": "F to pick the %s"}
const DID := {"water": "%s are in the ground. They look thirsty.", "grow": "Good. The sun does the rest.", "plant": "%s for the whole street."}
var main: Node
var data: Dictionary
var crops := {}
var built := false

func _ready():
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))

func state(s: Dictionary) -> Dictionary:
	if not s.get("community") is Dictionary: s.community = {}
	return RULES.state(s.community)

func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m

func _build():
	for p in data.plots:
		var g := Node3D.new()
		g.position = main.ground(Vector2(p.xz[0], p.xz[1]))
		add_child(g)
		_box(g, Vector3(2.8, 0.25, 1.8), Vector3(0, 0.12, 0), Color("503724"))
		for side in [-1, 1]:
			_box(g, Vector3(3, 0.35, 0.12), Vector3(0, 0.18, side * 0.96), Color("a28459"))
			_box(g, Vector3(0.12, 0.35, 2), Vector3(side * 1.45, 0.18, 0), Color("a28459"))
		var c := Node3D.new()
		g.add_child(c)
		crops[p.id] = c
		for dx in [-0.8, 0.0, 0.8]:
			for dz in [-0.4, 0.4]:
				_box(c, Vector3(0.13, 0.6, 0.13), Vector3(dx, 0.52, dz), Color("526f38"))
				_box(c, Vector3(0.4, 0.22, 0.3), Vector3(dx, 0.8, dz), Color("e7ba48") if p.crop == "Sunflowers" else Color("789d43"))
	var sign := Label3D.new()
	sign.text = data.name + "\nPlant · Water · Harvest"
	sign.font_size = 38
	sign.pixel_size = 0.005
	sign.visibility_range_end = 45.0
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = main.ground(Vector2(data.center[0], data.center[1])) + Vector3.UP * 2.5
	add_child(sign)
	built = true

func _process(dt: float):
	# Server advances each rider's garden only during active play; pause stops this node.
	if multiplayer.is_server():
		for id in main.econ:
			if main.players.has_node(str(id)):
				var s := state(main.econ[id])
				s.elapsed += dt
	var player: Node = main.me()
	if player == null: return
	var near: bool = Vector2(player.position.x, player.position.z).distance_to(Vector2(data.center[0], data.center[1])) < 180
	if near and not built: _build()
	visible = near
	if not near or not built: return
	var s := state(main.save)
	if not multiplayer.is_server(): s.elapsed += dt  # client display prediction, server validates harvest
	for id in crops:
		var k: String = RULES.stage(s, id, data)
		crops[id].visible = k != "plant"
		crops[id].scale.y = 1.0 if k == "harvest" else 0.45

func target(player: Node) -> Dictionary:
	if player.mode != "walk": return {}
	var s := state(main.save)
	var best := float(data.radius)
	var found := {}
	for p in data.plots:
		var at := Vector2(p.xz[0], p.xz[1])
		var distance := Vector2(player.position.x, player.position.z).distance_to(at)
		if distance < best and absf(player.position.y - main.ground(at).y) < 3.0:  # the ground last: she is far away nearly always
			best = distance
			found = p
	return found

func prompt(player: Node) -> String:
	var p := target(player)
	if p.is_empty(): return ""
	var s := state(main.save)
	var k: String = RULES.stage(s, p.id, data)
	return SAYS[k] % p.crop.to_lower()

func use(player: Node) -> bool:
	var p := target(player)
	if p.is_empty(): return false
	request.rpc_id(1, p.id)
	return true

@rpc("any_peer", "call_local", "reliable")
func request(id: String):
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0: peer = multiplayer.get_unique_id()
	var player: Node = main.players.get_node_or_null(str(peer))
	if player == null or player.mode != "walk" or not main.econ.has(peer): return
	var targets: Array = data.plots
	var hits: Array = targets.filter(func(p): return p.id == id)
	if hits.is_empty(): return
	var pos: Vector3 = main.ground(Vector2(hits[0].xz[0], hits[0].xz[1]))
	if Vector2(player.position.x - pos.x, player.position.z - pos.z).length() >= data.radius or absf(player.position.y - pos.y) >= 3.0: return
	var result: Dictionary = RULES.act(state(main.econ[peer]), id, data)
	if result.is_empty(): return
	main._award(peer, int(result.bucks), DID[RULES.stage(state(main.econ[peer]), id, data)].replace("%s", hits[0].crop))
	if result.get("kind") == "garden": _picked.rpc_id(peer, id)

# The outing belongs to whoever picked (interact/minigames.gd): her own card, her own journal.
@rpc("authority", "call_local", "reliable")
func _picked(id: String):
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.get("explore") and ix.explore.get("minigames") and ix.explore.bind(): ix.explore.minigames.note("garden", id)
