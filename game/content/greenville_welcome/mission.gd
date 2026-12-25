extends Node3D
# A Greenville Welcome coordinator (Shannon Lavrin's chapter, q_shannon_tour). While a quest step of type
# "greenville_welcome" is current, this node runs the one tour (greenville_welcome/tour.gd) across all four
# steps, lends it the delegation (content/delegates.gd builds and moves them) and owns the HUD.
# Rules and tuning: rules.gd. content.gd, world_missions.gd, main.gd and ui/photo_mode.gd only forward hooks.
# Online co-op: the host plays the tour; guests follow the shared objective card and see the delegation
# standing at the current step's stop (delegates.gd's own fallback). Local co-op riders walk and ride along;
# only player 1 leads.
const RULES = preload("res://content/greenville_welcome/rules.gd")
const HUD = preload("res://content/greenville_welcome/hud.gd")
const TOUR = preload("res://content/greenville_welcome/tour.gd")
const DELEGATES = preload("res://content/delegates.gd")
const VOICES = preload("res://content/voices.gd")
var content: Node
var hud: CanvasLayer
var voices: CanvasLayer          # what the delegates say, over their heads
var tour: RefCounted
var _was_blocked := false

func _ready():
	name = "GreenvilleWelcome"
	process_physics_priority = 110
	hud = HUD.new(content.main if content else null)
	add_child(hud)
	voices = VOICES.new(content.main if content else null)
	add_child(voices)

func current() -> Dictionary:
	if content == null or content.main == null or not content.data.has("quests") or not content.data.quests.has(RULES.QUEST): return {}
	if not content.st().get("quests", {}).has(RULES.QUEST): return {}
	var sp: Dictionary = content.step(RULES.QUEST)
	if str(sp.get("type", "")) != RULES.STEP_TYPE: return {}
	return {"task": str(sp.get("task", "")), "step": sp}

func active() -> bool:
	return tour != null

# With the delegation, or on the way with their bags; not while they still wait for her somewhere.
func at_work() -> bool:
	return tour != null and tour.phase not in ["", "wait", "over"]

func session() -> Node:
	return content.main.get_node_or_null("StoryCoop") if content and is_instance_valid(content.main) else null

func _available() -> bool:
	if content == null or not is_instance_valid(content.main) or content.get("_world_entities_ready") != true: return false
	if content.main.me() == null or content.main.free_play(): return false
	if preload("res://ui/input_guard.gd").competition_active(content.main): return false
	var coop := session()
	return not (coop and coop.guest())

func blocked() -> bool:
	if get_tree().paused or content.main.get("begin_pending") == true or content.main.get("travel_pending") == true: return true
	var ui := get_node_or_null("/root/ControllerUI")
	if ui and ui.blocks_gameplay(): return true
	var cuts: Node = content.main.get("cutscenes")
	if cuts and cuts.active(): return true
	var menus: Node = content.main.get("menus")
	if menus != null and menus.get("title_ui") != null: return true
	if content.talk.visible: return true
	if content.get("photo_cam") != null: return true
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
	if not _available() or current().is_empty():
		_end()
		hud.hide_all()
		return
	if tour and not is_same(tour.gw, content.st().quests[RULES.QUEST].get("gw")): _end()   # another save was loaded
	if tour == null:
		tour = TOUR.new()
		tour.setup(self)
	var now_blocked := blocked()
	if now_blocked != _was_blocked: tour.on_blocked(now_blocked)
	_was_blocked = now_blocked
	voices.held = now_blocked or content.main.get("travel_pending") == true   # nobody speaks behind the picture of a journey
	if not now_blocked: tour.tick(dt)

func _end():
	if tour:
		tour.teardown()
		clear_ebike_loan()
	tour = null; _was_blocked = false
	if is_instance_valid(hud): hud.hide_all()

# Shannon's e-bike is a loan until the chapter is done: once the tour ends any other way (a reset, an
# abandoned quest), every local rider loses the allowance the tour added.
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

# The tour's saved progress inside the active quest (survives a reload; erased with the quest).
func progress() -> Dictionary:
	var qs: Dictionary = content.st().quests[RULES.QUEST]
	if int(qs.get("gw_v", 0)) < RULES.VERSION or not qs.get("gw") is Dictionary or not qs.gw.has("at"):
		qs.gw = RULES.new_progress()
		qs.gw_v = RULES.VERSION
	return qs.gw

# The save-level record: the tour's result and the group photo (kept after the quest).
func record() -> Dictionary:
	var s: Dictionary = content.st()
	if not s.get(RULES.SAVE_KEY) is Dictionary: s[RULES.SAVE_KEY] = {}
	return s[RULES.SAVE_KEY]

# A stop that ends a quest step: the step's lore card is filed by content.advance (the tour keeps running).
func advance_step():
	content.advance(RULES.QUEST)

# The star card's Continue: the last step completes the quest (Rabbit Bucks and the e-bike come through
# content.advance, exactly once).
func finish():
	var qs: Dictionary = content.st().quests.get(RULES.QUEST, {})
	var index := int(qs.get("step", -1))
	_end()
	if content.st().quests.has(RULES.QUEST) and int(content.st().quests[RULES.QUEST].step) == index:
		content.advance(RULES.QUEST)

# Files a step's lore card now (the photo's): the advance at the end of that step then only records it.
func file_lore(index: int):
	content._mission_lore(RULES.QUEST, index)

# --- guidance hooks ---------------------------------------------------------------------
func instruction() -> String:
	return tour.instruction() if tour else ""

func marks() -> Array:
	var out: Array = tour.marks() if tour else []
	for m in out: m.xz = Vector2(m.position.x, m.position.z)
	return out

func guidance_progress() -> Dictionary:
	return {"visible": false}   # the tour's own group indicator is the one readout; the mission card keeps one line

func use(p: Node3D) -> bool:
	return tour != null and not blocked() and tour.use(p)

func prompt() -> String:
	return tour.prompt() if tour and not blocked() else ""

# ui/photo_mode.gd: while the group photo is being taken the tour owns the camera.
func owns_camera() -> bool:
	return tour != null and tour.capturing()

# --- shared helpers -----------------------------------------------------------------------
func rider() -> Node3D:
	return content.main.me()

func ground(xz: Vector2) -> Vector3:
	return content.main.ground(xz)

func sound(event: String, at = null, db := 0.0, pitch := 1.0):
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event(event, at, db, pitch)

func level() -> int:
	return preload("res://content/difficulty.gd").level(content.main)

# The delegates' node (content/delegates.gd, a child of content; never the community-ride neighbours).
func delegates() -> Node:
	for c in content.get_children():
		if c.get_script() == DELEGATES: return c
	return null

func _exit_tree():
	_end()
