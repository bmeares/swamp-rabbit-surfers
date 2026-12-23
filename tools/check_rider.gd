# v2 rider + vehicles: every clip plays on each outfit (jump once, the rest loop), each vehicle loads its
# v2 glb with Codex's rider offset, the jetpack rides on the spine at rest-space (0, 1.12, 0.26), skate
# boots copy the rider's feet, and the outfit switch rebuilds the rider.
# Run: godot --headless --path game -s ../tools/check_rider.gd
extends SceneTree

func _initialize():
	var p: CharacterBody3D = load("res://player/player.gd").new()
	p.name = "1"
	root.add_child(p)
	await process_frame
	var bad := 0
	for o in p.OUTFITS:
		p.outfit = o
		await process_frame
		var ok := []
		for c in p.CLIPS:
			p.rider_anim.play(c)
			p.rider_anim.advance(0.5)
			ok.append(p.rider_anim.current_animation == c or (c == "jump" and p.rider_anim.assigned_animation == "jump"))
		var path: String = p.rider_anim.get_parent().scene_file_path if p.rider_anim else ""
		print("outfit %-8s glb=%s clips played %d/%d loops: jump=%d walk=%d" % [o, path.get_file(), ok.count(true), p.CLIPS.size(),
			p.rider_anim.get_animation("jump").loop_mode, p.rider_anim.get_animation("walk").loop_mode])
		bad += int(ok.count(true) != p.CLIPS.size() or not path.contains("/v2/") or p.rider_anim.get_animation("jump").loop_mode != Animation.LOOP_NONE)
	# Wardrobe contract (life_catalog.json "wardrobe"): both builds x 12 outfits: the build's glb + LOD1, exactly one
	# outfit / hair / face (hair_tucked under the cycling and skater helmets), the same parts on LOD1, npc_tint on every
	# mesh, 17 clips (b35 added "wave"); a face the build lacks falls back to Classic; the look replicates through Sync (".:appearance").
	var W: Dictionary = p.wardrobe()
	var wbad := []
	for b in ["male", "female"]:
		for o in p.ids("outfits"):
			p.appearance = {"build": b, "outfit": o, "hair": "ponytail", "face": "oval", "glasses": "round", "skin_tone": 5, "hair_colour": 3}
			var l0: Node = p.visual.find_child("wardrobe_" + b, false, false)
			var l1: Node = p.visual.find_child("wardrobe_%s_lod1" % b, false, false)
			var vis := func(n: Node) -> Array:
				var a: Array = n.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.visible).map(func(m): return String(m.name)) if n else []
				a.sort()
				return a
			var want := ["body", "face_oval", "hair_tucked" if o in W.helmet_outfits else "hair_ponytail", "outfit_" + o]
			want.sort()
			# b36 WARDROBE: under a helmet the full-detail model also shows the ponytail coming out from under it
			# (gear_visuals.hair_under: hair_tucked + hair_under_ponytail); LOD1 has no under piece and keeps the old set
			var want0 := want.duplicate()
			if o in W.helmet_outfits:
				want0.append("hair_under_ponytail")
				want0.sort()
			var mats: bool = l0 != null and l0.find_children("*", "MeshInstance3D", true, false).all(func(m): return m.material_override is ShaderMaterial and m.material_override.shader == p.TINT)
			if vis.call(l0) != want0 or vis.call(l1) != want or not mats or p.rider_anim == null or Array(p.rider_anim.get_animation_list()).filter(func(a): return not a.contains("/")).size() != 17 or not p.rider_anim.has_animation("wave"):  # the glb's own clips (the motion/ and water/ libraries are added at runtime)  # b35: + the baked one-arm wave (WORLD)
				wbad.append("%s/%s: %s lod1 %s" % [b, o, vis.call(l0), vis.call(l1)])
	p.appearance = {"build": "male", "face": "freckles"}
	var fallback: String = p.appearance.face
	var synced: bool = p.get_node("Sync").replication_config.has_property(^".:appearance")
	print("wardrobe: 2 builds x %d outfits, bad %s; male + freckles -> face %s; Sync has .:appearance=%s" % [p.ids("outfits").size(), wbad, fallback, synced])
	bad += int(not wbad.is_empty() or fallback != "oval" or not synced or p.ids("outfits").size() != 12 or p.ids("hair").size() != 9)
	p.outfit = "cycling"
	for m in ["bike", "ebike", "skates", "trishaw", "jetpack"]:
		p.mode = m
		await process_frame
		await physics_frame
		var rider: Node3D = p.rider_skel.get_parent().get_parent() if p.rider_skel else null
		var extra := ""
		if m == "jetpack":
			var jp: Node3D = p.rider_skel.find_child("jetpack", true, false)
			p.rider_anim.stop()
			p.rider_skel.reset_bone_poses()
			await process_frame
			var rel: Vector3 = p.global_transform.affine_inverse() * jp.global_position if jp else Vector3.INF
			extra = "jetpack at rest-space %s (want (0, 1.12, 0.26))" % rel.snappedf(0.01)
			bad += int(rel.distance_to(p.JETPACK_ROOT) > 0.02)
		if m == "skates":
			var i: int = p.veh_skel.find_bone("foot.L")
			var j: int = p.rider_skel.find_bone("foot.L")
			var a: Vector3 = (p.veh_skel.global_transform * p.veh_skel.get_bone_global_pose(i)).origin
			var b: Vector3 = (p.rider_skel.global_transform * p.rider_skel.get_bone_global_pose(j)).origin
			extra = "skate foot.L to rider foot.L %.3f m" % a.distance_to(b)
			bad += int(a.distance_to(b) > 0.01)
		var want: Vector3 = p.MODES[m].offset
		print("%-8s v2_glb=%s rider offset=%s (want %s) %s" % [m, p.veh_skel != null or m == "jetpack", rider.position if rider else null, want, extra])
		bad += int(rider == null or not rider.position.is_equal_approx(want) or (p.veh_skel == null and m != "jetpack"))
	# Riding safety gear overlays the chosen outfit without changing the saved appearance; both LODs match.
	p.appearance = {"build": "female", "outfit": "casual", "hair": "ponytail", "face": "oval", "skin_tone": 3, "hair_colour": 1}
	p.mode = "bike"
	var helmet0: Node = p.visual.find_child("RidingHelmet", true, false)
	var helmet1: Node = p.rider_lod1.find_child("RidingHelmet", true, false) if p.rider_lod1 else null
	var helmets_present: bool = helmet0 != null and helmet1 != null
	var tucked: Node = p.rider_skel.find_child("hair_tucked", true, false)
	var hair_tucked: bool = tucked != null and tucked.visible
	var head: SpotLight3D = p.visual.get_node_or_null("CycleHeadlight")
	var tail: Node = p.visual.get_node_or_null("CycleTaillight")
	p.set_cycle_lights(-3.0)
	var dusk_lit: bool = head != null and tail != null and head.visible and tail.visible and head is SpotLight3D \
		and head.spot_range >= 12.0 and head.spot_angle >= 20.0 and head.rotation.x < 0.0
	p.set_cycle_lights(5.0)
	var day_dark: bool = head != null and tail != null and not head.visible and not tail.visible
	p.mode = "walk"
	var on_foot: bool = p.visual.find_child("RidingHelmet", true, false) == null and p.appearance.outfit == "casual"
	print("riding helmet: both LODs=%s tucked=%s saved casual=%s; cycle dusk=%s daylight off=%s" % [helmets_present, hair_tucked, on_foot, dusk_lit, day_dark])
	bad += int(not helmets_present or not hair_tucked or not on_foot or not dusk_lit or not day_dark)
	# NPC-b library (Codex): ten bodies load, exactly one face/hair/outfit shown, RGB mask tints set, five
	# clips play; the 40 residents map to bodies by body_type + sex + age band; triangles for all on screen.
	var C = load("res://content/content.gd")
	var cases := []
	for bt in ["slim", "average", "athletic", "sturdy"]:
		for sx in ["male", "female"]:
			cases.append({"id": "check_%s_%s" % [bt, sx], "body_type": bt, "sex": sx, "age_band": "adult", "outfit": "red jacket"})
	cases.append({"id": "check_child", "body_type": "slim", "sex": "female", "age_band": "child", "outfit": "blue"})
	cases.append({"id": "check_elder", "body_type": "average", "sex": "male", "age_band": "senior", "outfit": "tan"})
	for n in cases:
		var g: Node3D = C.npc_body(n)
		root.add_child(g)
		var ap: AnimationPlayer = g.get_meta("anim", null)
		var played := 0
		for c in C.NPC_CLIPS:
			if ap and ap.has_animation(c):
				ap.play(c)
				ap.advance(0.3)
				played += int(ap.current_animation == c)
		var shown := {}
		for part in ["face", "hair", "outfit"]:
			shown[part] = g.find_children(part + "_*", "MeshInstance3D", true, false).filter(func(m): return m.visible).size()
		var body: MeshInstance3D = g.find_child("body", true, false)
		var mat = body.material_override if body else null
		var tints := [mat.get_shader_parameter("outfit_tint"), mat.get_shader_parameter("skin_tint"), mat.get_shader_parameter("hair_tint")] if mat is ShaderMaterial else []
		var walk_len: float = ap.get_animation("walk").length if ap and ap.has_animation("walk") else 0.0
		var l1: Node3D = (g.get_meta("lod1") if g.has_meta("lod1") else null)
		var l1_ok: bool = l1 != null and ["face", "hair", "outfit"].all(func(pt): return l1.find_children(pt + "_*", "MeshInstance3D", true, false).filter(func(m): return m.visible).size() == 1) \
			and l1.find_child("body", true, false).visibility_range_begin == 40.0 and body.visibility_range_end == 40.0
		bad += int(not l1_ok)
		if l1: l1.free()
		print("npc %-26s clips %d/5 shown face/hair/outfit %d/%d/%d walk %.2f s tints set=%s lod1 beyond 40 m=%s" % [C.npc_glb(n).get_file(), played, shown.face, shown.hair, shown.outfit, walk_len, tints.size() == 3 and not tints.has(Color.WHITE), l1_ok])
		bad += int(played != 5 or shown.values() != [1, 1, 1] or tints.size() != 3 or tints.has(Color.WHITE) or C.npc_glb(n).get_file() == n.body_type + ".glb")
		g.free()
	var residents: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	var by_glb := {}
	var tris := 0
	for n in residents:
		var f: String = C.npc_glb(n).get_file()
		by_glb[f] = by_glb.get(f, 0) + 1
	var tris1 := 0
	for n in residents.slice(0, 31):  # 31 placed at 18:30 in check_activities
		var g: Node3D = C.npc_body(n)
		var l1: Node3D = (g.get_meta("lod1") if g.has_meta("lod1") else null)
		for m: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			if m.visible:
				tris += m.mesh.get_faces().size() / 3
		if l1:
			for m: MeshInstance3D in l1.find_children("*", "MeshInstance3D", true, false):
				if m.visible:
					tris1 += m.mesh.get_faces().size() / 3
			l1.free()
		g.free()
	print("residents -> bodies %s; visible triangles for 31 NPCs on screen: all LOD0 %d (%.1fk each), all LOD1 %d (%.1fk each)" % [by_glb, tris, tris / 31000.0, tris1, tris1 / 31000.0])
	p.mode = "walk"
	await process_frame
	var rl: Node3D = p.rider_lod1
	print("rider LOD1 beyond 40 m: %s" % [rl.scene_file_path.get_file() if rl else "missing"])
	bad += int(rl == null)
	bad += int(by_glb.keys().any(func(k): return k in ["slim.glb", "average.glb", "athletic.glb", "sturdy.glb", ""]))
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
