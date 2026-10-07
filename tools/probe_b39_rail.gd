extends SceneTree
var host: Node
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var w = host.get_node("World")
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	print("RAILP srt idx ", wj.srt.slice(0, 10), " size ", wj.srt.size())
	var p := Vector2(-777.0, -437.0)
	var best := [INF, -1, -1]
	for li in wj.trail.size():
		var l: Array = wj.trail[li]
		for i in l.size() - 1:
			var a := Vector2(l[i][0], l[i][1]); var b := Vector2(l[i+1][0], l[i+1][1])
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d < best[0]: best = [d, li, i]
	print("RAILP nearest trail line ", best, " in srt ", wj.srt.has(best[1]) or wj.srt.has(float(best[1])))
	var l2: Array = wj.trail[best[1]]
	var a2 := Vector2(l2[best[2]][0], l2[best[2]][1]); var b2 := Vector2(l2[best[2]+1][0], l2[best[2]+1][1])
	var d2 := (b2 - a2).normalized()
	for side: float in [-1.0, 1.0]:
		var nrm: Vector2 = Vector2(-d2.y, d2.x) * side
		var q: Vector2 = p + nrm * 2.85
		print("RAILP side %s y=%.2f gy=%.2f road_push=%s deck=%s in_falls=%s" % [side, w.surface_y(p, true), w.surface_y(p + nrm * 3.25, true), w._road_push(q, 1.0), w.deck_top(p), w._in_falls(p)])
	var mi = w.get_node_or_null("srt_bank_rails_mesh")
	if mi:
		var fc: PackedVector3Array = mi.mesh.get_faces()
		var nn := 0
		for v in fc:
			if Vector2(v.x, v.z).distance_to(p) < 40.0: nn += 1
		print("RAILP mesh faces %d near %d aabb %s visible %s range %s" % [fc.size() / 3, nn, mi.get_aabb(), mi.visible, mi.visibility_range_end])
	var body = w.get_node_or_null("srt_bank_rails_col")
	var near := 0
	var tot := 0
	if body:
		for cs in body.get_children():
			tot += 1
			if Vector2(cs.position.x, cs.position.z).distance_to(p) < 40.0: near += 1
	print("RAILP rails total %d near %d; trail_junctions near: %s" % [tot, near, Array(w.trail_junctions).filter(func(j): return j.distance_to(p) < 30.0)])
	quit(0)
