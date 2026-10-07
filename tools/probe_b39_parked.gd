extends SceneTree
# b39 WORLD probe: parked cars within the near-LOD ranges (35 m Low / Deck, 70 m High) of Main St points, and the LOD1
# triangles that adds (read-only, headless).
var host: Node
func _initialize(): call_deferred("run")
func run():
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var w = host.get_node("World")
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	var pos := PackedVector2Array()
	for tk in w._parked:
		for cell in w._parked[tk]:
			for kind in w._parked[tk][cell]:
				for xf: Transform3D in w._parked[tk][cell][kind][0]:
					pos.append(Vector2(xf.origin.x, xf.origin.z))
	var tris := 3824
	for p in [Vector2(150, -460), Vector2(200, -590), Vector2(250, -725), Vector2(300, -860), Vector2(116, -373)]:
		var n35 := 0
		var n70 := 0
		for q in pos:
			var d := q.distance_to(p)
			if d < 35.0: n35 += 1
			if d < 70.0: n70 += 1
		print("PARKED at %s: %d within 35 m (%d LOD1 tris), %d within 70 m (%d tris); total parked %d" % [p, n35, n35 * tris, n70, n70 * tris, pos.size()])
	quit(0)
