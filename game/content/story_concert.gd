extends Node3D
# The Steve Eager concert set (q_steve_concert only; Steve performs only in his own mission). b36 STAGE: played on the real TD Stage in the
# world (world/td_stage.gd, group "td_stage"): this node sits on its deck (local +Z toward the lawn), keeps the World
# shown and streaming (lifestyle hides it for the old set), puts Steve and a crowd on the stage and lawn, and frames a
# camera from the lawn. Nothing in the outdoor world is moved or replaced. Without a TD Stage it falls back to the old
# temporary set at y = 5000.
var life: Node
var camera: Camera3D
var audience: Array[Node3D] = []
var elapsed := 0.0
var stage: Node3D
var steve: Node3D
var cam_base := Transform3D()
var banner: Label3D  # b39: the title card fades once the song is under way (it sat behind the note highway)

func player_transform() -> Transform3D:  # lifestyle puts the player here once build() ran
	if stage == null: return player_transform_old()
	return global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(-1.3, 0.02, 0.6))

func build():
	stage = get_tree().get_first_node_in_group("td_stage")
	if stage == null or not stage.has_method("show_transform"):
		_build_old_set()
		return
	global_transform = stage.show_transform()
	# lifestyle hid the World (the old set floated over nothing): the TD Stage show needs it, and its streaming
	var world: Node = life.main.get_node_or_null("World")
	if world and life.concert_hidden.has(world):
		world.visible = life.concert_hidden[world][0]
		world.process_mode = life.concert_hidden[world][1]
		life.concert_hidden.erase(world)
	stage.set_show(true)
	var old_room = life.room
	life.room = self
	# mic stand + two monitor wedges at the front of the deck
	life.box(Vector3(-1.3, .7, 1.5), Vector3(.04, 1.4, .04), Color("23272e"))
	life.box(Vector3(-1.3, 1.42, 1.45), Vector3(.07, .07, .2), Color("424951"))
	for x in [-2.2, 1.0]:
		var wedge = life.box(Vector3(x, .17, 3.4), Vector3(.8, .34, .5), Color("17191c"))
		wedge.rotation.x = -0.35
	life.room = old_room
	banner = Label3D.new()
	banner.text = "STEVE EAGER\nwith you · live at the TD Stage"
	banner.font_size = 44
	banner.pixel_size = 0.006
	banner.outline_size = 8
	banner.modulate = Color("ffe1a0")
	banner.position = Vector3(0, 4.6, -1.0)
	add_child(banner)
	steve = life.main.content.npc_body(life.main.content.npc("steve_eager"))
	steve.name = "SteveOnStage"
	steve.position = Vector3(1.4, 0.02, 0.4)
	steve.rotation.y = PI
	add_child(steve)
	_play(steve, "wave", 0.0)
	_crowd(true)
	camera = Camera3D.new()
	camera.fov = 50
	camera.far = 3000.0
	add_child(camera)
	# from the lawn, a little to the north of centre (the reference photo's side: the Wyche Pavilion beyond the stage's
	# south end), looking up at the canopy
	camera.position = Vector3(-6.0, 2.2, 13.0)
	camera.look_at(global_transform * Vector3(0.4, 2.3, 0.0), Vector3.UP)
	cam_base = camera.transform
	camera.make_current()

func _crowd(outdoor: bool):
	var candidates: Array = life.main.content.data.npcs.npcs.filter(func(n): return n.get("age_band", "adult") == "adult" and n.id != "steve_eager" and not n.get("story", false))
	for i in 22:
		var body: Node3D = life.main.content.npc_body(candidates[(i * 7) % candidates.size()])
		if body.has_meta("lod1"):
			var low: Node3D = body.get_meta("lod1")
			body.free()
			body = low
		for mesh in body.find_children("*", "MeshInstance3D", true, false):
			mesh.visibility_range_begin = 0
			mesh.visibility_range_end = 0
		body.name = "Audience%d" % i
		add_child(body)
		if outdoor:
			# loose arcs on the lawn in front of the deck, facing the stage
			var row := i / 6
			var x := (i % 6 - 2.5) * 1.6 + (0.6 if row % 2 else 0.0) + sin(i * 2.3) * 0.3
			var z := 9.0 + row * 1.9 + cos(i * 1.7) * 0.3
			var g: Vector3 = global_transform * Vector3(x, 0, z)
			var gy: float = stage.lawn_y(Vector2(g.x, g.z))
			body.global_position = Vector3(g.x, gy, g.z)
			body.rotation.y = atan2(-x, z) * 0.6  # turned toward the middle of the stage
		else:
			body.position = Vector3((i % 6 - 2.5) * 1.15, 0, 4.5 + (i / 6) * 1.65)
		audience.append(body)
		_play(body, "wave" if i % 4 == 0 else "idle", i * .17)

func _play(body: Node3D, clip: String, at: float):
	for animation in body.find_children("*", "AnimationPlayer", true, false):
		var c := clip if animation.has_animation(clip) else "idle"
		if animation.has_animation(c):
			animation.get_animation(c).loop_mode = Animation.LOOP_LINEAR
			animation.play(c)
			animation.seek(at, true)

func _exit_tree():
	if stage and is_instance_valid(stage): stage.set_show(false)

func _process(dt):
	elapsed += dt
	for i in audience.size():
		audience[i].rotation.z = sin(elapsed * 2.2 + i * .9) * .035
	if steve: steve.rotation.z = sin(elapsed * 3.1) * .03
	var song_t: float = maxf(elapsed, float(life.concert_time) if life else 0.0)
	if banner and banner.visible and song_t > 5.0:
		banner.modulate.a = clampf(1.0 - (song_t - 5.0) / 2.0, 0.0, 1.0)
		banner.outline_modulate.a = banner.modulate.a
		if banner.modulate.a <= 0.0: banner.visible = false
	if camera and stage:  # a slow drift so the canopy and lights move against the sky
		camera.transform = cam_base.translated_local(Vector3(sin(elapsed * 0.12) * 1.2, sin(elapsed * 0.09) * 0.25, 0))

# ---- the pre-b36 temporary set (no TD Stage in the scene, e.g. a stripped harness) -------------------------------------
func _build_old_set():
	position = Vector3(0, 5000, 0)
	var old_room = life.room
	life.room = self
	life.box(Vector3(0, -.12, 3), Vector3(20,.24,20), Color("202d36"), true)
	life.box(Vector3(0,.12,-.5), Vector3(10,.24,6), Color("704f36"), true)
	life.box(Vector3(0,2.2,-3.5), Vector3(12,4.4,.2), Color("142e28"))
	for x in [-4.5,4.5]:
		life.box(Vector3(x,1.0,-1.8), Vector3(.8,2,.8), Color("151a20"))
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(x,4.5,0)
		lamp.omni_range = 18
		lamp.light_energy = 2
		lamp.light_color = Color("ffd997") if x < 0 else Color("9eceff")
		add_child(lamp)
	var sign := Label3D.new()
	sign.text = "FALL FOR GREENVILLE\nSteve Eager + you"
	sign.font_size = 48
	sign.position = Vector3(0,2.5,-3.3)
	sign.modulate = Color("ffe1a0")
	add_child(sign)
	life.box(Vector3(-1,.95,-.15), Vector3(.045,1.4,.045), Color("23272e"))
	life.box(Vector3(-1,1.67,-.15), Vector3(.08,.08,.24), Color("424951"))
	life.room = old_room
	steve = life.main.content.npc_body(life.main.content.npc("steve_eager"))
	steve.name = "SteveOnStage"
	steve.position = Vector3(1.7,.24,0)
	steve.rotation.y = PI
	add_child(steve)
	_crowd(false)
	camera = Camera3D.new()
	camera.position = Vector3(9,5.5,12)
	camera.fov = 62
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("142329")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("d9e5ee")
	environment.ambient_light_energy = .8
	camera.environment = environment
	add_child(camera)
	camera.look_at(global_position + Vector3(0,-1.0,1.5))
	camera.make_current()

func player_transform_old() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), global_position + Vector3(-1,.24,0))
