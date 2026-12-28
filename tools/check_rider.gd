extends SceneTree
## tools/run_check.sh --timeout=1100 check_rider
## Run this script in a graphical viewport with -- --render to also check
## actual draws at 40 m and its two adjacent binary32 distances.
const Kit := preload("res://content/char_kit.gd")
const RIDER_CLIPS := ["climb_out", "coast", "dive", "fly", "glide", "idle", "jump", "lie",
	"pedal", "run", "sit", "skate", "sprint", "swim", "tread", "walk", "wave"]
const NPC_CLIPS := ["idle", "walk", "talk", "sit", "wave"]
const OUTFITS := ["casual", "cycling", "furman", "jogger", "skater", "sundress", "hoodie",
	"business", "flannel", "rainshell", "volunteer", "wintercoat"]
const HAIR := ["crop", "curls", "ponytail", "bob", "long", "bald", "cap", "bun", "afro"]
const STREAMS := Mesh.ARRAY_FORMAT_VERTEX | Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_COLOR \
	| Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_INDEX
var Player: Script
var City: Script
var failures := 0
var clips_played := 0
var camera: Camera3D
var edge: Array[float] = []

func _initialize(): run.call_deferred()

func check(ok: bool, label: String) -> bool:
	if not ok:
		print("RIDER FAIL ", label)
		failures += 1
	return ok

# Godot 4.8 stable uses binary32 distances and includes both range endpoints.
# Obtain the adjacent floats independently of the production cutoff.
func distances():
	var bytes := PackedFloat32Array([40.0]).to_byte_array()
	var bits := bytes.decode_u32(0)
	for i in [-1, 0, 1]:
		bytes.encode_u32(0, bits + i)
		edge.append(bytes.decode_float(0))

func triangles(mi: MeshInstance3D, label: String, skinned := true) -> int:
	if not check(mi.mesh is ArrayMesh and mi.mesh.get_surface_count() == 1, label + " one surface"): return 0
	var mesh := mi.mesh as ArrayMesh
	var format := mesh.surface_get_format(0)
	var count := mesh.surface_get_array_index_len(0)
	check(mi.is_visible_in_tree() and mesh.surface_get_primitive_type(0) == Mesh.PRIMITIVE_TRIANGLES
		and count > 0 and count % 3 == 0 and (format & STREAMS) == STREAMS, label + " visible indexed kit triangles")
	check(mi.material_override == Kit.material() and mi.get_active_material(0) == Kit.material()
		and Kit.material().shader == Kit.SHADER, label + " shared kit shader")
	if skinned:
		check(mi.skin != null and mi.get_node_or_null(mi.skeleton) is Skeleton3D
			and (format & Mesh.ARRAY_FORMAT_BONES) and (format & Mesh.ARRAY_FORMAT_WEIGHTS), label + " bound to rig")
	return count / 3

# Range checks use the transformed box centre. Slightly different skinned bounds
# can leave a whole actor invisible, or draw both bodies, even with matching ranges.
func handoff(parts: Array, far: bool, end: float, label: String) -> Vector3:
	var center := Vector3.INF
	var valid := not parts.is_empty()
	for mi: MeshInstance3D in parts:
		var box := mi.custom_aabb
		var point := mi.global_transform * box.get_center()
		if center == Vector3.INF: center = point
		valid = valid and mi.mesh != null and box.has_volume() and box.encloses(mi.mesh.get_aabb()) and point == center \
			and mi.visibility_range_begin == (40.0 if far else 0.0) and mi.visibility_range_end == (end if far else edge[0]) \
			and mi.visibility_range_begin_margin == 0.0 and mi.visibility_range_end_margin == 0.0
		for i in edge.size():
			var draws := mi.visibility_range_begin <= edge[i] and edge[i] <= mi.visibility_range_end
			valid = valid and draws == (i > 0 if far else i == 0)
		if far: valid = valid and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(valid, label + " shared bounds and exclusive 40 m switch")
	return center

func pose(sk: Skeleton3D, rest := false) -> Array:
	var poses := []
	for i in sk.get_bone_count(): poses.append(sk.get_bone_rest(i) if rest else sk.get_bone_pose(i))
	return poses

func same(a: Array, b: Array) -> bool:
	if a.is_empty() or a.size() != b.size(): return false
	for i in a.size():
		if not a[i].is_equal_approx(b[i]): return false
	return true

# Play both actual rigs. A named but empty clip, a broken track target, or a
# distant rig stuck in a different pose must fail even when play() succeeds.
func animations(pair: Array, names: Array, label: String):
	var rider := names == RIDER_CLIPS
	var poses := {}
	for lod in 2:
		var ap: AnimationPlayer = pair[lod]
		if not check(ap != null and ap.has_animation_library(""), label + " animation player"): continue
		var sk := ap.get_parent().find_child("Skeleton3D", true, false) as Skeleton3D
		if not check(sk != null, label + " skeleton"): continue
		var body := ap.get_parent().find_child("body" if rider else "kit_body", true, false) as MeshInstance3D
		if not check(body != null, label + " skinned body"): continue
		if rider:
			check(ap.get_animation_library("").get_animation_list().size() == RIDER_CLIPS.size(), label + " 17 authored clips")
		for name in names:
			var tag := "%s LOD%d %s" % [label, lod, name]
			if not check(ap.has_animation(name), tag + " present"): continue
			var clip := ap.get_animation(name)
			if not rider or lod == 0: # Player._animate sets the far loop when selecting a clip.
				check(clip.loop_mode == (Animation.LOOP_NONE if name == "jump" else Animation.LOOP_LINEAR), tag + " loop")
			var valid := clip.length > 0.5 and clip.get_track_count() >= 16
			for t in clip.get_track_count():
				var path := clip.track_get_path(t)
				valid = valid and clip.track_is_enabled(t) and clip.track_get_key_count(t) > 0 and path.get_subname_count() == 1 \
					and sk.find_bone(path.get_subname(0)) >= 0 and ap.get_node(ap.root_node).get_node_or_null(NodePath(path.get_concatenated_names())) == sk
			check(valid, tag + " keyed skeleton tracks")
			ap.play(name, 0.0)
			ap.seek(clip.length * .13, true)
			var start := pose(sk)
			ap.advance(clip.length * .31)
			var finish := pose(sk)
			check(ap.current_animation == name, tag + " playing")
			# Treading water and diving take the rig below or well ahead of its rest pose.
			for bone in sk.get_bone_count():
				if not check(body.custom_aabb.has_point(sk.get_bone_global_pose(bone).origin), tag + " in bounds"): break
			if name in ["coast", "lie", "sit"]:
				check(not same(start, pose(sk, true)), tag + " posed")
			else:
				check(not same(start, finish), tag + " moves")
			if lod == 0: poses[name] = [start, finish]
			else: check(poses.has(name) and same(poses[name][0], start) and same(poses[name][1], finish), tag + " same poses")
			clips_played += 1
		ap.stop()

# Exercise the live handoff too. Imported distant clips have no loop flag
# until Player selects one. Include the installed motion and water libraries.
func select_clips(p: CharacterBody3D, label: String):
	for name in ["wave", "motion/walk", "water/tread", "jump", "idle"]:
		p.hold_clip = name
		p._animate(.016)
		for ap: AnimationPlayer in [p.rider_anim, p.rider_anim_lod1]:
			check(ap.current_animation == name and ap.get_animation(name).loop_mode ==
				(Animation.LOOP_NONE if name == "jump" else Animation.LOOP_LINEAR), label + " selects and loops " + name)
			ap.advance(.25)
		check(is_equal_approx(p.rider_anim.current_animation_position, p.rider_anim_lod1.current_animation_position),
			label + " same phase " + name)
	p.hold_clip = ""

func face_style(mesh: Mesh) -> int:
	for uv: Vector2 in mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
		if uv.x > 11.5: return roundi(uv.x)
	return -1

func parts_of(rig: Node3D) -> Array:
	return rig.find_children("*", "MeshInstance3D", true, false).filter(func(mi): return mi.is_visible_in_tree())

func wardrobe(p: CharacterBody3D, riding := false) -> Array:
	var a: Dictionary = p.appearance
	var w: Dictionary = Player.wardrobe()
	var label := "%s/%s/%s/%s/%s" % [a.build, a.outfit, a.hair, a.face, p.mode]
	var helmet: bool = riding or a.outfit in ["cycling", "skater"]
	# The male rig carries its freckles sculpt on the oval node.
	var face := "face_oval" if a.build == "male" and a.face == "freckles" else "face_" + str(a.face)
	var want := ["body", face, "outfit_" + a.outfit, "hair_tucked" if helmet else "hair_" + a.hair]
	if helmet:
		want.append("helmet_riding")
		if a.hair in ["bob","long","ponytail"]: want.append("hair_under_" + a.hair)
	if a.glasses != "none": want.append("glasses")
	if riding: want.append_array(["Satchel", "Scarf"])
	want.sort()
	var totals := [0, 0]
	var center := Vector3.INF
	var stock: Resource = load("res://assets/characters/town/rider_wardrobe_%s.res" % a.build)
	for lod in 2:
		var tag := label + " LOD" + str(lod)
		var rig: Node3D = p.rider_lod1 if lod else p.visual.get_node_or_null("wardrobe_" + a.build)
		var path := "res://assets/characters/rider/rider_wardrobe_%s%s.glb" % [a.build, "_lod1" if lod else ""]
		if not check(rig != null and rig.scene_file_path == path and rig.get_meta("kit","") == path, tag + " rig"): continue
		check(rig.find_children("*", "MeshInstance3D", true, false).all(func(mi): return mi.material_override == Kit.material()),
			tag + " shared material on every part")
		var parts := parts_of(rig)
		var names := parts.map(func(mi): return String(mi.name))
		names.sort()
		check(names == want, tag + " visible " + str(names) + " expected " + str(want))
		var point := handoff(parts, lod == 1, 400., tag)
		if lod == 0: center = point
		else: check(point == center, tag + " same origin")
		for mi: MeshInstance3D in parts:
			var key := String(mi.name)
			var what := tag + " " + key
			var count := triangles(mi, what)
			totals[lod] += count
			if not count: continue
			if key in ["Satchel", "Scarf"]:
				check(mi.mesh == load("res://player/art/%s.res" % key.to_lower()), what + " touring accessory")
				continue
			var sculpt := key
			if key == face:
				sculpt = "face_" + a.face
				check(face_style(mi.mesh) == 12 + ["oval","round","freckles","beard"].find(a.face), what + " face artwork")
			if key == "glasses":
				sculpt = "glasses_" + a.glasses
				var frame: Dictionary = w.glasses_colours[a.glasses_colour]
				check(mi.get_instance_shader_parameter("accent_tint") == Color(frame.get("blend", frame.srgb))
					and mi.get_instance_shader_parameter("accent_replace") == (0.0 if frame.has("blend") else 1.0), what + " frame tint")
			if key == "helmet_riding":
				check(mi.get_instance_shader_parameter("accent_tint") == Color(Player.HELMET_COLOURS[a.helmet_colour])
					and mi.get_instance_shader_parameter("accent_replace") == 1.0, what + " helmet tint")
			check(mi.get_instance_shader_parameter("skin_tint") == Color(w.skin_tones[a.skin_tone].srgb)
				and mi.get_instance_shader_parameter("hair_tint") == Color(w.hair_colours[a.hair_colour].srgb), what + " palette")
			if lod == 0 or key == "glasses":
				check(mi.mesh == load("res://sunday/cast/%s_%s.res" % [a.build, sculpt]), what + " sculpt")
			else:
				var keep := key in ["hair_crop","hair_curls","hair_bun","hair_ponytail","hair_bald","hair_tucked","hair_cap","hair_under_long"]
				var source: Dictionary = stock.primary if keep else stock.distant
				check(source.has(key) and mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == source[key][0][2]
					and count * 3 == source[key][0][1], what + " geometry and triangle count")
	check(totals[0] > 8000 and totals[1] > 1000 and totals[1] < totals[0], label + " triangle counts " + str(totals))
	return totals

func render_edge(label: String, center: Vector3, totals: Array):
	if not camera: return
	var seen := []
	for distance in edge:
		camera.position = center + Vector3.FORWARD * distance
		camera.look_at(center)
		for i in 2: await process_frame
		await RenderingServer.frame_post_draw
		var count := RenderingServer.viewport_get_render_info(root.get_viewport_rid(),
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		seen.append(count)
	check(seen == [totals[0], totals[1], totals[1]], "%s at %s drew %s triangles, near/far %s" % [label, edge, seen, totals])
	print("RIDER rendered ", label, " at ", edge, " triangles ", seen)

func players(p: CharacterBody3D):
	check(Kit.on and Player.ids("outfits").size() == 12 and OUTFITS.all(func(s): return s in Player.ids("outfits")), "12 kit outfits")
	check(Player.ids("hair").size() == 9 and HAIR.all(func(s): return s in Player.ids("hair")), "9 hair styles")
	var sync: SceneReplicationConfig = p.get_node("Sync").replication_config
	check(sync.has_property(^".:appearance") and sync.property_get_replication_mode(^".:appearance") == SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE, "replicated look")
	for build in ["male", "female"]:
		var faces: Array = Player.ids("faces", build)
		var frames: Array = Player.ids("glasses")
		check(faces.has("freckles") and frames.has("round") and frames.size() == 13, build + " wardrobe choices")
		p.appearance = {"build":build, "face":"oval", "hair":"ponytail", "glasses":"round",
			"helmet_colour":2, "skin_tone":5, "hair_colour":3}
		for outfit in OUTFITS:
			p.outfit = outfit
			var label: String = build + "/" + str(outfit)
			check(p.outfit == outfit and p.appearance.build == build and p.appearance.hair == "ponytail"
				and p.appearance.glasses == "round", label + " chosen look")
			var counts := wardrobe(p)
			animations([p.rider_anim, p.rider_anim_lod1], RIDER_CLIPS, label)
			if p.rider_anim and p.rider_anim_lod1: select_clips(p, label)
			await render_edge(label, Vector3.UP, counts)
		for hair in ["long", "bob"]:
			p.appearance = {"build":build, "outfit":"cycling", "hair":hair, "glasses":"round"}
			wardrobe(p)
		for i in frames.size():
			p.appearance = {"build":build, "outfit":"casual", "hair":HAIR[i % HAIR.size()], "face":faces[i % faces.size()],
				"glasses":frames[i], "glasses_colour":i % Player.wardrobe().glasses_colours.size()}
			check(p.appearance.hair == HAIR[i % HAIR.size()] and p.appearance.face == faces[i % faces.size()]
				and p.appearance.glasses == frames[i], build + " selected hair, face and glasses")
			wardrobe(p)
		p.appearance = {"build":build, "face":"missing", "glasses":"missing"}
		check(p.appearance.face == "oval" and p.appearance.glasses == "none", build + " invalid options fall back")
		wardrobe(p)
	print("RIDER both builds, 12 outfits, 9 hair styles, 13 eyewear choices, ", clips_played, " clip plays")

func skate(p: CharacterBody3D):
	p.speed = 9.
	p.throttle = 1.
	p._animate(.016)
	var feet := []
	for time in [.06, .28, .5]:
		for ap: AnimationPlayer in [p.rider_anim, p.rider_anim_lod1]:
			check(ap.current_animation == "motion/skate" or ap.assigned_animation == "motion/skate", "skating clip")
			ap.advance(.25)
			ap.seek(time, true)
			ap.pause()
		for i in 2: await process_frame
		var boot: Skeleton3D = p.veh_skel
		var sk: Skeleton3D = p.rider_skel
		for side in ["foot.L", "foot.R"]:
			var ri := sk.find_bone(side)
			var vi := boot.find_bone(side)
			if not check(ri >= 0 and vi >= 0, side + " on both rigs"): continue
			var mirror := Vector3(1. if side == "foot.L" else -1., 1., 1.)
			var sole := sk.global_transform * sk.get_bone_global_pose(ri) * sk.get_bone_global_rest(ri).affine_inverse()
			var bed := boot.global_transform * boot.get_bone_global_pose(vi) * boot.get_bone_global_rest(vi).affine_inverse()
			var shoe: Vector3 = sole * (Player.SKATE_SOLE * mirror)
			var wheel: Vector3 = bed * (Player.SKATE_BED * mirror)
			check(shoe.distance_to(wheel) < .002 and bed.basis.is_equal_approx(sole.basis.scaled(Vector3.ONE * Player.SKATE_FIT_SCALE)),
				"%s shoe to skate at %.2f s, %.2f mm" % [side, time, shoe.distance_to(wheel)*1000.])
			if side == "foot.L": feet.append(shoe)
	check(feet.size() == 3 and feet[0].distance_to(feet[1]) > .03, "skate stride moves")
	p.speed = 0.
	p.throttle = 0.

func vehicles(p: CharacterBody3D):
	p.outfit = "cycling"
	for mode in ["bike","ebike","skates","trishaw","jetpack"]:
		p.mode = mode
		if not check(p.rider_anim and p.rider_skel and p.rider_lod1 and p.rider_anim_lod1, mode + " rider rigs"): continue
		var rider: Node3D = p.rider_anim.get_parent()
		check(rider.position.is_equal_approx(p.MODES[mode].offset) and p.rider_lod1.position == rider.position, mode + " rider offsets")
		if mode != "jetpack" and not check(p.veh_skel != null, mode + " vehicle skeleton"): continue
		var vehicle: Node3D = p.rider_skel.find_child("jetpack", true, false) if mode == "jetpack" else p.veh_skel.get_parent().get_parent()
		check(vehicle != null and vehicle.scene_file_path == "res://assets/v2/vehicles/%s.glb" % mode, mode + " v2 vehicle")
		if mode == "jetpack":
			p.rider_anim.stop()
			p.rider_skel.reset_bone_poses()
			for i in 2: await process_frame
			check(vehicle != null and (p.global_transform.affine_inverse() * vehicle.global_position).distance_to(p.JETPACK_ROOT) < .02, "jetpack on spine at rest")
		if mode == "skates": await skate(p)
	p.appearance = {"build":"female","outfit":"casual","hair":"ponytail","glasses":"round","helmet_colour":4}
	var saved: Dictionary = p.appearance.duplicate(true)
	p.mode = "bike"
	check(p.appearance == saved, "mounted safety gear leaves saved look intact")
	wardrobe(p, true)
	var head := p.visual.get_node_or_null("CycleHeadlight") as SpotLight3D
	var tail: Node = p.visual.get_node_or_null("CycleTaillight")
	p.set_cycle_lights(-3.)
	check(head and tail and head.visible and tail.visible and head.spot_range >= 12. and head.spot_angle >= 20. and head.rotation.x < 0., "dusk lights")
	p.set_cycle_lights(5.)
	check(head and tail and not head.visible and not tail.visible, "daytime lights off")
	p.mode = "walk"
	check(p.appearance == saved, "safety gear leaves saved look intact")
	wardrobe(p)

# Ordinary residents are one draw. Verify the selected pieces survived the merge
# by comparing their actual vertex streams and index counts in template order.
func merged(mi: MeshInstance3D, look: Dictionary, path: String, far: bool, label: String):
	var t := Kit.neighbor_template(path, far)
	var keys := ["body", "face_" + look.face, "hair_" + look.hair, "outfit_" + look.outfit_style]
	for trim in look.get("trimmings", []): keys.append("trim_" + trim)
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := 0
	for key in t.order:
		if key not in keys: continue
		for s in t.arr[key]:
			vertices.append_array(s[2])
			uv.append_array(s[5])
			indices += s[1]
			if key in ["face_glasses", "face_stubble"]:
				# A plain head has only expression UVs. The frame and stubble
				# use the unpainted and hair channels on that same surface.
				var mask := .0 if key == "face_glasses" else .375
				check(Array(s[5]).filter(func(p): return absf(p.x - mask) < .05).size() > 100, label + " " + key + " detail")
	var arrays := mi.mesh.surface_get_arrays(0)
	check(t.arr.has_all(keys) and mi.mesh.surface_get_array_index_len(0) == indices
		and arrays[Mesh.ARRAY_VERTEX] == vertices and arrays[Mesh.ARRAY_TEX_UV] == uv, label + " merged " + str(keys))

func npc(n: Dictionary) -> Vector2i:
	var look := Kit.look(n)
	var path: String = City.npc_glb(look)
	var family := str(look.body_type).replace("sturdy", "average") + "_" + str(look.sex)
	if look.age_band == "child": family = "child"
	if look.age_band == "senior": family = "elder"
	check(path == "res://assets/characters/npc/%s.glb" % family, n.id + " body mapping")
	var body: Node3D = City.npc_body(n)
	root.add_child(body)
	var distant := body.get_meta("lod1") as Node3D if body.has_meta("lod1") else null
	if not check(distant != null, n.id + " LOD1"):
		body.free()
		return Vector2i.ZERO
	root.add_child(distant)
	check(body.scale == distant.scale and (look.body_type != "sturdy" or body.scale.x > 1.1), n.id + " build scale")
	var totals := [0, 0]
	var center := Vector3.INF
	var tints := []
	var players := []
	for lod in 2:
		var g: Node3D = [body, distant][lod]
		var label := "%s LOD%d" % [n.id, lod]
		var parts := parts_of(g)
		var bike: bool = "bike" in look.get("props", [])
		var names := parts.map(func(mi): return String(mi.name))
		names.sort()
		check(g.get_meta("kit", false) and names == (["kit_body","prop_bike"] if bike else ["kit_body"]), label + " merged body")
		var point := handoff(parts, lod == 1, 120., label)
		if lod == 0: center = point
		else: check(point == center, label + " same origin")
		for mi: MeshInstance3D in parts:
			var count := triangles(mi, label, mi.name != "prop_bike")
			totals[lod] += count
			if not count or mi.name != "kit_body": continue
			var palette := ["skin_tint","hair_tint","outfit_tint"].map(func(key): return mi.get_instance_shader_parameter(key))
			check(palette.all(func(c): return c is Color and c != Color.WHITE), label + " instance tints")
			if lod == 0: tints = palette
			else: check(palette == tints, label + " same tints")
			for i in 3:
				var key: String = ["skin_colour","hair_colour","outfit_colour"][i]
				if look.has(key): check(palette[i] == Color(look[key]), label + " " + key)
			if Kit.likeness().has(n.id):
				var sculpt := "res://sunday/cast/%s%s.res" % [n.id, "_far" if lod else ""]
				check(mi.mesh == load(sculpt) and mi.mesh.get_meta("face","") == "face_" + look.face
					and mi.mesh.get_meta("outfit","") == look.outfit_style and count >= (1800 if lod else 8000), label + " dressed portrait")
			else: merged(mi, look, path, lod == 1, label)
		var ap: AnimationPlayer = g.get_meta("anim")
		if look.has("idle"): check(ap and ap.has_animation(look.idle) and ap.get_animation("idle") == ap.get_animation(look.idle), label + " personality idle")
		players.append(ap)
	animations(players, NPC_CLIPS, n.id)
	check(totals[0] > 2500 and totals[1] > 700 and totals[1] < totals[0], n.id + " triangle counts " + str(totals))
	if camera:
		# The optional near-only chest label is independent of mesh geometry.
		for badge in body.find_children("*", "Label3D", true, false): badge.hide()
		await render_edge(n.id, center, totals)
	distant.free()
	body.free()
	return Vector2i(totals[0], totals[1])

func run():
	for node in root.get_children():
		node.process_mode = Node.PROCESS_MODE_DISABLED
		if node is Node3D: node.hide()
	Player = load("res://player/player.gd")
	City = load("res://content/content.gd")
	distances()
	if "--render" in OS.get_cmdline_user_args():
		if DisplayServer.get_name() == "headless":
			print("RIDER FAIL --render requires a display")
			quit(2)
			return
		camera = Camera3D.new()
		root.add_child(camera)
		camera.current = true
		camera.fov = 4.
	var p: CharacterBody3D = Player.new()
	p.name = "2"
	root.add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.motion_hint.y = 1.
	await players(p)
	await vehicles(p)
	p.free()
	var cases := []
	for build in ["slim","average","athletic","sturdy"]:
		for sex in ["male","female"]:
			cases.append({"body_type":build, "sex":sex, "age_band":"adult"})
	cases.append({"body_type":"slim", "sex":"female", "age_band":"child"})
	cases.append({"body_type":"average", "sex":"male", "age_band":"senior"})
	for n in cases:
		n.merge({"id":"check_%s_%s_%s" % [n.body_type,n.sex,n.age_band], "face":"glasses", "hair":"crop", "outfit_style":"casual"})
		await npc(n)
	var residents: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	var total := Vector2i.ZERO
	check(residents.size() >= 57, "resident roster")
	for n in residents: total += await npc(n)
	check(Kit.stats().readbacks == 0, "CPU templates require no GPU readback")
	print("RIDER 10 body cases + %d residents, %d/%d visible triangles, %d clip plays, %d failures" % [
		residents.size(), total.x, total.y, clips_played, failures])
	quit(int(failures > 0))
