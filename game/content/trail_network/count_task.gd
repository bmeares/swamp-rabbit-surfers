extends "res://content/trail_network/task.gd"
# GREEN LINE · Trail count. Ride the marked stretch; every walker, jogger,
# skater, stroller or cyclist passed courteously clicks Ty's counter. Polite
# streaks multiply, a buzz breaks the streak, and the task always finishes:
# reaching the end arch counts whatever you have as a good sample.
const USERS = preload("res://content/trail_network/trail_users.gd")
const ON_STRETCH_M := 14.0
const END_REACH_M := 7.0
var users: RefCounted
var target := 10
var length := 0.0
var rider_s := 0.0
var on_stretch := false
var _intro := false
var _end_arch: Node3D

func begin():
	length = ROUTES.length(ROUTES.COUNT)
	var tally: Dictionary = RULES.new_count()
	for key in tally: if not saved.has(key): saved[key] = tally[key]
	if not saved.has("target"): saved.target = RULES.count_target(_trail_busy())
	target = int(saved.target)
	root.add_child(PROPS.dashed_line(ROUTES.COUNT, PROPS.COLORS.green, ground, 6.0, length - 3.0))
	var along: Vector2 = ROUTES.tangent(ROUTES.COUNT, 0.0)
	add(PROPS.arch("green", "TRAIL COUNT"), ROUTES.at(ROUTES.COUNT, 6.0), atan2(along.x, along.y))
	var end_along: Vector2 = ROUTES.tangent(ROUTES.COUNT, length)
	_end_arch = add(PROPS.arch("green", "COUNT ENDS"), ROUTES.at(ROUTES.COUNT, length - 2.0), atan2(end_along.x, end_along.y))
	users = USERS.new(self, ROUTES.COUNT)
	users.stage(RULES.STAGED_USERS, 22.0, length - 12.0)

# 0..1: how busy the trail is right now (Crowd's own time-of-day curve).
func _trail_busy() -> float:
	var crowd := mission.get_node_or_null("/root/Crowd")
	if crowd == null or not crowd.has_method("clock"): return .5
	var c: Dictionary = crowd.clock()
	return crowd.busy("trail", float(c.get("hour", 12.0)), int(c.get("day", 0)), str(c.get("season", "fall")))

func tick(dt: float):
	users.step(dt)
	var here := rider_xz()
	var hit: Dictionary = ROUTES.project(ROUTES.COUNT, here)
	on_stretch = float(hit.off) < ON_STRETCH_M and float(hit.s) > 3.0
	rider_s = float(hit.s)
	if not on_stretch: return
	clock(dt)
	if not _intro:
		_intro = true
		mission.say("Ty", "Ring %s before you pass, and give folks room. Every polite pass clicks." % bell_key())
	users.recycle(rider_s, int(saved.count) < target)
	for crossing in users.detect(here, heading(), flat_speed(), mission.bell_age(), dt):
		_score(crossing)
	if int(saved.count) >= target or rider_s >= length - END_REACH_M:
		_finish()

func _score(crossing: Dictionary):
	var before := RULES.multiplier(int(saved.streak))
	RULES.score_pass(saved, crossing.fault)
	var gain := RULES.multiplier(int(saved.streak))
	if crossing.fault == "":
		users.react(crossing, "+%d  Thanks!" % gain)
		mission.hud.pulse_meter()
		mission.sound("coin_pickup", null, -4.0, 1.0 + .08 * minf(int(saved.streak), 8))
		if gain > before:
			mission.sound("party_ring")
			PROPS.pop_text(root, rider().global_position + Vector3.UP * 2.6, "Streak x%d" % gain, PROPS.COLORS.gold, 64)
	else:
		users.react(crossing, "Whoa!")
		mission.hud.pulse_meter(Color("ff6a52"))
		mission.sound("party_bump", null, -6.0)
		mission.say("", "%s · %s" % [{"too close": "Too close", "too fast": "Too fast", "no bell": "Ring first"}[crossing.fault], "streak reset"], 2.5)

func _finish():
	var result := {"count": int(saved.count), "target": target, "best_streak": int(saved.best), "polite": int(saved.polite), "buzzed": int(saved.buzzed), "seconds": float(saved.seconds)}
	var reached := int(saved.count) >= target
	mission.complete(result)
	var line := ("%d on the clicker. That's a useful count!" if reached else "%d counted. A good sample for today; thank you!") % int(result.count)
	if int(result.count) == 0: line = "Hmm, nobody got counted that time. Folks need room and a bell. We'll count again another day."
	mission.say("Ty", line)
	mission.say("Ty", "Now let's sketch an Orange Line link: follow the orange dashes and blaze each turn.", 5.5)

func instruction() -> String:
	if not on_stretch: return "Ride to the green count arch"
	return "Ring %s, pass people politely" % bell_key()

static func bell_key() -> String:
	return {"touch": "the bell", "pad": "X"}.get(preload("res://ui/input_prompts.gd").device(), "B")

func marks() -> Array:
	if not on_stretch: return [mark(ROUTES.at(ROUTES.COUNT, 6.0), "Green Line count", "Ride through the arch")]
	return [mark(ROUTES.at(ROUTES.COUNT, length - 2.0), "Count to the end arch", "Keep counting")]

func progress() -> Dictionary:
	return {"visible": true, "value": minf(int(saved.count), target), "max": target, "label": "Count %d/%d · Streak x%d" % [int(saved.count), target, RULES.multiplier(int(saved.streak))]}

func end():
	if users: users.clear()
