extends "res://content/delegates.gd"
# Reuse the existing surface-tested, animated Story follower implementation.
# Three anonymous neighbors can follow whoever last led a route stop.
var ride: Node
var leader: Node3D

func _physics_process(dt: float):
	_t -= dt
	if _t <= 0.0:
		_t = .5
		_decide()
	if people.is_empty() or not is_instance_valid(leader): return
	_follow(leader, dt)

func _decide():
	if not is_instance_valid(ride) or not ride._available() or ride.phase() != 3:
		_clear(); return
	var state: Dictionary = ride.snapshot()
	leader = ride.riders().get(str(state.get("leader", "")), content.main.me())
	if not is_instance_valid(leader) or content.main.me().global_position.distance_to(leader.global_position) > SHOW_M:
		_clear(); return
	anchor = leader.global_position; mode = "follow"
	if people.is_empty():
		_face = Basis(Vector3.UP, ride._facing(leader)) * Vector3.BACK
		_spawn_at_slots(leader)

func _spawn_at_slots(_player: Node3D):
	for i in 3:
		var row: Dictionary = ROWS[i].duplicate()
		row.id = "community_ride_neighbor_%d" % i
		row.outfit_style = "runner"; row.outfit_colour = ["#277f7b", "#e8b855", "#c66c4b"][i]
		var node := Node3D.new(); node.name = row.id
		var body: Node3D = content.npc_body(row); node.add_child(body)
		var lod: Node3D = body.get_meta("lod1") if body.has_meta("lod1") else null
		if is_instance_valid(lod): node.add_child(lod); body.remove_meta("lod1")
		content.add_child(node); people.append(node)
		node.global_position = _slot(i); node.set_meta("placed", true)
		node.rotation.y = atan2(-_face.x, -_face.z)

func _exit_tree():
	_clear()
