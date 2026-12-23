extends SceneTree
# Release smoke suite (docs/TEST-SUITE.md). Boots main.tscn ONCE and runs fast assertion modules in-process.
# Run it through tools/smoke/run_smoke.sh (temp XDG_DATA_HOME, hard time caps, the reload process, the summary).
#   phase main   (default)  static modules, title / new-game UI, one world boot, then the in-world modules; writes the
#                           save fixtures for the reload phase and touches user://smoke_save_ready when they are done
#   phase reload            a FRESH process: Continue on slot 1, then slot 2 (written by the main phase)
# Options (after --):  --phase=main|reload  --only=a,b  --skip=a,b  --list  --break=<what>  (fault injection, see run_smoke.sh)
# Output: "SMOKE PASS|FAIL <module> ..." per module, "SMOKE RESULT ..." at the end; exit 0 only if every module passed.
# Read-only (docs/TESTING.md): writes only user:// (run_smoke.sh gives it a temp XDG_DATA_HOME).

const DIFF := preload("res://content/difficulty.gd")
const CAST := ["main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge", "knox_white", "cameron_campbell", "shanna_raines", "ty_houck", "calin_owens"]
const RETIRED := ["mira_sutton", "devon_pratt", "nell_calder", "kit_morales", "ellis_cho", "ravi_mercer", "june_bell", "coach_lena"]
const CHAIN := ["q_mike_pizza", "q_ty_trail_connections", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare", "q_knox_district"]
const HOP_RX := "(?i)up to 15|15 hops|15 jumps|15 in a row"
const FIXTURE := "user://smoke_fixture.json"
const EXPECT := "user://smoke_save_expected.json"
const READY_MARK := "user://smoke_save_ready"

# [name, script (or "" for built-in), budget seconds, phase]. Order matters: title_ui runs before the world exists,
# save_write runs right after the boot so run_smoke.sh can start the reload process in parallel; district runs before
# story (finishing Knox's chapter builds the district, which clears the site for good).
const MODULES := [
	["scripts", "mod_scripts.gd", 60, "main"],
	["content", "mod_content.gd", 30, "main"],
	["charts", "mod_charts.gd", 10, "main"],
	["feel", "mod_feel.gd", 10, "main"],
	["title_ui", "mod_title_ui.gd", 75, "main"],
	["boot", "", 200, "main"],
	["save_write", "mod_save_write.gd", 30, "main"],
	["district", "mod_district.gd", 45, "main"],
	["rhythm", "mod_rhythm.gd", 60, "main"],
	["ui_layout", "mod_ui_layout.gd", 45, "main"],
	["ux", "mod_ux.gd", 30, "main"],
	["let_go", "mod_let_go.gd", 45, "main"],
	["camtune", "mod_camtune.gd", 30, "main"],  # b40 CAMTUNE
	["difficulty", "mod_difficulty.gd", 60, "main"],
	["playtest", "mod_playtest.gd", 90, "main"],
	["cottage", "mod_cottage.gd", 90, "main"],
	["story", "mod_story.gd", 60, "main"],
	["zoo", "mod_zoo.gd", 30, "main"],
	["stream", "mod_stream.gd", 75, "main"],
	["geometry", "mod_geometry.gd", 60, "main"],  # b47 GEOMETRY: Main St building overlaps, hero skins, ground z-fights
	["save_reload", "mod_save_reload.gd", 280, "reload"],
]

class ErrLog extends Logger:
	var mutex := Mutex.new()
	var script_errors := 0
	var first := ""
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT: return
		mutex.lock()
		script_errors += 1
		if first == "": first = "%s (%s:%d %s)" % [rationale if rationale != "" else code, file, line, function]
		mutex.unlock()
	func _log_message(_message: String, _error: bool) -> void:
		pass
	func take() -> Array:
		mutex.lock()
		var r := [script_errors, first]
		first = ""
		mutex.unlock()
		return r

var dir := ""
var phase := "main"
var only: Array = []
var skip: Array = []
var brk := ""
var errlog := ErrLog.new()
var host: Node
var c   # host.content
var w   # host.World
var results: Array = []
# per-module counters
var cur := ""
var m_pass := 0
var m_fail := 0
var m_first := ""
var m_note := ""
var m_t0 := 0

func _initialize(): call_deferred("run")

func arg(name: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name): return a.get_slice("=", 1)
	return fallback

# ------------------------------------------------------------------------------------------------ helpers for modules
func check(ok: bool, label: String) -> bool:
	print("SMOKE.check %s %s +%.1fs: %s" % ["PASS" if ok else "FAIL", cur, (Time.get_ticks_msec() - m_t0) / 1000.0, label])
	if ok: m_pass += 1
	else:
		m_fail += 1
		if m_first == "": m_first = label
	return ok

# Fault injection (run_smoke.sh SMOKE_BREAK=a,b): modules corrupt one input in memory so the gate can be shown to fail.
func broke(what: String) -> bool:
	return what in brk.split(",")

func note(s: String):
	m_note = s
	print("SMOKE.note %s: %s" % [cur, s])

func frames(n := 2):
	for i in n: await process_frame

func settle(sec: float):
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0): await process_frame

func until(f: Callable, secs: float) -> bool:
	var t := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < t:
		if f.call(): return true
		await process_frame
	return f.call()

func raw(p: String):
	return JSON.parse_string(FileAccess.get_file_as_string(p))

func write_json(path: String, d):
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()

func list(a: Array, n := 8) -> String:
	return "" if a.is_empty() else " · " + "; ".join(a.slice(0, n).map(func(x): return str(x))) + (" (+%d)" % (a.size() - n) if a.size() > n else "")

func fresh_story_save():
	for k in ["done", "story_completed", "owned", "found", "flags", "cutscenes_seen"]: host.save[k] = []
	host.save.free_play = false
	host.save.quests = {}
	for k in ["mission_lore", "friendships", "difficulty", "place_tiers", "ear_gifts", "friends", "retired_friends", "home", "tracked_world_mission", "reedy_visit"]: host.save.erase(k)
	host.save.bucks = 0
	host.econ[1] = host.save
	c._repaired = {}
	c._paid_tier = {}

func finish_quest(id: String):
	if not host.save.quests.has(id): c.start_quest(id)
	var guard := 0
	while host.save.quests.has(id) and guard < 12:
		c.advance(id)
		guard += 1

func clear_ui():
	var ov = c.victory()
	ov.queue.clear()
	if ov.active(): ov.dismiss()
	host.lifestyle.director.queue.clear()
	if host.lifestyle.panel: host.lifestyle.close_panel()
	c.close_talk()

# Test double for the rabbit-ears node (counts grants without the real HUD / hop logic).
class Ears extends Node:
	var granted: Array = []
	var gifts: Array = []
	func _ready(): add_to_group("rabbit_ears")
	func grant(id: String):
		if id not in granted: granted.append(id)
	func gift(id: String):
		if id not in gifts: gifts.append(id)
	func count() -> int: return granted.size()
	func max_hops() -> int: return 1

var ears: Ears
func stub_ears() -> Ears:
	if ears == null or not is_instance_valid(ears):
		for e in get_nodes_in_group("rabbit_ears"): e.remove_from_group("rabbit_ears")
		ears = Ears.new()
		root.add_child(ears)
	ears.granted.clear()
	ears.gifts.clear()
	return ears

# ------------------------------------------------------------------------------------------------ the runner
func run():
	dir = (get_script() as Script).resource_path.get_base_dir()
	phase = arg("phase", "main")
	brk = arg("break", "")
	var o := arg("only", "")
	if o != "": only = Array(o.split(","))
	var s := arg("skip", "")
	if s != "": skip = Array(s.split(","))
	if "--list" in OS.get_cmdline_user_args():
		for m in MODULES: print("%-12s %4ds  %s" % [m[0], m[2], m[3]])
		quit(0)
		return
	OS.add_logger(errlog)
	var t_all := Time.get_ticks_msec()
	var boot_failed := false
	for m in MODULES:
		if m[3] != phase: continue
		var name: String = m[0]
		if not only.is_empty() and name not in only and not (name == "boot" and _needs_world()): continue
		if name in skip: continue
		if boot_failed and _after_boot(name):
			_record(name, false, 0.0, "skipped: the world boot failed")
			continue
		var ok := await _exec(name, m[1], float(m[2]))
		if name == "boot" and not ok: boot_failed = true
	var fails := results.filter(func(r): return not r.ok)
	print("SMOKE RESULT %s: %d modules, %d failed%s, %.1f s (phase %s)" % ["PASS" if fails.is_empty() and not results.is_empty() else "FAIL",
		results.size(), fails.size(), (" (" + ", ".join(fails.map(func(r): return r.name)) + ")") if not fails.is_empty() else "",
		(Time.get_ticks_msec() - t_all) / 1000.0, phase])
	OS.remove_logger(errlog)
	quit(0 if fails.is_empty() and not results.is_empty() else 1)

func _needs_world() -> bool:
	for n in only: if _after_boot(n): return true
	return false

func _after_boot(name: String) -> bool:
	var seen := false
	for m in MODULES:
		if m[0] == "boot": seen = true
		elif m[0] == name: return seen and m[3] == "main"
	return false

func _exec(name: String, file: String, budget: float) -> bool:
	cur = name
	m_pass = 0
	m_fail = 0
	m_first = ""
	m_note = ""
	print("SMOKE BEGIN %s (budget %d s)" % [name, int(budget)])
	var errs0: int = errlog.take()[0]
	var obj = null
	if file != "":
		var sc = load(dir.path_join(file))
		if not (sc is Script) or not sc.can_instantiate():
			_record(name, false, 0.0, "module %s does not compile" % file)
			return false
		obj = sc.new()
	var st := {"done": false}
	var t0 := Time.get_ticks_msec()
	m_t0 = t0
	_drive(obj, st)
	var deadline := t0 + int(budget * 1000.0)
	var err_at := -1
	var why := ""
	while not st.done:
		if Time.get_ticks_msec() > deadline:
			why = "TIMEOUT after %d s (module budget)" % int(budget)
			break
		if err_at < 0 and errlog.script_errors > errs0: err_at = Time.get_ticks_msec()
		if err_at >= 0 and Time.get_ticks_msec() - err_at > 3000:
			why = "aborted by a script error"
			break
		await process_frame
	var dt := (Time.get_ticks_msec() - t0) / 1000.0
	var e: Array = errlog.take()
	var n_err: int = e[0] - errs0
	var ok := why == "" and m_fail == 0 and n_err == 0 and m_pass > 0
	var detail := "%d checks" % (m_pass + m_fail)
	if m_fail > 0: detail += ", %d failed: %s" % [m_fail, m_first.left(300)]
	if n_err > 0: detail += ", %d script error(s): %s" % [n_err, str(e[1]).left(300)]
	if why != "": detail += ", " + why
	if m_pass + m_fail == 0 and why == "": detail += " (module asserted nothing)"
	if m_note != "": detail += " | " + m_note
	_record(name, ok, dt, detail)
	return ok

func _drive(obj, st: Dictionary):
	if obj == null: await _boot()
	else: await obj.run(self)
	st.done = true

func _record(name: String, ok: bool, dt: float, detail: String):
	results.append({"name": name, "ok": ok, "s": dt})
	print("SMOKE %s %-11s %6.1f s  %s" % ["PASS" if ok else "FAIL", name, dt, detail])

# The one world boot (main phase). Basic quality, offline, title hidden, a fixture save so autosaves never touch a slot.
func _boot():
	load("res://world/env.gd").save_quality("Basic")
	if has_meta("start_slot"): remove_meta("start_slot")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(2)
	var t0 := Time.get_ticks_msec()
	host._offline()  # builds the world synchronously (checks' path; the game builds async behind the loading still)
	await frames(2)
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	host.SAVE = FIXTURE
	host.lifestyle.director.set_process(false)
	var ev := root.get_node_or_null("Events")
	if ev:
		ev.active = []
		ev.set_process(false)
	var ok: bool = await until(func(): return host.world_ready and host.me() != null, 120.0)
	c = host.content
	w = host.get_node_or_null("World")
	check(ok and w != null and c != null, "main.tscn boots offline: world_ready, a rider, content (%.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if c: c.zones_enabled = false
	check(host.get_node_or_null("HUD") != null and host.lifestyle != null and host.world_missions != null and host.env != null, "HUD, lifestyle, world missions and the clock are up")
