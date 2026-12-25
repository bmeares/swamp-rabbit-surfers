extends Node3D
# Room to Grow coordinator (Tina Belge's chapter, q_tima_daycare). Each quest step of
# type "room_to_grow" names a beat (yard, kit_run, opening); this node starts it, feeds
# it the rider, owns the HUD and keeps what she has built standing: the yard at the house and the play space.
# Rules and tuning: rules.gd. content.gd, world_missions.gd and main.gd only forward hooks.
# Online co-op: the host plays the beats; guests follow the shared objective card.
const RULES = preload("res://content/room_to_grow/rules.gd")
const PROPS = preload("res://content/room_to_grow/props.gd")
const HUD = preload("res://content/room_to_grow/hud.gd")
const VOICES = preload("res://content/voices.gd")
const BEATS := {
	"yard": preload("res://content/room_to_grow/yard_beat.gd"),
	"kit_run": preload("res://content/room_to_grow/kit_run_beat.gd"),
	"opening": preload("res://content/room_to_grow/opening_beat.gd"),
}
const SPACE = preload("res://content/room_to_grow/play_space.gd")
const YARD_SHOW_M := 170.0
const SPACE_M := 190.0   # farther than lifestyle.gd looks (160 m)
const SPEAK_M := 30.0   # Tina's words stand over her head this near; from farther off they come as a caption
var content: Node
var hud: CanvasLayer
var voices: CanvasLayer
var tina: Node3D        # wherever she stands in this chapter just now
var beat: RefCounted
var beat_name := ""
var _leaving: Array = []   # beats that are over; their people stay until she has ridden on
var _was_blocked := false
var _yard: Node3D       # the finished yard at the house (any beat after the first, and forever after)
var _yard_key := ""

func _ready():
	name = "RoomToGrow"
	process_physics_priority = 110
	hud = HUD.new(content.main if content else null)
	add_child(hud)
	voices = VOICES.new(content.main if content else null)
	voices.calls = hud
	add_child(voices)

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
	if content.main.me() == null or content.main.free_play(): return false
	if preload("res://ui/input_guard.gd").competition_active(content.main): return false
	var coop := session()
	return not (coop and coop.guest())

func blocked() -> bool:
	if get_tree().paused or content.main.travel_pending or content.main.get("begin_pending") == true: return true   # nobody speaks behind the picture of a journey
	var ui := get_node_or_null("/root/ControllerUI")
	if ui and ui.blocks_gameplay(): return true
	var cuts: Node = content.main.get("cutscenes")
	if cuts and cuts.active(): return true
	var menus: Node = content.main.get("menus")
	if menus != null and menus.get("title_ui") != null: return true
	if content.talk.visible: return true
	if menus != null and menus.get("pause_ui") != null: return true   # an online host's pause leaves the tree running
	var map = content.main.get("map")
	if map != null and map.visible: return true
	var victory = content.get("mission_complete")
	if is_instance_valid(victory) and victory.active(): return true
	var director = content.main.lifestyle.director if content.main.get("lifestyle") else null
	return director != null and is_instance_valid(director.panel)

func _physics_process(dt: float):
	if not _available():
		_end_beat()
		hud.hold_stage(false)
		if _leaving.is_empty(): return
		for done in _leaving: done.teardown()
		_leaving.clear()
		voices.hush()
		return
	var cur := current()
	if str(cur.get("task", "")) != beat_name:
		_end_beat()
		if not cur.is_empty() and BEATS.has(cur.task): _begin_beat(cur)
	_sync_yard()
	_sync_space()
	if beat == null and _leaving.is_empty() and not voices.talking():
		hud.hold_stage(false)
		return
	var now_blocked := blocked()
	voices.held = now_blocked
	hud.hold_stage(not voices.quiet() or (beat != null and beat.keeps_quiet()))   # while Tina speaks, nothing pops up over her
	if not now_blocked:
		for i in range(_leaving.size() - 1, -1, -1):
			if _leaving[i].afterglow(dt): continue
			_leaving[i].teardown()
			_leaving.remove_at(i)
	if beat == null: return
	if now_blocked != _was_blocked: beat.on_blocked(now_blocked)
	_was_blocked = now_blocked
	beat.pump_people()
	if not now_blocked: beat.tick(dt)

func _begin_beat(cur: Dictionary):
	for done in _leaving.duplicate():   # the same part again (another save, a second run): its old people go first
		if str(done.step.get("task", "")) != str(cur.task): continue
		done.teardown()
		_leaving.erase(done)
	_match_tiers()
	beat_name = cur.task
	beat = BEATS[beat_name].new()
	beat.setup(self, cur.step)

# `well`: she has done it. Then nobody vanishes before her eyes, and Tina may finish her sentence.
func _end_beat(well := false):
	if beat == null: return
	if well:
		beat.bow_out()
		_leaving.append(beat)
	else:
		beat.teardown()
		voices.hush()
	_refresh_loans()
	beat = null; beat_name = ""; _was_blocked = false
	hud.hide_all()

# Lines wait for each other.
func say(speaker: String, text: String, seconds := HUD.CAPTION_SECONDS):
	var here: bool = speaker == "Tina" and is_instance_valid(tina) and tina.global_position.distance_to(rider().global_position) < SPEAK_M
	voices.turn(speaker, text, seconds, tina if here else null)

# The play space follows the yard's tier (both are latched story places): a difficulty change between beats
# never sends the kits from Alta Vista to Thompson Gardner Park.
func _match_tiers():
	var DIFF = preload("res://content/difficulty.gd")
	var s: Dictionary = content.st()
	var latched: Dictionary = s.get_or_add("place_tiers", {})
	var yard_level: int = DIFF.place_level(content.main, "daycare_mchan")
	latched["daycare_mchan"] = yard_level
	latched["rtg_play_space"] = yard_level
	if not is_same(content.main.save, s): content.main.save.get_or_add("place_tiers", {}).merge(latched, true)

# The cargo bike is lent only while a beat lends it: every local rider's allowances are recomputed from the save
# (main._apply_play) when a beat ends, so couch co-op riders do not keep the loan until they respawn.
func _refresh_loans():
	var host: Node = content.main
	if not host.has_method("_apply_play"): return
	var riders: Array = []
	if host.me(): riders.append(host.me())
	for r in get_tree().get_nodes_in_group("coop_riders"):
		if r not in riders: riders.append(r)
	for r in riders:
		host._apply_play(r)
		if str(r.mode) not in r.allowed: r.mode = "walk"

# Per-beat saved progress inside the active quest (survives a reload; erased with the quest).
func progress_state() -> Dictionary:
	var qs: Dictionary = content.st().quests[RULES.QUEST]
	qs.rtg_v = RULES.VERSION
	if not qs.get("rtg") is Dictionary: qs.rtg = {}
	if not qs.rtg.get(beat_name) is Dictionary: qs.rtg[beat_name] = {}
	return qs.rtg[beat_name]

# The save-level record: the layout the player built and each beat's stars (kept after the quest).
func record() -> Dictionary:
	var s: Dictionary = content.st()
	if not s.get(RULES.SAVE_KEY) is Dictionary: s[RULES.SAVE_KEY] = {}
	var rec: Dictionary = s[RULES.SAVE_KEY]
	if not rec.get("stars") is Dictionary: rec.stars = {}
	return rec

# A beat is done: keep its stars, move the chapter on (the last beat completes the quest:
# Rabbit Bucks and the cargo bike come through content.advance, exactly once).
func complete(result: Dictionary):
	var finished := beat_name
	var rec := record()
	rec.stars[finished] = int(result.get("stars", 1))
	rec[finished] = result
	if finished == "yard": rec.layout = result.get("layout", RULES.GOOD_LAYOUT).duplicate(true)
	var qs: Dictionary = content.st().quests[RULES.QUEST]
	var index := int(qs.step)
	_end_beat(true)
	if finished == "opening": voices.hush()   # the big card speaks for her now
	if content.st().quests.has(RULES.QUEST) and int(content.st().quests[RULES.QUEST].step) == index:
		content.advance(RULES.QUEST)
	_yard_key = ""

# The goal line once more: its words have changed.
func tell():
	var guide = content.main.lifestyle.guide if content.main.get("lifestyle") else null
	if guide: guide.tell()

# It is done: the line that asked for it goes.
func told():
	var guide = content.main.lifestyle.guide if content.main.get("lifestyle") else null
	if guide: guide.line_t = guide.LINE_S

# --- guidance hooks ---------------------------------------------------------------------
func instruction() -> String:
	return beat.instruction() if beat else ""

func marks() -> Array:
	var out: Array = beat.marks() if beat else []
	for m in out: m.xz = Vector2(m.position.x, m.position.z)
	return out

func guidance_progress() -> Dictionary:
	return beat.progress() if beat else {"visible": false}

func use(p: Node3D) -> bool:
	return beat != null and not blocked() and beat.use(p)

# A D-pad press that just picked a kit is not also the mission-card or Actions button (content.gd and main.gd ask first).
# Only that press, this frame: the keys on the keyboard keep their own jobs.
func owns_dpad() -> bool:
	return is_instance_valid(hud) and hud.pad_frame == Engine.get_process_frames()

func prompt() -> String:
	return beat.prompt() if beat and not blocked() else ""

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

func clip(node: Node3D, name_: String):
	content._clip(node, name_)

func level() -> int:
	return preload("res://content/difficulty.gd").level(content.main)

# The yard's centre (world): the tier-latched house place plus the step's offset.
func yard_center() -> Vector3:
	var q: Dictionary = content.data.quests.get(RULES.QUEST, {})
	var off := RULES.yard_offset(q.get("steps", [{}])[0], preload("res://content/difficulty.gd").tier_key(content.main, "daycare_mchan"))
	var at = content.place("story:daycare_mchan")
	if not at is Vector3: return Vector3.INF
	return ground(Vector2(at.x, at.z) + off)

func yard_xz(local: Vector2) -> Vector2:
	var c := yard_center()
	return Vector2(c.x + local.x, c.z + local.y)

func yard_ground(local: Vector2) -> Vector3:
	return ground(yard_xz(local))

func tina_row() -> Dictionary:
	var row: Dictionary = content.data_npc("tima_belge").duplicate() if content.has_method("data_npc") else {}
	if row.is_empty(): row = {"sex": "female", "age_band": "adult", "body_type": "average", "outfit_colour": "#152946", "hair": "bob"}
	row.id = "tima_belge"   # her own portrait, as in her scenes
	return row

# --- the finished yard, standing at the house ----------------------------------------------
func _sync_yard():
	var s: Dictionary = content.st()
	var want: bool = RULES.yard_built(s) and beat_name != "yard"
	var key := ""
	if want:
		var c := yard_center()
		var me: Vector3 = rider().global_position
		if c.is_finite() and Vector2(me.x - c.x, me.z - c.z).length() < YARD_SHOW_M: key = str(RULES.built_layout(s))
	if key == _yard_key: return
	_yard_key = key
	if is_instance_valid(_yard): _yard.queue_free()
	_yard = null
	if key == "": return
	_yard = Node3D.new(); _yard.name = "BuiltPlayYard"; add_child(_yard)
	build_yard(_yard, RULES.built_layout(s))

# The yard frame and pieces. While she still builds (yard_beat.gd) the side toward the pile is open: raise_side() closes it.
func build_yard(parent: Node3D, layout: Dictionary, finished := true):
	parent.add_child(PROPS.yard_mat(yard_ground))
	for side: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]: PROPS.fence(parent, yard_ground, side)
	if finished: raise_side(parent)
	var gate: Node3D = PROPS.gate(); gate.name = "Gate"
	parent.add_child(gate); gate.global_position = yard_ground(PROPS.gate_spot())
	if not finished: return
	for id in layout:
		var node: Node3D = PROPS.piece(id)
		parent.add_child(node)
		place_piece(node, int(layout[id][0]), int(layout[id][1]))

func raise_side(parent: Node3D):
	PROPS.fence(parent, yard_ground, Vector2.UP)

func place_piece(node: Node3D, cell: int, f: int):
	node.global_position = yard_ground(RULES.cell_local(cell)) + Vector3.UP * .05
	var d: Vector2i = RULES.DIRS[clampi(f, 0, 3)]
	node.rotation.y = atan2(-float(d.x), -float(d.y))

# --- the finished play space, standing where opening day was ---------------------------------
# lifestyle.gd puts something of its own at a finished project's place unless it already stands there (civic_scenery).
var _looking: RefCounted
func _sync_space():
	var life = content.main.get("lifestyle")
	if life == null or beat_name == "opening": return
	var here = life.civic_scenery.get("rtg_play_space")
	if is_instance_valid(here) or RULES.QUEST not in content.st().get("story_completed", []): return
	var at = content.place("story:rtg_play_space")
	if not at is Vector3 or rider().global_position.distance_to(at) > SPACE_M: return
	var site := Vector2(at.x, at.z)
	if _looking == null or _looking.site != site: _looking = SPACE.new(self, site)
	var hurry: bool = rider().global_position.distance_to(at) < SPACE_M - 25.0      # set down close by: before lifestyle.gd comes
	while not _looking.think():      # a chapter finished before the place was laid out: one look a tick
		if not hurry: return
	life.civic_scenery["rtg_play_space"] = _looking.stand(life)
	_looking = null

func _exit_tree():
	_end_beat()
