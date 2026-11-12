extends RefCounted
# A Greenville Welcome (b93, Bennett: "Redesign the Shannon Lavrine mission too"): every rule and
# tuning number of Shannon Lavrin's chapter (q_shannon_tour), free of nodes, so fixtures test them
# directly. You are the tour guide and the delegates are the game. Four beats, one quest step each
# (the step indices and their lore keys predate b93, so saves map one to one):
#   0 walk      Keep the group together: the delegates follow you from the West End riverwalk to
#               Falls Park. Tourists peel off toward ducks, ice cream, a busker or a selfie; walk up
#               and call them back (Use, or the bell). At three stops a delegate asks a question and
#               you answer by pointing the camera at the real landmark and pressing Use.
#   1 pennants  Pennants in the wind: a gust takes the tour pennants off the Liberty Bridge; catch
#               them as they drift over the lower lawn (jump, or climb the low festival stages).
#               A missed pennant settles low on the grass: never a fail.
#   2 photo     Say Greenville!: compose the group photo on Main Street; wave stragglers in, get the
#               phone put away, time the blinker, press the shutter. Any photo is accepted.
#   3 ebike     Shannon lends her e-bike: fetch the welcome bags from City Hall and catch the
#               delegates' trolley. The driver waits: the countdown only decides a star.
# Nothing here fails. Presentation: greenville_welcome/*_beat.gd; coordinator: greenville_welcome/mission.gd.

const QUEST := "q_shannon_tour"
const STEP_TYPE := "greenville_welcome"
const BEATS := ["walk", "pennants", "photo", "ebike"]
const BEAT_NAMES := {"walk": "Keep the group together", "pennants": "Pennants in the wind", "photo": "Say Greenville!", "ebike": "Catch the trolley"}
const VERSION := 93                 # qs.gw_v: the step layout this save was migrated to
const SAVE_KEY := "greenville_welcome"   # save-level record: each beat's stars and the group photo
const GROUP := 6                    # delegates with you (the performance cap; delegates.gd builds at most this many)

# --- Beat 1 · keep the group together ------------------------------------------------------
# The walk (world x/z): from the river walk just south of the Main Street bridge (the West End edge of
# Falls Park), down the brick path along the river, past the Liberty Bridge's west end and the great lawn,
# to the lower lawn below the bridge. Checked open and walkable in the actual world (check_b93_greenville_welcome).
const WALK := [Vector2(-29.0, -12.0), Vector2(-26.0, -4.0), Vector2(-23.0, 12.0), Vector2(-22.0, 28.0), Vector2(-24.0, 42.0), Vector2(-30.0, 58.0),
	Vector2(-40.0, 68.0), Vector2(-56.0, 84.0), Vector2(-66.0, 96.0), Vector2(-62.0, 108.0), Vector2(-50.0, 118.0), Vector2(-40.0, 122.0)]
# A question waits at these points of the walk (in order): the group gathers and a delegate asks.
const STOPS := [Vector2(-22.0, 28.0), Vector2(-66.0, 96.0), Vector2(-50.0, 118.0)]
const STOP_M := 7.0                 # standing this close to a stop starts its question
const ASK_M := 30.0                 # the question stays open while you are this close
const WALK_END_M := 8.0
# Landmarks the camera can point at: world x/z and the height (m above the ground there) the aim tests.
const LANDMARKS := {
	"falls": {"name": "Reedy River Falls", "xz": Vector2(21.0, 75.6), "dy": 1.0},
	"liberty": {"name": "Liberty Bridge", "xz": Vector2(-10.0, 92.5), "dy": 3.0},
	"main_bridge": {"name": "Main Street bridge", "xz": Vector2(-23.1, -48.6), "dy": 8.0},
	"garden": {"name": "Stone terrace garden", "xz": Vector2(-49.4, 81.0), "dy": 1.2},
	"lawn": {"name": "The great lawn", "xz": Vector2(-80.0, 100.0), "dy": .6},
}
# Each question names the answer, the candidates lit up, and the step whose lore card (unchanged text and
# source) it files when answered.
const QUESTIONS := [
	{"id": "begin", "ask": "Where did Greenville begin?", "answer": "falls", "choices": ["falls", "main_bridge", "lawn"], "lore": 3,
		"right": "Ooh! The falls, the cradle of Greenville!"},
	{"id": "cable", "ask": "Which bridge hangs from a single cable?", "answer": "liberty", "choices": ["liberty", "main_bridge"], "lore": 1,
		"right": "Ooh! One cable, two leaning towers!"},
	{"id": "garden", "ask": "A garden club started this park. Where's a garden?", "answer": "garden", "choices": ["garden", "lawn", "liberty"], "lore": 0,
		"right": "Ooh! Look at those flowers!"},
]
const AIM_DEG := 12.0               # a lit candidate within this heading of the view's centre is the one pointed at ...
const AIM_PITCH_DEG := 28.0         # ... and within this much tilt (generous: the follow camera looks down at you)
# Distractions along the walk: where the stray goes, and the walk point that sets it off.
const DISTRACTIONS := [
	{"kind": "selfie", "at": Vector2(-17.5, 4.0), "near": Vector2(-26.0, -4.0), "bubble": "Selfie!", "says": "Just one selfie by the river!"},
	{"kind": "ice_cream", "at": Vector2(-32.0, 50.0), "near": Vector2(-24.0, 42.0), "bubble": "Ice cream!", "says": "Is that an ice-cream cart?"},
	{"kind": "busker", "at": Vector2(-33.0, 66.0), "near": Vector2(-40.0, 68.0), "bubble": "Music!", "says": "Ooh, a fiddle player!"},
	{"kind": "ducks", "at": Vector2(-22.0, 132.0), "near": Vector2(-50.0, 118.0), "bubble": "Ducks!", "says": "Ducks! Look at the ducks!"},
]
const DISTRACTIONS_BY_LEVEL := [3, 4, 4]   # Easy skips the last one
const TRIGGER_M := 9.0              # passing this close to a distraction's point sets it off
const CALL_M := 5.5                 # Use this close to a stray calls them back
const BELL_CALL_M := 10.0           # the bell reaches farther
const GROUP_M := 12.0               # a delegate this close to you counts as with the group
const STRAY_V := 2.2                # m/s a stray wanders off
const RETURN_V := 4.6               # m/s a called stray jogs back
const STRAY_PATIENCE_S := 32.0      # a stray left this long, out of sight, comes back by itself (the meter pays for it)
const TOGETHER_EASE := 1.4          # per second the meter eases toward the share of the group with you
const TOGETHER_STARS := [0.76, 0.88]  # average together for the second and third star
const WRONG_FOR_THIRD := 1          # at most this many wrong points for the third star

# --- Beat 2 · pennants in the wind ----------------------------------------------------------
# The lower lawn below the Liberty Bridge (world x/z of its centre; flat, open and dry), the bridge
# rail the delegates lean on, and each pennant's wind path in field-local metres: x east, z south,
# y above the lawn. The first point is at the deck; the path flutters down and along the lawn and
# its last point is where a missed pennant settles (low, easy to grab).
const FIELD := Vector2(-34.0, 121.0)
const RAIL := [Vector2(-20.0, 87.8), Vector2(-15.0, 90.2), Vector2(-25.0, 85.3), Vector2(-10.0, 92.5), Vector2(-30.0, 82.6), Vector2(-5.0, 94.4)]
const WIND := [
	[Vector3(14.0, 8.5, -31.0), Vector3(10.0, 4.6, -20.0), Vector3(3.0, 3.4, -11.0), Vector3(-2.0, 2.4, -4.0), Vector3(-7.0, 1.0, 2.0)],
	[Vector3(19.0, 8.5, -29.0), Vector3(16.0, 4.8, -18.0), Vector3(12.0, 3.2, -8.0), Vector3(9.0, 2.2, 0.0), Vector3(6.0, 1.0, 7.0)],
	[Vector3(9.0, 8.5, -33.0), Vector3(1.0, 4.6, -22.0), Vector3(-8.0, 3.6, -12.0), Vector3(-14.0, 2.3, -5.0), Vector3(-17.0, 1.0, 3.0)],
	[Vector3(24.0, 8.5, -28.0), Vector3(18.0, 4.4, -17.0), Vector3(10.0, 3.6, -5.0), Vector3(1.0, 2.5, 4.0), Vector3(-3.0, 1.0, 10.0)],
	[Vector3(4.0, 8.5, -36.0), Vector3(-2.0, 5.0, -24.0), Vector3(-6.0, 3.6, -12.0), Vector3(-9.0, 2.4, 2.0), Vector3(-12.0, 1.0, 9.0)],
]
# Low festival stages (field-local x, z, deck height): a step up to the pennants while they are still high.
const STAGES := [Vector3(2.0, -10.0, 1.0), Vector3(-8.0, -12.5, 1.0), Vector3(11.5, -6.0, 1.0), Vector3(-3.0, 0.5, 1.25)]
const STAGE_SIZE := Vector2(2.6, 2.6)
const PENNANTS_BY_LEVEL := [3, 4, 5]
const FLIGHT_S_BY_LEVEL := [17.0, 15.0, 13.0]  # seconds each pennant drifts before it settles
const RELEASE_GAP_S := 5.0          # a pennant leaves the rail this long after the one before
const FIRST_RELEASE_S := 2.5
const CATCH_R := 1.7                # m horizontally
const CATCH_BELOW := .7             # the pennant may be this far below your feet ...
const CATCH_ABOVE := 2.1            # ... or this far above them (arms up; a jump lifts your feet 1.9 m)
const COMBO_S := 7.0                # catches this close together chain into a combo
const FLUTTER_M := .55

# --- Beat 3 · say Greenville! -----------------------------------------------------------------
# The group lines up on the lawn beside Main Street at the Joel Poinsett statue (story:gw_group_photo),
# the street's tree canopy and towers behind them; you frame them from the photographer's spot
# PHOTO_BACK_M in front (world x/z of the line's centre, and the way the group faces: away from the street).
const PHOTO_LINE := Vector2(72.0, -209.4)
const PHOTO_FACE := Vector2(0.936, 0.35)
const PHOTO_BACK_M := 7.5
const PHOTO_SPOT_M := 2.6           # standing this close to the spot raises the viewfinder
const LINE_GAP := 1.0               # m between delegates in the line
const FAR_OUT := 4.2                # m a straggler stands past the line's end
const ISSUES := {0: "far", 5: "far", 2: "phone", 3: "blink"}
const BLINK_PERIOD_BY_LEVEL := [2.4, 2.0, 1.6]
const BLINK_SHUT_S := .55
const FIX_S := .9                   # a waved-in straggler takes this long to shuffle in
const FRAME_MARGIN := .06           # a delegate's head must be this far inside the frame edges

# --- Finale · catch the trolley -------------------------------------------------------------------
const BAGS_XZ := Vector2(89.0, -329.0)      # the welcome bags on the City Hall forecourt, beside Shannon
const TROLLEY_XZ := Vector2(226.0, -682.0)  # near where the delegates' trolley waits (snapped to the Main Street curb)
const BIKE_SIDE_M := 2.4            # Shannon's e-bike waits this far beside you after the photo
const BAG_M := 7.0
const TROLLEY_M := 10.0
const BAGS := 6
const DASH_S_BY_LEVEL := [62.0, 55.0, 50.0]   # the friendly countdown (the driver waits anyway)
const BOOST_S := 1.2                # seconds of boost that count as having learned it

static func help(task: String) -> String:
	match task:
		"walk": return "The delegates follow you as a loose group. Lead them along the gold markers from the West End riverwalk to Falls Park. Now and then someone wanders off toward ducks, ice cream, music or a selfie (a thought bubble shows where): walk up to them and press Use, or ring your bell nearby, to call them back. The together meter shows how close the group is; it is never a fail, and a stray left behind comes back by itself after a while. At each question stop, turn the camera toward the landmark that answers it (the lit candidates) and press Use. A wrong pick only gets a friendly \"not that one\"; try again."
		"pennants": return "A gust took the tour pennants off the Liberty Bridge. Catch each one as it drifts down over the lawn: run under it and jump (or climb a low festival stage to reach the high ones). The delegates on the bridge point at the next one. A pennant you miss settles low on the grass where you can pick it up. Catches in the air and quick chains earn stars."
		"photo": return "Stand on the photographer's spot to raise the viewfinder. Each delegate shows whether they are ready. Pick someone with left / right (arrow keys, D-pad, stick) and press Use (or tap them) to wave a straggler into the frame or ask for the phone to go away. One delegate blinks: press the shutter (Jump, Enter, the Camera button, or tap SNAP) when everyone is green. Any photo is accepted; a perfect one earns the third star. The postcard is saved to your postcards."
		"ebike": return "Shannon lends you her e-bike: switch to it (Switch wheels) or press Use beside it. Ride to City Hall for the welcome bags, then on to the delegates' trolley on Main Street. Hold Sprint for the e-bike's boost. The countdown is friendly: the driver waits, arriving in time only earns a star."
	return ""

# ---------------------------------------------------------------------------- walk
static func new_walk() -> Dictionary:
	return {"together": 1.0, "sum": 0.0, "time": 0.0, "question": 0, "wrong": 0, "calls": 0, "self_returns": 0, "fired": [], "seconds": 0.0}

static func distractions(level: int) -> Array:
	return DISTRACTIONS.slice(0, DISTRACTIONS_BY_LEVEL[clampi(level, 0, DISTRACTIONS_BY_LEVEL.size() - 1)])

# One tick of the together meter: `with_you` of `total` delegates are with the group.
static func together_tick(state: Dictionary, with_you: int, total: int, dt: float) -> void:
	var target := float(with_you) / maxf(1.0, float(total))
	var t := float(state.together)
	t = move_toward(t, target, TOGETHER_EASE * dt) if absf(t - target) > .001 else target
	state.together = t
	state.sum = float(state.sum) + t * dt
	state.time = float(state.time) + dt

static func together_avg(state: Dictionary) -> float:
	return float(state.sum) / float(state.time) if float(state.time) > .01 else float(state.get("together", 1.0))

# The landmark the view points at: the lit candidate nearest the view's centre, using the camera's full
# direction: within AIM_DEG of heading and AIM_PITCH_DEG of tilt (a generous cone). "" when none.
static func aimed(eye: Vector3, forward: Vector3, candidates: Dictionary) -> String:
	var best := ""
	var best_score := INF
	var f := Vector2(forward.x, forward.z)
	if f.length() < .01: return ""
	var f_pitch := atan2(forward.y, f.length())
	for id in candidates:
		var to: Vector3 = (candidates[id] as Vector3) - eye
		var flat := Vector2(to.x, to.z)
		if flat.length() < .5: continue
		var yaw := rad_to_deg(absf(f.angle_to(flat)))
		var pitch := rad_to_deg(absf(atan2(to.y, flat.length()) - f_pitch))
		if yaw > AIM_DEG or pitch > AIM_PITCH_DEG: continue
		var score := yaw + pitch * .3
		if score < best_score:
			best_score = score; best = str(id)
	return best

# Pointing at `pick` for the current question: true when right (the next question is up).
static func answer(state: Dictionary, pick: String) -> bool:
	var i := int(state.question)
	if i >= QUESTIONS.size() or pick == "": return false
	if pick == str(QUESTIONS[i].answer):
		state.question = i + 1
		return true
	state.wrong = int(state.wrong) + 1
	return false

static func walk_stars(state: Dictionary) -> int:
	var avg := together_avg(state)
	return 1 + int(avg >= TOGETHER_STARS[0]) + int(avg >= TOGETHER_STARS[1] and int(state.wrong) <= WRONG_FOR_THIRD)

# ---------------------------------------------------------------------------- pennants
static func pennant_count(level: int) -> int:
	return PENNANTS_BY_LEVEL[clampi(level, 0, PENNANTS_BY_LEVEL.size() - 1)]

static func flight_s(level: int) -> float:
	return FLIGHT_S_BY_LEVEL[clampi(level, 0, FLIGHT_S_BY_LEVEL.size() - 1)]

static func new_pennants(level: int) -> Dictionary:
	var list: Array = []
	for i in pennant_count(level): list.append({"state": "wait", "t": 0.0, "air": false})
	return {"list": list, "clock": 0.0, "caught": 0, "air": 0, "combo": 0, "best_combo": 0, "last_catch": -100.0, "seconds": 0.0}

static func release_at(i: int) -> float:
	return FIRST_RELEASE_S + RELEASE_GAP_S * i

# Field-local position of a pennant `u` (0..1) along its wind path, with a readable flutter.
static func drift(path: Array, u: float, flutter_t := 0.0) -> Vector3:
	u = clampf(u, 0.0, 1.0)
	var n := path.size() - 1
	var f := u * n
	var i := mini(int(floor(f)), n - 1)
	var k := f - i
	var p0: Vector3 = path[maxi(i - 1, 0)]; var p1: Vector3 = path[i]; var p2: Vector3 = path[i + 1]; var p3: Vector3 = path[mini(i + 2, n)]
	var at := 0.5 * ((2.0 * p1) + (-p0 + p2) * k + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * k * k + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * k * k * k)
	var calm := 1.0 - smoothstep(.85, 1.0, u)   # the flutter dies away as it settles
	return at + Vector3(sin(flutter_t * 2.3) * FLUTTER_M, sin(flutter_t * 3.1) * FLUTTER_M * .5, cos(flutter_t * 1.7) * FLUTTER_M * .6) * calm

# Advances the clock: releases pennants and settles the ones whose flight is over. Returns the events
# ("released:i", "settled:i").
static func pennants_tick(state: Dictionary, dt: float, level: int) -> Array:
	var events: Array = []
	state.clock = float(state.clock) + dt
	state.seconds = float(state.get("seconds", 0.0)) + dt
	# a quiet sky after a catch releases the next one at once (never wait for the clock with nothing to catch)
	var busy: bool = state.list.any(func(p): return p.state == "fly" or p.state == "settled")
	if not busy and int(state.caught) > 0:
		for i in state.list.size():
			if state.list[i].state == "wait":
				state.clock = maxf(float(state.clock), release_at(i)); break
	var flight := flight_s(level)
	for i in state.list.size():
		var p: Dictionary = state.list[i]
		match str(p.state):
			"wait":
				if float(state.clock) >= release_at(i):
					p.state = "fly"; p.t = 0.0; events.append("released:%d" % i)
			"fly":
				p.t = float(p.t) + dt
				if float(p.t) >= flight:
					p.state = "settled"; p.t = flight; events.append("settled:%d" % i)
	return events

# Can a rider standing at `feet` (field-local, y above the lawn) catch a pennant at `at`?
static func reach(feet: Vector3, at: Vector3) -> bool:
	if Vector2(feet.x - at.x, feet.z - at.z).length() > CATCH_R: return false
	var dy := at.y - feet.y
	return dy >= -CATCH_BELOW and dy <= CATCH_ABOVE

static func catch(state: Dictionary, i: int) -> Dictionary:
	var p: Dictionary = state.list[i]
	if p.state != "fly" and p.state != "settled": return {}
	var in_air: bool = p.state == "fly"
	p.state = "caught"; p.air = in_air
	state.caught = int(state.caught) + 1
	if in_air: state.air = int(state.air) + 1
	# only catches in the air chain (picking one up off the grass breaks the chain)
	if not in_air: state.combo = 0
	elif float(state.clock) - float(state.last_catch) <= COMBO_S: state.combo = int(state.combo) + 1
	else: state.combo = 1
	state.best_combo = maxi(int(state.best_combo), int(state.combo))
	state.last_catch = state.clock
	return {"air": in_air, "combo": int(state.combo)}

static func pennants_done(state: Dictionary) -> bool:
	return state.list.all(func(p): return p.state == "caught")

# A star for finishing, one for two catches in the air, one for all but one in the air or a chain of three.
static func pennant_stars(state: Dictionary) -> int:
	var n: int = state.list.size()
	return 1 + int(int(state.air) >= 2) + int(int(state.air) >= n - 1 or int(state.best_combo) >= 3)

# ---------------------------------------------------------------------------- photo
static func blink_period(level: int) -> float:
	return BLINK_PERIOD_BY_LEVEL[clampi(level, 0, BLINK_PERIOD_BY_LEVEL.size() - 1)]

static func new_photo() -> Dictionary:
	var issues := {}
	for k in ISSUES: issues[str(k)] = ISSUES[k]
	return {"issues": issues, "fixed": [], "t": 0.0, "snaps": 0, "ready": 0, "seconds": 0.0, "fixes": 0}

static func eyes_open(t: float, level: int) -> bool:
	return fmod(t, blink_period(level)) < blink_period(level) - BLINK_SHUT_S

# Why delegate i is not ready ("" when ready): "far" (out of frame), "phone", "blink". in_frame comes from the
# actual camera (the beat projects each head).
static func not_ready(state: Dictionary, i: int, in_frame: bool, level: int) -> String:
	var issue := str(state.issues.get(str(i), ""))
	if not in_frame: return "far"
	if issue == "phone" and i not in state.fixed: return "phone"
	if issue == "blink" and not eyes_open(float(state.t), level): return "blink"
	return ""

static func fixable(state: Dictionary, i: int) -> bool:
	var issue := str(state.issues.get(str(i), ""))
	return (issue == "far" or issue == "phone") and i not in state.fixed

static func fix(state: Dictionary, i: int) -> bool:
	if not fixable(state, i): return false
	state.fixed.append(i)
	state.fixes = int(state.fixes) + 1
	return true

static func photo_stars(ready: int, total: int) -> int:
	return 3 if ready >= total else (2 if ready >= total - 1 else 1)

# ---------------------------------------------------------------------------- finale
static func dash_s(level: int) -> float:
	return DASH_S_BY_LEVEL[clampi(level, 0, DASH_S_BY_LEVEL.size() - 1)]

static func new_dash() -> Dictionary:
	return {"phase": "bike", "clock": 0.0, "boost": 0.0, "bags": false, "seconds": 0.0}

# A star for arriving, one for using the boost, one for beating the friendly countdown.
static func dash_stars(state: Dictionary, level: int) -> int:
	return 1 + int(float(state.boost) >= BOOST_S) + int(float(state.clock) <= dash_s(level))

# ---------------------------------------------------------------------------- the whole chapter
static func overall(stars: Dictionary) -> int:
	var total := 0
	for beat in BEATS: total += clampi(int(stars.get(beat, 1)), 1, 3)
	return clampi(roundi(float(total) / BEATS.size()), 1, 3)

# Stars in words for pop text and the mission card (the HUD draws star shapes; the UI font has no star glyph).
static func star_text(n: int) -> String:
	return "%d star%s" % [clampi(n, 0, 3), "" if clampi(n, 0, 3) == 1 else "s"]

# ---------------------------------------------------------------------------- saves
# An active pre-b93 save lands in the matching beat (the step indices are unchanged): mid-walk (service
# route) restarts the walk, at the hop the pennant chase, photo pending the group photo, the talk with
# Shannon the e-bike finale. Nothing finished is replayed; completed saves are never touched. Idempotent.
static func migrate(s: Dictionary) -> void:
	var quests = s.get("quests", {})
	var qs = quests.get(QUEST) if quests is Dictionary else null
	if not qs is Dictionary: return
	if int(qs.get("gw_v", 0)) >= VERSION: return
	if qs.has("gw"):  # started under b93 before the version key was written
		qs.gw_v = VERSION
		return
	qs.step = clampi(int(qs.get("step", 0)), 0, BEATS.size() - 1)
	for field in ["cargo", "via", "world_activity", "world_route", "l0"]: qs.erase(field)
	qs.n = 0.0
	qs.gw = {}
	qs.gw_v = VERSION

# main._apply_play: Shannon's e-bike is lent for the finale.
static func loans_ebike(save: Dictionary) -> bool:
	var quests = save.get("quests", {})
	var qs = quests.get(QUEST) if quests is Dictionary else null
	return qs is Dictionary and int(qs.get("step", 0)) >= 3 and int(qs.get("gw_v", 0)) >= VERSION
