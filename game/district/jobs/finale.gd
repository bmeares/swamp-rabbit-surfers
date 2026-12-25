extends Node3D
# Knox White's finale coordinator (b93, q_knox_district). Each quest step of type "district_finale" names a task
# (convoy, break_ground, raise_center, raise_homes, park); the task is a short run of jobs, one module each, played
# in the real world at the real lot. This node picks the job the saved district calls for, plays the crew's scene
# for the step first (talk, skippable), feeds the job the rider, keeps the friends watching at the site, owns the
# HUD and the comic pops, and runs the plaque's rebuild and the victory lap after the story. Rules and tuning:
# rules.gd. content.gd, world_missions.gd, mission_briefing.gd and district.gd only forward hooks.
# Online co-op: the host plays the jobs; guests follow the shared objective card and see the built district.
const RULES = preload("res://district/jobs/rules.gd")
const ROUTES = preload("res://district/jobs/routes.gd")
const PROPS = preload("res://district/jobs/props.gd")
const HUD = preload("res://district/jobs/hud.gd")
const DIFF = preload("res://content/difficulty.gd")
const JOB_SCRIPTS := {
	"convoy": preload("res://district/jobs/convoy_job.gd"),
	"wreck": preload("res://district/jobs/wreck_job.gd"),
	"dozer": preload("res://district/jobs/dozer_job.gd"),
	"dig": preload("res://district/jobs/dig_job.gd"),
	"crane": preload("res://district/jobs/crane_job.gd"),
	"turf": preload("res://district/jobs/turf_job.gd"),
	"trees": preload("res://district/jobs/trees_job.gd"),
	"paths": preload("res://district/jobs/paths_job.gd"),
	"lap": preload("res://district/jobs/lap_job.gd"),
}
const TITLES := {"convoy": "RALLY THE CREW", "wreck": "BREAK GROUND · WRECKING BALL", "dozer": "BREAK GROUND · BULLDOZER", "dig": "DIG THE GARAGE",
	"crane": "RAISE THE DISTRICT", "turf": "GROW THE PARK · TURF", "trees": "GROW THE PARK · TREES", "paths": "GROW THE PARK · PATHS", "lap": "VICTORY LAP"}
const SITE_R := 75.0           # m from the gate: at the site (machine jobs start, crew scenes play)
const PARK_R := 170.0
const CREW_SHOW := ["knox_white", "ty_houck", "calin_owens", "mary_mcgowan", "steve_eager", "shannon_lavrine", "main_st_mike", "tima_belge"]
var content: Node
var hud: CanvasLayer
var fx: Node3D
var job: RefCounted
var job_id := ""
var job_task := ""
var free_run := {}             # the plaque's rebuild or a free-play build: {replay, tasks, state}
var _was_blocked := false
var _scene := ""               # a crew scene this node started and is waiting on
var _boarded := Vector2.INF    # where she was as the job began: in a machine she stays there, unless a journey takes her away
var _crew: Dictionary = {}     # id -> Node3D (friends watching the work)
var _crew_pending: Array = []
var _crew_spot := Vector2.INF
var _crew_face := Vector2.ZERO
var _cheer_t := 0.0
var _celebrated := ""
var _lap_ring: Node3D

func _ready():
	name = "DistrictFinale"
	process_physics_priority = 110
	hud = HUD.new(content.main if content else null)
	add_child(hud)
	fx = load("res://district/jobs/comic_fx.gd").new()  # pooled comic pops
	fx.name = "FinaleFX"
	add_child(fx)

# --- state -------------------------------------------------------------------------------------------------------
func district() -> Node:
	return content.main.get_node_or_null("District") if content and is_instance_valid(content.main) else null

func level() -> int:
	return DIFF.level(content.main)

func session() -> Node:
	return content.main.get_node_or_null("StoryCoop") if content and is_instance_valid(content.main) else null

func state() -> Dictionary:
	if not free_run.is_empty(): return free_run.state
	var d := district()
	return d.state() if d else {}

# The site summary the rules read (ids and positions from the district node).
func site() -> Dictionary:
	var d := district()
	if d == null: return {}
	d._ensure_site()
	var buildings := {}
	for b in d.data.buildings: buildings[str(b.id)] = str(b.stage)
	var counts := {}
	for p in d.data.park.paths: counts[str(p.id)] = p.nodes.size()
	return {"kiosks": d.kiosks, "olds": d.olds, "pole_groups": d.pole_groups, "patches": d.patches.map(func(p): return p.id),
		"zones": d.zones, "sections": d.data.garage.sections, "buildings": buildings, "lawns": d.data.park.lawns.map(func(l): return l.id),
		"trees": d.data.park.trees.size(), "paths": counts, "gate": gate()}

func gate() -> Vector2:
	var d := district()
	if d and d.view and d.view.gate_xz.is_finite(): return d.view.gate_xz
	return ROUTES.HOME

func current() -> Dictionary:
	if not free_run.is_empty():
		return {"task": str(free_run.tasks[0]), "step": {}, "free": true} if not free_run.tasks.is_empty() else {}
	if content == null or not content.data.has("quests") or not content.st().get("quests", {}).has(RULES.QUEST): return {}
	var sp: Dictionary = content.step(RULES.QUEST)
	if str(sp.get("type", "")) != RULES.STEP_TYPE: return {}
	return {"task": str(sp.get("task", "")), "step": sp, "index": int(content.st().quests[RULES.QUEST].step)}

func active() -> bool:
	return job != null

func free_active() -> bool:
	return not free_run.is_empty()

func machine_active() -> bool:
	return job != null and job.machine

# At the job right now. A job on foot (turf, trees, paths) waits at the site when she rides away from it.
func at_work() -> bool:
	return job != null and rider() != null and (job.machine or rider_xz().distance_to(gate()) < PARK_R)

func _available() -> bool:
	if content == null or not is_instance_valid(content.main) or content.get("_world_entities_ready") != true: return false
	if content.main.me() == null: return false
	if district() == null or not district()._ready_world: return false
	if preload("res://ui/input_guard.gd").competition_active(content.main): return false
	var coop := session()
	return not (coop and coop.guest())

func blocked() -> bool:
	if get_tree().paused: return true
	# On a journey she is held until the place is there. A scene or a machine that began now would keep her held for good.
	if content.main.get("travel_pending") == true or content.main.get("begin_pending") == true: return true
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

# --- the loop -----------------------------------------------------------------------------------------------------
func _physics_process(dt: float):
	var cuts: Node = content.main.get("cutscenes") if content and is_instance_valid(content.main) else null
	hud.visible = not (cuts and cuts.active())
	if not _available():
		_end_job(); hud.hide_all()
		return
	_watch_celebration()
	_pump_crew(dt)
	var cur := current()
	if cur.is_empty() or str(cur.task) in ["convoy", "lap"]:
		if _crew_spot.is_finite() or not _crew.is_empty(): crew_hide()
	if cur.is_empty():
		_end_job(); hud.show_meter("")
		_sync_lap()
		return
	if _lap_ring: _lap_ring.visible = false
	var next := _next_job(cur)
	var want: String = next[0]
	# a job whose last piece of work just saved finishes itself (its result, its stage) on its own next tick
	var finishing: bool = job != null and not job.finished and str(cur.task) in [job_task, "lap"] and RULES.TASKS.find(job_task) >= RULES.TASKS.find(str(next[1]))
	if not finishing and (want != job_id or str(next[1]) != job_task):
		_end_job()
		if want == "":
			_task_finished(cur)
			return
		if _ready_for(want, cur): _begin_job(want, str(next[1]))
	if job and job.machine and not blocked() and rider_xz().distance_to(_boarded) > 40.0:
		_end_job()   # she opened the map and left: the machine waits at the site with the work done so far, and she has her own view again
		if free_active(): _end_free()   # a rebuild for fun is simply over; the sign at the site starts the next one
	if job == null or not job.machine:
		if not _held_notes.is_empty() and not blocked(): release_notes()
	if job == null:
		hud.show_meter("")
		return
	var now_blocked := blocked()
	if job.machine: hold_notes()  # Greenville Notes wait for the next stop while you work a machine
	if now_blocked != _was_blocked: job.on_blocked(now_blocked)
	_was_blocked = now_blocked
	if not now_blocked: job.tick(dt)
	if job: hud.show_meter(job.readout() if not now_blocked else "")

# [job, task] the saved work calls for next (["", task] when the task is complete). Work an earlier act still owes
# (an inconsistent old save) comes first, so nothing is ever skipped.
func _next_job(cur: Dictionary) -> Array:
	var task: String = cur.task
	if task == "convoy": return ["convoy", task]
	if task == "lap": return ["lap" if not free_run.get("lap_done", false) else "", task]
	var s := site()
	for t in RULES.TASKS.slice(1, RULES.TASKS.find(task) + 1):
		if t == "park" and task != "park": continue
		for j in RULES.JOBS.get(t, []):
			if not RULES.job_done(j, state(), s, t): return [j, t]
	return ["", task]

# A job starts once its crew scene has played and the rider is where the work is.
func _ready_for(want: String, cur: Dictionary) -> bool:
	if blocked() or _scene != "": return false
	if want in ["convoy", "lap"]: return true
	var near := rider_xz().distance_to(gate()) < (PARK_R if want in ["turf", "trees", "paths"] else SITE_R)
	if not near: return false
	if cur.get("free", false): return true
	var scene := str(cur.step.get("scene", ""))
	var cs = content.main.get("cutscenes")
	if scene != "" and cs and cs.scenes.has(scene) and not cs.seen(scene):
		_play_scene(scene, cur.step)
		return false
	return true

func _play_scene(scene: String, sp: Dictionary):
	var cs = content.main.cutscenes
	var d := district()
	_scene = scene
	var amb := str(sp.get("ambience", ""))
	var audio := get_node_or_null("/root/Audio")
	var mus = audio.get("music") if audio else null
	var arbiter: bool = mus != null and mus.has_method("play") and mus.has_method("stop_story")
	if amb != "" and arbiter: mus.play(amb.get_file().get_basename(), {"priority": 50, "fade": 2.5})  # b37: AUDIO's one-track arbiter
	elif amb != "" and d: d.play_ambience(amb, float(sp.get("ambience_db", -15.0)))
	if d and d.has_method("stage_scene_rider"): d.stage_scene_rider()  # b38: the rider at the open site gate
	cs.play(scene, func():
		_scene = ""
		if arbiter: mus.stop_story(2.0)
		elif d: d.stop_ambience())

func _begin_job(want: String, task: String):
	job_id = want; job_task = task
	_boarded = rider_xz()
	job = JOB_SCRIPTS[want].new()
	job.setup(self, want, job_task, progress_state(want), state())
	var title: String = TITLES.get(want, want.to_upper())
	if want == "crane": title = "RAISE THE DISTRICT · " + ("CONFERENCE CENTER" if job_task == "raise_center" else "OFFICES AND HOMES")
	hud.show_card(title, 2.4)

func _end_job():
	if job: job.teardown()
	if job and is_instance_valid(hud): hud.clear_captions()
	job = null; job_id = ""; job_task = ""; _was_blocked = false
	if is_instance_valid(hud): hud.set_gauge("")

# Per-job saved progress inside the active quest (survives a reload, erased with the quest); scratch in a free run.
func progress_state(id: String) -> Dictionary:
	var key := id + ("_" + job_task if id == "crane" else "")
	if not free_run.is_empty():
		return free_run.get_or_add("progress", {}).get_or_add(key, {})
	var qs: Dictionary = content.st().quests[RULES.QUEST]
	if not qs.get("df") is Dictionary: qs.df = {}
	if not qs.df.get(key) is Dictionary: qs.df[key] = {}
	return qs.df[key]

# The save-level record: each job's result (kept after the quest).
func record() -> Dictionary:
	var s: Dictionary = content.st()
	if not s.get(RULES.SAVE_KEY) is Dictionary: s[RULES.SAVE_KEY] = {}
	var rec: Dictionary = s[RULES.SAVE_KEY]
	if not rec.get("results") is Dictionary: rec.results = {}
	return rec

func job_done(j: RefCounted, result: Dictionary):
	var key: String = j.job + ("_" + j.task if j.job == "crane" else "")
	if free_run.is_empty() or not free_run.get("replay", false):
		record().results[key] = result
	if j.job == "lap":
		free_run.lap_done = true
		record().lap = true
	var d := district()
	var s: Dictionary = state()
	if j.job in ["wreck", "dozer"]: s.clear_secs = float(s.get("clear_secs", 0.0)) + float(result.get("seconds", 0.0))
	if d and j.job != "convoy" and j.job != "lap":
		var stage := RULES.stage_for(s, site())
		if stage != "done": s.stage = stage
		commit_district(s)
		if j.job in ["dozer", "dig"]: d.refresh_world(s if free_active() else {})
		elif j.job == "crane" and s.stage == "park" and d.view: d.view.open_park_side()
	_end_job()
	if j.job == "convoy":
		_after_convoy()

func commit_district(s: Dictionary):
	var d := district()
	if d == null: return
	if free_run.get("replay", false): return  # a replay's scratch copy is only adopted at its end
	d.commit("")

# The step's jobs are all done: move the chapter on (the last act builds the district).
func _task_finished(cur: Dictionary):
	var task: String = cur.task
	if task == "park" or (cur.get("free", false) and free_run.tasks.size() == 1 and task != "lap"):
		_open_district()
	if cur.get("free", false):
		free_run.tasks.pop_front()
		if free_run.tasks.is_empty(): _end_free()
		return
	if task == "convoy": return
	var qs: Dictionary = content.st().quests[RULES.QUEST]
	var index := int(qs.step)
	content.advance(RULES.QUEST)
	_crew_spot = Vector2.INF
	if task == "park" and content.st().quests.has(RULES.QUEST):
		hud.show_card("THE DISTRICT IS BUILT", 2.6, PROPS.GOLD)
		hud.say("Knox", "Come find me for the ribbon. Bring everybody.", 4.0)
	elif content.st().quests.has(RULES.QUEST) and int(content.st().quests[RULES.QUEST].step) == index + 1:
		hud.show_card("NICE WORK", 1.2, PROPS.GOLD)

func _after_convoy():
	if content.st().quests.has(RULES.QUEST) and content.step(RULES.QUEST).get("task", "") == "convoy":
		content.advance(RULES.QUEST)
	_crew_spot = Vector2.INF

# The finished district: built, the hoarding down, the medal paid once per level (district.json meter.medals.bucks).
func _open_district():
	var d := district()
	if d == null: return
	var s: Dictionary = state()
	var summary: Dictionary = d._finish(s)
	var md: Dictionary = d.district_medal()
	var dd: Dictionary = d.state()
	var had := str(dd.get("best_medal", ""))
	var table: Dictionary = d.data.meter.medals.bucks
	var bucks := 0
	if d.medal_stars(str(md.medal)) > d.medal_stars(had):
		bucks = int(table.get(str(md.medal), 0)) - int(table.get(had, 0))
		dd.best_medal = str(md.medal)
		content.st().bucks = int(content.st().get("bucks", 0)) + bucks
		d.commit("")
	var medal := str(md.medal).to_upper()
	hud.show_card("%s DISTRICT MEDAL%s" % [medal, ("\n+%d Rabbit Bucks" % bucks) if bucks > 0 else ""], 3.2, PROPS.GOLD)
	sound("victory_chime")   # b95: a happy chime, never a fireworks bang
	var c: Vector2 = d.to_world_uv(Vector2(80, 60))
	PROPS.confetti(self, Vector3(c.x, d.gy(c) + 8.0, c.y), 120, 70.0)
	summary.medal = md

# --- free runs: the plaque's rebuild (a scratch copy; the better layout is kept) and a free-play build ----------------
func start_free(opts := {}) -> bool:
	var d := district()
	if d == null or job != null or not free_run.is_empty() or current().size() > 0: return false
	var replay: bool = bool(opts.get("replay", false)) or d.is_built()
	var s: Dictionary
	if replay:
		var real: Dictionary = d.state()
		s = {"v": 1, "stage": "clear", "done": {}, "dig": {}, "placed": {}, "paths": real.paths.duplicate(true), "stars": 0, "built": false, "clear_secs": 0.0}
		for k in real.done:  # the park stays as it is: the rebuild is the building acts
			var ks := str(k)
			if ks.begins_with("lawn") or ks.begins_with("tree_") or ks == "overlook": s.done[k] = true
		if real.has("drawn"): s.drawn = real.drawn.duplicate(true)
	else:
		s = d.state()
		s.started = true
	free_run = {"replay": replay, "state": s, "tasks": ["break_ground", "raise_center", "raise_homes"] + ([] if replay else ["park"])}
	d.refresh_world(s)
	return true

func _end_free():
	var d := district()
	free_run = {}
	_crew_spot = Vector2.INF
	if d: d.refresh_world()

# Leave a rebuild early (the district stays as it was).
func abort_free():
	_end_job()
	_end_free()

# --- hooks (content.gd, world_missions.gd, mission_briefing.gd) --------------------------------------------------------
func instruction() -> String:
	if job: return job.instruction()
	var cur := current()
	if cur.is_empty(): return ""
	if _scene != "": return "Meet the crew at the gate"
	return "Ride to the district site gate"

func marks() -> Array:
	var out: Array = job.marks() if job else []
	if job == null and not current().is_empty():
		out = [{"position": ground(gate()), "label": "District site", "near_action": "The crew is waiting"}]
	for m in out: m.xz = Vector2(m.position.x, m.position.z)
	return out

func guidance_progress() -> Dictionary:
	return {"visible": false}

# A machine job owns Use (and Jump) while it runs: nothing else in the world reacts to them.
func use(_p: Node3D) -> bool:
	return machine_active() and not blocked()

func prompt() -> String:
	return ""

static func help(task: String) -> String:
	var parts: Array = []
	for j in RULES.JOBS.get(task, []): parts.append(RULES.help(j))
	return "\n\n".join(parts)

# Greenville Notes (ui/lore_notes.gd) wait while a machine has the screen; they show once the work stops.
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
	if _held_notes.is_empty() or content == null or not is_instance_valid(content.main): return
	var guide = content.main.lifestyle.guide if content.main.get("lifestyle") else null
	var notes = guide.get("lore_notes") if guide else null
	if notes == null: return
	for entry in _held_notes: notes.show_note(entry, str(entry.get("heading", "GREENVILLE NOTE")))
	_held_notes.clear()

# --- shared helpers for jobs ---------------------------------------------------------------------------------------------
func rider() -> Node3D:
	return content.main.me()

func rider_xz() -> Vector2:
	var at: Vector3 = rider().global_position
	return Vector2(at.x, at.z)

func ground(xz: Vector2) -> Vector3:
	var d := district()
	return Vector3(xz.x, d.gy(xz), xz.y) if d else content.main.ground(xz)

func sound(event: String, at = null, db := 0.0, pitch := 1.0):
	var audio := get_node_or_null("/root/Audio")
	if audio == null: return
	if event.begins_with("demo_") and audio.has_method("sfx"): audio.sfx(event, at, db, pitch)
	else: audio.play_event(event, at, db, pitch)

func pop(at: Vector3, word: String, color: Color, size := 1.0):
	if is_instance_valid(fx): fx.pop(at, word, color, size)

func explode(at: Vector3, radius: float, color: Color):
	if is_instance_valid(fx): fx.explode(at, radius, color)

func npc_row(id: String) -> Dictionary:
	var row: Dictionary = content.data_npc(id).duplicate() if content.has_method("data_npc") else {}
	if row.is_empty(): row = {"id": id, "sex": "male", "age_band": "adult", "body_type": "average"}
	row.id = id
	return row

func npc_name(id: String) -> String:
	var full := str(content.npc(id).get("name", id))
	return full.get_slice(" ", full.get_slice_count(" ") - 1) if full.begins_with("Main St ") else full.get_slice(" ", 0)  # "Main St Mike" is Mike

# --- friends at the site: they watch the work, cheer each hit and stand in for the crew in the trucks -------------
func crew_watch(center: Vector2, face_to: Vector2):
	if _crew_spot.is_finite() and _crew_spot.distance_to(center) < 1.0: return
	_crew_spot = center; _crew_face = face_to
	var ids: Array = CREW_SHOW.filter(func(id): return content.npcs.has(id) or not content.data_npc(id).is_empty()) if content.has_method("data_npc") else CREW_SHOW
	for id in ids:
		if not _crew.has(id) and id not in _crew_pending: _crew_pending.append(id)
	_place_crew()

func crew_hide():
	_crew_spot = Vector2.INF
	for id in _crew:
		if is_instance_valid(_crew[id]): _crew[id].visible = false

func _place_crew():
	if not _crew_spot.is_finite(): return
	var ids: Array = _crew.keys()
	ids.sort_custom(func(a, b): return CREW_SHOW.find(a) < CREW_SHOW.find(b))
	var face := (_crew_face - _crew_spot).normalized() if _crew_face.distance_to(_crew_spot) > .1 else Vector2(0, -1)
	var side := face.orthogonal()
	for i in ids.size():
		var n: Node3D = _crew[ids[i]]
		if not is_instance_valid(n): continue
		var off := (float(i) - float(ids.size() - 1) * .5) * 1.7
		var at := _crew_spot + side * off - face * absf(off) * .18
		n.visible = true
		n.global_position = ground(at)
		n.rotation.y = atan2(-face.x, -face.y)

func _pump_crew(dt: float):
	_cheer_t = maxf(0.0, _cheer_t - dt)
	if _crew_pending.is_empty() or not _crew_spot.is_finite(): return
	var id: String = _crew_pending.pop_front()
	var node := Node3D.new(); node.name = "crew_" + id
	var body: Node3D = content.npc_body(npc_row(id))
	node.add_child(body)
	var lod = body.get_meta("lod1") if body.has_meta("lod1") else null
	if lod is Node3D: node.add_child(lod); body.remove_meta("lod1")
	PROPS.tag(node, npc_name(id), 2.3)
	add_child(node)
	_crew[id] = node
	content._clip(node, "idle")
	_place_crew()

func cheer(word := ""):
	for id in _crew:
		var n: Node3D = _crew[id]
		if is_instance_valid(n) and n.visible:
			content._clip(n, "wave")
	if _cheer_t <= 0.0:
		_cheer_t = 1.6
		get_tree().create_timer(1.6).timeout.connect(func():
			if not is_inside_tree() or not is_instance_valid(content): return
			for id in _crew:
				if is_instance_valid(_crew[id]): content._clip(_crew[id], "idle"))
	if word != "" and _crew_spot.is_finite():
		PROPS.pop_text(self, ground(_crew_spot) + Vector3.UP * 3.2, word, PROPS.GOLD, 80, .02, .6)

func crew_node(id: String) -> Node3D:
	var n = _crew.get(id)
	return n if is_instance_valid(n) else null

# --- the ribbon-cutting and the victory lap -------------------------------------------------------------------------
func _watch_celebration():
	var cuts: Node = content.main.get("cutscenes")
	var playing: String = str(cuts.playing) if cuts and cuts.active() else ""
	if playing == _celebrated or playing != "post:" + RULES.QUEST: return
	_celebrated = playing
	var d := district()
	var at: Vector3 = rider().global_position
	for k in 4:
		get_tree().create_timer(1.5 + k * 2.2).timeout.connect(func():
			if not is_inside_tree(): return
			var off := Vector3(cos(k * 1.9) * 9.0, 9.0 + k, sin(k * 1.9) * 9.0)
			PROPS.confetti(self, at + off, 90, 70.0)
			if k == 0: sound("victory_chime")   # b95: one chime with the first burst; the rest are silent (no fireworks bang)
		)

func lap_offered() -> bool:
	return content.story_complete() and not bool(record().get("lap", false)) and free_run.is_empty()

func _sync_lap():
	var show := lap_offered() and not blocked() and rider_xz().distance_to(gate()) < 140.0
	if show and _lap_ring == null:
		_lap_ring = Node3D.new(); _lap_ring.name = "VictoryLapGate"; add_child(_lap_ring)
		_lap_ring.add_child(PROPS.ring(RULES.LAP_GATE_R)); _lap_ring.add_child(PROPS.beacon())
		var label := PROPS.tag(_lap_ring, "Victory lap (optional)", 4.2)
		label.visibility_range_end = 300.0
	if _lap_ring:
		_lap_ring.visible = show
		if show:
			_lap_ring.global_position = ground(lap_start())
			if rider_xz().distance_to(lap_start()) < RULES.LAP_GATE_R and str(rider().mode) not in ["plane", "jetpack"]:
				free_run = {"replay": false, "state": state(), "tasks": ["lap"]}

func lap_start() -> Vector2:
	return gate() + (gate() - district().to_world_uv(Vector2(80, 60))).normalized() * 14.0

func _exit_tree():
	_end_job()
