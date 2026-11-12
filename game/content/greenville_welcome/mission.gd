extends Node3D
# A Greenville Welcome coordinator (Shannon Lavrin's chapter, q_shannon_tour). Each quest step of
# type "greenville_welcome" names a beat (walk, pennants, photo, ebike); this node starts it, feeds
# it the rider, lends it the delegates (content/delegates.gd builds and moves them) and owns the HUD.
# Rules and tuning: rules.gd. content.gd, world_missions.gd, main.gd and ui/photo_mode.gd only forward hooks.
# Online co-op: the host plays the beats; guests follow the shared objective card and see the group
# standing at the current beat's spot (delegates.gd's own fallback). Local co-op riders walk and ride
# along; only player 1's actions count.
const RULES = preload("res://content/greenville_welcome/rules.gd")
const PROPS = preload("res://content/greenville_welcome/props.gd")
const HUD = preload("res://content/greenville_welcome/hud.gd")
const DELEGATES = preload("res://content/delegates.gd")
const BEATS := {
	"walk": preload("res://content/greenville_welcome/walk_beat.gd"),
	"pennants": preload("res://content/greenville_welcome/pennant_beat.gd"),
	"photo": preload("res://content/greenville_welcome/photo_beat.gd"),
	"ebike": preload("res://content/greenville_welcome/ebike_beat.gd"),
}
var content: Node
var hud: CanvasLayer
var beat: RefCounted
var beat_name := ""
var _was_blocked := false

func _ready():
	name = "GreenvilleWelcome"
	process_physics_priority = 110
	hud = HUD.new(content.main if content else null)
	add_child(hud)

func current() -> Dictionary:
	if content == null or content.main == null or not content.data.has("quests") or not content.data.quests.has(RULES.QUEST): return {}
	if not content.st().get("quests", {}).has(RULES.QUEST): return {}
	var sp: Dictionary = content.step(RULES.QUEST)
	if str(sp.get("type", "")) != RULES.STEP_TYPE: return {}
	return {"task": str(sp.get("task", "")), "step": sp}

func active() -> bool:
	return beat != null

func session() -> Node:
	return content.main.get_node_or_null("StoryCoop") if content and is_instance_valid(content.main) else null

func _available() -> bool:
	if content == null or not is_instance_valid(content.main) or content.get("_world_entities_ready") != true: return false
	if content.main.me() == null or content.main.party_session or content.main.free_play(): return false
	if preload("res://party/input_guard.gd").competition_active(content.main): return false
	var coop := session()
	return not (coop and coop.guest())

func blocked() -> bool:
	if get_tree().paused: return true
	var ui := get_node_or_null("/root/ControllerUI")
	if ui and ui.blocks_gameplay(): return true
	var cuts: Node = content.main.get("cutscenes")
	if cuts and cuts.active(): return true
	var menus: Node = content.main.get("menus")
	if menus != null and menus.get("title_ui") != null: return true
	if content.talk.visible: return true
	if content.get("photo_cam") != null: return true
	if traveling: return true
	# the map, the pause menu or another screen over the game (an online host's tree is never paused)
	var map = content.main.get("map")
	if map != null and is_instance_valid(map) and map.visible: return true
	if menus != null and menus.get("pause_ui") != null: return true
	var victory = content.get("mission_complete")
	if is_instance_valid(victory) and victory.active(): return true
	var life = content.main.get("lifestyle")
	if life and is_instance_valid(life.get("panel")): return true
	var director = life.director if life else null
	return director != null and is_instance_valid(director.panel)

func _physics_process(dt: float):
	if not _available():
		_end_beat()
		hud.hide_all()
		return
	var cur := current()
	if str(cur.get("task", "")) != beat_name:
		_end_beat()
		if not cur.is_empty() and BEATS.has(cur.task): _begin_beat(cur)
	if beat == null: return
	var now_blocked := blocked()
	if now_blocked != _was_blocked: beat.on_blocked(now_blocked)
	_was_blocked = now_blocked
	if not now_blocked: beat.tick(dt)

func _begin_beat(cur: Dictionary):
	beat_name = cur.task
	beat = BEATS[beat_name].new()
	beat.setup(self, cur.step)

func _end_beat():
	if beat: beat.teardown()
	beat = null; beat_name = ""; _was_blocked = false
	if is_instance_valid(hud): hud.hide_all()

# --- between beats: a short fade instead of a walking errand ---------------------------------
# The group strolls on together: the screen dips, player 1 and any local co-op riders are set down at
# `xz` facing `yaw`, the place streams in under the cover, and the caption says where you are now.
var traveling := false
func travel(xz: Vector2, yaw: float, caption: String) -> void:
	if traveling: return
	traveling = true
	var fade := preload("res://ui/cutscene_player.gd").new()
	add_child(fade)
	fade.accept_input = false
	var riders: Array = [rider()]
	for r in get_tree().get_nodes_in_group("coop_riders"):
		if r not in riders: riders.append(r)
	for r in riders: if is_instance_valid(r): r.parked = true
	await fade.fade_to(1.0, .35)
	var w: Node = content.main.get_node_or_null("World")
	if w:
		w.terrain.stream(xz); w.stream_focus = xz; w.stream([xz])
		var deadline := Time.get_ticks_msec() + 12000
		while w.ring_progress(xz, 30.0, false) < 1.0 and Time.get_ticks_msec() < deadline: await get_tree().process_frame
	var side := Vector2(cos(yaw), -sin(yaw))
	for i in riders.size():
		var r: Node3D = riders[i]
		if not is_instance_valid(r): continue
		var at := xz + side * 1.6 * float(i)
		var was := r.global_position
		r.global_position = ground(at) + Vector3.UP * .1
		r.rotation.y = yaw
		r.velocity = Vector3.ZERO
		if r.get("cam") is Camera3D: r.cam.global_position += r.global_position - was
		if "_cam_fresh" in r: r._cam_fresh = true
	if w: w.update_colliders([rider().global_position])
	await get_tree().physics_frame
	hud.say("", caption, 3.0)
	await fade.fade_to(0.0, .45)
	fade.queue_free()
	for r in riders: if is_instance_valid(r): r.parked = false
	traveling = false

# Shannon's e-bike is a loan until the chapter is done: once the finale ends any other way (a reset, an
# abandoned quest), every local rider loses the allowance the beat added.
func clear_ebike_loan():
	var s: Dictionary = content.st()
	if "ebike" in s.get("owned", []) or RULES.loans_ebike(s): return
	var riders: Array = [rider()]
	for r in get_tree().get_nodes_in_group("coop_riders"):
		if r not in riders: riders.append(r)
	for r in riders:
		if not is_instance_valid(r): continue
		r.allowed.erase("ebike")
		if str(r.mode) == "ebike": r.mode = "walk"

# Per-beat saved progress inside the active quest (survives a reload; erased with the quest).
func progress_state() -> Dictionary:
	var qs: Dictionary = content.st().quests[RULES.QUEST]
	qs.gw_v = RULES.VERSION
	if not qs.get("gw") is Dictionary: qs.gw = {}
	if not qs.gw.get(beat_name) is Dictionary: qs.gw[beat_name] = {}
	return qs.gw[beat_name]

# The save-level record: each beat's stars and the group photo (kept after the quest).
func record() -> Dictionary:
	var s: Dictionary = content.st()
	if not s.get(RULES.SAVE_KEY) is Dictionary: s[RULES.SAVE_KEY] = {}
	var rec: Dictionary = s[RULES.SAVE_KEY]
	if not rec.get("stars") is Dictionary: rec.stars = {}
	return rec

# A beat is done: keep its stars, move the chapter on (the last beat completes the quest: Rabbit Bucks
# and the e-bike come through content.advance, exactly once).
func complete(result: Dictionary):
	var finished := beat_name
	var rec := record()
	rec.stars[finished] = int(result.get("stars", 1))
	rec[finished] = result
	var qs: Dictionary = content.st().quests[RULES.QUEST]
	var index := int(qs.step)
	_end_beat()
	if content.st().quests.has(RULES.QUEST) and int(content.st().quests[RULES.QUEST].step) == index:
		content.advance(RULES.QUEST)

# Files a step's lore card now (a question answered): the advance at the end of that step then only records it.
func file_lore(index: int):
	content._mission_lore(RULES.QUEST, index)

# --- guidance hooks ---------------------------------------------------------------------
func instruction() -> String:
	return beat.instruction() if beat else ""

func marks() -> Array:
	var out: Array = beat.marks() if beat else []
	for m in out: m.xz = Vector2(m.position.x, m.position.z)
	return out

func guidance_progress() -> Dictionary:
	return {"visible": false}   # the beat's own banner carries the score; the mission card keeps one line

func use(p: Node3D) -> bool:
	return beat != null and not blocked() and beat.use(p)

func prompt() -> String:
	return beat.prompt() if beat and not blocked() else ""

# ui/photo_mode.gd: the group photo's viewfinder owns the camera (the Camera button is its shutter).
func owns_camera() -> bool:
	return beat != null and beat.has_method("framing") and beat.framing()

# Greenville Notes wait while the player is busy (ui/lore_notes.gd queue); they show at the next calm moment.
var _held_notes: Array = []
func hold_notes():
	var guide = content.main.lifestyle.guide if content.main.get("lifestyle") else null
	var notes = guide.get("lore_notes") if guide else null
	if notes == null: return
	if not notes.current.is_empty():
		_held_notes.append(notes.current); notes.current = {}; notes.panel.hide()
	for entry in notes.queue: _held_notes.append(entry)
	notes.queue.clear()

func release_notes():
	var guide = content.main.lifestyle.guide if content.main.get("lifestyle") else null
	var notes = guide.get("lore_notes") if guide else null
	if notes == null: return
	for entry in _held_notes: notes.show_note(entry, str(entry.get("heading", "GREENVILLE NOTE")))
	_held_notes.clear()

# --- shared helpers -----------------------------------------------------------------------
func rider() -> Node3D:
	return content.main.me()

func ground(xz: Vector2) -> Vector3:
	return content.main.ground(xz)

func sound(event: String, at = null, db := 0.0, pitch := 1.0):
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event(event, at, db, pitch)

# Seconds since this rider last rang their bell (any input: B, pad, touch).
func bell_age() -> float:
	var audio := get_node_or_null("/root/Audio")
	if audio == null: return INF
	var recent: Dictionary = audio.get("_recent") if audio.get("_recent") is Dictionary else {}
	return float(audio.get("_now")) - float(recent.get("bicycle_bell", -1e9))

func level() -> int:
	return preload("res://content/difficulty.gd").level(content.main)

# The delegates' node (content/delegates.gd, a child of content; never the community-ride neighbours).
func delegates() -> Node:
	for c in content.get_children():
		if c.get_script() == DELEGATES: return c
	return null

func shannon_row() -> Dictionary:
	var row: Dictionary = content.data_npc("shannon_lavrine").duplicate() if content.has_method("data_npc") else {}
	if row.is_empty(): row = {"sex": "female", "age_band": "adult", "body_type": "average", "outfit_colour": "#FF168D", "outfit_style": "business", "hair": "long"}
	row.id = "gw_shannon"
	return row

func _exit_tree():
	_end_beat()
