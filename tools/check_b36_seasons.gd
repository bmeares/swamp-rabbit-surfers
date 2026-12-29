extends SceneTree
# b36 SEASONS: seasonal events (forced dates for each event: active, decorations placed, activities completed, stamps,
# badges, HOME decor via call_group, next-year return, festival closures kept) and shortcuts (each built on real
# collision, opens the A Short Hike way, persists in the save, shows on the map; zip line and rope traversal; gate and
# footbridge colliders; BCycle Express).
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://../tools/check_b36_seasons.gd
#   -- --seasons   only the seasonal part      -- --shortcuts   only the shortcuts part
#   SRS_SEASON_EVENT=duck_derby ... -- --env    the env override alone (asserts the forced event is on)
#   -- --indoors   no rain / snow inside the cottage (HOME) or any lifestyle interior, the weather heard muffled
var main: Node
var p: CharacterBody3D
var sec: Node
var sea: Node
var sc: Node
var evs: Node
var fails := 0
var passes := 0
var report := []
var granted := []

class HomeStub extends Node:
	var got := []
	func grant_item(id: String, _info := {}): got.append(id)

func check(ok: bool, label: String):
	print("B36 ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

func frames(n: int):
	for i in n: await physics_frame

func secs(t: float):
	# Dwell awards accumulate _process delta. Wall time can be much
	# faster or slower during a fixed-rate run and during a city stream.
	var elapsed:=0.
	while elapsed<t:
		await process_frame
		elapsed+=main.get_process_delta_time()

func _initialize(): call_deferred("run")

func go(at: Vector3, exact := true):
	await main.teleport(at + Vector3.UP * 0.3, exact)
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	await frames(20)

func space() -> PhysicsDirectSpaceState3D:
	return p.get_world_3d().direct_space_state

# At the Falls, GodotPhysics produces phantom faces around holes. Mirror
# the rider's active local collision patch for probes at their actual feet.
func exclusions(at: Vector3) -> Array[RID]:
	var rids: Array[RID] = [p.get_rid()]
	var ground: RID = p._falls_hole_terrain_rid
	if ground.is_valid() and p.global_position.distance_to(at) < 1.0:
		rids.append(ground)
	return rids

func support(at: Vector3) -> Dictionary:
	var rq := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 3.0)
	rq.exclude = exclusions(at)
	return space().intersect_ray(rq)

func blocked(at: Vector3, r := 0.3) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = r
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis(), at + Vector3.UP * 0.95)
	q.exclude = exclusions(at)
	return space().intersect_shape(q, 4).map(func(h): return str(h.collider.name))

func spot_ok(at: Vector3) -> bool:
	var q := Vector2(at.x, at.z)
	var sp := support(at)
	var w := water(q)
	return not sp.is_empty() and absf(sp.position.y - at.y) < 0.4 and (w.kind == "none" or float(w.depth) < 0.3) \
		and not main.get_node("World").in_carriageway(q, 0.5) and blocked(at, 0.45).is_empty()

func suggest(at: Vector3) -> Vector2:  # the nearest open, dry, walkable point (for re-placing a spot)
	for r in [2.0, 3.5, 5.0, 7.0, 9.0, 12.0]:
		for k in 12:
			var q: Vector2 = Vector2(at.x, at.z) + Vector2.from_angle(TAU * k / 12.0) * r
			if spot_ok(main.ground(q)): return q
	return Vector2.INF

func water(q: Vector2) -> Dictionary:
	var ix := root.get_node_or_null("Interact")
	return ix.swim.water_at(q) if ix and ix.swim else {"kind": "none", "depth": 0.0}

func run():
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	main._offline()
	await frames(5)
	p = main.me()
	var ix := root.get_node_or_null("Interact")
	if ix:
		ix.enabled = true  # water volumes (swim.water_at) for the dry-spot checks
		await frames(5)
	main.env.frozen = true
	main.env.set_hour(12.0)
	evs = root.get_node_or_null("Events")
	sec = get_first_node_in_group("secrets")
	sea = get_first_node_in_group("seasonal_events")
	sc = get_first_node_in_group("shortcuts")
	check(sec != null and sea != null and sc != null and evs != null, "secrets, seasonal_events, shortcuts, Events present")
	if sea == null or sc == null: return finish()
	var home := HomeStub.new()
	home.add_to_group("home")
	root.add_child(home)
	var args := OS.get_cmdline_user_args()
	if "--env" in args:
		await frames(10)
		var want := OS.get_environment("SRS_SEASON_EVENT")
		check(want != "" and sea.is_active(want), "SRS_SEASON_EVENT=%s forces the event on (date %s)" % [want, evs.date_text()])
		return finish()
	if "--indoors" in args:
		await indoors()
		return finish()
	var provs := get_nodes_in_group("collection_provider")
	check(sea in provs and sc in provs, "both are collection providers")
	if not "--shortcuts" in args: await seasons(home)
	if not "--seasons" in args: await shortcuts()
	finish()

# --- seasonal events -------------------------------------------------------------------------------------------

func seasons(home: Node):
	main.save.bucks = 0
	for eid in sea.order:
		var dt: Dictionary = sea.force_event(eid)
		await frames(3)
		check(sea.is_active(eid), "%s: forced to %d-%02d-%02d, active" % [eid, int(dt.get("year", 0)), int(dt.get("month", 0)), int(dt.get("day", 0))])
		var d: Dictionary = sea.defs[eid]
		# decorations
		var dn: Node = sea.decor.get(eid)
		var count := 0
		var bad := []
		if dn:
			for mmi in dn.get_children():
				if mmi is MultiMeshInstance3D and mmi.has_meta("xforms"):
					for xf: Transform3D in mmi.get_meta("xforms"):
						count += 1
						var q := Vector2(xf.origin.x, xf.origin.z)
						if main.get_node("World").in_carriageway(q, 0.0): bad.append("%s in street at %.0f,%.0f" % [mmi.name, q.x, q.y])
						var w := water(q)
						if w.kind != "none" and float(w.depth) > 0.3: bad.append("%s in water at %.0f,%.0f" % [mmi.name, q.x, q.y])
		var needs_decor: bool = d.get("decor", []).any(func(x): return not x.has("trail"))
		check(not needs_decor or count > 0 or (dn and dn.get_child_count() > 0), "%s: %d decorations placed" % [eid, count])
		check(bad.is_empty(), "%s: decorations off the carriageway and out of the water %s" % [eid, str(bad.slice(0, 4))])
		report.append("%s on %s: %d decor instances" % [eid, evs.date_text(), count])
		if eid in ["fall_for_greenville", "artisphere"]:
			check(not evs.closures().is_empty(), "%s: Main St closed to traffic (festival closures still apply)" % eid)
		await do_activities(eid)
		var g: Dictionary = sea.state()
		check(eid in g.badges, "%s: badge earned (%s)" % [eid, d.badge])
		check((g.stamps.get(eid, []) as Array).size() >= 1, "%s: stamp %s" % [eid, str(g.stamps.get(eid, []))])
		if d.has("decor_item"):
			check(d.decor_item in home.got and d.decor_item in g.decor, "%s: HOME got %s via call_group" % [eid, d.decor_item])
		else:
			check(not d.has("decor_name") and eid in ["saturday_market","christmas_parade"], "%s: stamp and badge only" % eid)
	# next year: collectibles return (pumpkins respawn, a new stamp), nothing lost
	var y0: int = sea.state().stamps.pumpkin_season[0]
	sea.force_date(y0 + 1, 10, 20, 12.0)
	await frames(3)
	var a: Dictionary = sea.act_def("pumpkin_season", "hidden_pumpkins")
	var spot: Vector3 = sea._spots_for("pumpkin_season", a)[0]
	await go(spot + Vector3(3, 0, 0), false)
	await secs(1.2)
	check(is_instance_valid(sea.picks.get("pumpkin_season/hidden_pumpkins", {}).get(0)), "next year: the pumpkins are back")
	await go(spot)
	await secs(1.2)
	check(y0 + 1 in sea.state().stamps.pumpkin_season, "next year: a %d stamp added (%s)" % [y0 + 1, str(sea.state().stamps.pumpkin_season)])
	# a missed event: progress carried, never reset
	check(sea.state().badges.size() == sea.order.size(), "all %d badges kept across years" % sea.order.size())
	var disk = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	check(disk is Dictionary and disk.get("seasonal", {}).get("badges", []).size() == sea.order.size(), "seasonal state in the save file")
	var cs: Array = sea.collection_sections()
	check(cs.size() == 1 and cs[0].rows.size() > sea.order.size() * 2, "seasonal collection_sections: %d rows (%s)" % [cs[0].rows.size() if cs.size() else 0, cs[0].title if cs.size() else ""])
	report.append("seasonal next windows: " + ", ".join(sea.order.map(func(x): return "%s %s" % [x, sea.when_text(x)])))

func do_activities(eid: String):
	var d: Dictionary = sea.defs[eid]
	for a in d.activities:
		var k: String = sea.akey(eid, a.id)
		var hour: float = float(d.get("sample_hour", 12.0))
		if a.has("when"):
			var w = a.when[0] if a.when is Array else a.when
			if w.has("hours"): hour = float(w.hours[0]) + 0.1
		match a.type:
			"collect":
				main.env.set_hour(hour)
				var spots: Array = sea._spots_for(eid, a)
				check(spots.size() == (a.items.size() if a.has("items") else int(a.count)), "%s: %d spots for %s" % [eid, spots.size(), a.id])
				var bad := []
				for i in spots.size():
					var at: Vector3 = spots[i]
					await go(at + Vector3(4, 0, 0), false)
					await secs(1.2)
					at = sea._spots_for(eid, a)[i]  # settled on open ground once the rider is near (seasonal._nudge)
					var sp := support(at)
					var q := Vector2(at.x, at.z)
					var w := water(q)
					if sp.is_empty() or absf(sp.position.y - at.y) > 0.6: bad.append("%d no support (%.1f vs %s)" % [i, at.y, str(sp.get("position", "-"))])
					if w.kind != "none" and float(w.depth) > 0.3: bad.append("%d in %s" % [i, w.kind])
					if main.get_node("World").in_carriageway(q, 0.0): bad.append("%d in street" % i)
					var bl := blocked(at)
					if not bl.is_empty(): bad.append("%d inside %s" % [i, str(bl)])
					if not bad.is_empty() and str(bad[-1]).begins_with(str(i) + " "): report.append("%s/%s spot %d %s: try %s" % [eid, a.id, i, str(q), str(suggest(at))])
					await go(at)
					await secs(1.0)
				check(bad.is_empty(), "%s/%s: every spot on dry, open, walkable ground %s" % [eid, a.id, str(bad.slice(0, 5))])
				check(sea.is_done(eid, a.id), "%s/%s: all %d collected" % [eid, a.id, spots.size()])
			"visit":
				var wv = a.get("when", {})
				if wv is Dictionary and wv.has("dates"):  # a one-day activity (the Fourth's fireworks): go to that day
					var md: PackedStringArray = str(wv.dates[0][0]).split("-")
					sea.force_date(int(evs.date().year), int(md[0]), int(md[1]), hour)
				main.env.set_hour(hour)
				var at: Vector3 = main.ground(Vector2(float(a.at[0]), float(a.at[1])))
				if a.has("min_y"): at = Vector3(at.x, 37.89, at.z)  # the Honor Tower deck
				await go(at + Vector3(0.5, 0, 0.5), a.has("min_y"))
				await secs(float(a.secs) + 1.5)
				check(sea.is_done(eid, a.id), "%s/%s: visit at %.0f,%.0f done (hour %.1f)" % [eid, a.id, at.x, at.z, hour])
			"nights":
				var got := 0
				var start: Dictionary = evs.date()
				for n in int(a.count):
					var w: Dictionary = sea.next_window(eid)
					var dt: Dictionary = w.date
					sea.force_date(int(dt.year), int(dt.month), int(dt.day), 18.6)
					await go(main.ground(Vector2(float(a.at[0]), float(a.at[1]))) + Vector3(2, 0, 1), false)
					await secs(float(a.secs) + 1.5)
					got = (sea.state().nights.get(k, []) as Array).size()
					sea.force_date(int(dt.year), int(dt.month), int(dt.day) + 1 if int(dt.day) < 28 else 1, 10.0)  # leave the night
				check(sea.is_done(eid, a.id), "%s/%s: %d evening shows on separate nights" % [eid, a.id, got])
			"visit_props":
				main.env.set_hour(hour)
				var props: Array = evs.props.get(eid, []).filter(func(n): return is_instance_valid(n) and str(n.get_meta("kind", "")) == str(a.kind))
				check(props.size() >= int(a.count), "%s: %d %s props from events.gd" % [eid, props.size(), a.kind])
				for i in mini(int(a.count), props.size()):
					var n: Node3D = props[i]
					await go(main.ground(Vector2(n.global_position.x + 2.5, n.global_position.z + 2.5)), false)
					await secs(float(a.secs) + 1.2)
				check(sea.is_done(eid, a.id), "%s/%s done" % [eid, a.id])
	if eid == "duck_derby":
		main.env.set_hour(14.8)
		await go(main.ground(Vector2(-30, 64)), false)
		await secs(0.5)
		var mm: MultiMesh = sea._ducks.multimesh if is_instance_valid(sea._ducks) else null
		check(mm != null and mm.visible_instance_count > 100, "duck_derby: %d ducks racing at 14:48" % (mm.visible_instance_count if mm else 0))
	if eid == "trail_leaves":
		await go(main.ground(Vector2(-1274.4, -2269.5)) + Vector3(3, 0, 0), false)
		sea._drift_at = Vector2.INF
		await secs(1.2)
		var n: int = sea._drift.multimesh.instance_count if is_instance_valid(sea._drift) else 0
		check(n > 30, "trail_leaves: %d leaf drifts streamed along the trail near Hampton Station" % n)

# --- shortcuts ---------------------------------------------------------------------------------------------------

func await_built(id: String) -> bool:
	for i in 40:
		if is_instance_valid(sc.built.get(id)): return true
		await secs(0.25)
	return false

func why() -> String:  # why the shortcut prompt may be empty
	var cu = root.get_node_or_null("ControllerUI")
	return "[tp=%s bp=%s paused=%s title=%s ui_block=%s mode=%s inside=%s cut=%s parked=%s ride=%s pos=%s]" % [main.travel_pending, main.begin_pending,
		paused, main.menus.title_ui != null, (str(cu.screen().get_path()) if cu and cu.screen() else "-"), p.get("mode"), main.lifestyle.inside if main.lifestyle else false,
		main.cutscenes.active() if main.cutscenes else false, p.parked, sc.ride.get("kind", ""), str(p.global_position)]

func press_use():
	Input.action_press("use")
	await process_frame
	await process_frame
	Input.action_release("use")
	await process_frame

func shortcuts():
	main.save.shortcuts = {}
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.substr(7)
	var expected: Array = []
	for id in sc.order:
		if only != "" and not id in only.split(","): continue
		expected.append(id)
		var d: Dictionary = sc.defs[id]
		var xs: Array = sc._raw_xz(id)
		if not sec.look.is_empty(): sec.end_overlook()
		p.parked = false
		var ix := root.get_node_or_null("Interact")
		var near: Vector3 = main.ground(xs[0] + Vector2(5, 5))
		if ix and ix.swim:  # approach on dry ground (never into the river under a bridge)
			for k in 12:
				var q: Vector2 = xs[0] + Vector2.from_angle(TAU * k / 12.0) * 7.0
				var wq: Dictionary = ix.swim.water_at(q)
				if wq.kind == "none" or float(wq.depth) < 0.3:
					near = main.ground(q)
					break
		await go(near, false)
		var ok: bool = await await_built(id)
		check(ok, "%s: built near %s" % [id, str(xs[0])])
		if not ok:
			report.append("%s anchors: %s" % [id, str(sc.anchors(id))])
			continue
		check(not sc.is_open(id), "%s: starts locked" % id)
		match d.type:
			"zip": await zip_case(id)
			"rope": await rope_case(id)
			"gate": await gate_case(id)
			"repair": await repair_case(id)
			"dock": await dock_case(id)
	var disk = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	var open_disk: Array = disk.get("shortcuts", {}).get("open", []) if disk is Dictionary else []
	check(not expected.is_empty() and open_disk.size() == expected.size() and expected.all(func(id): return id in open_disk),
		"every tested shortcut open in the save file (%d / %d)" % [open_disk.size(), expected.size()])
	var mk: Array = sc.map_markers().filter(func(m): return str(m.kind).begins_with("shortcut_"))  # map_overlay.gd polls group "shortcuts"
	check(not sec.map_markers().any(func(m): return str(m.get("kind", "")).begins_with("shortcut_")), "shortcuts not duplicated in secrets.map_markers()")
	check(mk.size() == sc.order.size() and mk.all(func(m): return m.open == (m.id in expected)), "map markers: %d shortcuts, open state matches save" % mk.size())
	var cs: Array = sc.collection_sections()
	check(cs.size() == 1 and cs[0].rows.size() == sc.order.size(), "shortcuts collection section: %s" % (cs[0].title if cs.size() else ""))
	# reload: the save brings them back open
	main.save.shortcuts = {}
	check(sc.open_count() == 0, "a cleared save has none open")
	main.save.shortcuts = disk.shortcuts
	check(sc.open_count() == expected.size() and expected.all(func(id): return sc.is_open(id)), "loading the save re-opens all %d tested shortcuts" % expected.size())

func cable_clear(id: String) -> Array:  # colliders the rider's body would pass through along the cable
	var c: Array = sc.cable(id)
	var L: float = (c[0] as Vector3).distance_to(c[1])
	var hits := []
	var sph := SphereShape3D.new()
	sph.radius = 0.45
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sph
	q.exclude = [p.get_rid()]
	var n := int(L / 2.0)
	for i in n:
		var u := float(i) / n
		if u * L < 3.0 or (1.0 - u) * L < 3.0: continue
		var at: Vector3 = sc.cable_at(c, u) + Vector3.DOWN * (sc.ZIP_HANG - 0.9)
		q.transform = Transform3D(Basis(), at)
		for h in space().intersect_shape(q, 2):
			hits.append("%s@%.0f m" % [str(h.collider.name).left(20), u * L])
		var t: float = main.get_node("World").terrain.height(at.x, at.z)
		if at.y - 1.0 < t: hits.append("terrain@%.0f m" % (u * L))
	return hits

func zip_case(id: String):
	var top: Vector3 = sc.pt(id, "top")
	var bot: Vector3 = sc.pt(id, "bottom")
	check(top.is_finite() and bot.is_finite(), "%s: anchors %s -> %s" % [id, str(top), str(bot)])
	await go(bot + Vector3(1.0, 0, 0))
	await secs(2.0)
	var sb := support(bot)
	var wb := water(Vector2(bot.x, bot.z))
	check(not sb.is_empty() and absf(sb.position.y - bot.y) < 0.6 and blocked(bot).is_empty() and (wb.kind == "none" or float(wb.depth) < 0.3),
		"%s: bottom on dry open ground (%s at %.2f vs %.2f, %s, water %s)" % [id, str(sb.get("collider", "-")), float(sb.get("position", Vector3.INF).y) if not sb.is_empty() else -999.0, bot.y, str(blocked(bot)), wb.kind])
	check(not sc.is_open(id), "%s: the bottom alone does not rig it" % id)
	var back: Vector3 = (top - bot) * Vector3(1, 0, 1)
	var near_top: Vector3 = top + back.normalized() * 2.2  # on the deck / roof, off the mat
	await go(near_top)
	await secs(1.0)
	var st := support(top)
	check(not st.is_empty() and absf(st.position.y - top.y) < 0.8, "%s: top anchor on %s at %.1f" % [id, str(st.get("collider", "-")), top.y])
	check(sc.is_open(id), "%s: reaching the top rigs it" % id)
	await secs(0.8)
	var hits := cable_clear(id)
	check(hits.is_empty(), "%s: cable path clear of buildings, trees and terrain %s" % [id, str(hits.slice(0, 6))])
	check(not sc.riding(), "%s: no ride until you step on the mat" % id)
	await go(near_top)
	await secs(0.6)
	check("mat" in sc.prompt, "%s: prompt near the top: %s" % [id, sc.prompt])
	await go(top)
	var t0 := Time.get_ticks_msec()
	while not sc.riding() and Time.get_ticks_msec() - t0 < 4000: await process_frame
	check(sc.riding(), "%s: standing on the mat clips in (%.1f s)" % [id, (Time.get_ticks_msec() - t0) / 1000.0])
	t0 = Time.get_ticks_msec()
	var mid_ok := true
	while sc.riding() and Time.get_ticks_msec() - t0 < 240000:
		await physics_frame
		if p.global_position.y < main.get_node("World").terrain.height(p.global_position.x, p.global_position.z) - 0.5: mid_ok = false
	var ride_s := (Time.get_ticks_msec() - t0) / 1000.0
	await frames(30)
	var land := Vector2(p.global_position.x - bot.x, p.global_position.z - bot.z).length()
	check(not sc.riding() and land < 2.0 and not p.parked, "%s: rode to the bottom in %.1f s (landed %.1f m off)" % [id, ride_s, land])
	check(mid_ok, "%s: never under the terrain while riding" % id)
	check(p.is_on_floor() or absf(p.global_position.y - bot.y) < 1.0, "%s: standing after the ride" % id)
	var dist := Vector2(top.x - bot.x, top.z - bot.z).length()
	report.append("%s: %.0f m in %.1f s (walking %.0f s, plus the climb down)" % [id, dist, ride_s, dist / 5.0])
	check(ride_s < dist / 5.0, "%s: quicker than walking (%.1f s vs %.0f s)" % [id, ride_s, dist / 5.0])

func rope_case(id: String):
	var top: Vector3 = sc.pt(id, "top")
	await go(top)
	await secs(0.8)
	top = sc.pt(id, "top")
	var bot: Vector3 = sc.pt(id, "bottom")
	check(top.is_finite() and bot.is_finite() and top.y - bot.y > 4.0, "%s: rail %s over %s" % [id, str(top), str(bot)])
	if not bot.is_finite(): return
	var w := water(Vector2(bot.x, bot.z))
	check(w.kind == "none" or float(w.depth) < 0.3, "%s: the bottom is dry (%s %.2f)" % [id, w.kind, float(w.get("depth", 0.0))])
	check("tie off the rope" in sc.prompt, "%s: prompt at the rail: %s %s" % [id, sc.prompt, why()])
	await press_use()
	check(sc.is_open(id), "%s: F drops the rope for good" % id)
	await go(bot)
	await secs(0.8)
	var sb := support(bot)
	check(not sb.is_empty() and blocked(bot, 0.25).is_empty(), "%s: room to stand at the bottom (%s, %s)" % [id, str(sb.get("collider", "-")), str(blocked(bot, 0.25))])
	check(p.is_on_floor() and p.global_position.distance_to(bot)<.65, "%s: stable footing at the rope %s target %s" % [id,p.global_position,bot])
	check("climb the rope" in sc.prompt, "%s: prompt at the bottom: %s %s" % [id, sc.prompt, why()])
	var t0 := Time.get_ticks_msec()
	await press_use()
	while sc.riding() and Time.get_ticks_msec() - t0 < 30000: await physics_frame
	await frames(30)
	var up_s := (Time.get_ticks_msec() - t0) / 1000.0
	check(absf(p.global_position.y - top.y) < 1.2, "%s: climbed to the deck in %.1f s (y %.1f vs %.1f)" % [id, up_s, p.global_position.y, top.y])
	report.append("%s: %.1f m climb in %.1f s" % [id, top.y - bot.y, up_s])

func gate_case(id: String):
	var a: Vector3 = sc.pt(id, "a")
	var b: Vector3 = sc.pt(id, "b")
	await bridge_ends(id, a, b)
	var gate: Vector3 = a.lerp(b, 0.12)
	var f := (b - a).normalized()
	# from the locked side: no way through, no F
	await go(main.ground(Vector2(a.x, a.z)) - Vector3(f.x, 0, f.z) * 0.5, false)
	await secs(0.8)
	check(not sc.is_open(id) and "Padlocked" in sc.prompt, "%s: locked side says so: %s %s" % [id, sc.prompt, why()])
	await press_use()
	check(not sc.is_open(id), "%s: F on the locked side does nothing" % id)
	# the far side: walk the bridge to the gate and open it
	var far: Vector3 = a.lerp(b, 0.24) + Vector3.UP * 0.6  # on the deck just past the gate leaf (u 0.12)
	await go(far)
	await secs(0.8)
	check(p.global_position.y > a.lerp(b, 0.24).y - 0.3, "%s: standing on the deck (y %.2f)" % [id, p.global_position.y])
	check("open the gate" in sc.prompt, "%s: far side prompt: %s %s" % [id, sc.prompt, why()])
	await press_use()
	check(sc.is_open(id), "%s: opened from the far side" % id)
	await secs(1.2)
	var leaf := false
	var n: Node = sc.built.get(id)
	if n: leaf = n.find_child("gate_leaf", true, false) != null
	check(not leaf, "%s: the gate leaf collider is gone once open" % id)

func repair_case(id: String):
	var a: Vector3 = sc.pt(id, "a")
	var b: Vector3 = sc.pt(id, "b")
	await bridge_ends(id, a, b)
	var mid := a.lerp(b, 0.5)
	var rq := PhysicsRayQueryParameters3D.create(mid + Vector3.UP * 3.0, mid + Vector3.DOWN * 0.6)
	rq.exclude = [p.get_rid()]
	check(space().intersect_ray(rq).is_empty(), "%s: broken in the middle before the repair" % id)
	await go(a + Vector3.UP * 0.3)
	await secs(0.6)
	check("repairs" in sc.prompt, "%s: closed sign prompt: %s" % [id, sc.prompt])
	get_first_node_in_group("shortcuts").get_tree().call_group("shortcuts", "open", id)  # SOCIAL's hook
	check(sc.is_open(id), "%s: call_group(shortcuts, open) mends it" % id)
	await secs(1.2)
	var hit := space().intersect_ray(rq)
	check(not hit.is_empty() and str(hit.collider.name).begins_with("deck"), "%s: the deck spans the river once mended (%s)" % [id, str(hit.get("collider", "-"))])
	await go(mid + Vector3.UP * 0.8)
	await secs(1.0)
	check(p.is_on_floor() and absf(p.global_position.y - mid.y) < 1.6, "%s: a rider stands mid-span (y %.2f, deck about %.2f)" % [id, p.global_position.y, mid.y])

func bridge_ends(id: String, a: Vector3, b: Vector3):
	var bad := []
	for k in [["a", a], ["b", b]]:
		var at: Vector3 = k[1]
		var w := water(Vector2(at.x, at.z))
		if w.kind != "none" and float(w.depth) > 0.3: bad.append("%s in %s" % [k[0], w.kind])
		if main.get_node("World").in_carriageway(Vector2(at.x, at.z), 0.0): bad.append(k[0] + " in a street")
	check(bad.is_empty(), "%s: both ends on dry banks %s" % [id, str(bad)])
	# The Cleveland Park Drive approach is longer than the trail approach.
	# Check a continuous crossing of the 14 m channel, wherever it falls
	# between the two dry landings. A single wet point can graze a bank.
	var start := Vector2(a.x, a.z)
	var end := Vector2(b.x, b.z)
	var samples := ceili(start.distance_to(end) / .25)
	var run := 0
	var longest := 0
	for i in samples:
		var kind: String = water(start.lerp(end, (i + .5) / samples)).kind
		run = run + 1 if kind in ["river", "pool"] else 0
		longest = maxi(run, longest)
	var width := start.distance_to(end) * longest / maxi(1, samples)
	check(width >= 13.5, "%s: it crosses the Reedy (%.2f m over water)" % [id, width])
	report.append("%s: %.1f m span, ends %s / %s" % [id, a.distance_to(b), str(a), str(b)])

func dock_case(id: String):
	var d: Dictionary = sc.defs[id]
	var ka: Vector3 = sc.pt(id, "kiosk_a")
	var kb: Vector3 = sc.pt(id, "kiosk_b")
	check(ka.is_finite() and kb.is_finite(), "%s: kiosks at %s and %s" % [id, str(ka), str(kb)])
	for i in 2:
		var k: Vector3 = ka if i == 0 else kb
		await go(k + Vector3(0.6, 0, 0.6))
		await secs(0.8)
		var nm: String = d.docks[i]
		check(not main.get_node("World").in_carriageway(Vector2(k.x, k.z), 0.0) and blocked(k, 0.25).is_empty(), "%s: kiosk %d on open ground off the street" % [id, i])
		check("check in" in sc.prompt, "%s: prompt at %s: %s %s" % [id, nm, sc.prompt, why()])
		await press_use()
		await frames(5)
	check(sc.is_open(id), "%s: both checked in, open" % id)
	await go(ka + Vector3(0.6, 0, 0.6))
	await secs(0.8)
	check("BCycle Express" in sc.prompt, "%s: ride prompt: %s" % [id, sc.prompt])
	var t0 := Time.get_ticks_msec()
	await press_use()
	await frames(5)
	while main.travel_pending and Time.get_ticks_msec() - t0 < 60000: await process_frame
	var dd := Vector2(p.global_position.x - kb.x, p.global_position.z - kb.z).length()
	check(dd < 3.0, "%s: rode to %s (%.1f m off)" % [id, d.docks[1], dd])
	report.append("%s: %.0f m between stations" % [id, Vector2(ka.x - kb.x, ka.z - kb.z).length()])

# --- weather indoors (HOME hook) ----------------------------------------------------------------------------------
func indoors():
	var wx := root.get_node_or_null("Weather")
	var au := root.get_node_or_null("Audio")
	check(wx != null and wx.has_method("indoors"), "Weather autoload with indoors()")
	if wx == null: return
	for st in ["rain", "thunderstorm", "snow"]:
		wx.force(st, true)
		await frames(20)
		var out_ok: bool = wx.rig.visible and (wx.snow_fx.emitting if st == "snow" else wx.rain_fx.emitting) and not wx.indoors()
		var out_rain: float = float(au.rain) if au and "rain" in au else -1.0
		check(out_ok, "%s outdoors: rig shown, particles on (audio.rain %.2f)" % [st, out_rain])
		# 1. the cottage (HOME): home.enter_home -> lifestyle.enter
		var home: Node = null
		for n in get_nodes_in_group("home"):
			if n.has_method("enter_home"): home = n
		var entered := false
		if home and home.has_method("enter_home"):
			if home.has_method("grant_key") and not home.has_key(): home.grant_key()
			await home.enter_home(true)
			await frames(20)
			entered = main.lifestyle.inside
		if not entered:  # no cottage: any lifestyle interior
			main.lifestyle.enter({"id": "check_room", "kind": "cafe", "name": "Check room"})
			await frames(20)
		var in_rain: float = float(au.rain) if au and "rain" in au else -1.0
		check(main.lifestyle.inside and wx.indoors(), "%s: inside %s" % [st, "the cottage" if entered else "a lifestyle interior"])
		check(not wx.rig.visible and not wx.rain_fx.emitting and not wx.storm_fx.emitting and not wx.snow_fx.emitting,
			"%s indoors: no rain or snow (rig hidden, emitters off)" % st)
		check(st == "snow" or (in_rain > 0.0 and in_rain < out_rain * 0.3), "%s indoors: the rain heard muffled (audio.rain %.2f vs %.2f outside)" % [st, in_rain, out_rain])
		if st == "thunderstorm":
			var fl := false
			for i in 120:
				await physics_frame
				if wx.flash.visible: fl = true
			check(not fl, "thunderstorm indoors: no lightning flash in the room")
		main.lifestyle.leave()
		await frames(20)
		check(not wx.indoors() and wx.rig.visible, "%s: back outside, the weather is back" % st)
	# 2. any node in group "indoors" (other interiors), and meta active=false switches it off
	var marker := Node3D.new()
	marker.add_to_group("indoors")
	root.add_child(marker)
	wx.force("rain", true)
	await frames(10)
	check(wx.indoors() and not wx.rain_fx.emitting, "a visible node in group indoors: no rain")
	marker.set_meta("active", false)
	await frames(10)
	check(not wx.indoors() and wx.rain_fx.emitting, "group indoors node with meta active=false: rain again")
	marker.queue_free()
	wx.force(null)

func finish():
	print("B36 REPORT ----------")
	for l in report: print("  ", l)
	print("B36 %d passed, %d failed" % [passes, fails])
	quit(1 if fails else 0)
