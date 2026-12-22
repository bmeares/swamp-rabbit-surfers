extends Node
# Contextual, cancellable activities. Props and clips exist only while in use.
const ITEMS := [
	["Wheelie", "Tricks", "coast", "wheelie"], ["Hop", "Tricks", "coast", "hop"], ["Skating twirl", "Tricks", "skate", "twirl"], ["Skate backwards", "Tricks", "skate", "backwards"],
	["Read a book", "Relax", "sit", "book"], ["Hammock", "Relax", "lie", "hammock"],
	["Drink a coffee", "Relax", "idle", "cup"], ["Lie on the grass", "Outdoors", "lie", "grass"],
	["Nap", "Relax", "lie", ""], ["Work on laptop", "Create", "sit", "laptop"],
	["Knit", "Create", "sit", "knit"], ["Garden", "Outdoors", "sit", "garden"],
	["Jump rope", "Move", "idle", "rope"], ["Fish", "Outdoors", "idle", "fish"],
	["Cook", "Create", "idle", "cook"], ["Sing", "Move", "idle", "sing"],
	["Ice skate", "Move", "skate", "ice"], ["Take pictures", "Create", "idle", "photo"],
	["Do yoga", "Move", "idle", "yoga"], ["Dance", "Move", "idle", "dance"],
	["Pet a dog", "Outdoors", "sit", "dog"], ["Pet your cat", "Relax", "sit", "cat"],
	["Say hello to a baby", "Outdoors", "idle", "baby"], ["Stretch", "Move", "idle", "stretch"], ["Wave hello", "Move", "idle", "wave"]]
var life: Node
var active := ""
var prop: Node3D
var elapsed := 0.0
var old_mode := "walk"
var companion := {}
var base_visual_y := 0.0
var old_parked := false
var old_hold_clip := ""

func reason(item: Array) -> String:
	var p = life.main.me()
	if p == null: return "Enter the world first"
	if p.mode in ["plane", "jetpack"]: return "Find a safe place on foot"
	var context: String = item[3]
	if context in ["wheelie","twirl","backwards","hop"]:
		if not tricks_unlocked(): return "Complete Mary’s Bike Valet to unlock"
		if life.inside: return "Head outside"
		if context == "hop" and p.mode not in ["bike","ebike","cargo_bike","skates"]: return "Ride a bike or put on skates"
		if context == "wheelie" and p.mode not in ["bike","ebike","cargo_bike"]: return "Ride a bike"
		if context in ["twirl","backwards"] and p.mode != "skates": return "Put on skates"
	var ix = get_node_or_null("/root/Interact")
	if ix and ix.swim and ix.swim.swimming: return "Find dry ground first"
	if context == "dog": return "" if get_node("/root/Crowd").dogs.near(p) else "Stop beside a dog"
	if context == "baby" and nearby_companion().is_empty(): return "Approach a family with a stroller"
	if context == "cat" and str(life.current.get("kind", "")) == "b36_home" and life.inside:   # the cottage has a real cat, asleep on its bed
		return "" if life.main.get_node("Home").has_cat() else "A cat would like a cat bed first"
	if context == "cat" and not (life.inside and life.current.get("kind") == "home" and life.current.id in life.state().owned): return "Visit your cat at home"
	if context in ["grass", "garden"]:
		if life.inside: return "Find a park lawn"
		var found := false
		for park in life.main.content.places.get("parks", []):
			if life.main.content.in_rings(park.get("rings", []), Vector2(p.position.x, p.position.z)): found = true
		if not found: return "Find a park lawn"
	# b36: HOME's mill cottage enters with kind "b36_home" (home/home.gd HOME_ID); a bought lifestyle home is "home"
	if context == "cook" and not (life.inside and str(life.current.get("kind", "")) in ["home", "b36_home"]): return "Use your home kitchen"
	if context == "fish":   # the real thing (interact/fishing/)
		var fishing := get_tree().get_first_node_in_group("fishing")
		return fishing.reason(p) if fishing else "Stand by the water"
	if context == "ice":
		var events = get_node_or_null("/root/Events")
		var on_ice := false
		if events:
			for id in events.props:
				var rink = events._rink(id)
				if rink and rink.is_visible_in_tree() and rink.get_meta("rink").has_point(Vector2(p.position.x, p.position.z)): on_ice = true
		if not on_ice: return "Visit the open Ice on Main rink"
	return ""

func open(category := ""):
	stop()
	life.show_panel("Actions", "Choose a moment to enjoy. Move or press Use to stop.")
	if category == "":
		for group in ["Relax", "Move", "Create", "Outdoors", "Tricks"]:
			life.button(group, func(): open(group))
		life.button("Collection · gear, perks & keepsakes", func(): life.open_collection())
	else:
		for item in ITEMS:
			if item[1] != category: continue
			var why := reason(item)
			life.button(item[0] + (" · " + why if why != "" else ""), func(): start(item))
			life.column.get_child(-1).disabled = why != ""
		life.button("Back", func(): open())
	life.button("Close", life.close_panel)
	ControllerUI.focus_screen(life.panel)

func start(item: Array):
	if reason(item) != "": return
	life.close_panel()
	var p = life.main.me()
	if item[3] in ["wheelie","twirl","backwards","hop"]:
		p.start_trick(item[3])
		life.main.msg = item[0] + " · Keep riding! Actions → Tricks to do another."
		return
	if item[3] == "hammock":
		life.main.content.hammock_key(p)
		return
	if item[3] == "photo":
		var ix = get_node_or_null("/root/Interact")
		if ix and ix.explore: ix.explore.photo.enter()
		return
	if item[3] == "cat" and str(life.current.get("kind", "")) == "b36_home":
		life.main.get_node("Home").pet_cat(p)
		return
	if item[3] == "fish":
		get_tree().call_group("fishing", "start", p)
		return
	if item[3] == "dog":   # a real one (crowd/dogs.gd)
		get_node("/root/Crowd").dogs.start(p)
		return
	if item[3] == "ice":
		if "skates" not in p.allowed: p.allowed.append("skates")
		p.mode = "skates"
		life.main.msg = "Enjoy Ice on Main! Skate within the rink."
		return
	stop()
	active = item[0]
	elapsed = 0
	old_mode = p.mode
	old_parked = p.parked
	old_hold_clip = p.hold_clip
	p.mode = "walk"
	p.parked = true
	p.velocity = Vector3.ZERO
	if p.get("speed") != null: p.speed = 0
	base_visual_y = p.visual.position.y if p.get("visual") else 0.0
	p.hold_clip = item[2]
	prop = Node3D.new()
	p.add_child(prop)
	var kind: String = item[3]
	if kind == "baby":
		companion = nearby_companion()
		if not companion.is_empty():
			companion.activity_held = true
			var at: Vector3 = Vector3(companion.xz.x, p.position.y, companion.xz.y)
			if p.position.distance_to(at) > 0.1: p.look_at(at)
	if kind == "cat":
		box(Vector3(0, 0.23, -0.55), Vector3(0.22, 0.25, 0.4), Color("d2aa83"))
		box(Vector3(0, 0.39, -0.73), Vector3(0.23, 0.23, 0.2), Color("d2aa83"))
		for x in [-0.075, 0.075]: box(Vector3(x, 0.54, -0.73), Vector3(0.065, 0.1, 0.065), Color("aa795c"))
		box(Vector3(0, 0.29, -0.19), Vector3(0.055, 0.055, 0.35), Color("d2aa83"))
	elif kind == "rope":
		var rope := MeshInstance3D.new()
		rope.mesh = TorusMesh.new()
		rope.mesh.inner_radius = 0.68
		rope.mesh.outer_radius = 0.70
		rope.position = Vector3(0, 0.8, 0)
		rope.rotation.z = PI / 2
		prop.add_child(rope)
	elif kind == "book":
		box(Vector3(0, 0.85, -0.35), Vector3(0.35, 0.04, 0.24), Color("356957"))
		box(Vector3(0, 0.876, -0.35), Vector3(0.32, 0.01, 0.22), Color("fff1ce"))
	elif kind == "cup": box(Vector3(0.24, 1.18, -0.22), Vector3(0.09, 0.13, 0.09), Color("e5ac70"))
	elif kind == "laptop":
		box(Vector3(0, 0.72, -0.35), Vector3(0.4, 0.025, 0.28), Color("777f87"))
		box(Vector3(0, 0.86, -0.48), Vector3(0.4, 0.27, 0.02), Color("345e73"))
	elif kind == "knit":
		box(Vector3(0, 0.8, -0.3), Vector3(0.25, 0.06, 0.23), Color("b879a1"))
		for x in [-0.1, 0.1]: box(Vector3(x, 0.88, -0.3), Vector3(0.015, 0.015, 0.38), Color("dac492"))
	elif kind == "garden": box(Vector3(0.24, 0.55, -0.4), Vector3(0.06, 0.4, 0.08), Color("896d43"))
	elif kind == "cook":
		box(Vector3(0, 0.8, -0.5), Vector3(0.75, 0.08, 0.4), Color("6a6e72"))
		box(Vector3(0, 0.88, -0.5), Vector3(0.26, 0.09, 0.25), Color("272d32"))
	elif kind == "yoga": box(Vector3(0, 0.03, 0), Vector3(0.7, 0.025, 1.8), Color("758aac"))
	make_clip(p, item)
	life.main.msg = active + " · Move or press " + ("X" if preload("res://ui/input_prompts.gd").pad() else "F") + " to stop"

func box(at: Vector3, size: Vector3, color: Color):
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	mesh.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material_override = material
	prop.add_child(mesh)

func make_clip(p: Node, item: Array):
	if not p.get("rider_anim") or not p.get("rider_skel"): return
	if item[3] == "wave" and p.rider_anim.has_animation("wave"):  # b35: the baked one-arm wave (arm stays attached)
		p.hold_clip = "wave"
		return
	var anim: Animation = p.rider_anim.get_animation(item[2]).duplicate()
	anim.length = 2.0
	anim.loop_mode = Animation.LOOP_LINEAR
	var kind: String = item[3]
	var sk: Skeleton3D = p.rider_skel
	var path := String(p.rider_anim.get_node(p.rider_anim.root_node).get_path_to(sk))
	var tracks := {}
	for t in range(anim.get_track_count() - 1, -1, -1):
		var bone := String(anim.track_get_path(t)).get_slice(":", 1)
		if bone.begins_with("upper_arm.") or bone.begins_with("forearm.") or bone.begins_with("hand."):
			anim.remove_track(t)
	for side in ["L", "R"]:
		for part in ["upper_arm", "forearm", "hand"]:
			var bone: String = part + "." + side
			var rotation := anim.add_track(Animation.TYPE_ROTATION_3D)
			var position := anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(rotation, NodePath(path + ":" + bone))
			anim.track_set_path(position, NodePath(path + ":" + bone))
			tracks[bone] = [rotation, position]
	var scale: float = sk.get_bone_global_rest(sk.find_bone("hips")).origin.y / 0.98
	for k in 9:
		var time := k * 0.25
		p.rider_anim.play(item[2])
		p.rider_anim.seek(fposmod(time, p.rider_anim.get_animation(item[2]).length), true)
		p.rider_anim.advance(0.0)
		sk.force_update_all_bone_transforms()
		for side in ["L", "R"]:
			var names := ["upper_arm." + side, "forearm." + side, "hand." + side]
			var rest := []
			for bone in names: rest.append(sk.get_bone_global_rest(sk.find_bone(bone)))
			var shoulder: Vector3 = sk.get_bone_global_pose(sk.find_bone(names[0])).origin
			var wrist := _activity_wrist(kind, side, time * PI, scale, shoulder)
			if item[2] == "lie": wrist = sk.get_bone_global_pose(sk.find_bone(names[2])).origin
			var upper: float = rest[0].origin.distance_to(rest[1].origin)
			var lower: float = rest[1].origin.distance_to(rest[2].origin)
			if shoulder.distance_to(wrist) >= upper + lower:
				wrist = shoulder + (wrist - shoulder).normalized() * (upper + lower - .001)
			var elbow := preload("res://player/locomotion.gd").joint(shoulder, wrist, upper, lower, Vector3.DOWN + Vector3(.3 if side == "L" else -.3, 0, 0))
			var points := [shoulder, elbow, wrist]
			var parent: Transform3D = sk.get_bone_global_pose(sk.get_bone_parent(sk.find_bone(names[0])))
			for j in 3:
				var direction: Vector3 = (points[j+1] - points[j]).normalized() if j < 2 else (wrist - elbow).normalized()
				var original: Vector3 = (rest[j+1].origin - rest[j].origin).normalized() if j < 2 else rest[j].basis.y.normalized()
				var pose := Transform3D(Basis(Quaternion(original, direction)) * rest[j].basis, points[j])
				var local := parent.affine_inverse() * pose
				anim.rotation_track_insert_key(tracks[names[j]][0], time, local.basis.get_rotation_quaternion())
				anim.position_track_insert_key(tracks[names[j]][1], time, local.origin)
				parent = pose
	var lib := AnimationLibrary.new()
	lib.add_animation("pose", anim)
	if p.rider_anim.has_animation_library("activity"): p.rider_anim.remove_animation_library("activity")
	p.rider_anim.add_animation_library("activity", lib)
	p.hold_clip = "activity/pose"

# Targets use the same forward (-Z) space as the activity's visible props.
static func _activity_wrist(kind: String, side: String, phase: float, scale: float, shoulder: Vector3) -> Vector3:
	var sign := 1.0 if side == "L" else -1.0
	var target := Vector3(sign * .16, .85, -.32)
	if kind == "laptop": target = Vector3(sign * .14, .76 + sin(phase * 2) * .015, -.35)
	elif kind in ["knit", "cook", "garden", "cat", "baby"]:
		target = Vector3(sign * .16, (.58 if kind in ["garden", "cat"] else .88) + sin(phase * 2) * .035, -.38)
	elif kind == "cup":
		if side == "L": return shoulder + Vector3(.06, -.48, -.05) * scale
		target = Vector3(.24, 1.18 + sin(phase) * .1, -.22)
	elif kind == "rope": target = Vector3(sign * .38, 1.0 + cos(phase) * .15, -.12 + sin(phase) * .22)
	elif kind in ["dance", "sing", "stretch", "yoga"]: target = Vector3(sign * (.32 + sin(phase) * .1), 1.15 + cos(phase) * .2, -.28)
	return target * scale

func stop():
	if active == "": return
	if not companion.is_empty(): companion.activity_held = false
	companion = {}
	var p = life.main.me()
	if p:
		p.parked = old_parked
		p.hold_clip = old_hold_clip
		if p.get("visual"): p.visual.position.y = base_visual_y
		p.mode = old_mode
	if is_instance_valid(prop): prop.queue_free()
	prop = null
	active = ""

func _process(dt):
	if active == "": return
	elapsed += dt
	var p = life.main.me()
	if not p: stop(); return
	if elapsed > 0.3 and (Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.15 or Input.is_action_just_pressed("use") or Input.is_action_just_pressed("jump")):
		stop()
		return
	if p.visual and active in ["Dance", "Jump rope", "Ice skate"]:
		p.visual.position.y = base_visual_y + absf(sin(elapsed * (8 if active == "Jump rope" else 3))) * 0.12

func nearby_companion() -> Dictionary:
	var crowd = get_node_or_null("/root/Crowd")
	if not crowd: return {}
	var p = life.main.me()
	for agent in crowd.agents:
		if agent.type == "stroller" and not agent.hidden and agent.xz.distance_to(Vector2(p.position.x, p.position.z)) < 3.0:
			return agent
	return {}

func tricks_unlocked() -> bool:
	return "q_mary_parade" in life.main.save.get("done",[]) or "q_mary_parade" in life.main.save.get("story_completed",[]) or "bwg_tricks" in life.main.save.get("flags",[])
