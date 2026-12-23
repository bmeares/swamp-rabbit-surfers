extends SceneTree
## Glasses: old looks move over, every pair loads for both builds, one pair at most is worn, first person hides it, looks travel.
##   tools/run_check.sh --timeout=100 check_glasses
var P: Script
const KIT := preload("res://content/char_kit.gd")
var failures := 0

func _initialize(): run.call_deferred()

func ok(good: bool, what: String):
	print("GLASSES ", "PASS " if good else "FAIL ", what)
	failures += int(not good)

func pairs(node: Node) -> Array:
	return node.find_children("glasses*", "MeshInstance3D", true, false).filter(func(m): return not m.is_queued_for_deletion())

func faces(node: Node) -> Array:
	return node.find_children("face_*", "MeshInstance3D", true, false).filter(func(m): return m.visible)

func run():
	P = load("res://player/player.gd")
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	var w: Dictionary = P.wardrobe()
	var ids: Array = P.ids("glasses")
	# looks
	for build in ["male", "female"]:
		var old: Dictionary = P.normalize({"build": build, "face": "glasses", "hair": "bob"})
		ok(old.face == "oval" and old.glasses == "round" and old.glasses_colour == 0, build + ": the old glasses face becomes a classic face with round ink glasses")
		ok("freckles" in P.ids("faces", build) and not "glasses" in P.ids("faces", build), build + ": freckles are a face, glasses are not")
	ok(not "beard" in P.ids("faces", "female"), "the beard stays with the masculine build")
	var plain: Dictionary = P.normalize({"face": "freckles", "build": "female"})
	ok(plain.glasses == "none" and plain.face == "freckles", "a look from before has no glasses")
	for bad in [{"glasses": "monocle", "glasses_colour": 99}, {"glasses": 7, "glasses_colour": -4}, {"glasses": null}]:
		var safe: Dictionary = P.normalize(bad)
		ok(safe.glasses == "none" and safe.glasses_colour >= 0 and safe.glasses_colour < w.glasses_colours.size(), "unknown values fall back: %s" % [bad])
	var full: Dictionary = P.normalize({"build": "male", "face": "freckles", "glasses": "halfrim", "glasses_colour": 4})
	ok(P.normalize(full) == full and full.glasses == "halfrim" and full.glasses_colour == 4, "a look stays the same when it is read again")
	var text: Dictionary = P.normalize(JSON.parse_string(JSON.stringify(full)))
	ok(text == full, "a look survives a save file and the network")
	ok(P.saved_look({"appearance": full, "outfit": "casual"}).glasses == "halfrim", "a saved game keeps the glasses")
	var profiles: Script = load("res://party/profiles.gd")
	profiles.save("1", "Test", full)
	var kept: Dictionary = profiles.read_saved().get("1", {}).get("appearance", {})
	ok(kept.get("glasses") == "halfrim" and int(kept.get("glasses_colour", -1)) == 4, "a party profile keeps the glasses")
	var some := 0
	for i in 600: some += int(P.random_glasses().glasses != "none")
	ok(some > 130 and some < 270, "chance gives glasses to about one in three (%d of 600)" % some)
	# the sculpts
	for build in ["male", "female"]:
		var body: ArrayMesh = load("res://sunday/cast/%s_face_oval.res" % build)
		var head := bone(body)
		for id in ids:
			if id == "none": continue
			var path := "res://sunday/cast/%s_glasses_%s.res" % [build, id]
			var mesh: ArrayMesh = load(path) if ResourceLoader.exists(path) else null
			ok(mesh != null and mesh.get_surface_count() == 1 and mesh.surface_get_format(0) == body.surface_get_format(0) and mesh.surface_get_material(0) == null
				and bone(mesh) == head and head >= 0 and mesh.surface_get_array_index_len(0) < 6000, "%s %s: one piece on the head, in the format of the face" % [build, id])
	var edges: Array = load("res://sunday/cast/female_glasses_halfrim.res").surface_get_arrays(0)
	ok(1 in Array(edges[Mesh.ARRAY_TEX_UV]).map(func(uv): return roundi(uv.x * 8)), "the bare edge of a lens takes its shade from the skin")
	# on the rider
	for build in ["male", "female"]:
		for far in [false, true]:
			var look: Dictionary = P.normalize({"build": build, "face": "freckles"})
			var r: Node3D = P.wardrobe_rider(look, far)
			root.add_child(r)
			ok(pairs(r).is_empty() and faces(r).size() == 1, "%s far=%s: freckles and nothing else" % [build, far])
			var good := true
			for id in ids + ids.slice(1):
				look.glasses = id
				P.apply_look(r, look, id == "square")
				var worn := pairs(r)
				good = good and worn.size() == (0 if id == "none" else 1) and faces(r).size() == 1
				if id != "none":
					good = good and worn[0].visible and worn[0].mesh == load("res://sunday/cast/%s_glasses_%s.res" % [build, id]) and worn[0].material_override == KIT.material() \
						and worn[0].skin == faces(r)[0].skin and worn[0].get_node(worn[0].skeleton) is Skeleton3D
			ok(good, "%s far=%s: exactly one pair after each change, on the shared material" % [build, far])
			look.glasses_colour = 4
			P.apply_look(r, look)
			ok(pairs(r)[0].get_instance_shader_parameter("accent_tint") == Color(w.glasses_colours[4].srgb) and pairs(r)[0].get_instance_shader_parameter("accent_replace") == 1.0, "%s far=%s: the frame takes its color" % [build, far])
			look.glasses = "none"
			P.apply_look(r, look)
			ok(pairs(r).is_empty(), "%s far=%s: taken off without a trace" % [build, far])
			r.free()
		if build == "male":
			var bare: Node3D = P.wardrobe_rider(P.normalize({"build": build, "face": "freckles"}))
			ok(faces(bare)[0].mesh.get_aabb().size.is_equal_approx(load("res://sunday/cast/male_face_freckles.res").get_aabb().size) and shade(faces(bare)[0].mesh) == shade(load("res://sunday/cast/male_face_freckles.res")), "the masculine build shows its own freckled face")
			bare.free()
	# first person, and a whole player
	var p: CharacterBody3D = P.new()
	p.name = "1"
	root.add_child(p)
	await process_frame
	p.set_physics_process(false)
	p.set_process(false)
	p.appearance = {"build": "female", "face": "freckles", "glasses": "cateye"}
	for i in 3: await process_frame
	var view: Script = load("res://player/first_person_visual.gd")
	for mode in ["walk", "bike"]:
		p.mode = mode
		for i in 3: await process_frame
		var worn := pairs(p.visual)
		ok(worn.size() == 2, mode + ": one pair near and one far on the player (%d)" % worn.size())
		view.apply(p, true)
		var seen: int = view.camera_mask(p, 1)
		ok(not worn.is_empty() and worn.all(func(m): return m.layers & seen == 0), mode + ": her own glasses are out of the first person view")
		view.apply(p, false)
		ok(worn.all(func(m): return m.layers & 1), mode + ": and back afterwards")
	p.free()
	# the tab
	var screen: Control = load("res://ui/wardrobe.gd").new(null, {}, {})
	root.add_child(screen)
	await process_frame
	screen.select_tab(2)
	ok(screen.rows.glasses.box.visible and screen.rows.glasses_colour.box.visible and not screen.rows.face.box.visible and not screen.rows.outfit.box.visible and not screen.dress_up, "the third tab shows the glasses only")
	ok(screen.glasses_cards.size() == ids.size() and screen.glasses_cards.values().all(func(b): return b.icon != null), "a card with a picture for each pair")
	ok(screen.rows.glasses_colour.buttons.all(func(b): return b.disabled), "no colors to choose without glasses")
	screen.glasses_cards.heart.pressed.emit()
	ok(screen.look.glasses == "heart" and screen.look.glasses_colour == 5 and not screen.rows.glasses_colour.buttons[0].disabled, "hearts start in rose")
	screen.rows.glasses_colour.buttons[2].pressed.emit()
	screen.glasses_cards.aviator.pressed.emit()
	screen.glasses_cards.square.pressed.emit()
	ok(screen.look.glasses == "square" and screen.look.glasses_colour == 2, "a chosen color stays with the next pair")
	for start in [[1, 5, "a pair in its own color leaves the next one its own"], [3, 3, "a color chosen earlier stays"]]:
		var again: Control = load("res://ui/wardrobe.gd").new(null, {"glasses": "square", "glasses_colour": start[0]}, {})
		root.add_child(again)
		again.set_value("glasses", "heart")
		ok(again.look.glasses_colour == start[1], "after opening again: " + start[2])
		again.free()
	screen.select_tab(true)
	ok(screen.dress_up and screen.rows.outfit.box.visible and not screen.rows.glasses.box.visible, "true still opens the outfits")
	screen.select_tab(false)
	ok(not screen.dress_up and screen.rows.face.box.visible and not screen.rows.glasses.box.visible, "false still opens face and hair")
	screen.free()
	print("GLASSES_RESULT ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(int(failures > 0))

# The one bone all of a mesh hangs on, or -1.
func bone(mesh: ArrayMesh) -> int:
	var a := mesh.surface_get_arrays(0)
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	for i in bones.size():
		if weights[i] > .01 and bones[i] != bones[0]: return -1
	return bones[0]

func shade(mesh: ArrayMesh) -> float:
	var most := -INF
	for uv: Vector2 in mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]: most = maxf(most, uv.x)
	return snappedf(most, .001)
