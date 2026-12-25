extends Node3D
# b93 Trail Network chapter, played rather than heard. Ty Houck (Greenville County) and
# Calin Owens (City of Greenville) share one chapter, "County and City, One Trail"
# (2.63 layout): the county's half (listen to five neighbors along the trail) then the
# city's half (a grandmother's trishaw ride, the first ride on the city link), then one
# talk at the board. Each quest step of type "trail_network" names a task module; this
# coordinator starts it, feeds it the rider, lights the shared network board (with the
# neighbors' wishes as dotted Orange links) and cheers when a half joins the board.
# Rules, tuning and save migration: trail_network/rules.gd. content.gd only forwards hooks.
const RULES = preload("res://content/trail_network/rules.gd")
const PROPS = preload("res://content/trail_network/props.gd")
const HUD = preload("res://content/trail_network/hud.gd")
const VOICES = preload("res://content/voices.gd")
const TASKS := {
	"listen": preload("res://content/trail_network/listen_task.gd"),
	"trishaw": preload("res://content/trail_network/trishaw_task.gd"),
	"link": preload("res://content/trail_network/link_task.gd"),
}
const TASK_LINE := {"listen": "green", "trishaw": "blue", "link": "gold"}
const QUEST := RULES.QUEST
var content: Node
var hud: CanvasLayer
var task: RefCounted
var task_name := ""
var task_quest := ""
var _board_key := ""
var _celebrated := ""
var _was_blocked := false
var voices: CanvasLayer          # words over the heads of whoever is there to be seen
var _leaving: Array = []         # tasks that are done; their people and lamps stay until she has ridden on

func _ready():
	name = "TrailNetwork"
	process_physics_priority = 110
	hud = HUD.new(content.main if content else null)
	add_child(hud)
	voices = VOICES.new(content.main if content else null)
	voices.calls = hud
	add_child(voices)

# Whether a rider may play a loaned trishaw (main.gd _apply_play): only while
# the Blue Line grandmother's ride (the city half's first step) is the current step.
static func loans_trishaw(save: Dictionary) -> bool:
	var qs = save.get("quests", {}).get(QUEST)
	return qs is Dictionary and int(qs.get("step", -1)) == RULES.COUNTY_STEPS and int(qs.get("v", 0)) >= RULES.LAYOUT_VERSION

# Help (pause → mission help) for each task: what to do, how it is judged, what is forgiven.
static func help(task_id: String) -> String:
	match task_id:
		"listen": return "Ride the Swamp Rabbit Trail northwest from the board, along the green dashes. Five neighbors stand beside it at their own gates: ride (or walk) up to each one and they tell you where they wish the trail reached. No buttons, any order, any speed."
		"trishaw": return "Stop beside the trishaw at the board, on foot or on any ride, and the grandmother gets in. The trishaw is on loan for this ride. Start and stop gently (release to coast instead of braking hard), slow down for corners, keep under about 7 mph in the SLOW zones at the bridge and the trailhead, ring before passing, and never hop curbs. Comfort sets one to three stars; every finished ride completes the task. If you get off, she waits right there until you switch back to the trishaw. If you quit and come back later, she waits a little way back along the path."
		"link": return "From the South Hudson Street trailhead, ride the gold-dashed city link back to the board. Each pair of lamps switches on as you pass. There is no clock and no one to beat: Ty and Calin wait where the link meets the county's trail."
	return ""

func current() -> Dictionary:
	if content == null or content.main == null or not content.data.has("quests"): return {}
	var quests: Dictionary = content.st().get("quests", {})
	if not quests.has(QUEST) or not content.data.quests.has(QUEST): return {}
	var sp: Dictionary = content.step(QUEST)
	if sp.get("type", "") == "trail_network": return {"quest": QUEST, "task": str(sp.get("task", "")), "step": sp}
	return {}

func active() -> bool:
	return task != null

# At the task right now: beside its next mark, or with somebody aboard. A task she has ridden away from waits for days.
func at_work() -> bool:
	if task == null or rider() == null: return false
	if task_name == "trishaw" and bool(task.progress().visible): return true
	var here := rider().global_position
	for m in marks(): if Vector2(here.x, here.z).distance_to(m.xz) < 90.0: return true
	return false

func session() -> Node:
	return content.main.get_node_or_null("StoryCoop") if content and is_instance_valid(content.main) else null

func _available() -> bool:
	if content == null or not is_instance_valid(content.main) or content.get("_world_entities_ready") != true: return false
	if content.main.me() == null or content.main.free_play(): return false
	if preload("res://ui/input_guard.gd").competition_active(content.main): return false
	var coop := session()
	return not (coop and coop.guest())  # the host plays the tasks; guests follow its shared objective

func blocked() -> bool:
	if get_tree().paused or content.main.get("begin_pending") == true or content.main.get("travel_pending") == true: return true
	var ui := get_node_or_null("/root/ControllerUI")
	if ui and ui.blocks_gameplay(): return true
	var cuts: Node = content.main.get("cutscenes")
	if cuts and cuts.active(): return true
	var menus: Node = content.main.get("menus")
	if menus != null and menus.get("title_ui") != null: return true
	if content.talk.visible: return true
	var victory = content.get("mission_complete")
	return is_instance_valid(victory) and victory.active()

func _physics_process(dt: float):
	if not _available():
		_end_task()
		_clear_leaving()
		return
	_sync_board()
	_watch_celebration()
	var cur := current()
	if str(cur.get("task", "")) != task_name or str(cur.get("quest", "")) != task_quest:
		_end_task()
		if not cur.is_empty() and TASKS.has(cur.task): _begin_task(cur)
	if not content.st().get("quests", {}).has(QUEST) and voices.talking(): hush()
	if task == null and _leaving.is_empty() and not voices.talking(): return
	var now_blocked := blocked()
	voices.held = now_blocked or content.main.get("travel_pending") == true   # nobody speaks behind the picture of a journey
	if not now_blocked:
		for done in _leaving.duplicate():
			if done.afterglow(dt): continue
			done.teardown()
			_leaving.erase(done)
	if task == null: return
	if now_blocked != _was_blocked and task.has_method("on_blocked"): task.on_blocked(now_blocked)
	_was_blocked = now_blocked
	if not now_blocked: task.tick(dt)
	if task:
		var shown: Dictionary = task.progress()
		hud.show_meter(str(shown.get("label", "")) if shown.get("visible", false) and not now_blocked else "")

func _begin_task(cur: Dictionary):
	for done in _leaving.duplicate():    # the same task again (another save, a second run): its old props go first
		if str(done.step.get("task", "")) != str(cur.task): continue
		done.teardown()
		_leaving.erase(done)
	task_name = cur.task; task_quest = cur.quest
	task = TASKS[task_name].new()
	task.setup(self, cur.step)

func _end_task():
	if task: task.teardown()
	task = null; task_name = ""; task_quest = ""; _was_blocked = false
	if is_instance_valid(hud): hud.show_meter("")

func _clear_leaving():
	for done in _leaving: done.teardown()
	_leaving.clear()
	if is_instance_valid(hud): hush()

# Per-task saved progress inside the active quest (survives a reload, cleared
# with the quest when the chapter completes).
func progress_state() -> Dictionary:
	var qs: Dictionary = content.st().quests[task_quest]
	if not qs.get("tn") is Dictionary: qs.tn = {}
	if not qs.tn.get(task_name) is Dictionary: qs.tn[task_name] = {}
	return qs.tn[task_name]

func record() -> Dictionary:
	return RULES.record(content.st())

# A task is done: light its line, keep its result, move the chapter on.
func complete(result: Dictionary):
	var quest := task_quest; var line: String = TASK_LINE[task_name]
	var r := record()
	RULES.light(content.st(), line)
	r.times[task_name] = snappedf(float(result.get("seconds", 0.0)), .1)
	r[task_name] = result
	var joined := line == RULES.COUNTY_LINES[-1]  # the county's half is on the board; the city's starts at the trishaw
	hush()
	_leaving.append(task)
	task = null
	_end_task()
	content.advance(quest)
	_sync_board()
	if joined: _cheer(false)

# --- guidance hooks (content.gd / mission_briefing / world_missions) ----------------
func instruction() -> String:
	return task.instruction() if task else ""

func marks() -> Array:
	var out: Array = task.marks() if task else []
	for mark in out: mark.xz = Vector2(mark.position.x, mark.position.z)
	return out

# The task's score shows once, in the HUD pill beside the action (hud.show_meter), so the
# mission card keeps only the objective.
func guidance_progress() -> Dictionary:
	return {"visible": false}

# --- shared helpers for task modules ----------------------------------------------------
func rider() -> Node3D:
	return content.main.me()

func ground(xz: Vector2) -> Vector3:
	return content.main.ground(xz)

# Lines wait for each other. With `by` they stand over that head; without, somebody calls by walkie-talkie (a caption).
func say(speaker: String, text: String, seconds := HUD.CAPTION_SECONDS, by: Node3D = null, up := 2.0):
	voices.turn(speaker, text, seconds, by, up)

func talking() -> bool:
	return voices.talking()

# A new part begins: older lines give way.
func hush():
	voices.hush()

func sound(event: String, at = null, db := 0.0, pitch := 1.0):
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event(event, at, db, pitch)

# Seconds since this rider last rang their own bell (any input: B, pad, touch).
func bell_age() -> float:
	var audio := get_node_or_null("/root/Audio")
	if audio == null: return INF
	var recent: Dictionary = audio.get("_recent") if audio.get("_recent") is Dictionary else {}
	return float(audio.get("_now")) - float(recent.get("bicycle_bell", -1e9))

func npc(id: String) -> Node3D:
	var node = content.npcs.get(id)
	return node if is_instance_valid(node) else null

# --- the board ----------------------------------------------------------------------------
func board() -> Node:
	return content.get_node_or_null("UnityDestinations")

func _sync_board():
	var park := board()
	if park == null or not park.has_method("set_lines"): return
	var lit: Dictionary = RULES.lit_lines(content.st())
	var wishes: int = RULES.wishes_heard(content.st())
	var next := ""
	var cur := current()
	if not cur.is_empty(): next = TASK_LINE.get(str(cur.task), "")
	var key := "%s|%s|%d" % [str(lit), next, wishes]
	if key == _board_key: return
	_board_key = key
	park.set_lines(lit, next, wishes)

func _watch_celebration():
	var cuts: Node = content.main.get("cutscenes")
	var playing: String = str(cuts.playing) if cuts and cuts.active() else ""
	if playing == "": _celebrated = ""  # a scene that plays again later (a replay, another save) cheers again
	if playing == _celebrated or not playing.begins_with("post:"): return
	if playing.trim_prefix("post:") != QUEST: return
	_celebrated = playing
	_cheer(true)

# The board's light chase and confetti: small when the county's half joins it, big when the whole network opens.
func _cheer(whole: bool):
	var park := board()
	if park and park.has_method("celebrate"): park.celebrate(whole)
	var site: Node3D = park.sites.get("trail_board") if park and park.get("sites") else null
	if site:
		PROPS.confetti(self, site.global_position + Vector3.UP * 2.6, 90 if whole else 50)
	sound("victory_chime" if whole else "party_cup")   # b95: a happy chime, never a fireworks bang

func _exit_tree():
	_end_task()
	_clear_leaving()
