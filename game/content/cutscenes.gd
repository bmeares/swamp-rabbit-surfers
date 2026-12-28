# b34 story cutscenes (Bennett: "Add an opening animation explaining why you are here and welcoming you to Greenville
# (similar to Animal Crossing) ... Need more cutscenes that progress the story before and after missions.")
# Data: data/content/cutscenes.json (source data/activities/cutscenes.json). Presentation: ui/cutscene_player.gd.
#   opening        a new game only (main.begin with save.new_slot): card beats over a painted backdrop start with the
#                  loading screen, wait for the world if they finish first, then Cameron Campbell (b39: was the invented June Bell) welcomes you on Main Street
#                  with your own camera; the final fade waits until the place round the first mission has loaded, and
#                  fades into q_mike_pizza already accepted (story slots).
#   pre:<quest>    the first time you talk to the giver while that story mission is offered (content.open_talk).
#   meet:<quest>   when she walks up to somebody a running mission sends her to (content/first_ride.gd: Mike at his oven).
#   post:<quest>   after the "Mission accomplished" card, through the story director's queue (content.advance).
# stage() lends screen, camera and the way out to a scene that another module directs with its own props
# (content/first_door.gd, content/porch_evening.gd).
# Each scene plays once (save.cutscenes_seen). While a scene is in the world, its root is lent to the story director as
# director.panel, so every system that already waits for a director scene (HUD prompts, guide, lore notes, events,
# controller focus) waits for this one too.
extends Node

const PLAYER = preload("res://ui/cutscene_player.gd")
const DATA := "res://data/content/cutscenes.json"
const DIFF = preload("res://content/difficulty.gd")  # b39: tiered places named in lines (Easy text unchanged)
const READY_TIMEOUT_MS := 12000   # the final fade never waits longer than this for the first mission's surroundings

var main: Node
var scenes := {}
var npc_rows := {}
var view: CanvasLayer          # the player while a scene is up
var playing := ""
var phase := ""                # checks: "cards", "wait", "world", "out", ""
var cam: Camera3D
var prev_cam: Camera3D
var actors := {}               # speaker id -> Node3D
var _temp: Array[Node3D] = []
var _oven: RefCounted
var _was_parked := false
var _skip := false
var _abort := false
var played: Array[String] = [] # checks: scenes started this session
var line_i := -1               # checks / stills: the line on screen in a world scene
var framing_log: Array = []    # b37 checks: one entry per world line {scene, line, speaker, ok, why, cam, head}

func _ready():
	name = "Cutscenes"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else {}
	scenes = d.get("scenes", {}) if d is Dictionary else {}
	var n = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json"))
	if n is Dictionary:
		for row in n.get("npcs", []): npc_rows[row.id] = row

func active() -> bool:
	return view != null

# --- save ---------------------------------------------------------------------------------------------------------
func _saves() -> Array:
	var out: Array = [main.save]
	if main.content:
		var s: Dictionary = main.content.st()
		if not is_same(s, main.save): out.append(s)
	return out

func seen(id: String) -> bool:
	for s in _saves():
		if id in s.get("cutscenes_seen", []): return true
	return false

func mark(id: String):
	for s in _saves():
		var a: Array = s.get_or_add("cutscenes_seen", [])
		if id not in a: a.append(id)
	if main.env: main.save_time()

# --- story hooks ----------------------------------------------------------------------------------------------------
func opening_quest() -> String:
	return str(scenes.get("opening", {}).get("give_quest", ""))

# The accepted mission's intro caption (director) is redundant when a scene already set it up.
func has_pre(quest_id: String) -> bool:
	return scenes.has("pre:" + quest_id) or quest_id == opening_quest()

func pre_for(giver: String) -> String:
	if main.content == null or main.free_play() or active(): return ""
	for q in main.content.data.quests.values():
		if main.content.gives(q, giver) and q.get("story", false) and scenes.has("pre:" + q.id) and not seen("pre:" + q.id) and main.content.quest_available(q):
			return "pre:" + q.id
	return ""

func has_post(quest_id: String) -> bool:
	return scenes.has("post:" + quest_id) and not seen("post:" + quest_id)

func wants_finale() -> bool:
	return scenes.has("finale") and not seen("finale")

func wants_opening() -> bool:
	return scenes.has("opening") and not seen("opening")

# --- in-world scenes (pre / post) -------------------------------------------------------------------------------------
func play(id: String, finished := Callable(), replay := false):
	if scenes.get(id, {}).has("tour") and not active() and main.me() != null and (replay or not seen(id)):
		await _play_tour(id)  # b35: the finale
		if finished.is_valid(): finished.call()
		return
	if active() or not scenes.has(id) or main.me() == null or (seen(id) and not replay):
		if scenes.has(id) and not active(): mark(id)  # never retried in a loop by the caller's callback
		if finished.is_valid(): finished.call_deferred()
		return
	mark(id)
	played.append(id)
	_open(id)
	phase = "world"
	view.set_letterbox(true)
	var pre_streamed := false
	if id == "post:" + FINALE_AFTER and wants_finale():  # b38: the finale's first place streams in during this scene
		_pre_stream([scenes.finale.tour[0]])
		pre_streamed = true
	await _world_lines(scenes[id], id.get_slice(":", 1))
	if not _abort:
		await view.fade_to(1.0, 0.35)
		_close()
		if id == "post:" + FINALE_AFTER and wants_finale():  # b35: stay in black straight into the finale tour
			var black := view
			view = null
			_chain_black = true
			get_tree().create_timer(3.0).timeout.connect(func():
				if is_instance_valid(black): black.queue_free()
				if playing != "finale": _pre_stream([]))
		else:
			if pre_streamed: _pre_stream([])
			await _fade_in()
	else:
		if pre_streamed: _pre_stream([])
		_close()
		_drop_view()  # b36: an aborted scene must not leave active() true (it blocked free roam after an abort)
	if finished.is_valid(): finished.call()

# --- scenes directed by another module ------------------------------------------------------------------------------
# act() is a coroutine: it puts its people and props in place and uses look(), say() and pause(); all three return at once
# when she skips, so act() always reaches its end. done(ok) runs under the black before the city comes back: ok is false
# only when the game is leaving (back to the title), and then nothing that happened in the scene may count.
func stage(id: String, act: Callable, done: Callable):
	var p: Node3D = main.me()
	if active() or p == null:
		done.call_deferred(false)
		return
	played.append(id)
	_open(id)
	phase = "world"
	view.set_letterbox(true)
	p.ground_for_conversation()
	_was_parked = p.parked and main.get("travel_pending") != true
	p.parked = true
	p.velocity = Vector3.ZERO
	_lend_panel()
	prev_cam = get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.far = 4000.0
	main.add_child(cam)
	cam.global_transform = prev_cam.global_transform if prev_cam else p.global_transform
	cam.fov = prev_cam.fov if prev_cam else 60.0
	cam.make_current()
	await act.call()
	if not _abort: await view.fade_to(1.0, 0.35 if not _skip else 0.2)
	_close()
	done.call(not _abort)
	if _abort: _drop_view()
	else: await _fade_in()

func skipping() -> bool:
	return _skip or _abort

func look(from: Vector3, to: Vector3, fov := 45.0):
	cam.fov = fov
	cam.look_at_from_position(from, to)

func say(id: String, text: String, clip := "talk"):
	if skipping(): return
	if actors.has(id): _clip(actors[id], clip)
	view.show_line(_name(id), id, text)
	await _wait_advance()
	view.clear_text()
	if is_instance_valid(actors.get(id)): _clip(actors[id], "idle")

# A letter on the stationery of the opening. It stays until she turns it away.
func letter(text: String):
	if skipping(): return
	view.play_cards([{"letter": true, "text": text}])
	view._card_hold_ms = 600000
	while view.cards_playing() and not skipping():
		if main.menus and main.menus.title_ui != null: _abort = true
		await get_tree().process_frame
	view.stop_cards()
	view.clear_text()

func pause(secs: float):
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end and not skipping():
		if main.menus and main.menus.title_ui != null: _abort = true
		await get_tree().process_frame

# Somebody from town for the scene, wherever they are just now: a stand-in, and the resident stays out of sight.
func bring(id: String, at: Vector3, facing: Vector3) -> Node3D:
	_hide_resident(id, main.content.npcs.get(id) if main.content else null)
	var a := _stand_in(id)
	a.global_position = at
	_face(a, at + facing)
	actors[id] = a
	_clip(a, "idle")
	return a

# --- opening --------------------------------------------------------------------------------------------------------
func start_opening():
	if active() or not wants_opening(): return
	played.append("opening")
	_open("opening")
	_run_opening()

func _run_opening():
	var sc: Dictionary = scenes.opening
	phase = "cards"
	view.show_backdrop(str(sc.get("backdrop", "")))
	view.set_letterbox(true)
	view.progress_src = func(): return main.menus.load_frac if main.menus else 0.0
	view.play_cards(sc.get("cards", []))  # b47: the view advances them on the wall clock, also while the build blocks frames
	while view.cards_playing() and not _skip and not _abort:
		await get_tree().process_frame
	view.stop_cards()
	view.clear_text()
	phase = "wait"
	while not _world_up() and not _abort:
		if view.wait_l.text != main.loading_stage:
			view.show_wait(main.loading_stage)
		await get_tree().process_frame
	view.show_wait("")
	if _abort:
		_close()
		_drop_view()
		return
	# into the world: the live city appears behind the painted backdrop
	phase = "world"
	var story: bool = not main.free_play()
	var p: Node3D = main.me()
	p.ground_for_conversation()
	_stage_opening(p)
	_was_parked = p.parked
	p.parked = true
	p.velocity = Vector3.ZERO
	_lend_panel()
	if not _skip:
		view.hide_backdrop(1.4)
		var lines: Array = sc.get("lines", []).filter(func(l): return story or not l.get("story_only", false))
		await _world_lines({"lines": lines, "actors": sc.get("actors", [])}, opening_quest(), true)
	# never fade into a half-loaded street: the place round the first mission (the rider stands beside Mike)
	phase = "out"
	view.accept_input = false
	var w: Node = main.get_node_or_null("World")
	var t0 := Time.get_ticks_msec()
	while w and is_instance_valid(p) and w.ring_progress(Vector2(p.global_position.x, p.global_position.z), 100.0, true) < 1.0 \
			and Time.get_ticks_msec() - t0 < READY_TIMEOUT_MS and not _abort:
		await get_tree().process_frame
	await view.fade_to(1.0, 0.5 if not _skip else 0.25)
	mark("opening")
	_close()
	if story and main.content and opening_quest() != "":
		main.content.start_quest(opening_quest())
		face_opening_walk(p)
	main.msg = "Mike's oven is across Main Street. Follow the blue arrows." if story \
		else "Welcome to Greenville! Free Play: every ride is yours. Explore anywhere."
	await _fade_in()

# Continue only restores position. Recover the opening heading on the first
# stretch, before Mike has handed over the pizza.
func face_opening_walk(p: Node):
	const FIRST_RIDE = preload("res://content/first_ride.gd")
	const CORNER := Vector2(203.02, -579.92)  # near curb at East Washington and Main
	# Only the local rider spawned by Main has the full city and guide.
	if not is_instance_valid(main) or main.get("world_ready") != true or not main.get("PLAYER"): return
	if not is_instance_valid(p) or not p.is_inside_tree() or p.get_script() != main.PLAYER: return
	if p.free_play or p.mode != "walk" or main.me() != p: return
	var save = main.get("save")
	if not save is Dictionary or save.get("free_play", true) or opening_quest() != FIRST_RIDE.QUEST: return
	if save.get("tracked_world_mission", "") not in ["", FIRST_RIDE.QUEST]: return
	var pickup: Dictionary = save.get("quests", {}).get(FIRST_RIDE.QUEST, {})
	if int(pickup.get("step", -1)) != 0 or FIRST_RIDE.bike_lent(save): return
	if "opening" not in save.get("cutscenes_seen", []) or FIRST_RIDE.HELLO in save.cutscenes_seen: return
	if not main.get("content") or not main.get("lifestyle") or not main.lifestyle.get("guide"): return
	var at := Vector2(p.global_position.x, p.global_position.z)
	if at.distance_to(Geometry2D.get_closest_point_to_segment(at, main.STORY_START, CORNER)) > 0.3: return
	# The oven is behind the willow oak. Sight along the blue route just past
	# the junction, leaving room for both the trunk and the lamp on the way
	# to the curb. Use the surveyed corner while the route graph is loading.
	var oven = main.content.quest_destination(FIRST_RIDE.QUEST)
	if not oven is Vector3: return
	var road = main.lifestyle.guide.road
	road.update(at, Vector2(oven.x, oven.z), 0.0)
	var way: Vector2 = road.sample(18.0)[0] if road.length() >= 18.0 else at + (CORNER - main.STORY_START)
	_face(p, Vector3(way.x, p.global_position.y, way.y))
	p.reset_physics_interpolation()
	p._cam_fresh = true
	# Skip and Continue can bypass the dialogue's crowd sweep. Clear the same
	# patch once under cover so a passing cyclist can't push her into the oak.
	_keep_clear(true)
	_keep_clear(false)

func _world_up() -> bool:
	return main.world_ready and not main.begin_pending and main.me() != null and not get_viewport().disable_3d

# --- shared -----------------------------------------------------------------------------------------------------------
func _open(id: String):
	playing = id
	var weather := get_node_or_null("/root/Weather")
	if weather and not weather.remote: weather._final_daylight()
	_skip = false
	_abort = false
	view = PLAYER.new()
	add_child(view)
	view.skipped.connect(func(): _skip = true; view.advanced.emit())

func _lend_panel():
	var life = main.get("lifestyle")
	if life and life.director:
		life.director.borrow(view.root)

# Nobody rides through between the camera and whoever speaks.
func _keep_clear(on: bool):
	var crowd := get_node_or_null("/root/Crowd")
	if crowd == null or not crowd.has_method("set_exclusion_zone"): return
	var p: Node3D = main.me()
	if not on: crowd.set_exclusion_zone("cutscene", Vector2.ZERO, 0.0, false)
	elif p: crowd.set_exclusion_zone("cutscene", Vector2(p.global_position.x, p.global_position.z) - Vector2(p.global_basis.z.x, p.global_basis.z.z) * 1.5, 6.5, true)

func _close():
	_keep_clear(false)
	if _oven:
		_oven.close(main.me())
		_oven = null
	var life = main.get("lifestyle")
	if life and life.director: life.director.release(view.root if view else null)
	for a in _temp:
		if is_instance_valid(a): a.queue_free()
	_temp.clear()
	_bike = null
	actors.clear()
	for n in _hidden:
		if is_instance_valid(n): n.visible = true
	_hidden.clear()
	if main.content:
		for id in _hidden_ids:
			var resident: Node3D = main.content.npcs.get(id)
			if is_instance_valid(resident): resident.visible = true
	_hidden_ids.clear()
	var p: Node3D = main.me()
	if is_instance_valid(prev_cam): prev_cam.make_current()
	elif p and p.get("cam"): p.cam.make_current()
	if is_instance_valid(cam): cam.queue_free()
	cam = null
	prev_cam = null
	if p and phase in ["world", "out"]: p.parked = _was_parked and p.parked      # what held her before may have let go during the scene
	phase = ""
	playing = ""
	if is_instance_valid(view):
		view.clear_text()
		view.accept_input = false
		view.visible = false

func _drop_view():
	if is_instance_valid(view): view.queue_free()
	view = null

func _fade_in():
	var v := view
	view = null
	if not is_instance_valid(v): return
	v.visible = true
	v.root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_letterbox(false)
	v.skip_pill.visible = false
	await v.fade_to(0.0, 0.6)
	v.queue_free()

func abort():
	_abort = true
	_skip = true
	_pre_stream([])
	if view: view.advanced.emit()

# Waits for confirm / skip (or `timeout` seconds of wall time, for beats that may sit under a blocked loading screen).
func _wait_advance(timeout := -1.0):
	if _skip or _abort: return
	var done := [false]
	var cb := func(): done[0] = true
	view.advanced.connect(cb)
	var t0 := Time.get_ticks_msec()
	while not done[0] and not _skip and not _abort:
		if timeout > 0 and Time.get_ticks_msec() - t0 > timeout * 1000.0 and view.typed(): break
		if main.menus and main.menus.title_ui != null and phase == "world": _abort = true
		await get_tree().process_frame
	if is_instance_valid(view) and view.advanced.is_connected(cb): view.advanced.disconnect(cb)

func _name(id: String) -> String:
	return str(npc_rows.get(id, {}).get("name", "")) if id != "" else ""

# Speakers: the resident already standing near the rider, or a stand-in body (content.npc_body, the same models) placed
# beside them for the scene.
func _cast(lines: Array, extra: Array, quest_id: String):
	var p: Node3D = main.me()
	_keep_clear(true)
	if playing in ["meet:q_mike_pizza", "post:q_mike_pizza"]:
		var oven := preload("res://content/mikes_oven.gd").new()
		if oven.arrange(self,p):
			_oven = oven
			return
	var want: Array = extra.duplicate()
	for l in lines:
		var s: String = l.get("speaker", "")
		if s != "" and s not in want: want.append(s)
	var fwd := -p.global_basis.z
	fwd.y = 0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP)
	var giver: String = main.content.data.quests.get(quest_id, {}).get("giver", "") if main.content else ""
	if playing == "opening":
		# All speakers stand on the same checked sidewalk, including Mike.
		# Residents near the old pizza-shop spawn may be inside a City model.
		var ahead := Vector3(main.STORY_FACING.x, 0.0, main.STORY_FACING.y)
		for i in want.size():
			var id: String = want[i]
			if not npc_rows.has(id): continue
			_hide_resident(id, main.content.npcs.get(id) if main.content else null)
			var a := _stand_in(id)
			var at: Vector3 = p.global_position + ahead * (2.6 + i * 2.2)
			a.global_position = main.ground(Vector2(at.x, at.z))
			actors[id] = a
			_face(a, p.global_position)
		p.rotation.y = atan2(-ahead.x, -ahead.z)
		return
	if want.size() > 4:
		_cast_crew(want, giver, p, fwd, side)
		return
	var slot := 0
	for id in want:
		var node: Node3D = main.content.npcs.get(id) if main.content else null
		if node and node.global_position.distance_to(p.global_position) < (30.0 if id == giver else 14.0):
			actors[id] = node
			continue
		if not npc_rows.has(id): continue
		_hide_resident(id, node)
		var a := _stand_in(id)
		var offsets := [fwd * 2.4 + side * 0.6, fwd * 2.2 - side * 1.6, fwd * 3.2 + side * 2.0, fwd * 3.4 - side * 2.8]
		var at: Vector3 = p.global_position + offsets[slot % offsets.size()]
		slot += 1
		var g: Vector3 = main.ground(Vector2(at.x, at.z))
		a.global_position = g if g.is_finite() else Vector3(at.x, p.global_position.y, at.z)
		actors[id] = a
	for id in actors:
		_face(actors[id], p.global_position)
	if not actors.is_empty():
		var first: Node3D = actors.values()[0]
		var d: Vector3 = first.global_position - p.global_position
		p.rotation.y = atan2(-d.x, -d.z)  # the rider's -Z faces the host

func _stand_in(id: String) -> Node3D:
	var a := Node3D.new()
	a.name = "cutscene_" + id
	var body: Node3D = preload("res://content/content.gd").single_body(npc_rows[id])
	a.add_child(body)
	main.add_child(a)
	_temp.append(a)
	return a

# b35 integration: the whole crew (Knox's pre / post scenes) stands in one even arc in front of the rider, the giver in
# the middle. Everyone is a stand-in, and the residents of those ids (plus any other resident near the arc) are hidden
# for the scene: a wandering or waving resident stood inside a stand-in on the Mac (knox_pre_06). Slots are 1.6 m apart
# along the arc, and a slot is pushed outward if anything is closer than CREW_GAP.
const CREW_GAP := 1.25
var _hidden: Array[Node3D] = []
var _hidden_ids := {}

func _stage_opening(p: Node3D):
	# The corner is chosen by hand (main.STORY_START). Look again once the ground is there and before the backdrop lifts:
	# if something stands on it, or right in front of the camera that follows her, the pair moves a little together.
	var home := Vector3(main.STORY_START.x, p.global_position.y, main.STORY_START.y)
	var ahead := Vector3(main.STORY_FACING.x, 0.0, main.STORY_FACING.y)
	for ring in 9:
		for i in (1 if ring == 0 else 8):
			var at: Vector3 = home + ahead.rotated(Vector3.UP, TAU * i / 8.0) * ring * 1.5
			if not _opening_clear(at, p) or not _opening_clear(at + ahead * 2.6, p) or not _lens_clear(at, ahead, p): continue
			p.global_position = main.ground(Vector2(at.x, at.z)) + Vector3.UP * .05
			p.velocity = Vector3.ZERO
			p.reset_physics_interpolation()
			return
	push_error("No clear Main Street opening stage")

# Nothing hangs or stands where the camera rides behind her: no trunk, lamp or flower basket fills her first view.
func _lens_clear(at: Vector3, ahead: Vector3, p: Node3D) -> bool:
	var ground: Vector3 = main.ground(Vector2(at.x, at.z))
	var eye := ground - ahead * 4.6 + Vector3.UP * 2.5
	var world: Node = main.get_node("World")
	if not world.trees_near(Vector2(eye.x, eye.z), 1.0).is_empty(): return false
	var cell := Vector2i((Vector2(eye.x, eye.z) / 64.0).floor())
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for head: Vector3 in world.lamp_grid.get(cell + Vector2i(dx, dz), []):
				for back in [2.4, 4.6]:
					if Vector2(head.x - at.x, head.z - at.z).distance_to(Vector2(-ahead.x, -ahead.z) * back) < 1.6: return false
	var ray := PhysicsRayQueryParameters3D.create(ground + Vector3.UP * 1.5, eye)
	if p is CollisionObject3D: ray.exclude = [(p as CollisionObject3D).get_rid()]
	return p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _opening_clear(at: Vector3, p: Node3D) -> bool:
	if not _slot_ok(at,p): return false
	var w: Node = main.get_node_or_null("World")
	var xz := Vector2(at.x,at.z)
	# Street trees and pooled lamp posts are drawn as MultiMeshes and need
	# explicit clearance in addition to the physics capsule.
	if w.trees_near(xz,1.65).size()>0: return false
	var cell := Vector2i((xz/64.0).floor())
	for dx in range(-1,2):
		for dz in range(-1,2):
			for head: Vector3 in w.lamp_grid.get(cell+Vector2i(dx,dz),[]):
				if xz.distance_to(Vector2(head.x,head.z))<.85: return false
	return true

func resident_hidden(id: String) -> bool:
	return _hidden_ids.has(id)

func _hide_resident(id: String, node: Node3D):
	_hidden_ids[id] = true
	if is_instance_valid(node):
		node.visible = false
		if node not in _hidden: _hidden.append(node)

func _cast_crew(want: Array, giver: String, p: Node3D, fwd: Vector3, side: Vector3):
	var order: Array = want.filter(func(id): return npc_rows.has(id))
	if giver in order:  # the giver in the middle of the arc
		order.erase(giver)
		order.insert(order.size() / 2, giver)
	var n := order.size()
	var radius := 4.2
	var step := 2.0 * asin(0.8 / radius)  # 1.6 m chords
	# the arc faces the most open way: the rider's own heading first, then turning 45 degrees at a time, so the crew never
	# stands in a street, in a parked car or a wall (the Mac post-scene stills had them on S Main St's asphalt)
	var best_dir := fwd
	var best_ok := -1
	for k in [0, 1, -1, 2, -2, 3, -3, 4]:
		var d: Vector3 = fwd.rotated(Vector3.UP, deg_to_rad(45.0 * k))
		var ok := 0
		for i in n:
			var ang := (float(i) - float(n - 1) * 0.5) * step
			if _slot_ok(p.global_position + (d * cos(ang) + d.cross(Vector3.UP) * sin(ang)) * radius, p): ok += 1
		if ok > best_ok:
			best_ok = ok
			best_dir = d
		if ok == n: break
	fwd = best_dir
	side = fwd.cross(Vector3.UP)
	var taken: Array = [p.global_position]
	for i in n:
		var ang := (float(i) - float(n - 1) * 0.5) * step
		var ideal: Vector3 = p.global_position + (fwd * cos(ang) + side * sin(ang)) * radius
		var at := ideal
		var found := false
		for r in [radius, radius + 0.7, radius - 0.6, radius + 1.4, radius + 2.1]:
			for da in [0.0, 0.18, -0.18, 0.36, -0.36]:
				var c: Vector3 = p.global_position + (fwd * cos(ang + da) + side * sin(ang + da)) * r
				var clear := true
				for q in taken:
					if Vector2(q.x - c.x, q.z - c.z).length() < CREW_GAP: clear = false
				if clear and _slot_ok(c, p):
					at = c
					found = true
					break
			if found: break
		if not found:  # nowhere open: at least keep clear of the others
			var r2 := radius
			for tries in 6:
				at = p.global_position + (fwd * cos(ang) + side * sin(ang)) * r2
				var clear2 := true
				for q in taken:
					if Vector2(q.x - at.x, q.z - at.z).length() < CREW_GAP: clear2 = false
				if clear2: break
				r2 += 0.6
		taken.append(at)
		var a := _stand_in(order[i])
		var g: Vector3 = main.ground(Vector2(at.x, at.z))
		a.global_position = g if g.is_finite() else Vector3(at.x, p.global_position.y, at.z)
		actors[order[i]] = a
	if main.content:
		for id in main.content.npcs:
			var node: Node3D = main.content.npcs[id]
			if not is_instance_valid(node): continue
			if id in order or node.global_position.distance_to(p.global_position) < radius + 4.0:
				_hide_resident(id, node)
	for id in actors:
		_face(actors[id], p.global_position)
	p.rotation.y = atan2(-fwd.x, -fwd.z)  # the rider keeps facing the middle of the arc

# A crew slot: real ground about level with the rider, off every carriageway, and nothing solid (a parked car, a
# wall, a bench, a lamp post) where a person would stand.
func _slot_ok(at: Vector3, p: Node3D) -> bool:
	var g: Vector3 = main.ground(Vector2(at.x, at.z))
	if not g.is_finite() or absf(g.y - p.global_position.y) > 1.2: return false
	var w: Node = main.get_node_or_null("World")
	if w and not w._poly_at(Vector2(at.x, at.z)).is_empty(): return false
	if w and w.has_method("in_carriageway") and w.in_carriageway(Vector2(at.x, at.z), 0.6): return false
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis(), g + Vector3.UP * 1.0)
	if p is CollisionObject3D: q.exclude = [(p as CollisionObject3D).get_rid()]
	return p.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _face(n: Node3D, at: Vector3):
	var d := at - n.global_position
	if Vector2(d.x, d.z).length() > 0.2: n.rotation.y = atan2(-d.x, -d.z)  # b35: NPC models face -Z (content._wander), seen on the Mac

func _clip(n: Node3D, c: String):
	for ch in n.get_children():
		var ap: AnimationPlayer = ch.get_meta("anim") if ch.has_meta("anim") else null
		if ap and ap.has_animation(c) and ap.current_animation != c: ap.play(c, 0.3)

# b35: a line can depend on the save ("if_done" / "unless_done": a quest id), so a migrated save from the old chapter
# order is never sent to a friend it already helped.
func line_ok(l: Dictionary) -> bool:
	var c = main.content
	if c == null: return true
	if l.has("if_done") and not c.quest_completed(str(l.if_done)): return false
	if l.has("unless_done") and c.quest_completed(str(l.unless_done)): return false
	return true

func _world_lines(sc: Dictionary, quest_id: String, opening := false):
	var lines: Array = sc.get("lines", []).filter(line_ok)
	var p: Node3D = main.me()
	if p == null: return
	p.ground_for_conversation()
	if not opening:
		_was_parked = p.parked and main.get("travel_pending") != true   # a journey holds her only until she has arrived
		p.parked = true
		p.velocity = Vector3.ZERO
		_lend_panel()
	_cast(lines, sc.get("actors", []), quest_id)
	prev_cam = get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.fov = 50
	main.add_child(cam)
	cam.global_transform = prev_cam.global_transform if prev_cam else p.global_transform
	cam.make_current()
	var i := 0
	var tw: Tween
	var line_prop: Node3D
	for l in lines:
		if is_instance_valid(line_prop): line_prop.queue_free()
		line_prop = null
		if _skip or _abort: break
		var who: String = l.get("speaker", "")
		var actor: Node3D = _actor(who, p)
		var prop := str(l.get("prop", ""))
		if prop == "pizza_bike" and actor: _pizza_bike(actor, p)
		var pose := _shot(actor, p, i, l.get("shot", "") == "crane" or prop == "pizza_bike")
		if l.get("shot", "") == "crane":
			var high := pose
			high.origin += Vector3.UP * 9.0 - high.basis.z * -8.0
			high = high.looking_at(p.global_position + Vector3.UP, Vector3.UP)
			cam.global_transform = high
		var fhead: Vector3 = (actor.global_position if actor else p.global_position) + Vector3.UP * 1.65
		var fr: Dictionary = FRAMING.check(p.get_world_3d().direct_space_state, pose, cam.fov, get_viewport().get_visible_rect().size.aspect(), fhead, [p.get_rid()], FRAMING.covered(p.get_world_3d().direct_space_state, fhead - Vector3.UP * 1.3, [p.get_rid()]))
		framing_log.append({"scene": playing, "line": i, "speaker": who, "ok": fr.ok, "why": fr.why, "cam": pose.origin, "head": fhead})
		line_i = i
		if tw:
			tw.kill()
			tw = null
		if l.get("shot", "") == "crane":
			tw = create_tween()
			tw.tween_property(cam, "global_transform", pose, 2.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		else:
			cam.global_transform = pose
		if actor and l.get("prop", "") == "ear":
			var gift := Node3D.new()
			line_prop = gift
			actor.add_child(gift)
			gift.position = Vector3(0.2, 1.06, -0.36)     # in the hand, below the face
			preload("res://explore/glint.gd").ear_mesh(gift, Vector3.ZERO, 0.42)
			_temp.append(gift)
		if actor and prop == "tomato" and "first_door" in main.content.st().get("flags", []):  # from the first door, with greetings
			line_prop = preload("res://content/first_door.gd").tomato_model()
			actor.add_child(line_prop)
			line_prop.position = Vector3(0.0, 1.12, -0.36)
			_temp.append(line_prop)
		for id in actors:
			if is_instance_valid(actors[id]): _clip(actors[id], "idle")
		if actor:
			_face(actor, p.global_position + _oven.front * 1.2 if _oven else p.global_position)
			if _oven: _oven.hold(actor,line_prop,prop == "ear")
			_clip(actor, str(l.get("anim", "talk")))
		view.show_line(_name(who), who, DIFF.text(main, str(l.text)))
		await _wait_advance()
		i += 1
	if tw: tw.kill()
	for id in actors:
		if is_instance_valid(actors[id]): _clip(actors[id], "idle")

# b48 (Bennett: "Why does the camera cut to the weird angle by the Main St bridge during cutscenes sometimes?"): the
# speaker of a line, alive and beside the rider, every line. A speaker cast from the resident standing nearby is a node
# content.gd owns, and its hourly respawn (spawn_npcs on the hour) freed every resident: a scene running across the hour
# went on with a freed actor (a script error in a debug build; in a release build the freed node was read for its
# position, so the shot was framed round a stale or garbage point instead of the speaker). Content now holds the
# respawn during a scene, and every line re-checks its speaker here: a freed or wandered-off resident is replaced by
# the respawned resident if it stands near, else by a stand-in beside the rider, never a distant spot.
const ACTOR_MAX_M := 32.0
func _actor(id: String, p: Node3D) -> Node3D:
	if id == "": return null
	var a = actors.get(id)
	if is_instance_valid(a) and (a as Node3D).is_inside_tree() and (a as Node3D).global_position.distance_to(p.global_position) < ACTOR_MAX_M:
		return a
	actors.erase(id)
	if not npc_rows.has(id): return null
	var node = main.content.npcs.get(id) if main.content else null
	if is_instance_valid(node) and (node as Node3D).is_inside_tree() and (node as Node3D).global_position.distance_to(p.global_position) < 14.0:
		actors[id] = node
		return node
	_hide_resident(id, node if is_instance_valid(node) else null)
	var s := _stand_in(id)
	var fwd := -p.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var side := fwd.cross(Vector3.UP)
	var at: Vector3 = p.global_position + fwd * 2.4 + side * 0.6
	for c in [at, p.global_position + fwd * 2.4 - side * 1.2, p.global_position - side * 2.4, p.global_position + side * 2.4]:
		var clear := true
		for other in actors.values():
			if is_instance_valid(other) and Vector2(other.global_position.x - c.x, other.global_position.z - c.z).length() < CREW_GAP: clear = false
		if clear and _slot_ok(c, p):
			at = c
			break
	var g: Vector3 = main.ground(Vector2(at.x, at.z))
	s.global_position = g if g.is_finite() else Vector3(at.x, p.global_position.y, at.z)
	_face(s, p.global_position)
	actors[id] = s
	return s

# b48 (Bennett: the "Borrow my delivery bike" beat "should show Main St Mike and his bike and a pizza"): Mike's
# delivery bike parked beside him with the pizza on its rack (content/pizza_prop.gd), on the rider's side of the
# speaker, once per scene (lines with "prop": "pizza_bike"; those lines use the wider shot).
var _bike: Node3D
func _pizza_bike(actor: Node3D, p: Node3D):
	if is_instance_valid(_bike): return
	var to: Vector3 = p.global_position - actor.global_position
	to.y = 0.0
	to = to.normalized() if to.length() > 0.2 else Vector3.BACK
	var side := to.cross(Vector3.UP)
	var at: Vector3 = actor.global_position + side * 1.15 + to * 0.35
	for c in [at, actor.global_position - side * 1.15 + to * 0.35, actor.global_position + side * 1.6 - to * 0.4, actor.global_position - side * 1.6 - to * 0.4]:
		if _slot_ok(c, p):
			at = c
			break
	_bike = preload("res://content/pizza_prop.gd").parked_bike(true)
	main.add_child(_bike)
	_temp.append(_bike)
	var g: Vector3 = main.ground(Vector2(at.x, at.z))
	_bike.global_position = g if g.is_finite() else Vector3(at.x, actor.global_position.y, at.z)
	_bike.rotation.y = atan2(-to.x, -to.z) + PI * 0.5  # broadside to the rider (and the camera behind the rider)

# Over the rider's shoulder toward the speaker, alternating sides. b37: content/framing.gd keeps the lens out of
# walls, off the bridge underpass and the speaker's head inside the frame (it tries other angles when the first
# spot fails the check).
const FRAMING = preload("res://content/framing.gd")
func _trunk_line_clear(from: Vector3, to: Vector3) -> bool:
	var w: Node = main.get_node_or_null("World")
	var a:=Vector2(from.x,from.z)
	var b:=Vector2(to.x,to.z)
	for index: int in w.trees_near((a+b)*.5,a.distance_to(b)*.5+1.2):
		var tree: Vector2=w.tree_spots[index]
		if tree.distance_to(Geometry2D.get_closest_point_to_segment(tree,a,b))<1.2: return false
	return true

func _shot(actor: Node3D, p: Node3D, i: int, wide: bool) -> Transform3D:
	if _oven and actor:
		return _oven.shot(actor,p,i,wide,get_viewport().get_visible_rect().size.aspect())
	if playing.contains("q_ty_trail_connections") and actors.has("ty_houck") and actors.has("calin_owens"):
		return _trail_pair_shot(p)
	var head: Vector3 = (actor.global_position if actor else p.global_position) + Vector3.UP * 1.65
	var from_dir: Vector3 = (p.global_position - head) if actor else p.global_basis.z
	from_dir.y = 0
	from_dir = from_dir.normalized() if from_dir.length() > 0.1 else Vector3.BACK
	var side := from_dir.cross(Vector3.UP)
	var dist := 5.5 if wide else (3.6 if i % 2 == 0 else 2.9)
	var apart := Vector2(p.global_position.x - head.x, p.global_position.z - head.z).length() if actor else INF
	if not wide and i % 2 == 1 and absf(apart - dist) < 1.0: dist = maxf(1.9, apart - .7)   # in front of her: no shoulder of hers fills a corner
	var pref := head + from_dir * dist + side * (1.5 if i % 2 == 0 else -1.2) + Vector3.UP * (0.0 if wide else -0.4)
	var space := p.get_world_3d().direct_space_state
	var ex: Array = [p.get_rid()]
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var pose: Transform3D = FRAMING.best(space, head, pref, from_dir, ex, 50.0, aspect, dist)
	if playing != "opening" or _trunk_line_clear(pose.origin,head): return pose
	for angle in [45.0,-45.0,90.0,-90.0,180.0]:
		var direction: Vector3=from_dir.rotated(Vector3.UP,deg_to_rad(angle))
		var candidate: Transform3D=FRAMING.best(space,head,head+direction*dist,direction,ex,50.0,aspect,dist)
		if _trunk_line_clear(candidate.origin,head): return candidate
	return pose

# Keep the city/county partnership visible throughout these joint conversations: both faces, and she beside them, never before them.
func _trail_pair_shot(p: Node3D) -> Transform3D:
	var heads: Array = [actors.ty_houck.global_position + Vector3.UP * 1.6, actors.calin_owens.global_position + Vector3.UP * 1.6]
	var center: Vector3 = (heads[0] + heads[1]) * .5
	var direction := p.global_position - center
	direction.y = 0
	direction = direction.normalized() if direction.length() > .1 else Vector3.BACK
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var near := maxf(3.4, heads[0].distance_to(heads[1]) * 1.5)
	var space := p.get_world_3d().direct_space_state
	var best_pose := Transform3D(Basis(), center + direction * 6.0 + Vector3.UP * 1.6).looking_at(center)
	var best_score := -INF
	for angle in [0.0, 25.0, -25.0, 45.0, -45.0, 65.0, -65.0, 90.0, -90.0]:
		for far in [near, near + 1.2, near + 2.6]:
			for high in [.15, .8, 1.5]:
				var at: Vector3 = center + direction.rotated(Vector3.UP, deg_to_rad(angle)) * far + Vector3.UP * high
				var pose := Transform3D(Basis(), at).looking_at(center + Vector3.DOWN * .3, Vector3.UP)
				var score: float = -absf(angle) * .01 - high * .1
				for head: Vector3 in heads:
					score -= 4.0 * FRAMING.check(space, pose, 50.0, aspect, head, [p.get_rid()], false).why.size()
					if not FRAMING.open(pose, 50.0, aspect, head): score -= 3.0
				if score > best_score:
					best_score = score
					best_pose = pose
	return best_pose

# --- b35: the finale ------------------------------------------------------------------------------------------------
# Bennett: after Knox White, a full finale cinematic: a camera tour of real Greenville in the game world (Falls Park and
# the Liberty Bridge, Main Street, the Peace Center, the Swamp Rabbit Trail at Unity Park, Unity Park, kids at the Unity
# Park splash pad, the Hughes Main Library), Knox in subtitles only (no voice blips), a music swell, a gentle credits
# card, then back to free roam. Each shot cuts through black while the world streams in round its look point (the
# world builder streams round the current camera), then the camera glides from `from` to `to` while the line shows.
# The rider stays parked where the scene began and is never moved. Hold to skip; confirm moves to the next shot.
const TOUR_RING_M := 160.0
const FINALE_AFTER := "q_knox_district"
var tour_wait_ms := 8000         # the first shot's wait for the world (checks shorten it)
const TOUR_DIP_OUT := 0.2        # b38: the dip between shots: out, cut, in (black for well under 0.5 s)
const TOUR_DIP_IN := 0.35
const TOUR_DIP_WAIT_MS := 1500   # last resort under the dip if the next shot's area is still not ready after the hold
const TOUR_HOLD_MAX := 16.0      # seconds a shot may hold at its end for the next shot's area to finish streaming
var tour_log: Array = []         # b38 checks: per shot {id, wait_ms, hold_ms, shown}
var _chain_black := false
var tour_shot := ""              # checks / stills: the shot on screen
var tour_kids: Array[Node3D] = []
var _music: AudioStreamPlayer
var _kid_t := 0.0

# A shot's camera height is over the higher of the ground under the camera and under the look point, so a camera on
# a lawn above the gorge never sinks into the bank. Every shot was framed on the Mac (tools/render_b35_finale.gd), so no
# collision pull-in: it fired on terrain hills near the rider and dropped the downstream Falls shots behind a bank.
func _gy(x: float, z: float) -> float:
	var g: Vector3 = main.ground(Vector2(x, z))
	return g.y if g.is_finite() else 0.0

func tour_pose(shot: Dictionary, t: float) -> Transform3D:
	var look: Array = shot.look
	var target := Vector3(float(look[0]), _gy(float(look[0]), float(look[1])) + float(look[2]), float(look[1]))
	var a: Array = shot.from
	var b: Array = shot.get("to", shot.from)
	var u := smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))
	var x := lerpf(float(a[0]), float(b[0]), u)
	var z := lerpf(float(a[1]), float(b[1]), u)
	# Level tracking shots use one vertical datum for the whole move. Sampling
	# ground every frame would lift the camera onto a deck as it passes below.
	var base := target.y - float(look[2])
	if not shot.get("level", false): base = maxf(_gy(x, z), base)
	var at := Vector3(x, base + lerpf(float(a[2]), float(b[2]), u), z)
	return Transform3D(Basis(), at).looking_at(target, Vector3.UP)

func _tour_ready(shot: Dictionary) -> bool:
	var w: Node = main.get_node_or_null("World")
	if w == null or not w.has_method("ring_progress"): return true
	return w.ring_progress(Vector2(float(shot.look[0]), float(shot.look[1])), TOUR_RING_M, true) >= 0.98

# b38: the world streams round the camera; these extra points (look points of the shots) stream as well, so the next
# shot's place is built before the camera gets there. world_builder.stream_extra (an Array of xz Vector2).
func _pre_stream(shots: Array):
	var w: Node = main.get_node_or_null("World")
	if w == null or not ("stream_extra" in w): return
	var pts: Array = []
	for sh in shots: pts.append(Vector2(float(sh.look[0]), float(sh.look[1])))
	if not pts.is_empty():
		var p: Node3D = main.me()
		if is_instance_valid(p):
			pts.append(Vector2(p.global_position.x, p.global_position.z))
	if w.has_method("prewarm_tour"):
		w.prewarm_tour(pts)
	else:
		w.stream_extra = pts

func _tour_wait_black(shot: Dictionary, cap_ms: int) -> int:
	var w: Node = main.get_node_or_null("World")
	var t0 := Time.get_ticks_msec()
	var boosted := false
	if w:
		if not _tour_ready(shot) and "pump_budget_ms" in w:
			w.pump_budget_ms = float(main.COVERED_STREAM_BUDGET_MS)
			boosted = true
		if w.has_method("stream") and w.has_method("_focus"):
			w.stream(w._focus())
	while not _tour_ready(shot) and Time.get_ticks_msec() - t0 < cap_ms and not _skip and not _abort:
		await get_tree().process_frame
	if boosted and is_instance_valid(w) and "pump_budget_ms" in w:
		w.pump_budget_ms = float(w.STREAM_BUDGET_MS)
	return Time.get_ticks_msec() - t0

func _wait_rider_ring(p: Node3D, cap_ms := 6000):
	if _abort or not is_instance_valid(p): return
	var w: Node = main.get_node_or_null("World")
	if w == null or not w.has_method("ring_progress"): return
	if is_instance_valid(cam): cam.global_position = p.global_position
	var xz := Vector2(p.global_position.x, p.global_position.z)
	var t0 := Time.get_ticks_msec()
	var boosted := false
	if w.ring_progress(xz, TOUR_RING_M, true) < 0.98 and "pump_budget_ms" in w:
		w.pump_budget_ms = float(main.COVERED_STREAM_BUDGET_MS)
		boosted = true
	if w.has_method("stream"): w.stream([xz])
	while w.ring_progress(xz, TOUR_RING_M, true) < 0.98 and Time.get_ticks_msec() - t0 < cap_ms and not _abort and is_instance_valid(p):
		await get_tree().process_frame
	if boosted and is_instance_valid(w) and "pump_budget_ms" in w:
		w.pump_budget_ms = float(w.STREAM_BUDGET_MS)

func _play_tour(id: String):
	var sc: Dictionary = scenes[id]
	mark(id)
	played.append(id)
	_open(id)
	phase = "world"
	var p: Node3D = main.me()
	_was_parked = p.parked
	p.parked = true
	p.velocity = Vector3.ZERO
	_lend_panel()
	view.set_letterbox(true)
	if _chain_black:
		view.fade.color.a = 1.0
		view.letterbox = 1.0
		_chain_black = false
	if view.fade.color.a < 0.99: await view.fade_to(1.0, 0.5)
	var env = main.get("env")
	var env_was := {"hour": float(env.hour), "frozen": bool(env.frozen)} if env else {}
	if env:  # the finale stays in the same sunny afternoon as the last mission
		env.set_hour(14.0)
		env.frozen = true
	# b40 FINALE: Knox has just declared Fall for Greenville open: Main St closes and dresses now, under the black, so the
	# props, crowds and the instant closure (no cars driving out on camera) are in place before anything is shown
	if str(sc.get("festival", "")) != "":
		var weather := get_node_or_null("/root/Weather")
		var from_h := float(weather._final_weather.get("hour", env_was.get("hour", -1.0))) if weather else float(env_was.get("hour", -1.0))
		_open_festival(str(sc.festival), from_h)
	prev_cam = get_viewport().get_camera_3d()
	cam = Camera3D.new()
	cam.fov = 55
	cam.far = 4000.0
	main.add_child(cam)
	cam.make_current()
	_music_start(str(sc.get("music", "")))
	var who: String = str(sc.get("speaker", "knox_white"))
	var shots: Array = sc.get("tour", [])
	tour_log.clear()
	for i in shots.size():
		if _skip or _abort: break
		var shot: Dictionary = shots[i]
		var entry := {"id": str(shot.get("id", "")), "wait_ms": 0, "hold_ms": 0, "shown": false}
		tour_log.append(entry)
		tour_shot = str(shot.get("id", ""))
		cam.fov = float(shot.get("fov", 55.0))
		cam.global_transform = tour_pose(shot, 0.0)
		_tour_kids(shot)
		_pre_stream([shot, shots[i + 1]] if i + 1 < shots.size() else [shot])  # keep this shot's area + preserve pre-built next shot
		# under the dip (or the first black): normally ready at once, because the previous shot streamed this area ahead
		var cap := tour_wait_ms if i == 0 else TOUR_DIP_WAIT_MS
		entry.wait_ms = await _tour_wait_black(shot, cap)
		for k in 3:  # a few frames so freshly built tiles and LODs settle under the black
			await get_tree().process_frame
		if _skip or _abort: break
		view.show_line(_name(who), who, DIFF.text(main, str(shot.text)), false)
		var secs := float(shot.get("secs", 8.0))
		view.fade_to(0.0, TOUR_DIP_IN if i > 0 else 0.7)
		entry.shown = true
		var chained := false
		var done := [false]
		var cb := func(): done[0] = true
		view.advanced.connect(cb)
		var el := 0.0
		var last := Time.get_ticks_msec()
		var hold_t := 0.0
		while not _skip and not _abort:
			await get_tree().process_frame
			var now := Time.get_ticks_msec()
			var dt := minf(0.1, (now - last) / 1000.0)
			last = now
			el += dt
			cam.global_transform = tour_pose(shot, el / secs)
			_tick_kids(dt)
			if not chained and i + 2 < shots.size() and _tour_ready(shots[i + 1]):
				chained = true
				_pre_stream([shot, shots[i + 1], shots[i + 2]])
			if done[0] and view.typed() and el > 1.5: break
			if el >= secs and view.typed() and el >= 2.0 + str(shot.text).length() / 22.0:
				# b38: never cut into a half-loaded place: hold this shot a little longer until the next one is ready
				if i + 1 >= shots.size() or _tour_ready(shots[i + 1]) or hold_t >= TOUR_HOLD_MAX: break
				hold_t += dt
		entry.hold_ms = int(hold_t * 1000.0)
		if view.advanced.is_connected(cb): view.advanced.disconnect(cb)
		# the last shot flows into the credits (no black); otherwise a quick dip to the next shot
		if i + 1 < shots.size() or sc.get("credits", []).is_empty():
			if not (_skip or _abort): await view.fade_to(1.0, TOUR_DIP_OUT)
		_clear_kids()
	tour_shot = ""
	_clear_kids()
	_pre_stream([])
	view.clear_text()
	# credits over the last view of the falls, dimmed (a crossfade from the last shot, not a trip through black)
	if not (_skip or _abort) and not sc.get("credits", []).is_empty():
		tour_shot = "credits"
		var last_shot: Dictionary = sc.tour.back()
		cam.global_transform = tour_pose(last_shot, 1.0)
		view.set_dim(0.62)
		view.fade.color.a = 0.0
		var ep := epilogue_shot(sc)
		if not ep.is_empty(): _pre_stream([ep])  # b40 FINALE: the festival street streams in during the credits
		for ci in sc.credits.size():
			var c: Dictionary = sc.credits[ci]
			if _skip or _abort: break
			if ci == sc.credits.size() - 1 and _music_ms > 0:
				# b38: the last card arrives with the music's final chord (never later than FINALE_CHORD_WAIT_MS of waiting)
				var w0 := Time.get_ticks_msec()
				while Time.get_ticks_msec() - _music_ms < FINALE_CHORD_MS - 400 and Time.get_ticks_msec() - w0 < FINALE_CHORD_WAIT_MS and not _skip and not _abort:
					await get_tree().process_frame
			view.show_card(c)
			await _wait_advance(6.5 + str(c.text).length() / 30.0)
		view.clear_text()
		await view.fade_to(1.0, 0.9 if ep.is_empty() or _skip or _abort else EPI_DIP_OUT)
		tour_shot = ""
		if not ep.is_empty() and not (_skip or _abort):
			await _play_epilogue(ep, who, env, env_was)
	elif not _abort:
		await view.fade_to(1.0, 0.3)
	_pre_stream([])
	_music_stop()
	view.set_dim(0.0)
	if env and not env_was.is_empty():
		if absf(float(env.hour) - float(env_was.hour)) > 0.01: env.set_hour(float(env_was.hour))
		env.frozen = env_was.frozen
	if not _abort:
		await _wait_rider_ring(p, tour_wait_ms)
	_close()
	if _abort:
		_drop_view()
	else:
		main.msg = "The story is complete! Neighbors with a $ have small jobs for you."
		await _fade_in()

# --- b40 FINALE: the finale opens the festival ----------------------------------------------------------------------
# Bennett: after Knox's ribbon-cutting, Knox declares Fall for Greenville open; Main St closes and dresses for it (the
# Events API holds the real event for the rest of that game day, whatever the calendar says: Events.hold_story_festival),
# and after the credits the closing shot glides down the festival street in daylight while the
# finale cue rings out and the festival music takes over. Then free roam, with the festival (and its taste tour) on.
const EPI_DIP_OUT := 0.45
const EPI_FADE_IN := 0.6

func _ev() -> Node:
	return get_node_or_null("/root/Events")

func _open_festival(eid: String, from_h: float):
	var ev := _ev()
	if ev == null or not ev.has_method("hold_story_festival") or not ev.defs.has(eid): return
	# the seasonal "Seasonal event: Fall for Greenville" welcome toast would land over the first shot: count it as seen
	for n in get_tree().root.find_children("Seasonal", "", true, false):
		if n.has_method("state") and n.has_method("season_year") and n.get("defs") is Dictionary and n.defs.has(eid):
			n.state().seen[eid] = n.season_year()
	ev.hold_story_festival(eid, from_h)

# The closing shot from the event's own street (Events.main_st_path of its place.main_st), so it follows the footprint:
# a glide along the centreline from s[0] to s[1] (fractions of the street), up[0] -> up[1] m over the road, looking
# `ahead` m further up the street. Empty when the event is not on (no Events, or the hold failed).
func epilogue_shot(sc: Dictionary) -> Dictionary:
	var ep: Dictionary = sc.get("epilogue", {})
	var ev := _ev()
	var eid := str(ep.get("event", sc.get("festival", "")))
	if ep.is_empty() or ev == null or not ev.defs.has(eid) or not ev.is_active(eid): return {}
	var pl: Dictionary = ev.defs[eid].get("place", {})
	if not pl.has("main_st"): return {}
	var path: PackedVector2Array = ev.main_st_path(pl.main_st)
	if path.size() < 2: return {}
	var L: float = ev.path_len(path)
	var sf: Array = ep.get("s", [0.56, 0.6])
	var up: Array = ep.get("up", [6.0, 4.0])
	var a: Vector2 = ev.path_at(path, L * float(sf[0]))[0]
	var b: Vector2 = ev.path_at(path, L * float(sf[1]))[0]
	var k: Vector2 = ev.path_at(path, minf(L, L * float(sf[1]) + float(ep.get("ahead", 55.0))))[0]
	var out := ep.duplicate()
	out.from = [a.x, a.y, float(up[0])]
	out.to = [b.x, b.y, float(up[1])]
	out.look = [k.x, k.y, float(ep.get("look_up", 2.0))]
	return out

func _play_epilogue(ep: Dictionary, who: String, env, env_was: Dictionary):
	var entry := {"id": str(ep.get("id", "festival")), "wait_ms": 0, "hold_ms": 0, "shown": false}
	tour_log.append(entry)
	tour_shot = entry.id
	view.set_dim(0.0)
	if env: env.set_hour(14.0)  # the closing festival shot stays in the sunny afternoon
	cam.global_transform = tour_pose(ep, 0.0)
	_pre_stream([ep])
	_music_stop()  # the finale cue rings out (its last chord has played); Audio.music's festival set follows
	entry.wait_ms = await _tour_wait_black(ep, TOUR_DIP_WAIT_MS)
	for f in 3: await get_tree().process_frame
	if _skip or _abort:
		_pre_stream([])
		return
	view.show_line(_name(who), who, DIFF.text(main, str(ep.text)), false)
	view.fade_to(0.0, EPI_FADE_IN)
	entry.shown = true
	var secs := float(ep.get("secs", 10.0))
	var done := [false]
	var cb := func(): done[0] = true
	view.advanced.connect(cb)
	var el := 0.0
	var last := Time.get_ticks_msec()
	while not _skip and not _abort:
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		el += minf(0.1, (now - last) / 1000.0)
		last = now
		cam.global_transform = tour_pose(ep, el / secs)
		if done[0] and view.typed() and el > 1.5: break
		if el >= secs and view.typed() and el >= 2.0 + str(ep.text).length() / 22.0: break
	if view.advanced.is_connected(cb): view.advanced.disconnect(cb)
	view.clear_text()
	_pre_stream([])
	if not _abort: await view.fade_to(1.0, 0.9)
	tour_shot = ""

func _api():
	var a = get_node_or_null("/root/Audio")
	var m = a.get("music") if a else null
	return m if m != null and m.has_method("play") and m.has_method("stop") else null

const FINALE_CHORD_MS := 123200      # finale_rise.ogg: the final D chord (tools/audio/b37_audio.py finale_rise, bar 39 at 76 bpm)
const FINALE_CHORD_WAIT_MS := 12000
var _music_ms := 0
func _music_start(path: String):
	_music_ms = Time.get_ticks_msec() if path != "" else 0
	if path == "": return
	var api = _api()  # b37: AUDIO's arbiter (finale_rise at priority 70); the local swell player is the fallback
	if api != null:
		_api_id = path.get_file().get_basename()
		if api.play(_api_id, {"priority": 70, "fade": 4.0}): return
	if not ResourceLoader.exists(path): return
	_music = AudioStreamPlayer.new()
	_music.stream = load(path)
	_music.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	_music.volume_db = -34.0
	_music.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_music)
	_music.play()
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", -7.0, 5.0).set_trans(Tween.TRANS_SINE)  # the swell

var _api_id := ""
func _music_stop():
	var api = _api()
	if api != null and _api_id != "":
		api.stop(_api_id, 3.0)
		_api_id = ""
	if not is_instance_valid(_music): return
	var m := _music
	_music = null
	var tw := m.create_tween()
	tw.tween_property(m, "volume_db", -60.0, 3.0)
	tw.tween_callback(m.queue_free)

var _kids_audio: Node
const KID_COLOURS := ["#E8724F", "#6CB6D9", "#F2C14E", "#8BC97B", "#C77DD1", "#F59AB5", "#4F8FE8", "#FFB347"]
func _tour_kids(shot: Dictionary):
	_clear_kids()
	var n := int(shot.get("kids", 0))
	if n <= 0: return
	var w: Node = main.get_node_or_null("World")
	if w and "_jet_t" in w: w._jet_t = 0.0  # the fountains run for the shot (6 s on, 2 s off)
	var c := Vector2(float(shot.look[0]), float(shot.look[1]))
	for i in n:
		var row := {"id": "finale_kid_%d" % i, "age_band": "child", "sex": "female" if i % 2 == 0 else "male", "body_type": "average",
			"outfit_style": "casual", "outfit_colour": KID_COLOURS[i % KID_COLOURS.size()]}
		var a := Node3D.new()
		a.name = "finale_kid_%d" % i
		var body: Node3D = preload("res://content/content.gd").single_body(row)
		a.add_child(body)
		main.add_child(a)
		var r := 1.4 + 0.7 * float(i)  # b35 integration: every kid on its own ring (0.7 m apart), so no two ever run through each other
		var phase := TAU * float(i) / float(n)
		a.set_meta("orbit", [c, r, phase, (0.9 + 0.25 * float(i % 3)) * (1.0 if i % 2 == 0 else -1.0)])
		var ap: AnimationPlayer = body.get_meta("anim") if body.has_meta("anim") else null
		if ap:
			var clip := "wave" if i % 4 == 3 else "walk"
			if ap.has_animation(clip): ap.play(clip)
			ap.speed_scale = 1.7 if clip == "walk" else 1.0
		tour_kids.append(a)
	_tick_kids(0.0)
	var audio := get_node_or_null("/root/Audio")
	if audio and not tour_kids.is_empty():
		_kids_audio = audio.sfx_loop("playground_kids_distant", tour_kids[0], -2.0)  # b93: dB like room_to_grow/opening_beat.gd (clip ~-23 dB mean); +8 was a slip
		if _kids_audio: _kids_audio.bus = "Ambience"

func _tick_kids(dt: float):
	_kid_t += dt
	for a in tour_kids:
		if not is_instance_valid(a): continue
		var o: Array = a.get_meta("orbit")
		var c: Vector2 = o[0]
		var waving: bool = a.name.ends_with("3") or a.name.ends_with("7")
		var ang: float = float(o[2]) + (_kid_t * float(o[3]) / float(o[1]) * 1.6 if not waving else 0.0)
		var xz := c + Vector2(cos(ang), sin(ang)) * float(o[1])
		var g: Vector3 = main.ground(xz)
		var hop := absf(sin(_kid_t * 7.0 + float(o[2]) * 3.0)) * (0.18 if not waving else 0.3)
		a.global_position = Vector3(xz.x, (g.y if g.is_finite() else a.global_position.y) + hop, xz.y)
		var tangent := Vector2(-sin(ang), cos(ang)) * signf(float(o[3]))
		a.rotation.y = atan2(-tangent.x, -tangent.y) if not waving else atan2(cos(ang), sin(ang))  # models face -Z

func _clear_kids():
	if is_instance_valid(_kids_audio):
		_kids_audio.stop()
		_kids_audio.queue_free()
	_kids_audio = null
	for a in tour_kids:
		if is_instance_valid(a): a.queue_free()
	tour_kids.clear()
