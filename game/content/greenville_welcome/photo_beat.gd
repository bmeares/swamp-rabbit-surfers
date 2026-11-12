extends "res://content/greenville_welcome/beat.gd"
# BEAT 3 · SAY GREENVILLE! The delegates line up on Main Street with the street's trees and towers
# behind them. Stand on the photographer's spot and the viewfinder comes up: a chip over each delegate
# says whether they are ready. Two stragglers stand too far apart (wave them in), one is on the phone
# (ask for it to go away), one blinks on a rhythm (time the shutter). Pick a delegate with left /
# right and press Use (or tap their chip); press the shutter when everyone is green. Any photo is
# accepted; a perfect one earns the third star. The postcard joins the player's postcards (the same
# journal list ui/photo_mode.gd saves to), captioned for the welcome album.
const CAPTION := "Say Greenville! · The welcome group on Main Street"
const EYE_H := 1.55
var state: Dictionary
var spot: Vector3
var cam: Camera3D
var ring: MeshInstance3D
var phones: Dictionary = {}     # delegate index -> phone node
var framing_now := false
var cursor := 0
var _ready_now: Array = []
var _snapping := false
var _was_parked := false
var _stick_ready := true
var _done := false

func begin():
	if not saved.get("photo") is Dictionary: saved.photo = RULES.new_photo()
	state = saved.photo
	var c := ground(RULES.PHOTO_LINE)
	var face_dir := Vector3(RULES.PHOTO_FACE.x, 0, RULES.PHOTO_FACE.y)
	take_group(c, face_dir)
	spot = ground(RULES.PHOTO_LINE + RULES.PHOTO_FACE * RULES.PHOTO_BACK_M)
	ring = PROPS.spot_ring(1.1); root.add_child(ring); ring.global_position = spot + Vector3.UP * .06
	var tag := PROPS.label("Photographer", PROPS.GOLD, 54, .008); root.add_child(tag); tag.global_position = spot + Vector3.UP * 2.3
	for i in group.size():
		group[i].global_position = footing(_slot(i))
		group[i].rotation.y = atan2(-face_dir.x, -face_dir.z)
		if str(state.issues.get(str(i), "")) == "phone" and i not in state.fixed:
			var ph: Node3D = PROPS.phone(); group[i].add_child(ph); ph.position = Vector3(.12, 1.25, -.28); ph.rotation.x = -.9
			phones[i] = ph
	# Between beats there is no walking errand: the group strolls up to Main Street under a short fade.
	if rider().global_position.distance_to(spot) > 40.0:
		var back := RULES.PHOTO_LINE + RULES.PHOTO_FACE * (RULES.PHOTO_BACK_M + 3.5)
		mission.travel(back, atan2(RULES.PHOTO_FACE.x, RULES.PHOTO_FACE.y), "The group strolls up to Main Street")
	mission.hud.chip_tapped.connect(_tapped)
	mission.hud.snap_tapped.connect(snap)
	if not saved.get("intro", false):
		saved.intro = true
		say("Group photo for the welcome album! Find the photographer's spot.", 4.0, "Delegate")

func _tapped(i: int):
	if not mission.blocked(): fix_one(i)

# Where delegate i stands: the line across the sidewalk; stragglers well past either end until waved in.
func _slot(i: int) -> Vector3:
	var side := Vector2(-RULES.PHOTO_FACE.y, RULES.PHOTO_FACE.x)
	var x := (float(i) - (group.size() - 1) * .5) * RULES.LINE_GAP
	if str(state.issues.get(str(i), "")) == "far" and i not in state.fixed: x += signf(x) * RULES.FAR_OUT
	var back := .35 if i % 2 == 1 else 0.0   # a slightly staggered row
	var xz := RULES.PHOTO_LINE + side * x - RULES.PHOTO_FACE * back
	return ground(xz)

func framing() -> bool:
	return framing_now

# --- per frame -------------------------------------------------------------------------------
func tick(dt: float):
	if group.is_empty(): return
	saved.seconds = float(saved.seconds) + dt
	state.seconds = saved.seconds
	state.t = float(state.t) + dt
	var face_dir := Vector3(RULES.PHOTO_FACE.x, 0, RULES.PHOTO_FACE.y)
	for i in group.size():
		var a: Node3D = group[i]
		if walk(a, footing(_slot(i)), 1.6, dt):
			face(a, a.global_position + face_dir, dt)
			clip(a, "wave" if framing_now and str(state.issues.get(str(i), "")) == "" and (i + int(state.t)) % 5 == 0 else "idle")
	if ring: ring.rotation.y += dt * .6
	if _done: return
	var near := rider().global_position.distance_to(spot) < RULES.PHOTO_SPOT_M
	if not framing_now and near and not _snapping and str(rider().mode) == "walk": _raise()
	elif not framing_now and near and str(rider().mode) != "walk" and not saved.get("walk_hint", false):
		saved.walk_hint = true
		mission.hud.popup("Hop off to take the photo", PROPS.CREAM, 1.6)
	if framing_now: _frame_tick()
	else: _update_hud()

func _raise():
	framing_now = true
	var p := rider()
	_was_parked = p.parked
	p.parked = true; p.velocity = Vector3.ZERO
	cam = Camera3D.new(); cam.name = "GroupPhotoCam"; cam.fov = 52.0; cam.far = 1500.0
	root.add_child(cam)
	var c := ground(RULES.PHOTO_LINE) + Vector3.UP * 1.25
	cam.global_position = spot + Vector3.UP * EYE_H
	cam.look_at(c, Vector3.UP)
	cam.current = true
	rider().visible = false
	mission.hud.show_finder(true, group.size())
	mission.hud.show_banner(false)
	cursor = _first_unready()
	mission.sound("ui_confirm", null, -6.0)

func _lower():
	framing_now = false
	var p := rider()
	p.parked = _was_parked
	p.visible = true
	if is_instance_valid(cam): cam.queue_free()
	cam = null
	if p.get("cam") is Camera3D: p.cam.current = true
	mission.hud.show_finder(false)

func _frame_tick():
	var vp := mission.get_viewport().get_visible_rect().size
	var all := true
	_ready_now.clear()
	for i in group.size():
		var head: Vector3 = group[i].global_position + Vector3.UP * 1.75
		var at := Vector2.INF
		var inside := false
		if is_instance_valid(cam) and not cam.is_position_behind(head):
			at = cam.unproject_position(head)
			var m := RULES.FRAME_MARGIN
			inside = at.x > vp.x * m and at.x < vp.x * (1.0 - m) and at.y > vp.y * m and at.y < vp.y * (1.0 - m)
		var why := RULES.not_ready(state, i, inside, mission.level())
		if why != "": all = false
		else: _ready_now.append(i)
		var shown := at
		if not inside and at.is_finite(): shown = Vector2(clampf(at.x, 70.0, vp.x - 70.0), clampf(at.y, 120.0, vp.y - 60.0))
		mission.hud.set_chip(i, shown, why if why != "" else "ready", i == cursor)
	var n := _ready_now.size()
	var hint := "Everyone's ready! %s" % _shutter_words() if all else "%d/%d ready  ·  ← → pick  ·  %s: fix  ·  %s" % [n, group.size(), PROMPTS.key("use"), _shutter_words()]
	if PROMPTS.device() == "touch": hint = "Everyone's ready! Tap SNAP" if all else "%d/%d ready  ·  tap a delegate to fix  ·  SNAP" % [n, group.size()]
	mission.hud.set_finder_hint(hint)
	_finder_input()

func _shutter_words() -> String:
	match PROMPTS.device():
		"pad": return "A or RB: snap"
		"touch": return "SNAP"
	return "Space / P: snap"

func _finder_input():
	if _snapping: return
	if Input.is_action_just_pressed("ui_cancel"):
		_lower()
		mission.hud.popup("Step back on the spot when ready", PROPS.CREAM, 1.4)
		return
	var dir := 0
	if Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("ui_left"): dir = -1
	elif Input.is_action_just_pressed("move_right") or Input.is_action_just_pressed("ui_right"): dir = 1
	var axis := Input.get_axis("move_left", "move_right")
	if dir != 0: _stick_ready = false   # a key or D-pad press: the held key must not also count as a stick flick
	elif absf(axis) < .3: _stick_ready = true
	elif _stick_ready and absf(axis) > .65:
		_stick_ready = false; dir = int(signf(axis))
	if dir != 0:
		cursor = posmod(cursor + dir, group.size())
		mission.sound("ui_click", null, -8.0)
	if Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("photo") or Input.is_action_just_pressed("photo_save"):
		snap()

func _first_unready() -> int:
	for i in group.size():
		if RULES.fixable(state, i): return i
	return 0

func fix_one(i: int) -> bool:
	if not framing_now or i < 0 or i >= group.size(): return false
	cursor = i
	if not RULES.fix(state, i):
		var why := RULES.not_ready(state, i, true, mission.level())
		mission.hud.popup("Wait for their eyes!" if why == "blink" else "They're ready!", PROPS.CREAM, 1.0)
		return true
	var issue := str(state.issues.get(str(i), ""))
	if issue == "phone":
		if phones.has(i) and is_instance_valid(phones[i]): phones[i].queue_free()
		phones.erase(i)
		PROPS.pop_text(root, group[i].global_position + Vector3.UP * 2.2, "Phone away!", PROPS.GREEN, 54)
	else:
		PROPS.pop_text(root, group[i].global_position + Vector3.UP * 2.2, "Squeezing in!", PROPS.GREEN, 54)
		clip(group[i], "wave")
	mission.sound("party_pickup", null, -6.0, 1.15)
	cursor = _first_unready()
	save_now()
	return true

func snap():
	if _snapping or not framing_now: return
	_snapping = true
	var ready := _ready_now.size()
	var stars := RULES.photo_stars(ready, group.size())
	state.snaps = int(state.snaps) + 1
	state.ready = ready
	mission.sound("photo_shutter")
	_capture(ready, stars)

func _capture(ready: int, stars: int):
	var meta := {}
	var ex = _explore()
	if ex and ex.has_method("when"): meta = ex.when()
	var frame: Dictionary = ex.spots.default_frame if ex and ex.get("spots") else {}
	meta.merge({"place": CAPTION, "grade": "Natural", "frame": str(frame.get("id", "")), "frame_name": str(frame.get("name", "")), "subjects": [],
		"photo_target": {}, "x": snappedf(spot.x, .1), "z": snappedf(spot.z, .1), "file": "", "thumb": "", "group_photo": RULES.QUEST,
		"ready": ready, "of": group.size()})
	if DisplayServer.get_name() != "headless":
		mission.hud.visible = false
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := mission.get_viewport().get_texture().get_image()
		mission.hud.visible = true
		if img and not img.is_empty():
			DirAccess.make_dir_recursive_absolute("user://postcards")
			var stamp: String = Time.get_datetime_string_from_system().replace(":", "").replace("-", "") + "_%03d" % (Time.get_ticks_msec() % 1000)
			var path := "user://postcards/postcard_%s.png" % stamp
			if img.save_png(path) == OK:
				meta.file = path
				var th: Image = img.duplicate()
				th.resize(384, maxi(1, int(384.0 * img.get_height() / img.get_width())), Image.INTERPOLATE_LANCZOS)
				if th.save_png(path.get_basename() + "_thumb.png") == OK: meta.thumb = path.get_basename() + "_thumb.png"
	if root == null: return   # the beat ended while the frame was drawing
	mission.hud.flash()
	if ex and ex.has_method("journal"):
		ex.journal().postcards.append(meta)
	mission.record().photo = {"file": meta.file, "thumb": meta.thumb, "ready": ready, "of": group.size(), "stars": stars}
	if ex and ex.has_method("commit"): ex.commit()
	var line := "Perfect! Everyone's smiling!" if stars == 3 else ("Lovely! Nearly everyone." if stars == 2 else "A keeper! Everyone's in the album.")
	mission.hud.popup("Say Greenville! " + RULES.star_text(stars))
	say(line, 3.0)
	for a in group: PROPS.hop(a)
	_done = true
	_lower()
	var result := {"stars": stars, "ready": ready, "of": group.size(), "snaps": int(state.snaps), "fixes": int(state.fixes), "seconds": snappedf(float(saved.seconds), .1), "postcard": str(meta.file)}
	mission.complete(result)

func _explore():
	var ix := mission.get_node_or_null("/root/Interact")
	return ix.get("explore") if ix else null

# --- input and guidance ---------------------------------------------------------------------------------
func use(_p: Node3D) -> bool:
	if not framing_now: return false
	fix_one(cursor)
	return true

func prompt() -> String:
	return ""

func instruction() -> String:
	return "Take the group photo on Main Street"

func marks() -> Array:
	if framing_now: return []
	return [mark(Vector2(spot.x, spot.z), "Photographer's spot", "Stand here")]

func _update_hud():
	mission.hud.show_banner(true, "SAY GREENVILLE!", "Stand on the photographer's spot", -1)
	mission.hud.show_meter(false)

func on_blocked(blocked: bool):
	if blocked and framing_now: mission.hud.show_finder(false)
	elif not blocked and framing_now: mission.hud.show_finder(true, group.size())

func end():
	if mission.hud.chip_tapped.is_connected(_tapped): mission.hud.chip_tapped.disconnect(_tapped)
	if mission.hud.snap_tapped.is_connected(snap): mission.hud.snap_tapped.disconnect(snap)
	if framing_now: _lower()
	if is_instance_valid(rider()): rider().visible = true
