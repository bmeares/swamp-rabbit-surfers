extends Node3D
# b93 Trail Network chapter, played rather than heard. 2.61.x: Ty Houck (Greenville
# County) and Calin Owens (City of Greenville) share one chapter, "County and City,
# One Trail": the county's half (count, blaze) then the city's half (trishaw, race),
# then one talk at the board. Each quest step of type "trail_network" names a task
# module; this coordinator starts it, feeds it the rider, lights the shared network
# board, cheers when a half joins the board and keeps the planted blazes.
# Rules, tuning and save migration: trail_network/rules.gd. content.gd only forwards hooks.
const RULES = preload("res://content/trail_network/rules.gd")
const ROUTES = preload("res://content/trail_network/routes.gd")
const PROPS = preload("res://content/trail_network/props.gd")
const HUD = preload("res://content/trail_network/hud.gd")
const TASKS := {
	"count": preload("res://content/trail_network/count_task.gd"),
	"blaze": preload("res://content/trail_network/blaze_task.gd"),
	"trishaw": preload("res://content/trail_network/trishaw_task.gd"),
	"race": preload("res://content/trail_network/race_task.gd"),
}
const TASK_LINE := {"count": "green", "blaze": "orange", "trishaw": "blue", "race": "gold"}
const QUEST := RULES.QUEST
const POST_SHOW_M := 260.0
var content: Node
var hud: CanvasLayer
var task: RefCounted
var task_name := ""
var task_quest := ""
var _board_key := ""
var _posts: Node3D
var _posts_key := ""
var _fresh_post := 0
var _celebrated := ""
var _was_blocked := false

func _ready():
	name = "TrailNetwork"
	process_physics_priority = 110
	hud = HUD.new(content.main if content else null)
	add_child(hud)
	hud.chosen.connect(func(id: String): if task and task.has_method("on_choice"): task.on_choice(id))

# Whether a rider may play a loaned trishaw (main.gd _apply_play): only while
# the Blue Line passenger ride (the city half's first step) is the current step.
static func loans_trishaw(save: Dictionary) -> bool:
	var qs = save.get("quests", {}).get(QUEST)
	return qs is Dictionary and int(qs.get("step", -1)) == RULES.COUNTY_STEPS and int(qs.get("v", 0)) >= RULES.LAYOUT_VERSION

# Help (pause → mission help) for each task: what to do, how it is judged, what is forgiven.
static func help(task_id: String) -> String:
	match task_id:
		"count": return "Ride the green-dashed stretch of the Swamp Rabbit Trail. Each walker, jogger, skater, stroller or cyclist you pass courteously clicks Ty's counter: pass no faster than about 15 mph, leave a step of room, and ring your bell (B · gamepad X · the touch bell) before overtaking someone heading your way. Polite streaks multiply the clicks (x2 after 3, x3 after 6). Buzzing someone only resets the streak. Reaching the end arch always finishes the count."
		"blaze": return "Follow the orange dashes off the trail. Stop at each stake and pick the arrow that matches where the dashes go next: left, straight or right (arrow keys or A / W / D, the D-pad or left stick, or tap). A wrong pick just wobbles; try again. Your three blazes stay in the world."
		"trishaw": return "Walk up to the trishaw at the board (or switch to it: it is a loan for this ride) to take your passenger aboard. Start and stop gently (release to coast instead of braking hard), slow down for corners, keep under about 7 mph in the SLOW zones at the bridge and the trailhead, ring before passing, and never hop curbs. Comfort sets one to three stars; every finished ride completes the task. Changing rides lets your passenger wait where you stopped; after a reload she waits at the last checkpoint along the way."
		"race": return "At the race start, wait for the countdown, then ride the trail back to the network board through the four gold hoops while Calin drives around by the streets. Hoops count in order. If Calin gets there first, retry instantly or ride on in: both light the Gold Line."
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

func session() -> Node:
	return content.main.get_node_or_null("StoryCoop") if content and is_instance_valid(content.main) else null

func _available() -> bool:
	if content == null or not is_instance_valid(content.main) or content.get("_world_entities_ready") != true: return false
	if content.main.me() == null or content.main.party_session or content.main.free_play(): return false
	if preload("res://party/input_guard.gd").competition_active(content.main): return false
	var coop := session()
	return not (coop and coop.guest())  # the host plays the tasks; guests follow its shared objective

func blocked() -> bool:
	if get_tree().paused: return true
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
		return
	_sync_board()
	_sync_posts()
	_watch_celebration()
	var cur := current()
	if str(cur.get("task", "")) != task_name or str(cur.get("quest", "")) != task_quest:
		_end_task()
		if not cur.is_empty() and TASKS.has(cur.task): _begin_task(cur)
	if task == null: return
	var now_blocked := blocked()
	if now_blocked != _was_blocked and task.has_method("on_blocked"): task.on_blocked(now_blocked)
	_was_blocked = now_blocked
	if not now_blocked: task.tick(dt)
	if task:
		var shown: Dictionary = task.progress()
		var strip := task_name == "race"  # the race strip already shows both riders
		hud.show_meter(str(shown.get("label", "")) if shown.get("visible", false) and not now_blocked and not strip else "")

func _begin_task(cur: Dictionary):
	task_name = cur.task; task_quest = cur.quest
	task = TASKS[task_name].new()
	task.setup(self, cur.step)

func _end_task():
	if task: task.teardown()
	task = null; task_name = ""; task_quest = ""; _was_blocked = false
	if is_instance_valid(hud):
		hud.close_choice(); hud.show_race(false); hud.count(""); hud.show_meter("")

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

func say(speaker: String, text: String, seconds := HUD.CAPTION_SECONDS):
	hud.say(speaker, text, seconds)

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

# --- the board and the planted blazes ---------------------------------------------------
func board() -> Node:
	return content.get_node_or_null("UnityDestinations")

func _sync_board():
	var park := board()
	if park == null or not park.has_method("set_lines"): return
	var lit: Dictionary = RULES.lit_lines(content.st())
	var next := ""
	var cur := current()
	if not cur.is_empty(): next = TASK_LINE.get(str(cur.task), "")
	var key := "%s|%s" % [str(lit), next]
	if key == _board_key: return
	_board_key = key
	park.set_lines(lit, next)

func planted_blazes() -> int:
	if RULES.lit_lines(content.st()).orange: return 3
	var qs: Dictionary = content.st().get("quests", {}).get(QUEST, {})
	var tn = qs.get("tn", {})
	return int(tn.get("blaze", {}).get("planted", 0)) if tn is Dictionary and tn.get("blaze") is Dictionary else 0

func _sync_posts():
	var rider_at: Vector3 = rider().global_position
	var near := Vector2(rider_at.x, rider_at.z).distance_to(ROUTES.ORANGE[2]) < POST_SHOW_M
	var count := planted_blazes() if near else 0
	var key := str(count)
	if key == _posts_key: return
	_posts_key = key
	if is_instance_valid(_posts): _posts.queue_free()
	_posts = null
	if count == 0: return
	_posts = Node3D.new(); _posts.name = "OrangeBlazes"; add_child(_posts)
	var turns: Array = RULES.decisions(ROUTES.ORANGE)
	for i in count:
		var post: Node3D = PROPS.blaze("orange", turns[i])
		_posts.add_child(post)
		place_post(post, i + 1)
		if i + 1 == _fresh_post:
			post.scale = Vector3.ONE * .05
			post.create_tween().tween_property(post, "scale", Vector3.ONE, .45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fresh_post = 0

# A blaze was just planted: show it now, popping up out of the ground.
func pop_post(i: int):
	_fresh_post = i; _posts_key = ""
	_sync_posts()

# Blaze i (1..3) stands beside its decision point, its plate facing the rider arriving along the spur.
func place_post(post: Node3D, i: int):
	var at: Vector2 = ROUTES.ORANGE[i]; var from: Vector2 = ROUTES.ORANGE[i - 1]
	var toward := (from - at).normalized()
	var side := toward.orthogonal() * 1.6
	post.global_position = ground(at + side)
	post.rotation.y = atan2(toward.x, toward.y)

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
	sound("fireworks_burst" if whole else "party_cup")

func _exit_tree():
	_end_task()
