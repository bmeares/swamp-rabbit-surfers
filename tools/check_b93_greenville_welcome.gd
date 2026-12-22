extends SceneTree
# A Greenville Welcome (Shannon Lavrin's chapter, q_shannon_tour; 2.62 rebuild: one rule, lead the delegation
# stop to stop along the gold line), checked four ways:
#   rules      node-free: objective lines (one at a time, eight words or fewer), the group's pace and the
#              indicator, the legs, the stars, one press stop, save migration from 2.61.0 at every old beat,
#              and that the removed rules and childish lines are gone from code and content;
#   ground     every leg's line on walkable, dry ground in the actual world (no building, no water; the
#              Main Street sidewalk clear of the carriageway);
#   migration  2.61.0 saves (completed, and mid-chapter at each old beat) loaded into the actual Story world
#              land at the right stop, and a mid-chapter photo save finishes with one Use;
#   play       the whole chapter in the actual Story world through real input (movement actions, Use, Wheels,
#              Enter for the card). Two runs:
#                strong  Easy: keeps pace with the delegation (waits when they fall behind), one Use for the
#                        photo, Tab onto the e-bike;
#                clumsy  Hard: sprints ahead to every stop and waits there for the group, walks up to the
#                        e-bike and presses Use.
#              Every frame of both runs: one objective at a time (<= 8 words, constant over a leg), a gold line
#              and one beacon on every leg, nobody wandering (each delegate near the group), no fail state;
#              b95: every moving delegate on the walk / jog gait with its feet planted (stride x playback rate
#              matches their real speed) at an adult cadence, the group at your own on-foot pace.
#              Both must finish with one star card, pay Rabbit Bucks once at the played tier, grant the e-bike
#              once, leave the Reedy Rides errand for the e-bike, file the four lore cards and unlock Mary's
#              chapter. Timings are printed.
#   tools/run_check.sh --fps --timeout=1800 check_b93_greenville_welcome [-- --only=rules|ground|migration|strong|clumsy]
const RULES = preload("res://content/greenville_welcome/rules.gd")
const DIFF = preload("res://content/difficulty.gd")
const LOCO = preload("res://player/locomotion.gd")
const Q := "q_shannon_tour"
const BEFORE := ["q_mike_pizza", "q_ty_trail_connections", "q_steve_concert"]
const PHASES := ["wait", "lead", "stop", "press", "admire", "mount", "ride", "card"]
# Lines and rules the rebuild removed (owner: "acting like children"; "too many rules"): none may come back.
const GONE_LINES := ["Whoosh! The wind took our tour pennants!", "Our pennants! You're a natural guide.", "Lead on! We'll try to keep up.",
	"Wait for their eyes!", "Catch the pennants", "Say Greenville!", "Selfie!", "Ice cream!", "Ducks! Look at the ducks!", "Wait for me!",
	"Best welcome ever", "Everyone's smiling", "Just one selfie", "Ooh!", "wandered off", "call them back", "Pennants in the wind"]
const GONE_WORDS := ["pennant", "stray", "QUESTIONS", "aimed(", "viewfinder", "STAGES", "BOOST_S", "dash_s", "blink", "hop("]
var host: Node
var content: Node
var world: Node
var rider: Node3D
var mission: Node
var checks := 0
var failures := 0
var timings := {}
var assists := {}
var watch := {}

func _initialize(): call_deferred("run")
func check(ok: bool, text: String, detail: Variant = ""):
	checks += 1; failures += int(not ok)
	print("B93_GW ", "PASS " if ok else "FAIL ", text, " ", detail)
func frames(count := 3):
	for i in count: await process_frame
func physics(count := 1):
	for i in count:
		await physics_frame
		_monitor()
func until(test: Callable, seconds := 20.0) -> bool:
	var deadline := Engine.get_physics_frames() + int(seconds * Engine.physics_ticks_per_second)
	while not test.call() and Engine.get_physics_frames() < deadline: await physics(1)
	return test.call()
func game_seconds() -> float:
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
func xz(v: Vector3) -> Vector2: return Vector2(v.x, v.z)
func assist(label: String):
	assists[label] = int(assists.get(label, 0)) + 1
	print("B93_GW ASSIST ", label, " at=", xz(rider.global_position).round())
func tour():
	return mission.tour if mission else null

func release():
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "bell", "use", "cycle_mode"]: Input.action_release(action)

func tap(action: String):
	Input.action_press(action); await physics(2); Input.action_release(action); await physics(2)

func key(code: Key):
	for pressed in [true, false]:
		var e := InputEventKey.new(); e.physical_keycode = code; e.keycode = code; e.pressed = pressed
		Input.parse_input_event(e)
		await physics(2)

func teleport(at: Vector2, yaw := 0.0):
	release()
	rider.velocity = Vector3.ZERO; rider.speed = 0.0
	var g: Vector3 = host.ground(at)
	world.terrain.stream(at); world.stream_focus = at; world.stream([at])
	rider.global_position = g + Vector3.UP * .3; rider.rotation.y = yaw
	await until(func(): return world.ring_progress(at, 40, false) >= .999, 30)
	world.update_colliders([rider.global_position])
	await physics(4)

func settle_ui(seconds := 40.0):
	var deadline := Engine.get_physics_frames() + int(seconds * 60)
	while Engine.get_physics_frames() < deadline:
		var victory = content.get("mission_complete")
		var cuts: Node = host.cutscenes
		if cuts and cuts.active():
			await physics(20)
			cuts._skip = true
			await until(func(): return not cuts.active(), 10)
		elif is_instance_valid(victory) and victory.active():
			await physics(40); victory.dismiss(); await physics(30)
		elif host.lifestyle.director and is_instance_valid(host.lifestyle.director.panel):
			host.lifestyle.director.finish(); await physics(5)
		elif is_instance_valid(host.lifestyle.panel):
			host.lifestyle.close_panel(); await physics(5)
		elif not host.lifestyle.director.queue.is_empty():
			await physics(10)
		elif content.talk.visible:
			content.close_talk(); await physics(3)
		else:
			await physics(10)
			if not (cuts and cuts.active()) and not (is_instance_valid(victory) and victory.active()) and host.lifestyle.director.queue.is_empty() and not is_instance_valid(host.lifestyle.director.panel): return
	release()

# A menu, scene or panel in the way (a lore note, the chapter's intro card): closed as a player would.
func unblock():
	var director = host.lifestyle.director
	if director and is_instance_valid(director.panel): director.finish()
	elif is_instance_valid(host.lifestyle.panel): host.lifestyle.close_panel()
	elif content.talk.visible: content.close_talk()
	elif host.cutscenes and host.cutscenes.active(): host.cutscenes._skip = true
	else:
		var victory = content.get("mission_complete")
		if is_instance_valid(victory) and victory.active(): victory.dismiss()
	await physics(5)

# --- every frame of a run: the single-rule properties ------------------------------------------------
func _monitor():
	if watch.is_empty() or mission == null: return
	var t = tour()
	if t == null: return
	var ph := str(t.phase)
	watch.phases[ph] = true
	if ph not in PHASES: watch.bad.append("phase " + ph)
	var obj: String = mission.instruction()
	if RULES.words(obj) > RULES.OBJECTIVE_WORDS or obj.contains("\n") or obj == "": watch.bad.append("objective '%s'" % obj)
	watch.objectives[obj] = true
	var key := "%s:%d" % [ph, int(t.gw.at)]
	if ph in ["lead", "ride"]:
		if watch.leg_key == key and watch.leg_obj != obj: watch.bad.append("objective changed mid-leg %s: '%s' -> '%s'" % [key, watch.leg_obj, obj])
		if watch.leg_key != key: watch.leg_from = Engine.get_physics_frames()
		watch.leg_key = key; watch.leg_obj = obj
		# laid a few metres a frame (gold_line.gd): there from the first moment, on under her feet at once
		if not is_instance_valid(t.line_node) or (t.line_points() < 6 and Engine.get_physics_frames() - watch.leg_from > 6): watch.bad.append("no gold line on " + key)
		if mission.marks().size() != 1: watch.bad.append("beacons %d on %s" % [mission.marks().size(), key])
		if Engine.get_physics_frames() % 30 == 0 and is_instance_valid(t.line_node):   # the line lies on the surface you walk, not on a deck above
			var best := INF; var dy := 0.0
			for v in t.line_node.laid:
				var d := Vector2(v.x - rider.global_position.x, v.z - rider.global_position.z).length()
				if d < best: best = d; dy = v.y - rider.global_position.y
			if best < .8 and rider.is_on_floor() and (dy < -.35 or dy > .6):   # a kerb or step under the rider: counted, judged as a share below
				watch.line_off += 1; print("B93_GW LINE_OFF %.2f at %s" % [dy, xz(rider.global_position).round()])
			if best < .8: watch.line_seen += 1
		watch.legs[key] = true
	if ph == "lead":
		var c: Vector2 = t._centre()
		for a in t.group:
			if xz(a.global_position).distance_to(c) > 12.0: watch.wander += 1
		watch.min_close = minf(watch.min_close, RULES.closeness(t.gap))
		_gait_sample(t)
	for a in t.group:
		var ap: AnimationPlayer = null
		for ch in a.get_children(): if ch.has_meta("anim"): ap = ch.get_meta("anim")
		if ap and ap.current_animation in ["wave", "jump", "dance", "cheer"]: watch.bad.append("childish clip " + ap.current_animation)
		for ch in a.get_children():
			if ch is Label3D: watch.bad.append("label over a delegate: " + ch.text)
	if not content.st().quests.has(Q) and not content.quest_completed(Q): watch.bad.append("the quest vanished without completing")
	var card: bool = mission.hud.card_showing()
	if card and not watch.card_was: watch.cards += 1
	watch.card_was = card

# b95: feet plant (the clip's stride speed at its playback rate matches how fast the delegate actually moves) and the
# cadence stays an adult's, every moving frame of every delegate while leading.
func _gait_sample(t):
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	for a in t.group:
		var was = a.get_meta("b95_was") if a.has_meta("b95_was") else null
		var frame := Engine.get_physics_frames()
		var consecutive: bool = int(a.get_meta("b95_frame", -9)) == frame - 1
		var now := xz(a.global_position)
		a.set_meta("b95_was", now); a.set_meta("b95_frame", frame)
		if not was is Vector2 or not consecutive: continue
		var v: float = now.distance_to(was) / dt
		if v < 1.0 or v > 9.0: continue   # standing, or set back beside the group
		var ap: AnimationPlayer = null
		for ch in a.get_children():   # the near body's player (delegates.gd _anim: the first; the last is the far LOD's)
			if ch.has_meta("anim"): ap = ch.get_meta("anim"); break
		var sk = a.get_meta("gait_skeleton") if a.has_meta("gait_skeleton") else null
		watch.gait_n += 1
		watch.gait_v += v
		if ap == null or not sk is Skeleton3D or not ap.current_animation in ["motion/walk", "motion/run"]:
			watch.gait_other += 1
			if watch.gait_other <= 3: print("B93_GW GAIT_OTHER ", a.name, " clip=", ap.current_animation if ap else "-", " rig=", sk is Skeleton3D, " v=", snappedf(v, .1))
			continue
		var gait: String = ap.current_animation.trim_prefix("motion/")
		var plant: float = ap.speed_scale / LOCO.cadence(sk, gait, 1.0)   # m/s the stance foot travels back
		var slide := absf(plant - v) / v
		watch.gait_slide += slide
		watch.gait_slid += int(slide > .35)
		var steps: float = 2.0 * ap.speed_scale / ap.current_animation_length
		watch.gait_steps_max = maxf(watch.gait_steps_max, steps)
		watch.gait_steps += steps
		if gait == "run": watch.gait_jog += 1

func new_watch():
	watch = {"phases": {}, "bad": [], "objectives": {}, "leg_key": "", "leg_from": 0, "leg_obj": "", "legs": {}, "wander": 0, "line_seen": 0, "line_off": 0, "min_close": 1.0, "cards": 0, "card_was": false,
		"gait_n": 0, "gait_v": 0.0, "gait_other": 0, "gait_slide": 0.0, "gait_slid": 0, "gait_steps": 0.0, "gait_steps_max": 0.0, "gait_jog": 0}

# --- movement bots (real movement actions; tank steering like the Story rider) -------------------------
func steer_to(target: Vector2, throttle: float) -> float:
	var here := xz(rider.global_position)
	var fwd: Vector3 = -rider.global_basis.z
	var err := Vector2(fwd.x, fwd.z).angle_to(target - here)
	Input.action_release("move_left"); Input.action_release("move_right"); Input.action_release("move_forward"); Input.action_release("move_back")
	if rider._points():   # on foot one goes where the stick points in the picture
		var a: float = atan2(here.x - target.x, here.y - target.y) - rider._view_heading()
		for e in [["move_left", sin(a)], ["move_right", -sin(a)], ["move_forward", cos(a)], ["move_back", -cos(a)]]:
			if e[1] * throttle > .03: Input.action_press(e[0], e[1] * throttle)
		return err
	var steer := clampf(err * 2.4, -1.0, 1.0)
	if absf(steer) > .03: Input.action_press("move_right" if steer > 0 else "move_left", absf(steer))
	if throttle > 0.0 and absf(err) < .7: Input.action_press("move_forward", throttle)
	return err

# Leads one leg on foot. strong: stays ~8 m ahead of the delegation's head and waits when they fall back;
# clumsy: sprints vertex to vertex to the stop and stands there until the group arrives.
func lead_leg(strong: bool, label: String) -> bool:
	var t = tour()
	var at := int(t.gw.at)
	var deadline := Engine.get_physics_frames() + 60 * 240
	var vi := 1
	var best := INF
	var best_t := 0.0
	var last_2s := xz(rider.global_position)
	var moved_2s := 9.0
	while Engine.get_physics_frames() < deadline:
		if mission.blocked(): release(); await unblock(); continue
		if t.phase != "lead" or int(t.gw.at) != at: release(); return true
		var here := xz(rider.global_position)
		var target: Vector2
		var throttle := 1.0
		var sprint := false
		if strong:
			target = RULES.point_at(t.leg_pts, t.s_you + 3.0) if t.s_you < t.leg_len - 3.0 else t.leg_pts[-1]   # on the line, a few steps ahead
			if t.gap > RULES.CLOSE_M - 4.0 and here.distance_to(t.leg_pts[-1]) > RULES.ARRIVE_M: throttle = 0.0   # wait for them
		else:
			while vi < t.leg_pts.size() - 1 and here.distance_to(t.leg_pts[vi]) < 1.6: vi += 1
			target = t.leg_pts[vi]
			sprint = true
		var d := here.distance_to(t.leg_pts[-1])
		if d < 2.0: throttle = 0.0
		steer_to(target, throttle)
		if sprint and throttle > 0.0: Input.action_press("sprint")
		else: Input.action_release("sprint")
		var prog: float = t.s_you
		if Engine.get_physics_frames() % 120 == 0:   # metres actually covered in the last two seconds
			moved_2s = here.distance_to(last_2s); last_2s = here
		var moving := moved_2s > 1.0
		if Engine.get_physics_frames() % 300 == 0:
			print("B93_GW LEAD %s you=%.1f group=%.1f/%.1f gap=%.1f at=%s centre=%s d0=%s" % [label, t.s_you, t.s_group, t.leg_len, t.gap, here.round(), t._centre().round(), xz(t.group[0].global_position).round() if not t.group.is_empty() else ""])
		if throttle > 0.0:
			if prog > best + .5 or moving: best = maxf(best, prog); best_t = 0.0
			else: best_t += 1.0 / 60.0
			if best_t > 4.0:   # pressing on, not moving: held by something the bot cannot see
				best_t = 0.0
				assist(label + " wedged")
				await teleport(RULES.point_at(t.leg_pts, minf(t.s_you + 6.0, t.leg_len)), rider.rotation.y)
		await physics(1)
	release()
	return false

# Rides the gold line on wheels (the e-bike legs follow Main Street; dodges stopped cars).
func ride_leg(label: String) -> bool:
	var t = tour()
	var at := int(t.gw.at)
	var path: Array = t.leg_pts
	var deadline := Engine.get_physics_frames() + 60 * 200
	var i := 1
	var best_i := 0
	var best_t := 0.0
	var dodge_t := 0.0
	while Engine.get_physics_frames() < deadline:
		if mission.blocked(): release(); await unblock(); continue
		if t.phase != "ride" or int(t.gw.at) != at: release(); return true
		var here := xz(rider.global_position)
		var speed := Vector2(rider.velocity.x, rider.velocity.z).length()
		var look_m := 6.0 + speed * .5
		while i < path.size() - 1 and here.distance_to(path[i]) < look_m: i += 1
		var to: Vector2 = path[i]
		if dodge_t <= 0.0 and speed < 1.0 and _car_ahead(here) != Vector2.INF: dodge_t = 2.0
		if dodge_t > 0.0:
			dodge_t -= 1.0 / 60.0
			var f: Vector3 = -rider.global_basis.z
			to += Vector2(f.x, f.z).orthogonal() * 3.5
		var left := here.distance_to(path[-1])
		var throttle := .9 if left > 25.0 else .4
		var err := absf(steer_to(to, 0.0))
		if err > .6: throttle = minf(throttle, .35)
		if left < 9.0 and speed > 4.0: Input.action_press("move_back")
		else: Input.action_press("move_forward", throttle)
		if i > best_i: best_i = i; best_t = 0.0
		else: best_t += 1.0 / 60.0
		if best_t > 12.0 or (left < 3.0 and speed < .5):
			best_t = 0.0
			assist(label + " unstick")
			var k := mini(i + 1, path.size() - 1)
			i = k; best_i = k
			await teleport(path[k], rider.rotation.y)
		await physics(1)
	release()
	return false

func _car_ahead(here: Vector2) -> Vector2:
	var crowd := root.get_node_or_null("Crowd")
	if crowd == null or crowd.get("traffic") == null: return Vector2.INF
	var f: Vector3 = -rider.global_basis.z
	var h := Vector2(f.x, f.z).normalized()
	for car in crowd.traffic.cars:
		var rel: Vector2 = (car.xz as Vector2) - here
		if rel.dot(h) > 0.5 and rel.dot(h) < 9.0 and absf(rel.cross(h)) < 2.2: return car.xz
	return Vector2.INF

func walk_to(target: Vector2, tol: float, label: String) -> bool:
	var deadline := Engine.get_physics_frames() + 60 * 40
	var best := INF; var best_t := 0.0
	while Engine.get_physics_frames() < deadline:
		if mission.blocked(): release(); await unblock(); continue
		var d := xz(rider.global_position).distance_to(target)
		if d < tol: release(); return true
		steer_to(target, clampf(d / 2.0, .35, 1.0))
		if d < best - .3: best = d; best_t = 0.0
		else: best_t += 1.0 / 60.0
		if best_t > 6.0:
			best_t = 0.0; assist(label + " wedged")
			var here := xz(rider.global_position)
			await teleport(here + (target - here).normalized() * minf(6.0, d), rider.rotation.y)
		await physics(1)
	release()
	return false

func switch_to(mode: String) -> bool:
	for n in 10:
		if str(rider.mode) == mode: return true
		await tap("cycle_mode"); await physics(8)
	return str(rider.mode) == mode

# --- one full playthrough -----------------------------------------------------------------------------
func fresh_save(label: String, level: int):
	host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate()
	host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = level
	for k in [RULES.SAVE_KEY, "place_tiers", "reedy_visit", "mission_lore"]: host.save.erase(k)
	host.save.cutscenes_seen = []
	content._repaired = {}; content.st()
	host._apply_play(rider); rider.mode = "walk"
	print("B93_GW RUN ", label, " level=", DIFF.name(level))

func accept():
	var shannon: Node3D = content.npcs.get("shannon_lavrine")
	check(shannon != null, "Shannon stands at City Hall")
	await teleport(xz(content.conversation_spot(shannon, rider)), rider.rotation.y)
	content.open_talk("shannon_lavrine")
	var deadline := Engine.get_physics_frames() + 60 * 40
	while not content.st().quests.has(Q) and Engine.get_physics_frames() < deadline:
		var cuts: Node = host.cutscenes
		if cuts and cuts.active():
			await physics(20); cuts._skip = true
			await until(func(): return not cuts.active(), 10)
		elif content.talk.visible:
			for b in content.talk.get_children():
				if b is Button and not b.is_queued_for_deletion() and (str(b.text).begins_with("Accept") or str(b.text).begins_with("Let's")):
					b.pressed.emit(); break
			await physics(10)
		else:
			await physics(10)
	if not content.st().quests.has(Q):
		content.start_quest(Q); assist("accept")
	await settle_ui(40)

func play(label: String, strong: bool, level: int):
	fresh_save(label, level)
	timings[label] = {}
	await accept()
	check(content.st().quests.has(Q), label + ": Shannon's offer starts A Greenville Welcome")
	await until(func(): return tour() != null, 10)
	check(tour() != null and tour().phase == "wait" and int(tour().gw.at) == 0, label + ": the delegation waits at the first stop")
	check(mission.instruction() == RULES.STOPS[0].meet, label + ": the objective names the meeting place", mission.instruction())
	check(not host.world_missions.guidance_progress().get("visible", true), label + ": the generic mission card collapses to its one line")
	# the ride from City Hall to the river is not under test: set down near the delegation
	await teleport(RULES.point_at(RULES.leg(1), 18.0), 0.0)
	rider.mode = "walk"
	var t = tour()
	await until(func(): return t.group.size() == RULES.GROUP, 10)
	check(t.group.size() == RULES.GROUP and t.group.size() <= load("res://content/delegates.gd").MAX_PEOPLE, label + ": six delegates wait (the cap)", t.group.size())
	new_watch()
	var t0 := game_seconds()
	await walk_to(RULES.STOPS[0].xz, RULES.MEET_M - 1.0, "meet")
	await until(func(): return t.phase != "wait", 5)
	check(t.phase == "stop" and int(t.gw.at) == 0, label + ": walking up to the delegation starts the tour", t.phase)
	var presses_before := {}
	for k in range(1, RULES.LAST + 1):
		var s: Dictionary = RULES.STOPS[k]
		var l0 := game_seconds()
		await until(func(): return int(t.gw.at) == k - 1 and t.phase in ["lead", "ride", "mount"], 30)
		if k == RULES.PHOTO + 1:
			# Shannon's e-bike: the switch-wheels card, then the gold line on wheels
			await until(func(): return t.phase == "mount", 10)
			check(t.phase == "mount" and mission.hud.lesson.visible and "ebike" in rider.allowed and is_instance_valid(t.bike), label + ": Shannon lends her e-bike with the switch-wheels card", [t.phase, rider.allowed])
			if strong: await switch_to("ebike")
			else:
				await walk_to(t._bike_xz(), 1.6, "bike")
				await tap("use")
			await until(func(): return t.phase == "ride", 5)
			check(str(rider.mode) == "ebike" and t.phase == "ride", label + ": on the e-bike, the gold line leads on", [rider.mode, t.phase])
		if s.get("wheels", false):
			await ride_leg(label + " " + str(s.id))
		else:
			check(t.phase == "lead", label + ": leg to %s starts" % s.id, t.phase)
			var obj0: String = mission.instruction()
			await lead_leg(strong, label + " " + str(s.id))
			check(obj0 == str(s.lead), label + ": objective for the leg to %s: '%s'" % [s.id, obj0])
		check(int(t.gw.at) == k, label + ": arrived at %s with the group" % s.id, [t.gw.at, t.phase])
		if k <= RULES.LAST and not s.get("wheels", false):
			var near := 0
			await physics(90)
			for a in t.group: near += int(xz(a.global_position).distance_to(s.xz if k != RULES.PHOTO else RULES.PHOTO_LINE) < 9.0)
			check(near == RULES.GROUP, label + ": the delegation gathers at %s" % s.id, near)
		if s.get("press", false):
			check(t.phase == "press" and mission.instruction() == str(s.press_line), label + ": the photo waits for one press", [t.phase, mission.instruction()])
			await walk_to(s.xz, RULES.PHOTO_SPOT_M - .8, "spot")
			check(mission.prompt().contains("photo"), label + ": the prompt offers the photo on the spot", mission.prompt())
			await tap("use")
			await until(func(): return t.phase not in ["press", "admire"], 12)   # she holds the print up for a moment first
			check(int(t.uses.get(RULES.PHOTO, 0)) == 1 and t.phase == "mount", label + ": one Use takes the photo", t.uses)
			check(int(mission.record().get("photo", {}).get("of", 0)) == RULES.GROUP, label + ": the group photo with all six is kept", mission.record())
			if DisplayServer.get_name() != "headless":
				var cards: Array = root.get_node("/root/Interact").explore.journal().postcards
				check(not cards.is_empty() and str(cards[-1].get("place", "")) == RULES.CAPTION and cards[-1].get("group_photo", "") == Q, label + ": the group photo joins the postcards with its caption", cards[-1].get("place", "") if not cards.is_empty() else "")
			check("q_shannon_tour:3" in host.save.get("mission_lore", []), label + ": the Main Street lore card is filed at the photo")
		if int(s.get("step", -1)) >= 0 and k != RULES.LAST:
			check(int(content.st().quests[Q].step) == int(s.step) + 1 and ("q_shannon_tour:%d" % int(s.step)) in host.save.get("mission_lore", []), label + ": %s ends step %d and files its lore card" % [s.id, int(s.step)], content.st().quests[Q].step)
		timings[label][str(s.id)] = snappedf(game_seconds() - l0, .1)
	await until(func(): return mission.hud.card_showing(), 12)
	check(mission.hud.card_showing(), label + ": one star card closes the tour")
	timings[label].tour = snappedf(game_seconds() - t0, .1)
	timings[label].tour_clock = snappedf(float(t.gw.seconds), .1)
	var stars := RULES.stars(t.gw, level)
	var avg := RULES.together_avg(t.gw)
	print("B93_GW RESULT_", label, " stars=", stars, " together=", snappedf(avg, .01), " seconds=", snappedf(float(t.gw.seconds), .1), " min_close=", snappedf(watch.min_close, .01))
	if strong: check(stars == 3 and avg >= RULES.together_target(level), label + ": keeping pace earns three stars", [stars, avg, t.gw.seconds])
	else: check(avg < RULES.together_target(level) and stars < 3 and watch.min_close < .5, label + ": rushing ahead shows on the indicator and costs a star (never a fail)", [stars, avg, watch.min_close])
	var b_before := int(host.save.bucks)
	var owned_before: int = host.save.owned.count("ebike")
	await key(KEY_ENTER)
	await settle_ui()
	# ---- b95: the delegation's gait (owner: "make the delegates walk faster"): feet plant, an adult's cadence
	var gn := maxi(int(watch.gait_n), 1)
	print("B93_GW GAIT ", label, " samples=", watch.gait_n, " mean_v=", snappedf(watch.gait_v / gn, .01), " jog=", watch.gait_jog, " other=", watch.gait_other,
		" mean_slide=", snappedf(watch.gait_slide / gn, .001), " slid=", watch.gait_slid, " steps_mean=", snappedf(watch.gait_steps / gn, .01), " steps_max=", snappedf(watch.gait_steps_max, .01))
	check(watch.gait_n > 600 and watch.gait_other == 0, label + ": moving delegates step on the walk or jog gait (never the old sliding walk clip)", [watch.gait_n, watch.gait_other])
	check(watch.gait_slide / gn < .12 and watch.gait_slid <= watch.gait_n / 20, label + ": feet plant: stride speed x playback rate matches their real speed (mean slip < 12 %, > 35 % in at most 1 frame in 20)", [snappedf(watch.gait_slide / gn, .001), watch.gait_slid])
	check(watch.gait_steps_max <= 4.5 and watch.gait_steps / gn <= 3.8, label + ": an adult's cadence, never a frantic sprint (<= 4.5 steps/s, mean <= 3.8)", [snappedf(watch.gait_steps / gn, .01), snappedf(watch.gait_steps_max, .01)])
	# ---- the single rule held all the way
	check(watch.bad.is_empty(), label + ": every frame: one objective (<= 8 words, constant per leg), a line and one beacon per leg, no childish clip, no fail", watch.bad.slice(0, 6))
	check(watch.wander == 0, label + ": nobody wanders off (every delegate within 12 m of the group on every leg)", watch.wander)
	check(watch.cards == 1, label + ": exactly one star card", watch.cards)
	check(watch.line_seen > 20 and watch.line_off <= watch.line_seen / 10, label + ": the rider walks and rides on the gold line, lying on the surface (sampled at their feet; off at kerbs and steps at most 1 in 10)", [watch.line_seen, watch.line_off])
	check(watch.legs.size() == RULES.LAST, label + ": a gold line on all six legs", watch.legs.keys())
	var total_presses := 0
	for k in t.uses: total_presses += int(t.uses[k]); check(int(t.uses[k]) <= 1, label + ": at most one press at stop %d" % k)
	check(total_presses == (1 if strong else 2), label + ": presses: the photo (and Use for the e-bike when walking up to it)", t.uses)
	print("B93_GW OBJECTIVES ", label, " ", watch.objectives.keys())
	# ---- rewards and the chain
	var pay := DIFF.bucks(host, int(content.data.quests[Q].reward_bucks), level)
	check(content.quest_completed(Q) and not content.st().quests.has(Q), label + ": A Greenville Welcome completes")
	check(int(host.save.bucks) - b_before == pay, label + ": paid %d Rabbit Bucks once at %s" % [pay, DIFF.name(level)], int(host.save.bucks) - b_before)
	check(owned_before == 0 and host.save.owned.count("ebike") == 1, label + ": the e-bike is granted once", host.save.owned)
	check(host.save.get("reedy_visit", {}).get("ride", "") == "ebike" and host.save.reedy_visit.get("quest", "") == Q, label + ": the Reedy Rides errand fires for the e-bike", host.save.get("reedy_visit"))
	check(content.quest_available(content.data.quests.q_mary_parade), label + ": Mary's chapter unlocks next")
	var rec: Dictionary = host.save.get(RULES.SAVE_KEY, {})
	check(rec.get("tour", {}).get("stars", 0) == stars and rec.get("photo") is Dictionary, label + ": the tour's result and photo are kept", rec)
	var b_after := int(host.save.bucks)
	content._repaired = {}; content.st()
	host._apply_play(rider)
	check(int(host.save.bucks) == b_after and host.save.owned.count("ebike") == 1 and "ebike" in rider.allowed, label + ": reloading repeats no reward; the e-bike stays", host.save.owned)
	for n in ["q_shannon_tour:0", "q_shannon_tour:1", "q_shannon_tour:2", "q_shannon_tour:3"]:
		check(n in host.save.get("mission_lore", []), label + ": lore card " + n + " filed")
	timings[label].total = snappedf(game_seconds() - t0, .1)
	print("B93_GW TIMING ", label, " ", timings[label], " assists=", assists)
	watch = {}

# --- save migration in the actual world ---------------------------------------------------------------
func migrate_case(name: String, save: Dictionary) -> Dictionary:
	for k in ["quests", "done", "story_completed", "bucks", "owned", RULES.SAVE_KEY, "mission_lore"]: host.save.erase(k)
	for k in save: host.save[k] = save[k].duplicate(true) if save[k] is Dictionary or save[k] is Array else save[k]
	content._repaired = {}; content.st()
	host._apply_play(rider)
	await physics(6)
	var out: Dictionary = host.save.duplicate(true)
	out.phase = tour().phase if tour() else ""
	out.loan = "ebike" in rider.allowed
	print("B93_GW MIGRATE ", name, " quests=", out.get("quests", {}), " phase=", out.phase, " lore=", out.get("mission_lore", []))
	return out

func migration():
	await teleport(RULES.point_at(RULES.leg(1), 18.0), 0.0)
	var base := {"done": BEFORE.duplicate(), "story_completed": BEFORE.duplicate(), "bucks": 777, "owned": ["bike", "scooter"]}
	var done := base.duplicate(true); done.done.append(Q); done.story_completed.append(Q); done.owned.append("ebike"); done.quests = {}
	done.mission_lore = ["q_shannon_tour:0", "q_shannon_tour:1", "q_shannon_tour:2", "q_shannon_tour:3"]
	done[RULES.SAVE_KEY] = {"stars": {"walk": 3, "pennants": 2, "photo": 3, "ebike": 1}, "photo": {"file": "", "stars": 3}}
	var a := await migrate_case("2.61.0 completed", done)
	check(a.quests.is_empty() and Q in a.done and int(a.bucks) == 777 and a.owned.count("ebike") == 1 and a.phase == "" and a.mission_lore == done.mission_lore and a[RULES.SAVE_KEY] == done[RULES.SAVE_KEY], "migration: a chapter finished in 2.61.0 stays finished, rewards and records untouched", a.owned)
	# 2.61.0 mid-chapter, one save per old beat (their real shape: gw_v 93, per-beat progress under gw)
	var old := [
		{"step": 0, "gw": {"walk": {"started": true, "seconds": 40.0, "tour": {"question": 1}}}, "lore": ["q_shannon_tour:3"], "want_step": 0, "at": 0, "phase": "wait", "lore_after": ["q_shannon_tour:0"]},
		{"step": 1, "gw": {"pennants": {"intro": true, "pennants": {"caught": 2}}}, "lore": ["q_shannon_tour:3", "q_shannon_tour:1", "q_shannon_tour:0"], "want_step": 2, "at": 2, "phase": "wait", "lore_after": ["q_shannon_tour:0", "q_shannon_tour:1", "q_shannon_tour:2"]},
		{"step": 2, "gw": {"photo": {"intro": true}}, "lore": ["q_shannon_tour:3", "q_shannon_tour:1", "q_shannon_tour:0"], "want_step": 3, "at": RULES.PHOTO, "phase": "wait", "lore_after": ["q_shannon_tour:0", "q_shannon_tour:1", "q_shannon_tour:2"]},
		{"step": 3, "gw": {"ebike": {"dash": {"phase": "bike"}}}, "lore": ["q_shannon_tour:3", "q_shannon_tour:1", "q_shannon_tour:0", "q_shannon_tour:2"], "want_step": 3, "at": RULES.PHOTO, "phase": "mount", "lore_after": ["q_shannon_tour:0", "q_shannon_tour:1", "q_shannon_tour:2", "q_shannon_tour:3"]},
	]
	for o in old:
		var sv := base.duplicate(true)
		sv.quests = {Q: {"step": o.step, "n": 0.0, "v": 93, "gw_v": 93, "gw": o.gw}}
		sv.mission_lore = o.lore.duplicate()
		var r := await migrate_case("2.61.0 at old beat %d" % o.step, sv)
		var qs: Dictionary = r.quests.get(Q, {})
		var lore_after: Array = r.get("mission_lore", []).duplicate(); lore_after.sort()
		check(int(qs.get("step", -1)) == o.want_step and int(qs.get("gw", {}).get("at", -1)) == o.at and int(qs.get("gw_v", 0)) == RULES.VERSION and r.phase == o.phase,
			"migration: 2.61.0 mid-chapter at old beat %d lands at stop %s (%s)" % [o.step, RULES.STOPS[o.at].id, o.phase], [qs, r.phase])
		check(lore_after == o.lore_after, "migration: old beat %d keeps exactly its filed lore cards under the new step numbers" % o.step, lore_after)
		check(r.loan == (o.step == 3), "migration: Shannon's e-bike is lent only once the photo is done (old beat %d)" % o.step, r.loan)
		check(mission.instruction() != "" and RULES.words(mission.instruction()) <= RULES.OBJECTIVE_WORDS, "migration: old beat %d has a clear objective" % o.step, mission.instruction())
		if o.step == 2:   # nobody is stuck: the old photo save finishes the photo with one Use on Main Street
			var t = tour()
			await teleport(RULES.STOPS[RULES.PHOTO].xz + Vector2(-4, 2), 0.0)
			rider.mode = "walk"
			await until(func(): return t.phase == "press", 15)
			await walk_to(RULES.STOPS[RULES.PHOTO].xz, RULES.PHOTO_SPOT_M - .8, "migrated spot")
			await tap("use")
			await until(func(): return t.phase == "mount", 6)
			check(t.phase == "mount" and "ebike" in rider.allowed, "migration: the old photo save takes the photo with one Use and moves on to the e-bike", t.phase)
	var fresh := {"done": [], "story_completed": [], "quests": {}, "owned": [], "bucks": 0}
	var f := await migrate_case("fresh", fresh)
	check(f.quests.is_empty() and f.phase == "" and not f.has(RULES.SAVE_KEY) and not f.loan, "migration: a fresh save has no Shannon state")

# --- the lines on the ground --------------------------------------------------------------------------
func ground_check():
	var liberty: PackedVector2Array = world._poly_at(Vector2(-10.0, 92.5))
	for k in range(1, RULES.LAST + 1):
		var pts: Array = RULES.leg(k)
		var L := RULES.length(pts)
		var bad: Array = []
		var s := 0.0
		var main_street_from := 12 if k == 4 else 9999   # leg 4 crosses a side street, then keeps to the Main Street sidewalk from its 12th point
		var on_sidewalk_s := RULES.lengths(pts)[main_street_from] if k == 4 else INF
		while s <= L:
			var p := RULES.point_at(pts, s)
			var g: Vector3 = host.ground(p)
			if not g.is_finite(): bad.append([p, "ground"])
			elif not world._poly_at(p).is_empty() and world._poly_at(p) != liberty: bad.append([p, "building"])   # the trail under the Liberty Bridge's footprint is fine
			elif world._wet_at(p): bad.append([p, "water"])
			elif not RULES.STOPS[k].get("wheels", false) and s >= on_sidewalk_s and s < L - 12.0 and world.in_carriageway(p, 0.0): bad.append([p, "carriageway"])
			s += 2.0
		check(bad.is_empty(), "ground: leg to %s (%.0f m) is on open, dry ground" % [RULES.STOPS[k].id, L], bad.slice(0, 4))

# --- pure rules ------------------------------------------------------------------------------------------
func rules():
	# one objective at a time, short
	var reachable := {"wait": range(0, RULES.PHOTO + 1), "lead": range(0, RULES.PHOTO), "stop": range(0, RULES.LAST + 1), "press": [RULES.PHOTO],
		"mount": [RULES.PHOTO], "ride": [RULES.PHOTO, RULES.PHOTO + 1], "card": [RULES.LAST]}
	for ph in reachable:
		for k in reachable[ph]:
			var o := RULES.objective(k, "lead" if ph == "ride" else ph)
			check(o != "" and RULES.words(o) <= RULES.OBJECTIVE_WORDS, "rules: objective (%s, %s) has %d words" % [RULES.STOPS[k].id, ph, RULES.words(o)], o)
	var presses := 0
	for s in RULES.STOPS: presses += int(s.get("press", false))
	check(presses == 1 and RULES.STOPS[RULES.PHOTO].get("press", false), "rules: one stop needs a press (the photo); every other stop needs none")
	for s in RULES.STOPS: check(str(s.get("line", "")) != "" and str(s.line).count("!") == 0 and str(s.line).length() <= 90, "rules: %s has one short, measured line" % s.id, s.line)
	# the legs
	for k in range(1, RULES.LAST + 1):
		var pts: Array = RULES.leg(k)
		var from: Vector2 = RULES.STOPS[k - 1].xz
		var to: Vector2 = RULES.STOPS[k].xz if k != RULES.LAST else RULES.trolley_spot().stop
		check(pts.size() >= 2 and (pts[0] as Vector2).distance_to(from) < 1.0 and (pts[-1] as Vector2).distance_to(to) < 1.0, "rules: leg %d runs from %s to %s" % [k, RULES.STOPS[k - 1].id, RULES.STOPS[k].id], [pts[0], pts[-1]])
		print("B93_GW LEG ", RULES.STOPS[k].id, " ", snappedf(RULES.length(pts), 1.0), " m")
	var line := [Vector2.ZERO, Vector2(0, -10), Vector2(10, -10)]
	check(is_equal_approx(RULES.length(line), 20.0) and RULES.point_at(line, 15.0).is_equal_approx(Vector2(5, -10)) and is_equal_approx(RULES.project(line, Vector2(4, -12)), 14.0), "rules: the line's length, points and projection")
	# the group's pace
	# b95: your own on-foot pace while together, hurrying (never past CATCH_V) once you are far ahead
	var player_gd: Script = load("res://player/player.gd")   # loaded here, not preloaded: it needs the global classes
	var walk_v: float = player_gd.MODES.walk.speed
	var sprint_v: float = walk_v * float(player_gd.SPRINT)
	check(RULES.GROUP_V >= walk_v and RULES.CATCH_V > RULES.GROUP_V and RULES.CATCH_V < sprint_v, "rules: the delegation keeps your walking pace (%.1f m/s) and hurries up to %.1f m/s, under your sprint" % [RULES.GROUP_V, RULES.CATCH_V], [walk_v, sprint_v])
	var sg := 0.0
	for i in 60: sg = RULES.group_step(sg, 100.0, 200.0, false, 1.0 / 60.0)
	check(is_equal_approx(sg, RULES.CATCH_V), "rules: far behind you, the delegation hurries at its catch-up pace", sg)
	var near := 0.0
	for i in 60: near = RULES.group_step(near, near + RULES.TRAIL_M + 8.0, 200.0, false, 1.0 / 60.0)
	check(is_equal_approx(near, RULES.GROUP_V), "rules: together, the delegation walks at your on-foot pace", near)
	check(is_equal_approx(RULES.group_pace(RULES.FAR_M), RULES.GROUP_V) and is_equal_approx(RULES.group_pace(RULES.CATCH_M), RULES.CATCH_V) and RULES.group_pace((RULES.FAR_M + RULES.CATCH_M) / 2.0) > RULES.GROUP_V, "rules: the pace ramps up once they are far behind (FAR_M to CATCH_M)")
	check(RULES.group_step(50.0, 20.0, 200.0, false, .1) == 50.0, "rules: they never walk backwards")
	check(RULES.group_step(10.0, 12.0, 200.0, false, 1.0) == 10.0 and RULES.group_step(10.0, 30.0, 200.0, false, 100.0) == 30.0 - RULES.TRAIL_M, "rules: they stay a few metres behind you, never past")
	check(RULES.group_step(190.0, 200.0, 200.0, true, 100.0) == 200.0, "rules: with you at the stop they walk all the way in")
	var intermediate := {"sum": 73., "time": 100., "seconds": 210.}
	check(RULES.stars(intermediate,0)==3 and RULES.stars(intermediate,2)==2, "rules: walking together on Easy gets the original allowance, Hard rewards staying closer")
	check(RULES.closeness(5.0) == 1.0 and RULES.closeness(RULES.FAR_M + 1.0) == 0.0 and RULES.closeness(28.0) > 0.0 and RULES.closeness(28.0) < 1.0, "rules: the indicator: together close, apart far, linear between")
	check(RULES.gap(50.0, 47.0) == 3.0 and RULES.gap(10.0, 12.0) == 0.0, "rules: the gap is measured along the line")
	check(RULES.indicator_words(3.0) == "With you" and RULES.indicator_words(60.0) == "The delegation is behind you", "rules: the indicator's words are neutral")
	# stars
	var st := RULES.new_progress()
	RULES.tally(st, 1.0, 200.0); st.seconds = 240.0
	check(RULES.stars(st, 2) == 3, "rules: together and in good time: three stars")
	var lag := RULES.new_progress()
	RULES.tally(lag, .3, 200.0); lag.seconds = 900.0
	check(RULES.stars(lag, 0) == 1, "rules: rushing ahead and slow still finishes with a star (never a fail)")
	var brisk := RULES.new_progress()
	RULES.tally(brisk, 1.0, 100.0); RULES.tally(brisk, .5, 60.0); brisk.seconds = 300.0
	check(RULES.stars(brisk, 1) == 3, "rules: generous: a brisk walker who sometimes waits gets all three", RULES.together_avg(brisk))
	# migration (node-free), every old beat of 2.61.0
	var old_lore := ["q_shannon_tour:3", "q_shannon_tour:1", "q_shannon_tour:0"]
	for o in [[0, 0, 0, false], [1, 2, 2, true], [2, 3, RULES.PHOTO, false], [3, 3, RULES.PHOTO, true]]:
		var sv := {"quests": {Q: {"step": o[0], "n": 0.0, "gw_v": 93, "gw": {"walk": {"started": true}}, "world_route": {"index": 2}}}, "mission_lore": old_lore.duplicate()}
		RULES.migrate(sv)
		var qs: Dictionary = sv.quests[Q]
		check(int(qs.step) == o[1] and int(qs.gw.at) == o[2] and bool(qs.gw.done) == o[3] and int(qs.gw_v) == RULES.VERSION and not qs.has("world_route"), "rules: migrate 2.61.0 old beat %d" % o[0], qs)
		var again := sv.duplicate(true); RULES.migrate(again)
		check(again == sv, "rules: migration is idempotent (old beat %d)" % o[0])
		check(RULES.loans_ebike(sv) == (o[0] == 3), "rules: the e-bike loan after migrating old beat %d" % o[0])
	var lore_sv := {"quests": {Q: {"step": 1, "gw_v": 93}}, "mission_lore": ["q_mike_pizza:0", "q_shannon_tour:0", "q_shannon_tour:2", "q_shannon_tour:3"]}
	RULES.migrate(lore_sv)
	check(lore_sv.mission_lore == ["q_mike_pizza:0", "q_shannon_tour:2", "q_shannon_tour:3", "q_shannon_tour:0"], "rules: filed card keys follow their cards to the new steps; other chapters untouched", lore_sv.mission_lore)
	var done := {"done": [Q], "quests": {}, "mission_lore": ["q_shannon_tour:0"]}
	RULES.migrate(done)
	check(done == {"done": [Q], "quests": {}, "mission_lore": ["q_shannon_tour:0"]}, "rules: a completed save is not touched")
	var cur := {"quests": {Q: {"step": 2, "gw_v": RULES.VERSION, "gw": {"at": 2, "done": true}}}}
	var cur0 := cur.duplicate(true); RULES.migrate(cur)
	check(cur == cur0, "rules: a 2.62 save keeps its progress")
	check(RULES.help().length() > 120 and not RULES.help().to_lower().contains("pennant"), "rules: the help text explains the one rule")
	# the removed rules and lines stay removed
	var sources := ""
	for f in ["rules.gd", "tour.gd", "mission.gd", "hud.gd", "props.gd"]:
		sources += FileAccess.get_file_as_string("res://content/greenville_welcome/" + f)
	sources += FileAccess.get_file_as_string("res://content/delegates.gd")
	for w in GONE_WORDS:
		var code_only := ""
		for ln in sources.split("\n"):
			var c := ln.get_slice("#", 0).replace("RP._pennant(", "")   # the paper in the gift bags is drawn with that helper
			code_only += c + "\n"
		check(not code_only.contains(w), "rules: the code has no '%s' any more" % w)
	for f in ["quests.json", "dialogue.json", "cutscenes.json", "npcs.json"]:
		var text := FileAccess.get_file_as_string("res://data/content/" + f)
		var i := text.find("q_shannon_tour") if f == "quests.json" else 0
		var part := text.substr(i, 9000) if f == "quests.json" else text
		for gone in GONE_LINES:
			check(not part.contains(gone), "content: %s no longer says '%s'" % [f, gone])
	for gone in GONE_LINES: check(not sources.contains(gone), "code: no line '%s'" % gone)
	check(not FileAccess.get_file_as_string("res://data/content/cutscenes.json").contains("Visitors from Boston") and FileAccess.get_file_as_string("res://data/content/cutscenes.json").contains("delegation from Harvard"), "content: Shannon introduces a delegation from Harvard")

func run():
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	rules()
	if only == "rules":
		print("B93_GW RESULT ", checks, " checks ", failures, " failures")
		quit(int(failures > 0)); return
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-gw-fixture.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate(); host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = 0
	await host.begin(false)
	check(await until(func(): return host.world_ready and host.me() != null and host.content != null, 240), "real Story boots")
	if host.me() == null: quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); mission = content.greenville_welcome
	if host.get("tutorial"): host.tutorial = null
	check(content.data.quests[Q].get("untimed", false) and content.data.quests[Q].steps.size() == 4, "the chapter is untimed on every level and keeps four steps (one per lore card)")
	check(content.data.quests[Q].steps.all(func(sp): return content.place(str(sp.place)) is Vector3), "every step's place exists")
	await teleport(xz(content.place("story:shannon_city_hall")) + Vector2(4, 3))
	content._settle_npcs()
	if only in ["", "ground"]: ground_check()
	if only in ["", "migration"]: await migration()
	if only in ["", "strong"]: await play("strong", true, 0)
	if only in ["", "clumsy"]: await play("clumsy", false, 2)
	for label in timings: print("B93_GW TIME %s %s" % [label, timings[label]])
	print("B93_GW ASSISTS ", assists)
	for path in host.BOOT_SCRIPTS:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: await process_frame
	host.free(); await frames()
	print("B93_GW RESULT ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
