# Crowd autoload (game/crowd/): ambient mix near Unity Park at 09:00 on a spring Saturday, an overtaking
# cyclist's bell, bell-waves, sidewalk pedestrians on the real sidewalks layer downtown at 18:30, cars on
# Main St at 18:00 / none at 03:00 / none in the trail corridor, a Bike Taxi call -> pickup < 60 s -> ride ->
# fare deducted, the trolley reaching its next stop, and the per-frame crowd logic cost.
# ponytail: runs against a small stand-in for main.gd (real world.json, terrain sampler and player script,
# no world build: that takes ~2 min headless); the members Crowd uses are asserted on the real scripts.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_crowd.gd
extends SceneTree

const GEO = preload("res://crowd/geo.gd")

class Stub extends Node3D:
	var wj := {}
	var lm := {}
	var econ := {1: {"bucks": 500}}
	var save := {}
	var msg := ""
	var env = null
	var content = null
	var dedicated := false
	var detail_radius_m := 150.0
	var terrain: Node3D
	var p: Node3D
	func me(): return p
	func ground(xz: Vector2, _under := false, _lift := true) -> Vector3: return Vector3(xz.x, terrain.height(xz.x, xz.y), xz.y)  # main.gd: under = through the Springer tunnel
	func anchor(_id: String, _n: String, fb: Vector3) -> Vector3: return fb
	@rpc("any_peer", "call_local", "reliable")
	func set_save(s: Dictionary, text: String):
		save = s
		msg = text

class StubContent extends Node:  # content.gd's Greenlink boarding surface
	var riding = null
	var talk = null
	var menu = null
	var photo_cam = null
	func board(_p: Node3D, b: Dictionary): riding = b

var bad := 0
var main: Stub
var crowd: Node
var p: Node3D

func ok(name: String, pass_: bool, info: String):
	print("%-10s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func frames(n: int):
	# n is the legacy 60 Hz frame count; keep the same elapsed time at Low's 30 Hz.
	for i in maxi(2, roundi(float(n) * float(Engine.physics_ticks_per_second) / 60.0)):
		await physics_frame

func tick_seconds() -> float:
	return 1.0 / float(Engine.physics_ticks_per_second)

func at(id: String) -> Vector3:
	return main.ground(Vector2(main.lm[id].x, main.lm[id].z)) + Vector3.UP * 0.2

func _initialize():
	var low: bool = load("res://world/env.gd").load_quality() == "Low"
	Engine.physics_ticks_per_second = 30 if low else 60
	Engine.max_physics_steps_per_frame = 3 if low else 8
	physics_interpolation = low
	print("CROWD tier=%s ticks=%d" % ["Low" if low else "High", Engine.physics_ticks_per_second])
	var t0 := Time.get_ticks_msec()
	var need := {"main": [load("res://main.gd"), ["me", "ground", "anchor", "set_save"], ["wj", "lm", "econ", "env", "content", "msg", "dedicated"]],
		"content": [load("res://content/content.gd"), ["board", "use", "npc_body"], ["riding", "buses"]]}
	for k in need:
		var s: Script = need[k][0]
		var ms := s.get_script_method_list().map(func(m): return m.name)
		var ps := s.get_script_property_list().map(func(m): return m.name)
		var miss: Array = need[k][1].filter(func(m): return m not in ms) + need[k][2].filter(func(m): return m not in ps)
		ok("contract", miss.is_empty(), "%s.gd has what Crowd reads%s" % [k, "" if miss.is_empty() else " MISSING " + str(miss)])
	await process_frame  # autoloads join the tree after _initialize starts
	crowd = root.get_node_or_null("Crowd")
	ok("autoload", crowd != null, "Crowd autoload registered")
	if crowd == null:
		quit(1)
		return
	for c in root.get_children():  # other autoloads (Events, Net, ...) poll main; the stand-in lacks their members
		if c != crowd and c.name != "Audio": c.process_mode = Node.PROCESS_MODE_DISABLED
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
	crowd.fixed = {"hour": 9.0, "day": 5, "season": "spring"}  # game Saturday
	p.global_position = at("unity_park")
	await frames(2)
	ok("load", crowd.main == main, "data + grids in %d ms: trail %d chains, sidewalks %d real segments, bike lanes %d, roads %d, quality %s budget %d" % [
		Time.get_ticks_msec() - t0, crowd.lines.trail.size(), crowd.lines.sidewalk.size(), crowd.lines.bike.size(), crowd.lines.road.size(), crowd.quality, crowd.budget()])
	# 1. Unity Park, 09:00 spring Saturday: mix by type
	crowd.census(true)
	crowd.traffic.census(true, crowd.player_xz())
	await frames(240)
	var c: Dictionary = crowd.counts()
	var trail: Array = crowd.agents.filter(func(a): return a.cat == "trail")
	var n := float(maxi(1, trail.size()))
	var share := func(types: Array) -> float: return trail.filter(func(a): return a.type in types).size() / n
	var trail_target: int = int(crowd.targets(crowd.player_xz()).get("trail", 0))
	ok("mix", trail.size() >= maxi(1, trail_target - 2) and crowd.agents.size() <= crowd.budget() and share.call(["walker"]) > 0.25 and share.call(["walker"]) < 0.45 \
		and share.call(["jogger"]) > 0.12 and share.call(["jogger"]) < 0.28 and share.call(["cyclist", "ebike"]) > 0.17 and share.call(["cyclist", "ebike"]) < 0.33 \
		and share.call(["skater", "dog"]) > 0.05 and share.call(["stroller", "trishaw"]) <= 0.1,
		"%d agents (trail %d, tier target %d) %s" % [crowd.agents.size(), trail.size(), trail_target, c])
	ok("families", c.get("parent", 0) >= 1 and c.get("kid", 0) >= c.get("parent", 0), "Unity Park: %d parents, %d kids" % [c.get("parent", 0), c.get("kid", 0)])
	var near: int = crowd.agents.filter(func(a): return a.node != null).size()
	ok("tiers", near > 0 and crowd.cards.multimesh.visible_instance_count > 0, "%d pooled nodes (<120 m), %d MultiMesh cards, %d glb visuals built, instancing %.1f ms total" % [
		near, crowd.cards.multimesh.visible_instance_count, crowd.stats.built, crowd.stats.inst_us / 1000.0])
	var ms: Vector2 = crowd.logic_ms()
	ok("perf", ms.x < 2.0, "crowd logic %.2f ms/frame avg, %.2f max (last 240 frames; %d agents + %d cars + trolley + 3 cabs)" % [ms.x, ms.y, crowd.agents.size(), crowd.traffic.cars.size()])
	# 2. an overtaking cyclist rings and says "On your left!"
	var pos: Vector2 = crowd.player_xz()
	var li := -1
	var best := INF
	for i in crowd.lines.trail.size():  # nearest trail chain with room to overtake
		var d: float = GEO.dist(crowd.lines.trail[i], pos)
		if crowd.lines.trail[i].len > 200 and d < best:
			best = d
			li = i
	var l0: Dictionary = crowd.lines.trail[li]
	var s0 := 0.0  # start near the player's closest vertex so the ring keeps them
	for i in l0.pts.size():
		if l0.pts[i].distance_to(pos) < GEO.at(l0, s0).distance_to(pos): s0 = l0.cum[i]
	s0 = clampf(s0, 10.0, l0.len - 120.0)
	var mk := func(type: String, s: float, v: float) -> Dictionary:
		var a: Dictionary = crowd._agent(type, "test", GEO.at(crowd.lines.trail[li], s))
		a.kind = "trail"; a.li = li; a.s = s; a.dir = 1; a.v0 = v; a.v = v; a.lane = 1.2 if type == "walker" else 0.7
		return a
	var slow: Dictionary = mk.call("walker", s0 + 20.0, 1.3)
	var fast: Dictionary = mk.call("cyclist", s0, 6.0)
	var rang := []
	var said := []
	crowd.bell.connect(func(a): rang.append(a.id))
	crowd.said.connect(func(t, _at): said.append(t))
	for i in 600:
		await physics_frame
		if fast.id in rang: break
	ok("bell", fast.id in rang and "On your left!" in said, "cyclist %.1f m/s behind a walker: bell=%s, bubble=%s, passing shift %.1f m" % [fast.v0, fast.id in rang, "On your left!" in said, fast.shift])
	p.mode = "bike"
	# world-content round: the bell makes way for the NPCs within 6 m ahead only (the walker 3 m ahead, not one 3 m behind)
	var lf: Dictionary = crowd.lines[slow.kind][slow.li]
	var tg: Vector2 = GEO.tangent(lf, slow.s) * slow.dir
	var behind: Dictionary = mk.call("walker", slow.s + slow.dir * 6.0, 0.0)
	await physics_frame
	var pxz: Vector2 = slow.xz - tg * 3.0
	behind.xz = pxz - tg * 3.0
	p.global_position = main.ground(pxz) + Vector3.UP * 0.2
	p.rotation = Vector3(0, GEO.yaw(tg), 0)
	var w0: int = crowd.stats.bell_waves
	var a0: float = slow.aside
	var b0a: float = behind.aside
	crowd.bell_heard()
	ok("bell_wave", crowd.stats.bell_waves > w0 and slow.aside >= 1.0 and behind.aside == b0a, "player's bell (B / touch / X with nothing to use): %d agents within 6 m ahead made way (ahead aside %.1f -> %.1f, behind %.1f -> %.1f)" % [
		crowd.stats.bell_waves - w0, a0, slow.aside, b0a, behind.aside])
	# world-content round: rider vs NPC collision (Crowd.push_out): a person on the rider's spot pushes it out to both radii
	var po: Vector2 = crowd.push_out(slow.xz + Vector2(0.1, 0.0), 0.35)
	var pc: Vector2 = crowd.push_out(Vector2(1e6, 1e6), 0.35)
	var bx: Vector2 = crowd._box_out(Vector2(0.5, 0.0), 0.4, Vector2.ZERO, 0.0, crowd.CAR_HALF)
	ok("push_out", po.length() > 0.4 and pc == Vector2.ZERO and bx.length() > 0.8, "person overlap -> push %.2f m (radii 0.65), nobody near -> %s; inside a car box -> %.2f m out" % [po.length(), pc, bx.length()])
	crowd.despawn(behind)
	crowd.despawn(slow)
	crowd.despawn(fast)
	p.mode = "walk"
	# 3. downtown 18:30 weekday: sidewalk pedestrians on real sidewalk geometry; cars on Main St at 18:00
	crowd.fixed = {"hour": 18.5, "day": 2, "season": "spring"}
	p.global_position = at("main_street")
	await frames(2)
	crowd.census(true)
	await frames(60)
	var peds: Array = crowd.agents.filter(func(a): return a.type == "ped")
	var downtown_bikes: Array = crowd.agents.filter(func(a): return a.cat == "bike")
	var off := peds.filter(func(a): return GEO.dist(crowd.lines.sidewalk[a.li], a.xz) > a.lane + absf(a.shift) + 0.2)
	ok("sidewalks", peds.size() >= 6 and off.is_empty(), "18:30 Main St: %d pedestrians, all within their lane of a real sidewalk segment (off: %d); %s" % [peds.size(), off.size(), crowd.counts()])
	ok("downtown_bikes", downtown_bikes.size() >= 1, "18:30 Main St: %d active bike-lane users" % downtown_bikes.size())
	crowd.fixed.hour = 18.0
	crowd.traffic.census(true, crowd.player_xz())
	await frames(120)
	var tr: Node = crowd.traffic
	var on_main: Array = tr.cars.filter(func(k): return tr.on_main(k))
	var in_corridor: Array = tr.cars.filter(func(k):
		var d := INF
		var e: PackedInt32Array = crowd.grid.trail.get(crowd._cell(k.xz), PackedInt32Array())
		for j in range(0, e.size(), 2):
			d = minf(d, GEO.dist(crowd.lines.trail[e[j]], k.xz))
		return d < 2.5 and not Array(tr.tcross(k.ri)).any(func(sx): return absf(sx - k.s) < 8.0))
	ok("cars_1800", on_main.size() >= 1 and tr.cars.size() >= 5 and in_corridor.is_empty(), "18:00 downtown: %d cars, %d on Main St (crawl %.1f m/s max), %d in the trail corridor" % [
		tr.cars.size(), on_main.size(), on_main.map(func(k): return k.v0).max() if on_main else 0.0, in_corridor.size()])
	# world-content round: the arterials (Augusta, Church, Academy, Laurens, Pleasantburg, Wade Hampton, Poinsett) carry
	# 4-8x the cars per km of the other streets round them at 18:00; the nearest cars within 40 m are heard
	var art_pos := Vector2.INF
	for ri in tr.art_roads:
		var al: Dictionary = tr.roads[ri].line
		if al.len > 150.0 and al.pts[0].distance_to(crowd.player_xz()) < 1500.0:
			art_pos = GEO.at(al, al.len / 2.0)
			break
	p.global_position = main.ground(art_pos) + Vector3.UP * 0.2
	for car in tr.cars.duplicate():
		tr._drop(car)
	tr.census(true, crowd.player_xz())
	await frames(60)
	var km := [0.0, 0.0]
	for ri in tr.roads.size():
		var l2: Dictionary = tr.roads[ri].line
		if tr.bad(ri):
			continue
		for i in l2.pts.size() - 1:
			if ((l2.pts[i] + l2.pts[i + 1]) / 2.0).distance_to(crowd.player_xz()) < tr.RING:
				km[int(tr.roads[ri].art)] += l2.pts[i].distance_to(l2.pts[i + 1]) / 1000.0
	var n_art: int = tr.cars.filter(func(k): return tr.roads[k.ri].art).size()
	var n_other: int = tr.cars.size() - n_art
	var ratio: float = (n_art / maxf(km[1], 0.01)) / maxf(n_other / maxf(km[0], 0.01), 0.01)
	var heard: int = tr._voices.filter(func(v): return v[0].playing).size() if not tr._voices.is_empty() else 0
	ok("arterials", n_art >= 5 and ratio >= 4.0 and tr.honks == 0, "18:00 by an arterial: %d cars on %.1f km of arterial, %d on %.1f km of other streets: %.1fx the density; car voices playing %d, horns %d" % [
		n_art, km[1], n_other, km[0], ratio, heard, tr.honks])
	p.global_position = at("main_street")  # back downtown for the night / Bike Taxi / trolley steps
	crowd.fixed.hour = 3.0
	crowd.census(true)
	tr.census(true, crowd.player_xz())
	await frames(30)
	ok("night", tr.cars.is_empty() and crowd.agents.size() <= 4, "03:00: %d cars, %d crowd agents" % [tr.cars.size(), crowd.agents.size()])
	# 4. Bike Taxi: call from Main St to Falls Park, arrive < 60 s, board, ride, fare deducted
	crowd.fixed.hour = 19.0
	crowd.census(true)
	var cab: Node = crowd.pedicab
	var b0: int = main.econ[1].bucks
	var why: String = cab.call_cab("falls_park")
	var t_call: float = 0.0
	while why == "" and cab.job.get("state") == "dispatch" and t_call < 70.0:
		await physics_frame
		t_call += tick_seconds()
	ok("cab_call", why == "" and cab.job.get("state") == "wait" and t_call <= 60.0, "%s arrived in %.1f s %s" % [cab.job.get("cab", {}).get("name", "?"), t_call, why])
	var boarded: bool = crowd.use(p)
	var t_ride := 0.0
	var fare: int = cab.job.get("fare", 0)
	while cab.job.get("state") == "ride" and t_ride < 900.0:
		await physics_frame
		t_ride += tick_seconds()
	var dfp: float = crowd.player_xz().distance_to(Vector2(main.lm.falls_park.x, main.lm.falls_park.z))
	ok("cab_ride", boarded and cab.job.is_empty() and cab.rides_done == 1 and fare >= 20 and main.econ[1].bucks == b0 - fare and dfp < 40.0 and not p.parked,
		"boarded=%s, ride %.0f s, fare %d, bucks %d -> %d, dropped %.0f m from Falls Park, msg \"%s\"" % [boarded, t_ride, fare, b0, main.econ[1].bucks, dfp, main.msg])
	p.parked = true
	# 5. trolley reaches its next stop (and boards through content's API while stopped)
	var tl: Node = crowd.trolley
	var want: int = tl.t.next
	var hit := []
	tl.stopped.connect(func(i, nm): hit.append([i, nm]))
	var t_tr := 0.0
	while hit.is_empty() and t_tr < 120.0:
		await physics_frame
		t_tr += tick_seconds()
	p.global_position = main.ground(tl.t.xz) + Vector3.UP * 0.2
	var on: bool = crowd.use(p)
	ok("trolley", not hit.is_empty() and hit[0][0] == want and on and main.content.riding == tl.t, "loop %.0f m, %d stops; reached stop %d \"%s\" after %.1f s; boarded=%s" % [
		tl.line.len, tl.stops.size(), want, hit[0][1] if hit else "-", t_tr, on])
	# 5b. trolley model (opus_catalog.json): LOD0 + LOD1, no stand-in leftovers; door opens at the stop, bell swings, wheels roll
	# The door needs about a second to finish opening; the bell decays after 1.5 s.
	for _i in roundi(float(Engine.physics_ticks_per_second) * 1.0):
		await physics_frame
	var tn: Node3D = tl.t.node
	var tl0: Node3D = tn.get_node_or_null("trolley")
	var tl1: Node3D = tn.get_node_or_null("trolley_lod1")
	var tmis: Array = tn.find_children("*", "MeshInstance3D", true, false)
	var ranges_ok: bool = tl0 != null and tl1 != null and tmis.all(func(m): return (m.visibility_range_end == 150.0 and m.visibility_range_begin == 0.0) if tl0.is_ancestor_of(m) else (m.visibility_range_begin == 150.0 and m.visibility_range_end == 500.0))
	var parts_ok: bool = ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr", "door_front", "bell"].all(func(k): return tl.parts.get(k, []).size() == 2)
	var wheel: float = tl.parts.wheel_fl[0].rotation.x if parts_ok else 0.0
	var door_y: float = tl.parts.door_front[0].rotation.y if parts_ok else 0.0
	var bell_z: float = tl.parts.bell[1].rotation.z if parts_ok else 0.0
	var clean: bool = tn.find_children("*", "Label3D", true, false).is_empty() and tl0 != null and tl0.scale == Vector3.ONE and tmis.all(func(m): return m.material_override == null)
	ok("trolley_model", ranges_ok and parts_ok and clean and tl.t.pause > 0.0 and absf(wheel + tl.t.s / 0.5) < 1e-4 and absf(door_y - 1.1) < 1e-4 and tl.bell_t < 1.5 and bell_z != 0.0,
		"%d meshes (LOD0 <150 m, LOD1 150-500 m), parts=%s, clean=%s, wheel_fl.x %.3f vs -s/0.5 %.3f, door_front.y %.3f, bell %.2f s ago z %.3f" % [
		tmis.size(), parts_ok, clean, wheel, -tl.t.s / 0.5, door_y, tl.bell_t, bell_z])
	# 6. role outfits (npcs.json outfit_style, perf/polish round): the six Bike Taxi drivers, the trolley driver, the
	# barista, the gardener and the Furman students carry their NPC-library outfit; cab riders wear the cycling kit
	var want_st := {"biketaxi": ["cab_darius", "cab_hannah", "cab_pete", "cab_marisol", "cab_jonah", "cab_tess"], "trolley": ["trolley_driver"],
		"barista": ["june_okafor"], "gardener": ["hattie_sims"], "furman": ["priya_natarajan", "quinn_delgado"]}
	var miss_st := []
	for st in want_st:
		for id in want_st[st]:
			if crowd.npc_by_id.get(id, {}).get("outfit_style", "") != st:
				miss_st.append(id)
	var cab_outfit: String = crowd.rider_outfit("cab_darius", "casual")
	ok("outfits", miss_st.is_empty() and cab_outfit == "cycling", "role outfit_style on %d named NPCs (missing %s); Bike Taxi rider outfit %s" % [
		want_st.values().reduce(func(a, v): return a + v.size(), 0), miss_st, cab_outfit])
	print("counts at end: crowd %s, cars %d, honks %d, waves %d, bells %d, chats %d" % [crowd.counts(), tr.cars.size(), tr.honks, crowd.stats.waves, crowd.stats.bells, crowd.stats.chats])
	print("ALL OK" if bad == 0 else "FAIL: %d" % bad)
	quit(0 if bad == 0 else 1)
