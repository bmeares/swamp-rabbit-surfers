extends RefCounted
# Trail Network chapter (b93; one quest since 2.61.x): every rule and tuning number, free of nodes and
# scenes, so fixtures can test them directly. Presentation lives in the task
# modules beside this file; content.gd only forwards its hooks.

# --- Green Line · listen along the county's trail ------------------------------
const WISHES := 5                   # neighbors beside the trail, one wish (one missing link) each
const HEAR_REACH := 6.5             # m: riding (or walking) this close to a neighbor is enough
const HEAR_HEIGHT := 2.5            # m: never from a jetpack or plane passing overhead

# --- trail courtesy (the trishaw's passes; trail_users.gd) -------------------------
const POLITE_SPEED := 7.0           # m/s: pass no faster than a brisk e-bike cruise
const POLITE_GAP := 1.1             # m: closest sideways distance while passing
const BELL_WINDOW := 7.0            # s: overtaking needs a bell this recently
const PASS_SIDE_MAX := 4.5          # m: farther to the side is not a pass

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

# --- Gold Line · first ride on the city link -----------------------------------
const LAMP_EVERY := 48.0            # m between lamp gates along the link
const LAMP_REACH := 9.0             # m: a gate also lights when you pass this close to it
const LINK_START_M := 22.0          # m: the ride begins near the Hudson Street end
const LINK_ARRIVE_M := 10.0         # m from the board's trail point: Ty and Calin are there

const LINES := ["green", "orange", "blue", "gold"]
# 2.63: one chapter, "County and City, One Trail", in four steps: the county's half (0: listen along the trail, Green;
# each neighbor's wish is a dotted Orange "missing link"), the city's half (1: the trishaw ride, Blue; 2: the first ride
# on the city link, Gold), then 3: the talk at the board, where the Orange links turn solid with the whole network.
# RETIRED was the county half's own quest until 2.61.0; saves keep its id in done / story_completed, so it still
# lights the county's Green Line and counts as that half paid.
const QUEST := "q_ty_trail_connections"
const RETIRED := "q_community_ride"
const COUNTY_LINES := ["green"]
const CITY_LINES := ["blue", "gold"]
const COUNTY_STEPS := 1             # the city's half starts at this step (the trishaw ride)
const STEP_TASKS := ["listen", "trishaw", "link", "talk"]
const RETIRED_BASE_BUCKS := 240     # the county half's base pay in 2.61.0 (older saves without community_ride_reward)
const CHAPTER_LINES := {RETIRED: COUNTY_LINES, QUEST: LINES}
const LAYOUT_VERSION := 95          # 93: the two-quest layout; 94: one quest (count, blaze, trishaw, race, talk); 95: four steps
const MERGE_VERSION := 94           # save.trail_merge: the one-quest merge (and its longboard) is settled
const PLAYED_VERSION := 93          # older layouts (b88 errands, b92 conversations) restart at their half's first task
const V94_COUNTY_STEPS := 2         # in the 93/94 layouts the city's half started at step 2
const V94_TO_V95 := [0, 0, 1, 2, 3] # count, blaze -> listen; trishaw -> trishaw; race -> city link; talk -> talk

# --- listen ---------------------------------------------------------------------
# Indices of the neighbors already heard (saved as floats by JSON), clean and in order.
static func heard(list) -> Array:
	var out: Array = []
	if not list is Array: return out
	for i in list:
		if int(i) >= 0 and int(i) < WISHES and int(i) not in out: out.append(int(i))
	out.sort()
	return out

# --- trail courtesy -----------------------------------------------------------------
# "" when a pass was courteous, otherwise why it was not (trail_users.gd: the trishaw's passes).
static func pass_fault(speed: float, gap: float, overtaking: bool, bell_age: float) -> String:
	if gap < POLITE_GAP: return "too close"
	if speed > POLITE_SPEED: return "too fast"
	if overtaking and bell_age > BELL_WINDOW: return "no bell"
	return ""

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

# --- link ---------------------------------------------------------------------------
# Arc lengths of the lamp gates along a route of `length` metres: evenly spaced, none at the very ends.
static func lamp_spots(length: float) -> Array:
	var n := maxi(1, floori(length / LAMP_EVERY))
	var out: Array = []
	for i in n: out.append((float(i) + .5) * length / float(n))
	return out

# Gates lit once the rider has come `s` metres along the link.
static func lamps_lit(spots: Array, s: float) -> int:
	var n := 0
	for spot in spots: if s >= float(spot) - 2.0: n += 1
	return n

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

# How many neighbors' wishes (dotted Orange links) the board shows: all of them once the county's half is behind you.
static func wishes_heard(save: Dictionary) -> int:
	if _finished(save, QUEST) or county_half_paid(save): return WISHES
	var qs = save.get("quests", {}).get(QUEST) if save.get("quests") is Dictionary else null
	if not qs is Dictionary: return 0
	if int(qs.get("step", 0)) >= COUNTY_STEPS: return WISHES
	var tn = qs.get("tn", {})
	var listen = tn.get("listen", {}) if tn is Dictionary else {}
	return heard(listen.get("heard", [])).size() if listen is Dictionary else 0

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

# Save migration (content.gd repair, every load; idempotent). Two stages:
# 1. Up to the 94 layout (unchanged since 2.61.x):
#  * Older layouts (b88 errands, b92 conversations) restart at the first task of their half.
#  * The retired county quest in progress becomes this chapter at the same task (finished county work kept; a save
#    waiting to talk to Ty goes on to the trishaw ride with the county lit).
#  * The old city quest in progress keeps its task, shifted past the county's two steps.
#  * A finished county half is never replayed or repaid (first_step, county_half_pay); finished chapters stay finished.
# 2. 94 -> 95 (2.63): the count and the blazes became one listening ride, the race a calm ride on the city link. A save
#    on the count or the blazes listens along the trail (the old tasks' progress is dropped); the trishaw ride keeps its
#    progress; the race becomes the city-link ride; the board talk stays the board talk. Nothing is paid on the way, so
#    nothing can be paid twice. The Orange Line is no longer lit by a task: it turns solid when the chapter completes.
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
	if old_city is Dictionary and int(old_city.get("v", 0)) < MERGE_VERSION and not county_half_paid(save):
		quests.erase(QUEST)
	elif old_city is Dictionary and int(old_city.get("v", 0)) < MERGE_VERSION:
		old_city.step = clampi(int(old_city.get("step", 0)), 0, 2) + V94_COUNTY_STEPS
		old_city.v = MERGE_VERSION
	var county = quests.get(RETIRED)
	if county is Dictionary:
		quests.erase(RETIRED)
		if not county_half_paid(save) and not _finished(save, QUEST) and not quests.has(QUEST):
			var step := clampi(int(county.get("step", 0)), 0, V94_COUNTY_STEPS)
			if step >= V94_COUNTY_STEPS:
				for line in COUNTY_LINES: light(save, line)
			county.step = step; county.n = 0.0; county.v = MERGE_VERSION
			quests[QUEST] = county
	# The chapter's ride arrived with the merge: a save that finished it before gets the longboard once.
	if _finished(save, QUEST) and int(save.get("trail_merge", 0)) < MERGE_VERSION and not save.get("free_play", false):
		if save.get("owned") is Array and "longboard" not in save.owned: save.owned.append("longboard")
	if _finished(save, QUEST) or _finished(save, RETIRED) or quests.has(QUEST): save.trail_merge = maxi(int(save.get("trail_merge", 0)), MERGE_VERSION)
	_migrate_95(save)

static func _migrate_95(save: Dictionary) -> void:
	var qs = save.quests.get(QUEST)
	if qs is Dictionary and not _finished(save, QUEST) and int(qs.get("v", 0)) < LAYOUT_VERSION:
		var step: int = V94_TO_V95[clampi(int(qs.get("step", 0)), 0, V94_TO_V95.size() - 1)]
		qs.step = step; qs.n = 0.0; qs.v = LAYOUT_VERSION
		var tn = qs.get("tn")
		if tn is Dictionary:
			for task in ["count", "blaze", "race"]: tn.erase(task)
			if step != COUNTY_STEPS: tn.erase("trishaw")
		var r := record(save)
		if step == 0: r.lines.erase("green")
		elif "green" not in r.lines: r.lines.append("green")
		if step <= COUNTY_STEPS: r.lines.erase("blue")
		if step <= COUNTY_STEPS + 1: r.lines.erase("gold")
	if not _finished(save, QUEST) and save.get("trail_network") is Dictionary and save.trail_network.get("lines") is Array:
		save.trail_network.lines.erase("orange")  # the missing links turn solid only when the chapter completes
