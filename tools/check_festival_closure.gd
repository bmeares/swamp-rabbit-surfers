# Street closure while a street festival is active (events.gd closure API, traffic.gd, crowd/trolley.gd, content.gd buses,
# world_builder.gd parked bays). Forces Fall for Greenville active (festival override, as the pause menu does), simulates
# 60 s with the player parked 60+ m off the closed street, and asserts (after a 3 s grace) zero moving cars, zero visible
# trolley / Greenlink bus inside the closure and zero enabled / drawn parked cars in its bays; then ends the festival and
# asserts the traffic, the buses, the trolley and the parked cars are back. Also reports the baseline (cars in the same
# footprint with no festival) so a pass is meaningful.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_festival_closure.gd
extends SceneTree

const GEO = preload("res://crowd/geo.gd")
const FEST := "fall_for_greenville"
const GRACE := 3.0

class Stub extends Node3D:
	var wj := {}
	var lm := {}
	var econ := {1: {"bucks": 500}}
	var save := {}
	var msg := ""
	var env = null
	var content = null
	var dedicated := false
	var menus: Node
	var detail_radius_m := 150.0
	var terrain: Node3D
	var p: Node3D
	func me(): return p
	func ground(xz: Vector2, _under := false, _lift := true, _near_y := NAN) -> Vector3: return Vector3(xz.x, terrain.height(xz.x, xz.y), xz.y)
	func anchor(_id: String, _n: String, fb: Vector3) -> Vector3: return fb
	@rpc("any_peer", "call_local", "reliable")
	func set_save(s: Dictionary, text: String):
		save = s
		msg = text

class StubContent extends Node:
	var riding = null
	var talk = null
	var menu = null
	var photo_cam = null
	func board(_p: Node3D, b: Dictionary): riding = b

var bad := 0
var main: Stub
var crowd: Node
var ev: Node
var p: Node3D
var fp := PackedVector2Array()  # the festival's closed footprint (kept while open)

func inside(q: Vector2, margin := 10.0) -> bool:
	return ev.dist_to_path(fp, q) < margin

func ok(name: String, pass_: bool, info: String):
	print("%-10s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func cars_in_closure() -> int:
	var n := 0
	for c in crowd.traffic.cars:
		if inside(c.xz):
			n += 1
	return n

func _initialize():
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	await process_frame
	crowd = root.get_node_or_null("Crowd")
	ev = root.get_node_or_null("Events")
	if crowd == null or ev == null:
		print("FAIL autoloads")
		quit(1)
		return
	for c in root.get_children():
		if c != crowd and c != ev and c.name != "Audio": c.process_mode = Node.PROCESS_MODE_DISABLED
	ev.process_mode = Node.PROCESS_MODE_DISABLED
	ev.ablate_event_population = true  # no props / crowds: the closure is what is under test
	main = Stub.new()
	main.name = "Main"
	main.wj = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		main.lm[l.id] = Vector3(l.x, 0, l.z)
	main.terrain = load("res://world/terrain.gd").new()
	main.terrain.server = true
	main.add_child(main.terrain)
	main.content = StubContent.new()
	main.add_child(main.content)
	p = load("res://player/player.gd").new()
	p.name = "1"
	p.parked = true
	main.p = p
	main.add_child(p)
	root.add_child(main)
	crowd.fixed = {"hour": 14.0, "day": 2, "season": "spring"}
	# The terrain stub is ready immediately, transit still has to load the street graph.
	await crowd.ensure_ready(main)
	for _i in 3: await physics_frame
	var tr: Node = crowd.traffic
	# the closure footprint, then back to no festival for the baseline
	ev.festival_override = FEST
	ev.refresh()
	ok("api", ev.closures().size() == 1 and ev.closures()[0].size() >= 2 and ev.closed_ids == [FEST] and ev.is_road_closed(ev.closures()[0][ev.closures()[0].size() / 2]), "%s closes %d polyline(s), %.0f m of Main St" % [FEST, ev.closures().size(), ev.path_len(ev.closures()[0]) if ev.closures().size() else 0.0])
	var path: PackedVector2Array = ev.closures()[0]
	fp = path
	var mid: Vector2 = ev.path_at(path, ev.path_len(path) * 0.5)[0]
	var signals := [0]
	ev.closure_changed.connect(func(_c): signals[0] += 1)
	ev.festival_override = ""
	ev.refresh()
	ok("reopen", ev.closures().is_empty() and not ev.is_road_closed(mid) and signals[0] == 1, "no festival: nothing closed, closure_changed fired %d time" % signals[0])
	# player parked 60+ m off the closed street, 20+ m off every road (a standing player holds cars up, and is 'seen' within 45 m)
	var spot := Vector2.INF
	for rad in range(80, 260, 10):
		for k in 24:
			var q := mid + Vector2.from_angle(k * TAU / 24.0) * rad
			var dmin := INF
			for r in tr.roads:
				dmin = minf(dmin, GEO.dist(r.line, q))
			if dmin > 20.0 and ev.dist_to_path(path, q) > 60.0:
				spot = q
				break
		if spot != Vector2.INF: break
	p.global_position = main.ground(spot) + Vector3.UP * 0.2
	for _i in 3: await physics_frame
	crowd.census(true)
	tr.census(true, crowd.player_xz())
	var t := 0.0
	var dt := 1.0 / 60.0
	var base_max := 0
	while t < 25.0:
		await physics_frame
		t += dt
		base_max = maxi(base_max, cars_in_closure())
	print("BASELINE up to %d cars in the footprint with no festival" % base_max)
	ok("baseline", base_max > 0, "%d cars use the street when it is open (else the check proves nothing)" % base_max)

	# --- parked bays: a stub builder with cars in the closed street and cars far away
	var wb: Node = load("res://world/world_builder.gd").new()
	var inside_i := []
	var tkey := func(q: Vector2) -> Vector2i: return Vector2i(floori(q.x / wb.TILE), floori(q.y / wb.TILE))
	var pts_in := []
	for i in 12:
		var a: Array = ev.path_at(path, 40.0 + i * 3.12)
		pts_in.append(a[0] + Vector2(-a[1].y, a[1].x) * 7.0)  # an angled stall's car, ~7 m off the centre line
	var pts_out := []
	for i in 12:
		pts_out.append(spot + Vector2(i * 3.12, 0.0))
	var tk_of := {}
	for q in pts_in + pts_out:
		var tk: Vector2i = tkey.call(q)
		var cell := Vector2i(floori(q.x / wb.PARKED_CELL), floori(q.y / wb.PARKED_CELL))
		var xf := Transform3D(Basis(), Vector3(q.x, 0.1, q.y))
		var g: Array = wb._parked.get_or_add(tk, {}).get_or_add(cell, {}).get_or_add("sedan", [[], []])
		g[0].append(xf)
		g[1].append(Color.WHITE)
		if not wb._parked_col.has(tk): wb._parked_col[tk] = []
		wb._parked_col[tk].append(Vector3(1.9, 1.45, 4.5))
		wb._parked_col[tk].append(xf * Transform3D(Basis(), Vector3(0, 0.62, 0)))
		tk_of[tk] = true
	var parked_count := func() -> Array:  # [drawn in closure, enabled in closure, drawn total, enabled total]
		var out := [0, 0, 0, 0]
		for tk in tk_of:
			for cell: Vector2i in wb._parked[tk]:
				for kind: String in wb._parked[tk][cell]:
					var mi := wb._tile(tk).get_node_or_null("parked_%s_%d_%d" % [kind, cell.x, cell.y]) as MultiMeshInstance3D
					if mi == null: continue
					var shut: PackedInt32Array = mi.get_meta("parked_shut", PackedInt32Array())
					var xfs: Array = wb._parked[tk][cell][kind][0]
					for i in xfs.size():
						var drawn: bool = not shut.has(i)
						out[2] += int(drawn)
						if inside(Vector2(xfs[i].origin.x, xfs[i].origin.z), 11.0): out[0] += int(drawn)
			var body: StaticBody3D = wb.tile_bodies.get(tk)
			if body:
				for cs: CollisionShape3D in body.get_children():
					out[3] += int(not cs.disabled)
					if inside(Vector2(cs.transform.origin.x, cs.transform.origin.z), 11.0): out[1] += int(not cs.disabled)
		return out
	for tk in tk_of:
		wb._parked_emit(tk)
		while true:
			var more: Array = wb._parked_col_emit(tk)
			if more.is_empty(): break
	var pc0: Array = parked_count.call()
	ok("parked_0", pc0[0] == 12 and pc0[1] == 12 and pc0[2] == 24 and pc0[3] == 24, "open street: %d cars drawn / %d colliders in the bays, %d / %d in all" % [pc0[0], pc0[1], pc0[2], pc0[3]])

	# --- buses on a stub content: a route along the street (out and back) with stops inside and outside the closure
	var c: Node = load("res://content/content.gd").new()  # not in the tree: only the functions
	c.main = main
	var route_pts := PackedVector2Array()
	var a0: Array = ev.path_at(path, 0.0)
	route_pts.append(a0[0] - a0[1] * 150.0)  # start 150 m before the closure (open street)
	for i in range(0, int(ev.path_len(path)), 20):
		route_pts.append(ev.path_at(path, float(i))[0])
	var z: Array = ev.path_at(path, ev.path_len(path))
	route_pts.append(z[0] + z[1] * 150.0)
	var cum := PackedFloat32Array([0.0])
	for i in route_pts.size() - 1:
		cum.append(cum[i] + route_pts[i].distance_to(route_pts[i + 1]))
	var stops := [[60.0, "before"], [cum[-1] * 0.5, "in the closure"], [cum[-1] * 0.5 + 200.0, "in the closure 2"], [cum[-1] - 60.0, "after"]]
	var bus_nodes := []
	c.buses = []
	for k in 2:
		var bn := Node3D.new()
		root.add_child(bn)
		bus_nodes.append(bn)
		c.buses.append({"node": bn, "route": {"id": "T%d" % k, "name": "test", "stops": stops}, "pts": route_pts, "cum": cum, "s": float(k) * 60.0, "pause": 0.0, "next": 0, "skel": null, "stop_xz": [], "steer": 0.0, "door_angle": 0.0, "lights": Node3D.new(), "em": []})
	# trolley: start it a little before the closed stretch so it crosses it during the run
	var tro: Node = crowd.trolley
	var has_tro: bool = tro != null and not tro.line.is_empty()

	# --- the festival: 60 s
	signals[0] = 0
	ev.festival_override = FEST
	ev.refresh()
	var pc_shut := 0
	if has_tro:
		tro._recompute_spans()
		var sp: Array = tro._spans[0] if not tro._spans.is_empty() else [200.0, 300.0]
		tro.t.s = maxf(0.0, sp[0] - 40.0)
		tro.t.next = 0
		while tro.stops[tro.t.next][0] < tro.t.s: tro.t.next += 1
		tro.t.pause = 0.0
	var moving := 0
	var cars_bad := 0
	var bus_bad := 0
	var bus_stop_bad := 0
	var trolley_bad := 0
	var trolley_held := 0
	var max_after_grace := 0
	var saw_signal: bool = signals[0] >= 1
	t = 0.0
	while t < 60.0:
		await physics_frame
		t += dt
		c._bus_tick(dt)
		if t < GRACE:
			continue
		var n := cars_in_closure()
		max_after_grace = maxi(max_after_grace, n)
		for car in crowd.traffic.cars:
			if inside(car.xz):
				cars_bad += 1
				if car.v > 0.2: moving += 1
		for b in c.buses:
			var q: Vector2 = Vector2(b.node.position.x, b.node.position.z)
			if b.node.visible and inside(q):
				bus_bad += 1
			if b.pause > 0.0 and inside(q):
				bus_stop_bad += 1
		if has_tro:
			if tro.t.node.visible and inside(tro.t.xz):
				trolley_bad += 1
			if tro.t.node.visible and tro.t.get("closure_held",false):
				trolley_held += 1
	ok("cars", cars_bad == 0, "%d car-samples inside the closure after %.0f s grace (%d moving, most cars at once %d; drops: %s)" % [cars_bad, GRACE, moving, max_after_grace, str(crowd.traffic.stats)])
	ok("buses", bus_bad == 0 and bus_stop_bad == 0, "%d visible-bus samples and %d stopped-bus samples inside the closure; spans %s" % [bus_bad, bus_stop_bad, str(c.buses[0].get("spans", []))])
	ok("bus_spans", not c.buses[0].get("spans", []).is_empty() and c.bus_stop_closed(c.buses[0], 1) and not c.bus_stop_closed(c.buses[0], 0), "stop 1 (in the closure) has paused service, stop 0 (open street) is open")
	if has_tro:
		ok("trolley", trolley_bad == 0 and trolley_held > 0, "%d visible-trolley samples inside the closure (held outside for %d samples)" % [trolley_bad, trolley_held])
	else:
		print("trolley    skip  no trolley line in this world")
	var pc1: Array = parked_count.call()
	ok("parked", pc1[0] == 0 and pc1[1] == 0 and pc1[2] == 12 and pc1[3] == 12, "closed street: %d drawn / %d colliders in the bays (was 12 / 12), the %d / %d elsewhere stay" % [pc1[0], pc1[1], pc1[2], pc1[3]])
	# a tile streamed in during the closure starts empty
	for tk in tk_of:
		for mi in wb._tile(tk).find_children("parked_*", "MultiMeshInstance3D", false, false):
			mi.free()
		wb.tile_bodies[tk].free()
		wb.tile_bodies.erase(tk)
		wb._parked_emit(tk)
		while true:
			var more2: Array = wb._parked_col_emit(tk)
			if more2.is_empty(): break
	var pc1b: Array = parked_count.call()
	ok("parked_new", pc1b[0] == 0 and pc1b[1] == 0 and pc1b[2] == 12 and pc1b[3] == 12, "tiles rebuilt during the closure: %d / %d in the bays" % [pc1b[0], pc1b[1]])

	# --- the festival ends: everything comes back
	ev.festival_override = ""
	ev.refresh()
	ok("signals", ev.closures().is_empty(), "closure_changed fired %d times over start + end" % signals[0])
	var after_back := 0
	var bus_seen_back := false
	if has_tro:
		tro.t.s = 0.0
	crowd.census(true)
	tr.census(true, crowd.player_xz())
	var end_max := 0
	t = 0.0
	while t < 30.0:
		await physics_frame
		t += dt
		c._bus_tick(dt)
		end_max = maxi(end_max, cars_in_closure())
		for b in c.buses:
			if b.node.visible and ev.segment_closed(Vector2.ZERO, Vector2.ZERO) == false and b.get("spans", []).is_empty():
				bus_seen_back = true
	ok("traffic_back", end_max > 0, "%d cars in the reopened street within 30 s (baseline %d)" % [end_max, base_max])
	ok("buses_back", bus_seen_back and c.buses[0].get("spans", []).is_empty() and not c.bus_stop_closed(c.buses[0], 1), "buses run the whole route again, no closed spans")
	if has_tro:
		ok("trolley_back", tro.t.node.visible and tro._spans.is_empty(), "trolley visible again, no closed spans")
	var pc2: Array = parked_count.call()
	ok("parked_back", pc2[0] == 12 and pc2[1] == 12 and pc2[2] == 24 and pc2[3] == 24, "reopened: %d / %d in the bays, %d / %d in all" % [pc2[0], pc2[1], pc2[2], pc2[3]])
	print("CHECK ", "FAIL" if bad > 0 else "PASS")
	quit(1 if bad > 0 else 0)
