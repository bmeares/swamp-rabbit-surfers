extends SceneTree
# b37: list the scattered trees (world.tree_spots) in the Peace Center's street frontage, in landmark-local metres.
var host: Node
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var w = host.get_node("World")
	w.stream_focus = Vector2(-52.9, -230.2)
	w.stream([Vector2(-52.9, -230.2)])
	for i in 600: await process_frame
	var pc: Transform3D = w.landmarks.peace_center.transform
	var inv := pc.affine_inverse()
	print("PEACE pc origin ", pc.origin, " spots ", w.tree_spots.size())
	for i in w.tree_spots.size():
		var q: Vector2 = w.tree_spots[i]
		var l: Vector3 = inv * Vector3(q.x, pc.origin.y, q.y)
		if absf(l.x) < 45.0 and l.z > -90.0 and l.z < -25.0:
			print("PEACE_TREE local (%.1f, %.1f) %s" % [l.x, l.z, w.tree_species[i] if i < w.tree_species.size() else "?"])
	quit(0)
