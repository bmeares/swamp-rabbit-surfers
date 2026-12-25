extends Node3D
# The Steve Eager concert set (q_steve_concert only; Steve performs only in his own mission). b36 STAGE: played on the real TD Stage in the
# world (world/td_stage.gd, group "td_stage"): this node sits on its deck (local +Z toward the lawn), keeps the World
# shown and streaming (lifestyle hides it for the old set), puts Steve and a crowd on the stage and lawn, and frames a
# camera from the lawn. Nothing in the outdoor world is moved or replaced. Without a TD Stage it falls back to the old
# temporary set at y = 5000.
const HANDS = preload("res://content/handwork/body.gd")
const SHAPES = preload("res://content/trail_network/shapes.gd")
const CLAPS = preload("res://content/sounds/applause.ogg")   # tools/audio/build_concert_sounds.py
const APPLAUSE_S := 4.8
const LAWN_S := 2.5            # first the people on the lawn, then the two of them on the stage
const CLAPPERS := 10           # so many of the front rows clap with their hands, the others wave
# Where the picture is taken from: place, aim and angle, from the middle of the deck (+Z is the lawn).
const VIEWS := {
	"near": [Vector3(-1.7, 1.7, 7.4), Vector3(0.1, 1.3, 0.4), 40.0],      # the two of them, while Steve counts
	"song": [Vector3(-3.6, 1.9, 9.8), Vector3(0.25, 1.75, 0.2), 44.0],    # the canopy over them, heads in front
	"lawn": [Vector3(4.4, 1.7, 3.4), Vector3(-1.4, 0.4, 11.0), 52.0],
	"bow": [Vector3(1.0, 1.3, 6.6), Vector3(0.05, 1.1, 0.4), 40.0],
}
const GLIDE_S := 5.0           # from the near view to the song's, and back for its last bars
const LAST_BARS := 11.0
var life: Node
var camera: Camera3D
var audience: Array[Node3D] = []
var _clapping: Array = []      # {body, hands, pace, late, till}
var _claps := -1.0             # s of applause
var _glide := 0.0
var elapsed := 0.0
var stage: Node3D
var steve: Node3D
var cam_base := Transform3D()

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
	_gear()
	life.room = old_room
	steve = life.main.content.npc_body(life.main.content.npc("steve_eager"))
	if steve.has_meta("lod1"):   # seen from a few metres only: his far body would be left over, outside the tree, at exit
		steve.get_meta("lod1").free()
		steve.remove_meta("lod1")
	steve.name = "SteveOnStage"
	steve.position = Vector3(1.4, 0.02, 0.4)
	steve.rotation.y = PI
	add_child(steve)
	_play(steve, "idle_guitar", 0.0)
	_crowd(true)
	camera = Camera3D.new()
	camera.far = 3000.0
	add_child(camera)
	# seen from the lawn, a little to the north of centre (the reference photo's side: the Wyche Pavilion beyond the
	# stage's south end)
	_view("near")
	camera.make_current()

# Her microphone on its stand, and the two speakers on the edge of the deck that they hear themselves through.
func _gear():
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("3a4048")
	var black := Color("1d2024")
	var foot := Vector3(-1.3, 0.0, 1.5)
	SHAPES.lathe(st, [[0, 0], [.15, 0], [.16, .012], [.15, .026], [.03, .035], [.022, .06], [.014, .07], [.014, .78], [.022, .79], [.022, .88], [.01, .89], [.01, 1.36], [0, 1.365]], foot, steel, Vector3.ZERO, 16)
	SHAPES.pipe(st, [foot + Vector3(0, 1.35, 0), foot + Vector3(0, 1.4, -.02), foot + Vector3(0, 1.42, -.05)], .014, black, 8)
	SHAPES.lathe(st, [[0, -.12], [.013, -.118], [.019, .02], [.026, .035], [.026, .05]], foot + Vector3(0, 1.425, -.05), black, Vector3(-1.2, 0, 0), 12)
	SHAPES.ball(st, .036, foot + Vector3(0, 1.455, -.125), Color("8b9097"), 1.1, 14)
	var side := PackedVector2Array([Vector2(-.25, 0), Vector2(.25, 0), Vector2(.25, .1), Vector2(-.08, .36), Vector2(-.25, .36)])
	for x in [-2.2, 1.0]:                                   # the sloping face looks up at the singer
		SHAPES.slab(st, side, .76, Vector3(x, 0, 3.4), black, Vector3(0, PI * .5, 0), .02)
		var tilt := atan2(.26, .33)
		var face := Vector3(x, .23, 3.4 - .085) + Vector3(0, cos(tilt), -sin(tilt)) * .008
		SHAPES.slab(st, SHAPES.rounded(Vector2(.68, .36), .03, 3), .014, face, steel, Vector3(PI * .5 - tilt, 0, 0), .005)
	var gear := MeshInstance3D.new()
	gear.name = "Gear"
	gear.mesh = st.commit()
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = .6
	gear.material_override = finish
	add_child(gear)

func _view(name_: String):
	cam_base = _at(name_)
	camera.transform = cam_base
	camera.fov = VIEWS[name_][2]
	camera.reset_physics_interpolation()

func _at(name_: String) -> Transform3D:
	var v: Array = VIEWS[name_]
	return Transform3D(Basis.looking_at(v[1] - v[0], Vector3.UP), v[0])

# Where on the picture something over Steve's head belongs.
func over_steve() -> Vector2:
	if not is_instance_valid(steve) or not is_instance_valid(camera) or not camera.is_current(): return Vector2.INF
	return camera.unproject_position(steve.global_position + Vector3.UP * 1.9)

# The song is over: the lawn claps, Steve and she wave. Returns how long.
func applaud() -> float:
	_claps = 0.0
	if stage: _view("lawn")
	_play(steve, "wave", 0.0)
	life.main.me().hold_clip = "wave"
	var noise := AudioStreamPlayer.new()
	noise.stream = CLAPS
	noise.bus = &"Music"       # every other bus rests during the concert (audio.gd, solo_music)
	noise.volume_db = -6.0
	add_child(noise)
	noise.play()
	for i in audience.size():
		var body := audience[i]
		var rigs := body.find_children("*", "Skeleton3D", true, false)
		if i >= CLAPPERS or rigs.is_empty():
			_play(body, "wave", i * .23)
			continue
		var hands := HANDS.new()
		hands.attach(rigs[0])
		_clapping.append({"body": body, "hands": hands, "pace": 3.3 + fmod(i * .37, 1.0), "late": fmod(i * .29, .5), "till": APPLAUSE_S + .6 - fmod(i * .41, .9)})
	return APPLAUSE_S

func _clap():
	for one: Dictionary in _clapping:
		if _claps < one.late: continue
		if _claps > one.till:
			one.hands.rest()
			continue
		var body: Node3D = one.body
		var gap := .03 + .15 * absf(sin((_claps - one.late) * one.pace * PI))
		var up := body.global_basis * Vector3(0, .8, -.6)
		one.hands.reach("L", body.global_transform * Vector3(gap, 1.24, -.36), up)
		one.hands.reach("R", body.global_transform * Vector3(-gap, 1.24, -.36), up)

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
	if _claps >= 0.0:
		var was := _claps
		_claps += dt
		_clap()
		if stage and was < LAWN_S and _claps >= LAWN_S: _view("bow")
	if camera and stage and _claps < 0.0:  # a slow drift so the canopy and lights move against the sky
		if str(life.concert_phase) == "song": _glide = move_toward(_glide, 1.0 if life.concert_time < life.concert_duration - LAST_BARS else 0.0, dt / GLIDE_S)
		var k := smoothstep(0.0, 1.0, _glide)
		cam_base = _at("near").interpolate_with(_at("song"), k)
		camera.fov = lerpf(VIEWS.near[2], VIEWS.song[2], k)
		camera.transform = cam_base.translated_local(Vector3(sin(elapsed * 0.12) * 1.2, sin(elapsed * 0.09) * 0.25, 0) * k)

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
