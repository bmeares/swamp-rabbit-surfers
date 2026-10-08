extends SceneTree
# b40 RIDERCACHE: headless spawn cost of crowd bodies on the character kit (crowd riders via KIT.crowd_rider, walkers via
# content.npc_body). Prints first-look / repeat-look per-spawn ms. --cold: skip the loading-screen prewarm.
#   godot --headless --path game -s res://../tools/bench_b40_ridercache.gd [-- --cold]
func _initialize(): call_deferred("run")

func _ms(t: int) -> float: return (Time.get_ticks_usec() - t) / 1000.0

func run():
	var KIT = load("res://content/char_kit.gd")
	var C = load("res://content/content.gd")
	var CROWD = load("res://crowd/crowd.gd")
	var PL = load("res://player/player.gd")
	var w: Dictionary = PL.wardrobe()
	var outfits: Array = PL.ids("outfits")
	var hel: Array = w.get("helmet_outfits", ["cycling", "skater"])
	var cold := "--cold" in OS.get_cmdline_user_args()
	var holder := Node3D.new()
	root.add_child(holder)
	if not cold and KIT.has_method("prewarm_riders"):  # the one-time loading-screen work (crowd.gd _load, content residents)
		var tp := Time.get_ticks_usec()
		KIT.prewarm_riders(["casual", "cycling", "furman", "jogger", "skater"], w, hel)
		print("prewarm_riders ms %.1f" % _ms(tp))
		tp = Time.get_ticks_usec()
		for f in DirAccess.get_files_at("res://assets/characters/npc/"):
			if f.ends_with(".glb"): KIT.template("res://assets/characters/npc/" + f)
		print("npc templates (glb load + arrays) ms %.1f" % _ms(tp))
	# scene loads are not the spawn cost: load both wardrobe glbs first (crowd keeps them loaded)
	var tl := Time.get_ticks_usec()
	for bt in ["male", "female"]:
		for lod in ["", "_lod1"]:
			KIT.scene(KIT.RIDER % ("rider_wardrobe_" + bt + lod))
	print("scene load ms ", _ms(tl))
	# GPU readback probe: ArrayMesh.surface_get_arrays on a real renderer reads the buffers back from the GPU
	var g: Node3D = KIT.scene(KIT.RIDER % "rider_wardrobe_male").instantiate()
	var tr := Time.get_ticks_usec()
	var nsurf := 0
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false).slice(0, 12):
		for s in mi.mesh.get_surface_count():
			mi.mesh.surface_get_arrays(s)
			nsurf += 1
	print("readback: %d surfaces %.2f ms" % [nsurf, _ms(tr)])
	var ti := Time.get_ticks_usec()
	var g2: Node3D = KIT.scene(KIT.RIDER % "rider_wardrobe_male").instantiate()
	print("instantiate wardrobe ms %.2f (%d mesh instances)" % [_ms(ti), g2.find_children("*", "MeshInstance3D", true, false).size()])
	g.free()
	g2.free()
	var res := {}
	for phase in ["first", "repeat"]:
		var worst := 0.0
		var tot := 0.0
		var n := 0
		for i in 60:
			var o: String = outfits[i % outfits.size()]
			var t := Time.get_ticks_usec()
			var rs: Array = KIT.crowd_rider(o, 1000 + i, w, hel)
			var root3 := Node3D.new()
			for r in rs: root3.add_child(r)
			holder.add_child(root3)
			var dt := _ms(t)
			worst = maxf(worst, dt)
			tot += dt
			n += 1
		res[phase] = [tot / n, worst]
		print("rider %s: mean %.2f ms  worst %.2f ms  (n=%d)" % [phase, tot / n, worst, n])
	for phase in ["first", "repeat"]:
		var worst := 0.0
		var tot := 0.0
		for i in 40:
			var nd: Dictionary = CROWD.pick_look({"id": "crowd_%d" % i, "body_type": ["slim", "average", "athletic", "average"][i % 4],
				"sex": "male" if i % 2 else "female", "age_band": ["adult", "adult", "adult", "child", "senior"][i % 5],
				"outfit_style": ["casual", "hoodie", "sundress", "business"][i % 4], "outfit": "crowd_%d" % i})
			var t := Time.get_ticks_usec()
			var b: Node3D = C.npc_body(nd)
			var r3 := Node3D.new()
			r3.add_child(b)
			if b.has_meta("lod1"): r3.add_child(b.get_meta("lod1"))
			holder.add_child(r3)
			var dt := _ms(t)
			worst = maxf(worst, dt)
			tot += dt
		print("walker %s: mean %.2f ms  worst %.2f ms  (n=40)" % [phase, tot / 40.0, worst])

	print("stats ", KIT.stats())
	quit(0)
