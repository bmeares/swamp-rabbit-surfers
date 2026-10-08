extends SceneTree
# b40 CHAR: the character kit as content.npc_body builds it (headless). For the eight real people and a sample of crowd
# looks, old (Codex) vs kit: visible mesh instances (= draw calls before shadows) and triangles per LOD, build time,
# personality idle, props, no glasses on the eight, Steve without glasses, the merged single mesh.
#   godot --headless --path game -s res://../tools/check_b40_char.gd
const IDS := ["main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge", "knox_white", "shanna_raines", "cameron_campbell"]
const IDLE := {"steve_eager": "idle_guitar", "mary_mcgowan": "idle_bike", "knox_white": "idle_wave", "shanna_raines": "idle_book", "cameron_campbell": "idle_clipboard"}
const PROPS := {"steve_eager": "guitar", "mary_mcgowan": "bike", "shanna_raines": "book", "cameron_campbell": "clipboard"}
var fails := 0
var passes := 0

func _initialize(): call_deferred("run")

func ok(c: bool, msg: String):
	if c: passes += 1
	else:
		fails += 1
		print("FAIL ", msg)

func _tris(mi: MeshInstance3D) -> int:
	var t := 0
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s)
		t += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] else a[Mesh.ARRAY_VERTEX].size()) / 3
	return t

func stats(body: Node3D) -> Dictionary:
	var out := {}
	var parts := [["lod0", body]]
	if body.has_meta("lod1"): parts.append(["lod1", body.get_meta("lod1")])
	for p in parts:
		var n := 0
		var t := 0
		var names := []
		for mi: MeshInstance3D in p[1].find_children("*", "MeshInstance3D", true, false):
			if not mi.visible: continue
			n += 1
			t += _tris(mi)
			names.append(String(mi.name))
		out[p[0]] = {"mi": n, "tris": t, "names": names}
	return out

func run():
	var C = load("res://content/content.gd")
	var KIT = load("res://content/char_kit.gd")
	var CROWD = load("res://crowd/crowd.gd")
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	var by := {}
	for r in rows: by[r.id] = r
	var crowd := []
	var bodies := ["slim", "average", "athletic"]
	var styles := ["casual", "business", "sundress", "hoodie", "runner", "barista", "cycling"]
	for i in 24:
		crowd.append(CROWD.pick_look({"id": "crowd_%d" % i, "body_type": bodies[i % 3], "sex": "male" if i % 2 else "female",
			"age_band": ["adult", "adult", "adult", "child", "senior"][i % 5], "outfit_style": styles[i % styles.size()], "outfit": "crowd_%d" % i}))
	var tot := {}
	for mode in ["old", "kit"]:
		KIT.on = mode == "kit"
		var agg := {"mi0": 0, "tris0": 0, "mi1": 0, "tris1": 0, "us": 0, "n": 0}
		for row in IDS.map(func(i): return by[i]) + crowd:
			var t0 := Time.get_ticks_usec()
			var body: Node3D = C.npc_body(row)
			agg.us += Time.get_ticks_usec() - t0
			agg.n += 1
			var st := stats(body)
			agg.mi0 += st.lod0.mi
			agg.tris0 += st.lod0.tris
			if st.has("lod1"):
				agg.mi1 += st.lod1.mi
				agg.tris1 += st.lod1.tris
			if str(row.id) in IDS:
				print("%s %-18s lod0 %d mi %5d tris | lod1 %d mi %5d tris  %s" % [mode, row.id, st.lod0.mi, st.lod0.tris, st.get("lod1", {}).get("mi", 0), st.get("lod1", {}).get("tris", 0), st.lod0.names])
				if mode == "kit":
					var ap: AnimationPlayer = body.get_meta("anim")
					ok(body.get_meta("kit", false), row.id + " uses the kit")
					ok(not body.find_children("face_glasses", "", true, false).any(func(x): return x.visible), row.id + " no glasses")
					if IDLE.has(row.id):
						ok(ap != null and ap.get_animation("idle") == ap.get_animation(IDLE[row.id]), row.id + " idle is " + IDLE[row.id])
					if PROPS.has(row.id):
						ok(body.find_children("prop_" + PROPS[row.id], "MeshInstance3D", true, false).size() > 0 or st.lod0.tris > 1800, row.id + " carries " + PROPS[row.id])
			if body.has_meta("lod1"): body.get_meta("lod1").free()
			body.free()
		tot[mode] = agg
		print("%s TOTAL %d bodies: LOD0 %d mesh instances %d tris, LOD1 %d mi %d tris, build %.1f ms avg" % [mode, agg.n, agg.mi0, agg.tris0, agg.mi1, agg.tris1, agg.us / 1000.0 / agg.n])
	ok(tot.kit.mi0 < tot.old.mi0, "kit draws fewer LOD0 mesh instances")
	ok(tot.kit.tris0 < tot.old.tris0, "kit has fewer LOD0 tris")
	ok(tot.kit.tris1 < tot.old.tris1, "kit has fewer LOD1 tris")
	# the merged mesh is cached: a second build of the same look is cheap
	KIT.on = true
	var t1 := Time.get_ticks_usec()
	for i in 20:
		var b: Node3D = C.npc_body(by["knox_white"])
		if b.has_meta("lod1"): b.get_meta("lod1").free()
		b.free()
	print("kit rebuild of a cached look: %.2f ms" % ((Time.get_ticks_usec() - t1) / 20000.0))
	# the player: the wardrobe rider on the kit (every outfit / hair / face, helmet while riding, gear hat fitted)
	var PL = load("res://player/player.gd")
	for build in ["male", "female"]:
		for outfit in PL.ids("outfits"):
			for hair in ["bun", "long", "crop"]:
				var a: Dictionary = PL.normalize({"build": build, "outfit": outfit, "hair": hair, "face": "oval", "gear": {"head": "hat_beanie_paris"}})
				for riding in [false, true]:
					var r: Node3D = PL.wardrobe_rider(a, false, riding)
					ok(r != null and r.has_meta("kit"), "rider kit %s %s" % [build, outfit])
					if r == null: continue
					var vis := r.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.visible).map(func(m): return String(m.name))
					ok("outfit_" + outfit in vis and "body" in vis and "face_oval" in vis, "rider parts %s %s %s" % [build, outfit, vis])
					var helmet: bool = riding or PL.helmet(outfit)
					ok(("helmet_riding" in vis) == helmet, "helmet shown %s %s riding=%s %s" % [build, outfit, riding, vis])
					ok(r.find_children("Gear_head", "", true, false).size() == (0 if helmet else 1), "hat %s %s riding=%s" % [build, outfit, riding])
					r.free()
	# crowd riders on the kit: one merged mesh per LOD
	var CK = load("res://content/char_kit.gd")
	for outfit in ["casual", "cycling", "furman", "jogger", "skater"]:
		var rs: Array = CK.crowd_rider(outfit, outfit.hash(), PL.wardrobe(), ["cycling", "skater"])
		ok(rs.size() == 2, "crowd rider %s has 2 LODs" % outfit)
		for r: Node3D in rs:
			ok(r.find_children("*", "MeshInstance3D", true, false).size() == 1, "crowd rider %s merged" % outfit)
			r.free()
	# b40 RIDERCACHE: unready seeded looks wear a ready look (merged on a worker meanwhile): still 2 merged LODs;
	# the kit never reads a mesh back from the GPU (the <glb>.arrays.bin sidecars are fresh)
	for i in 40:
		var o: String = ["casual", "cycling", "furman", "jogger", "skater"][i % 5]
		var rs: Array = CK.crowd_rider(o, 5000 + i, PL.wardrobe(), ["cycling", "skater"])
		ok(rs.size() == 2 and rs.all(func(r): return r.find_children("*", "MeshInstance3D", true, false).size() == 1), "cached crowd rider %s %d merged, 2 LODs" % [o, i])
		for r: Node3D in rs: r.free()
	var ks: Dictionary = CK.stats()
	print("KIT_STATS ", ks)
	ok(ks.readbacks == 0, "no GPU mesh readbacks (%d): rebake tools/bake_kit_arrays.gd --write" % ks.readbacks)
	ok(ks.stale_parts == 0, "kit arrays sidecars fresh (%d stale parts)" % ks.stale_parts)
	print("CHECK_B40_CHAR %d passed, %d failed" % [passes, fails])
	quit(1 if fails else 0)
