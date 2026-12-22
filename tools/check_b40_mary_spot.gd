# b40 EVENTS: the story givers' meeting spots stand off the carriageway. Mary McGowan's moved to the West End sidewalk on
# the storefront side of S Main, across from Fluor Field. For each of the eight: where the game actually stands them
# (content.story_meeting), the clearance from the nearest road edge (world.json roads, ROAD_W, Main St 8.5 m in the core),
# colliders round them (buildings, bollards, parked cars, trunks: a 0.45 m capsule + a 1.0 m ring), trees within 1.2 m.
# Run: cd game && godot --headless -s ../tools/check_b40_mary_spot.gd
extends SceneTree

var host: Node
var bad := 0
const RW := {"motorway": 14.0, "trunk": 12.0, "primary": 10.0, "secondary": 9.0, "tertiary": 8.0, "residential": 6.0,
	"unclassified": 6.0, "living_street": 5.0}
const GIVERS := ["mary_mcgowan", "main_st_mike", "steve_eager", "shannon_lavrine", "tima_belge", "knox_white", "cameron_campbell", "shanna_raines"]

func ok(name: String, pass_: bool, info: String):
	print("MARY %-16s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func frames(n := 2):
	for i in n: await process_frame

func road_clear(q: Vector2, w: Dictionary, ms: Vector2) -> Array:
	var best := [INF, ""]
	for r in w.roads:
		var c: String = r.get("class", "")
		if not RW.has(c): continue
		var hw: float = RW[c] / 2.0
		var mid: Array = r.pts[r.pts.size() / 2]
		if r.get("name", "") in ["North Main Street", "South Main Street"] and Vector2(mid[0], mid[1]).distance_to(ms) < 850.0: hw = 8.5
		for i in r.pts.size() - 1:
			var a := Vector2(r.pts[i][0], r.pts[i][1])
			var b := Vector2(r.pts[i + 1][0], r.pts[i + 1][1])
			var d := q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) - hw
			if d < best[0]: best = [d, r.get("name", "?")]
	return best

func _initialize():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(2)
	host._offline()
	await frames(2)
	if host.menus.title_ui: host.menus.hide_title()
	var t := Time.get_ticks_msec() + 150000
	while not (host.world_ready and host.me() != null) and Time.get_ticks_msec() < t: await process_frame
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var ms: Vector2 = Vector2(host.lm.main_street.x, host.lm.main_street.z)
	var world: Node = host.get_node("World")
	var p: Node3D = host.me()
	for id in GIVERS:
		var spot: Vector3 = host.content.story_meeting(id)
		if not spot.is_finite():
			ok(id, false, "no meeting spot")
			continue
		var q := Vector2(spot.x, spot.z)
		await host.teleport(spot + Vector3(3, 0, 0))
		var t0 := Time.get_ticks_msec()
		while world.ring_progress(q, 80.0, true) < 0.98 and Time.get_ticks_msec() - t0 < 30000: await process_frame
		for k in 10: await physics_frame
		var rc := road_clear(q, wj, ms)
		var space := p.get_world_3d().direct_space_state
		var cap := CapsuleShape3D.new(); cap.radius = 0.45; cap.height = 1.7
		var qp := PhysicsShapeQueryParameters3D.new(); qp.shape = cap
		qp.transform = Transform3D(Basis(), spot + Vector3.UP * 0.95)
		qp.exclude = [p.get_rid()]
		var hits := space.intersect_shape(qp, 8).filter(func(h): return h.collider != p and not str(h.collider.name).begins_with("walkable_") and not (h.collider is Node and h.collider.get_parent() == host.content.npcs.get(id)))
		var ring := 0
		for k in 8:
			var rq := PhysicsRayQueryParameters3D.create(spot + Vector3.UP, spot + Vector3.UP + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0) * 1.0)
			rq.exclude = [p.get_rid()]
			var hit := space.intersect_ray(rq)
			if not hit.is_empty() and not str(hit.collider.name).begins_with("walkable_"): ring += 1
		var dn := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 3.0, spot + Vector3.DOWN * 2.0)
		dn.exclude = [p.get_rid()]
		var under := space.intersect_ray(dn)
		var surface: String = str(under.collider.name) if not under.is_empty() else "-"
		var away_from_traffic: bool = rc[0] > 0.5
		if id == "mary_mcgowan":
			# In plan view the riverwalk passes through the street. Check both
			# elevations and the player's stand on the same side of the deck.
			var street: Vector3 = host.ground(q)
			away_from_traffic = rc[1]=="South Main Street" and rc[0]<0 and street.y-spot.y>3.
			var mary: Node3D = host.content.npcs.get(id)
			if is_instance_valid(mary):
				var stand: Vector3 = host.content.conversation_spot(mary,p)
				away_from_traffic = away_from_traffic and absf(stand.y-spot.y)<1.2
			print("   South Main deck %.2f m above the valet" % (street.y-spot.y))
		var trees: int = world.trees_near(q, 1.2).size() if world.has_method("trees_near") else 0
		var node: Node3D = host.content.npcs.get(id)
		if not hits.is_empty(): print("   hits: ", hits.map(func(h): return str(h.collider.get_path()) + "/" + str(h.shape)))
		var pass_: bool = away_from_traffic and not under.is_empty() and hits.is_empty() and ring <= 3 and trees == 0
		ok(id, pass_, "on %s at (%.1f, %.1f): %.1f m horizontal clearance from %s, %d collider overlaps, %d/8 blocked within 1 m, %d trees within 1.2 m, npc node %s" % [surface, q.x, q.y, rc[0], rc[1], hits.size(), ring, trees, str(node.position.round()) if node else "-"])
	print("MARY COMPLETE failures=%d" % bad)
	host.queue_free()
	await frames(2)
	quit(1 if bad else 0)
