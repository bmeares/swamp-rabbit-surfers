extends SceneTree
# b38: ground vs the Peace Center monument (landmark-local), headless.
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
	print("PEACE pc origin ", pc.origin)
	for lz in [-29.0, -31.0, -33.0, -36.0, -40.0, -45.0]:
		for lx in [-10.0, 1.0, 10.0]:
			var g: Vector3 = pc * Vector3(lx, 0, lz)
			print("PEACE local(%.0f,%.0f) terrain %.2f surface %.2f ground_y %.2f" % [lx, lz, w.terrain.height(g.x, g.z) - pc.origin.y, w.surface_y(Vector2(g.x, g.z)) - pc.origin.y, w.ground_y(Vector2(g.x, g.z)) - pc.origin.y])
	quit(0)
