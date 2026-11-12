extends RefCounted
# Trail Network chapter (b93; one quest since 2.61.x): every rule and tuning number, free of nodes and
# scenes, so fixtures can test them directly. Presentation lives in the task
# modules beside this file; content.gd only forwards its hooks.

# --- Green Line · trail count -------------------------------------------------
const COUNT_TARGET_BASE := 8        # clicks every count needs
const COUNT_TARGET_BUSY := 4        # extra clicks on the busiest trail hours (Crowd.busy)
const STAGED_USERS := 6             # Ty's own volunteers on the stretch: a count works at 3 a.m. too
const POLITE_SPEED := 7.0           # m/s: pass no faster than a brisk e-bike cruise
const POLITE_GAP := 1.1             # m: closest sideways distance while passing
const BELL_WINDOW := 7.0            # s: overtaking needs a bell this recently
const PASS_SIDE_MAX := 4.5          # m: farther to the side is not a pass
const STREAK_X2 := 3                # polite passes in a row for x2
const STREAK_X3 := 6                # ... and for x3

# --- Orange Line · mind the gap -------------------------------------------------
const STRAIGHT_DEG := 30.0          # a turn smaller than this reads as "straight"
const BLAZE_REACH := 5.0            # m: ride this close to a decision post to choose

# --- Blue Line · a ride for everyone -------------------------------------------
const COMFORT_START := 100.0
const COMFORT_RECOVER := 1.2        # points per second of smooth riding
const JOLT_ACCEL := 3.0             # m/s² of speed change counts as a jolt (trishaw pedals up at 1.8)
const JOLT_COST := 5.0
const SWERVE_LATERAL := 3.4         # m/s² sideways (speed x turn rate): take corners slowly
const SWERVE_COST := 4.0
const JOLT_GRACE := 1.0             # s between charges of the same kind
const AIR_COST := 12.0              # a curb hop or airborne wheel
const SLOW_SPEED := 3.2             # m/s inside a slow zone
const SLOW_COST := 8.0
const RUDE_PASS_COST := 6.0
const STAR_3 := 80.0
const STAR_2 := 50.0

# --- Gold Line · beat the traffic ----------------------------------------------
const RIVAL_PACE := 8.0             # m/s along your route: a decent bike ride (10+) wins
const RIVAL_STOPS := [0.28, 0.55, 0.8]   # Calin's red lights, as a share of his drive
const RIVAL_STOP_SECONDS := 2.5
const RIVAL_LEAD := 0.12            # far ahead of you, Calin catches every light (keeps a loss narrow)
const RIVAL_LEAD_PACE := 0.55
const CHECKPOINT_RADIUS := 11.0
const COUNTDOWN_SECONDS := 3.0

const LINES := ["green", "orange", "blue", "gold"]
# 2.61.x: one chapter, "County and City, One Trail". The county's half (count, blaze) and the city's half (trishaw,
# race) are steps 0-1 and 2-3; step 4 is the talk at the board. RETIRED was the county half's own quest until 2.61.0;
# saves keep its id in done / story_completed, so it still lights its two lines and counts as that half paid.
const QUEST := "q_ty_trail_connections"
const RETIRED := "q_community_ride"
const COUNTY_LINES := ["green", "orange"]
const CITY_LINES := ["blue", "gold"]
const COUNTY_STEPS := 2             # the city's half starts at this step
const RETIRED_BASE_BUCKS := 240     # the county half's base pay in 2.61.0 (older saves without community_ride_reward)
const CHAPTER_LINES := {RETIRED: COUNTY_LINES, QUEST: LINES}
const LAYOUT_VERSION := 94          # 93: the two-quest layout; 94: one quest
const PLAYED_VERSION := 93          # older layouts (b88 errands, b92 conversations) restart at their half's first task

# --- count ------------------------------------------------------------------------
static func count_target(busy: float) -> int:
	return COUNT_TARGET_BASE + roundi(clampf(busy, 0.0, 1.0) * COUNT_TARGET_BUSY)

static func multiplier(streak: int) -> int:
	return 3 if streak >= STREAK_X3 else (2 if streak >= STREAK_X2 else 1)

# "" when the pass was courteous, otherwise why it was not.
static func pass_fault(speed: float, gap: float, overtaking: bool, bell_age: float) -> String:
	if gap < POLITE_GAP: return "too close"
	if speed > POLITE_SPEED: return "too fast"
	if overtaking and bell_age > BELL_WINDOW: return "no bell"
	return ""

static func new_count() -> Dictionary:
	return {"count": 0, "streak": 0, "best": 0, "polite": 0, "buzzed": 0}

# One pass, scored: polite passes click the counter by the streak multiplier.
static func score_pass(state: Dictionary, fault: String) -> Dictionary:
	if fault == "":
		state.streak = int(state.streak) + 1
		state.polite = int(state.polite) + 1
		state.best = maxi(int(state.best), int(state.streak))
		state.count = int(state.count) + multiplier(int(state.streak))
	else:
		state.streak = 0
		state.buzzed = int(state.buzzed) + 1
	return state

# --- blaze ------------------------------------------------------------------------
# Which way the route turns at `at`, seen by a rider arriving from `from`.
static func turn(from: Vector2, at: Vector2, to: Vector2) -> String:
	var a := (at - from).normalized()
	var b := (to - at).normalized()
	var angle := rad_to_deg(a.angle_to(b))
	if absf(angle) < STRAIGHT_DEG: return "straight"
	# Godot: -Z is ahead and +X is right, so a positive xz angle turns right.
	return "right" if angle > 0.0 else "left"

static func decisions(route: Array) -> Array:
	var out := []
	for i in range(1, route.size() - 1): out.append(turn(route[i - 1], route[i], route[i + 1]))
	return out

# --- comfort ----------------------------------------------------------------------
static func new_comfort() -> Dictionary:
	return {"comfort": COMFORT_START, "jolts": 0, "swerves": 0, "hops": 0, "slow_misses": 0, "rude": 0, "cool": {}}

static func comfort_hit(state: Dictionary, kind: String, cost: float, now: float) -> bool:
	var cool: Dictionary = state.cool
	if now - float(cool.get(kind, -INF)) < JOLT_GRACE: return false
	cool[kind] = now
	state.comfort = maxf(0.0, float(state.comfort) - cost)
	state[{"jolt": "jolts", "swerve": "swerves", "hop": "hops", "slow": "slow_misses", "rude": "rude"}[kind]] += 1
	return true

# One sample of the ride: returns the kind of discomfort it caused ("" when smooth).
static func comfort_sample(state: Dictionary, accel: float, lateral: float, airborne: bool, now: float, dt: float) -> String:
	if airborne and comfort_hit(state, "hop", AIR_COST, now): return "hop"
	if absf(accel) > JOLT_ACCEL and comfort_hit(state, "jolt", JOLT_COST, now): return "jolt"
	if absf(lateral) > SWERVE_LATERAL and comfort_hit(state, "swerve", SWERVE_COST, now): return "swerve"
	if not airborne and absf(accel) <= JOLT_ACCEL and absf(lateral) <= SWERVE_LATERAL:
		state.comfort = minf(COMFORT_START, float(state.comfort) + COMFORT_RECOVER * dt)
	return ""

static func stars(comfort: float) -> int:
	return 3 if comfort >= STAR_3 else (2 if comfort >= STAR_2 else 1)

# --- race -------------------------------------------------------------------------
static func new_race(route_length: float) -> Dictionary:
	return {"rival": 0.0, "elapsed": 0.0, "stop": -1, "stop_left": 0.0, "length": route_length, "next_stop": 0}

# Calin's share of his drive after dt seconds; `you` is your share of your ride.
static func rival_step(state: Dictionary, dt: float, you: float) -> Dictionary:
	state.elapsed = float(state.elapsed) + dt
	if float(state.stop_left) > 0.0:
		state.stop_left = maxf(0.0, float(state.stop_left) - dt)
		return state
	var pace := RIVAL_PACE / maxf(1.0, float(state.length))
	if float(state.rival) - you > RIVAL_LEAD: pace *= RIVAL_LEAD_PACE
	state.rival = minf(1.0, float(state.rival) + pace * dt)
	var i := int(state.next_stop)
	if i < RIVAL_STOPS.size() and float(state.rival) >= float(RIVAL_STOPS[i]):
		state.next_stop = i + 1
		state.stop = i
		state.stop_left = RIVAL_STOP_SECONDS
	return state

# Calin's whole drive if you never get close (the clock a fixture can predict).
static func rival_seconds(route_length: float) -> float:
	return route_length / RIVAL_PACE + RIVAL_STOP_SECONDS * RIVAL_STOPS.size()

# --- board, save and migration ------------------------------------------------------
# Lines lit on the board: saved task results, plus every finished chapter.
static func lit_lines(save: Dictionary) -> Dictionary:
	var lit := {}
	var record: Dictionary = save.get("trail_network", {}) if save.get("trail_network") is Dictionary else {}
	for line in LINES: lit[line] = line in record.get("lines", [])
	for quest in CHAPTER_LINES:
		if quest in save.get("done", []) or quest in save.get("story_completed", []):
			for line in CHAPTER_LINES[quest]: lit[line] = true
	return lit

static func record(save: Dictionary) -> Dictionary:
	if not save.get("trail_network") is Dictionary: save.trail_network = {}
	var r: Dictionary = save.trail_network
	if not r.get("lines") is Array: r.lines = []
	if not r.get("times") is Dictionary: r.times = {}
	return r

static func light(save: Dictionary, line: String):
	var lines: Array = record(save).lines
	if line not in lines: lines.append(line)

static func _finished(save: Dictionary, id: String) -> bool:
	return id in save.get("done", []) or id in save.get("story_completed", [])

# The county's half was finished (and paid) as its own quest before the merge.
static func county_half_paid(save: Dictionary) -> bool:
	return _finished(save, RETIRED)

# The step a newly accepted chapter starts at: the city's half when the county's is already done.
static func first_step(save: Dictionary) -> int:
	return COUNTY_STEPS if county_half_paid(save) else 0

# What the county half actually paid (content.gd kept it in community_ride_reward), else its base pay.
static func county_half_pay(save: Dictionary) -> int:
	return int(save.get("community_ride_reward", RETIRED_BASE_BUCKS))

# Save migration (content.gd repair, every load; idempotent).
#  * Older layouts (b88 errands, b92 conversations) restart at the first task of their half.
#  * The retired county quest in progress becomes this chapter at the same task (finished county work kept; a save
#    waiting to talk to Ty goes on to the trishaw ride with Green and Orange lit).
#  * The old city quest in progress keeps its task, shifted past the county's two steps.
#  * A finished county half is never replayed or repaid (first_step, county_half_pay); finished chapters stay finished.
static func migrate(save: Dictionary) -> void:
	if not save.get("quests") is Dictionary: return
	var quests: Dictionary = save.quests
	for id in [RETIRED, QUEST]:
		var previous: Dictionary = quests.get(id, {}) if quests.get(id) is Dictionary else {}
		if previous.is_empty() or int(previous.get("v", 0)) >= PLAYED_VERSION: continue
		previous.step = 0; previous.n = 0.0; previous.elapsed = 0.0; previous.v = PLAYED_VERSION
		for field in ["cargo", "world_route", "world_activity", "ride_work", "tn"]: previous.erase(field)
	var old_city = quests.get(QUEST)
	# A pre-b92 photo errand could be under way before the county half: it waits for its turn.
	if old_city is Dictionary and int(old_city.get("v", 0)) < LAYOUT_VERSION and not county_half_paid(save):
		quests.erase(QUEST)
	elif old_city is Dictionary and int(old_city.get("v", 0)) < LAYOUT_VERSION:
		old_city.step = clampi(int(old_city.get("step", 0)), 0, 2) + COUNTY_STEPS
		old_city.v = LAYOUT_VERSION
	var county = quests.get(RETIRED)
	if county is Dictionary:
		quests.erase(RETIRED)
		if not county_half_paid(save) and not _finished(save, QUEST) and not quests.has(QUEST):
			var step := clampi(int(county.get("step", 0)), 0, COUNTY_STEPS)
			if step >= COUNTY_STEPS:
				for line in COUNTY_LINES: light(save, line)
			county.step = step; county.n = 0.0; county.v = LAYOUT_VERSION
			quests[QUEST] = county
	# The chapter's ride arrived with the merge: a save that finished it before gets the longboard once.
	if _finished(save, QUEST) and int(save.get("trail_merge", 0)) < LAYOUT_VERSION and not save.get("free_play", false):
		if save.get("owned") is Array and "longboard" not in save.owned: save.owned.append("longboard")
	if _finished(save, QUEST) or _finished(save, RETIRED) or quests.has(QUEST): save.trail_merge = LAYOUT_VERSION
