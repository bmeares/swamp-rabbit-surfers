extends RefCounted
# A Greenville Welcome (Shannon Lavrin's chapter, q_shannon_tour): every rule, place and tuning number,
# free of nodes, so checks test them directly. 2.62 rebuild (Bennett: "The tour group mission is now just
# confusing" / "the whole chapter changes rules too often"; "These are supposed to be delegates from Harvard
# but they are acting like children"). One rule for the whole chapter:
#   The delegation follows you. Lead them stop to stop along the gold line.
# A visiting delegation from Harvard (faculty and graduate researchers, never named) walks the line behind you
# at an adult pace. Get too far ahead and the group indicator shows the gap; slow down or wait and they catch
# up. Nobody wanders off, nothing fails. At each stop they gather, one of them says one line, and the stop's
# lore card is filed. The only button press is the group photo on Main Street (Use on the spot). Then Shannon
# lends her e-bike and the same gold line leads past City Hall (the welcome bags) to the delegation's trolley.
# One star card at the end: a star for finishing, one for keeping the group together, one for the time.
# Presentation: greenville_welcome/tour.gd; coordinator and hooks: greenville_welcome/mission.gd.

const QUEST := "q_shannon_tour"
const STEP_TYPE := "greenville_welcome"
const VERSION := 94                 # qs.gw_v: the progress layout this save was migrated to (93 = the 2.61.0 beats)
const SAVE_KEY := "greenville_welcome"   # save-level record: the tour result and the group photo (kept after the quest)
const GROUP := 6                    # delegates (the performance cap; delegates.gd builds at most this many)
const OBJECTIVE_WORDS := 8          # every objective line is this short or shorter

# --- the stops ---------------------------------------------------------------------------------
# World x/z of each stop, the landmark the delegation turns to, the objective lines and the one spoken line.
# `step`: the quest step that ends when you arrive (its lore card is that stop's; content.advance files it).
# `press`: the stop needs one Use on the spot. `wheels`: reached on Shannon's e-bike (no group to lead).
const STOPS := [
	{"id": "meet", "name": "Main Street bridge", "xz": Vector2(-18.7, -7.4), "look": Vector2(-25.0, -14.0), "step": -1,
		"meet": "Meet the delegation by the Main Street bridge",
		"speaker": "Delegate", "line": "Thank you for meeting us. We'd like to see what the river did for downtown."},
	{"id": "overlook", "name": "The falls", "xz": Vector2(-21.5, 59.8), "look": Vector2(12.0, 58.0), "step": 0,
		"lead": "Lead the delegation to the falls", "meet": "Rejoin the delegation at the falls",
		"speaker": "Delegate", "line": "A four-lane bridge hid these falls until 2002. Taking it down was a bold call."},
	{"id": "bridge", "name": "Below the Liberty Bridge", "xz": Vector2(-38.0, 97.6), "look": Vector2(-33.7, 100.5), "step": 1,
		"lead": "Lead the delegation below the Liberty Bridge", "meet": "Rejoin the delegation below the Liberty Bridge",
		"speaker": "Delegate", "line": "Cables on one side only. I'd like to see the engineering drawings."},
	{"id": "lawn", "name": "Falls Park lawn", "xz": Vector2(-64.5, 113.5), "look": Vector2(-114.2, 95.4), "step": 2,
		"lead": "Lead the delegation to the Falls Park lawn", "meet": "Rejoin the delegation on the Falls Park lawn",
		"speaker": "Delegate", "line": "A garden club started all this? Patient work, and it shows."},
	{"id": "photo", "name": "Main Street", "xz": Vector2(79.0, -206.8), "look": Vector2(72.0, -209.4), "step": -1, "press": true, "lore": 3,
		"lead": "Lead the delegation to Main Street", "meet": "Rejoin the delegation on Main Street",
		"press_line": "Take the delegation's photo on the spot",
		"speaker": "Delegate", "line": "Two lanes and trees where four lanes ran. That took nerve in 1979."},
	{"id": "bags", "name": "City Hall", "xz": Vector2(89.0, -329.0), "look": Vector2(83.0, -326.0), "step": -1, "wheels": true,
		"lead": "Ride to City Hall for the welcome bags",
		"speaker": "Shannon", "line": "Thank you. Their trolley is waiting up Main Street."},
	{"id": "trolley", "name": "The delegation's trolley", "xz": Vector2(226.0, -682.0), "look": Vector2(226.0, -682.0), "step": 3, "wheels": true,
		"lead": "Ride the bags to the delegation's trolley",
		"speaker": "Delegate", "line": "Thank you. We leave with pages of notes, mostly on how you paid for it."},
]
const MOUNT_LINE := "Hop on Shannon's e-bike"
const LAST := 6
const PHOTO := 4

# The gold line of each leg on foot (leg k runs from stop k-1 to stop k), on walkable ground checked in the
# actual world (check_b93_greenville_welcome; the paths are data/story_routes.json's walking network): the
# Swamp Rabbit Trail along the river from the Main Street bridge to the brick overlook at the falls, under the
# Liberty Bridge and on to where the lawn meets it without a wall, up the lawn, past the round stage and the
# Passerelle to Main Street, then Main Street's east sidewalk to the photographer's spot: down its middle, with room
# either side for the two who walk beside you between the parked cars and the trees, lamps and benches.
const ROUTES := {
	1: [Vector2(-18.7, -7.4), Vector2(-16.0, -3.8), Vector2(-12.6, 5.5), Vector2(-7.8, 12.1), Vector2(-4.3, 19.4), Vector2(-4.1, 27.6), Vector2(-4.7, 31.7),
		Vector2(-7.0, 39.6), Vector2(-10.7, 46.9), Vector2(-13.2, 50.3), Vector2(-20.9, 58.4), Vector2(-21.5, 59.8)],
	2: [Vector2(-21.5, 59.8), Vector2(-23.1, 62.6), Vector2(-25.1, 66.9), Vector2(-27.7, 76.1), Vector2(-31.2, 84.1), Vector2(-38.0, 97.6)],
	3: [Vector2(-38.0, 97.6), Vector2(-47.2, 110.9), Vector2(-57.5, 120.3), Vector2(-62.5, 119.6), Vector2(-64.3, 117.0), Vector2(-64.5, 113.5)],
	4: [Vector2(-64.5, 113.5), Vector2(-61.2, 107.0), Vector2(-61.2, 91.0), Vector2(-60.6, 72.0), Vector2(-61.8, 62.5), Vector2(-65.5, 52.0), Vector2(-65.5, 48.0),
		Vector2(-67.5, 45.5), Vector2(-68.0, 36.5), Vector2(-69.5, 32.5), Vector2(-66.0, 27.0), Vector2(-62.1, 21.7),
		Vector2(-58.4, 17.0), Vector2(-56.0, 13.9), Vector2(-52.3, 9.2), Vector2(-48.6, 4.4), Vector2(-45.8, 0.9), Vector2(-42.4, -4.0), Vector2(-40.2, -7.0),
		Vector2(-36.8, -11.9), Vector2(-33.3, -16.8), Vector2(-29.9, -21.8), Vector2(-22.9, -31.6),
		Vector2(-15.8, -41.7), Vector2(-9.7, -50.4), Vector2(-2.5, -60.0), Vector2(4.7, -69.6), Vector2(9.8, -76.5), Vector2(12.5, -79.1), Vector2(14.9, -83.2), Vector2(15.9, -86.8),
		Vector2(19.6, -89.6), Vector2(22.3, -92.8), Vector2(23.8, -96.2), Vector2(26.2, -100.6), Vector2(28.2, -103.6), Vector2(29.1, -106.0), Vector2(29.5, -111.0), Vector2(31.0, -115.0), Vector2(32.6, -119.0), Vector2(32.4, -123.0),
		Vector2(33.0, -126.6), Vector2(34.6, -129.8), Vector2(35.8, -131.4), Vector2(38.2, -133.6), Vector2(40.6, -139.6), Vector2(42.6, -142.6), Vector2(44.2, -150.0), Vector2(45.6, -154.6), Vector2(47.4, -159.4),
		Vector2(51.5, -167.6), Vector2(52.7, -172.8), Vector2(55.5, -177.2), Vector2(57.9, -185.4), Vector2(59.6, -189.0), Vector2(60.5, -193.5), Vector2(60.9, -197.0), Vector2(61.4, -199.7),
		Vector2(62.6, -201.4), Vector2(66.0, -201.8), Vector2(79.0, -206.8)],
}
# From the photographer's spot to the street: south of the cars parked along the curb.
const PAST_THE_CARS := [Vector2(76.5, -213.0), Vector2(68.5, -215.0), Vector2(60.2, -216.0)]
# Main Street's centre line from the Falls Park end to past the trolley stop (data/world.json roads, in order):
# the e-bike legs keep to its right-hand lane.
const LANE_M := 1.7
const MERGE_M := 8.0                # they turn into the street and out of it at a slant, the way a bicycle does
const MAIN_STREET := [Vector2(1.2, -81.5), Vector2(12.6, -101.1), Vector2(14.5, -104.5), Vector2(19.5, -115.0), Vector2(59.8, -222.6),
	Vector2(62.9, -231.1), Vector2(64.9, -236.3), Vector2(66.9, -241.8), Vector2(70.1, -250.2), Vector2(80.2, -277.2), Vector2(96.3, -320.3),
	Vector2(103.2, -338.6), Vector2(106.9, -348.5), Vector2(110.0, -356.8), Vector2(111.5, -360.8), Vector2(116.2, -373.4), Vector2(135.9, -426.2),
	Vector2(145.5, -451.6), Vector2(149.2, -461.6), Vector2(153.9, -474.1), Vector2(192.0, -575.9), Vector2(193.2, -579.0), Vector2(196.1, -587.0),
	Vector2(201.6, -600.8), Vector2(227.0, -665.4), Vector2(231.3, -676.3), Vector2(235.5, -687.9)]
const CURB_M := 6.0                 # the trolley parks this far from Main Street's centre line
const NOSE_M := 5.9                 # from its middle to the first of the six, who wait before its nose (it is 9 m long)
const TROLLEY_STOP := Vector2(9.5, 1.4)   # the line ends beside them: so far before its middle, so far out from the curb

# --- tuning ---------------------------------------------------------------------------------------
# b95 (owner: "make the delegates walk faster"; was 3.6 m/s, together 14 m, apart 42 m, par 7:00/6:30/6:00): the
# group keeps your own pace on foot (player.gd MODES.walk 4.8 m/s, so walking you are never held back) and hurries
# to close a gap: from FAR_M behind they speed up, reaching CATCH_V at CATCH_M (a board at 10-11 m/s still pulls
# ahead, but a wait at the stop is short). The together band widens a little with the pace (15 / 45 m) but a
# sprint ahead on foot still shows: the group's catch-up stays under your sprint.
const GROUP_V := 4.8                # m/s: the delegation's pace (your on-foot cruise; sprinting or wheels pull ahead)
const CATCH_V := 5.8                # m/s: their pace when far behind you (ramps up from GROUP_V between FAR_M and CATCH_M)
const CATCH_M := 90.0               # m: they hurry at full CATCH_V this far behind
const TRAIL_M := 3.0                # they walk this far behind you along the line
const CLOSE_M := 15.0               # the group within this of you along the line: together
const FAR_M := 45.0                 # ... and this far: apart (the indicator falls off linearly between)
const MEET_M := 9.0                 # walking up to a waiting delegation this close rejoins them
const ARRIVE_M := 6.0               # you at a stop this close ...
const GROUP_ARRIVE_M := 4.0         # ... and the group's head this close to the end of the line: arrived
const PHOTO_SPOT_M := 2.6           # Use counts this close to the photographer's spot
const STOP_HOLD_S := 5.5            # the group gathers, everybody looks, and the line plays before the next leg starts
const ADMIRE_S := 3.8               # the group photo is held up this long before Shannon calls about her e-bike
const BAG_M := 7.0                  # riding this close to City Hall's bags picks them up
const TROLLEY_M := 10.0             # stopping this close to the trolley arrives (slower than ARRIVE_V)
const ARRIVE_V := 7.0
const BIKE_SIDE_M := 2.4            # Shannon's e-bike waits this far beside you after the photo
const TOGETHER_BY_LEVEL := [.7, .75, .8]  # Easy keeps the original brisk walking allowance.
const PAR_S_BY_LEVEL := [360.0, 330.0, 300.0]   # tour seconds for the third star (Easy, Medium, Hard; b95: the faster group)

# --- the photo stop (the line of delegates on the lawn beside Main Street, facing the photographer) --
const PHOTO_LINE := Vector2(72.0, -209.4)
const PHOTO_FACE := Vector2(0.936, 0.35)
const PHOTO_EYE_H := 1.55
const LINE_GAP := 1.0
const CAPTION := "A Greenville Welcome · The Harvard delegation on Main Street"

static func help(_task := "") -> String:
	return "A delegation from Harvard is visiting. They follow you as a group: lead them stop to stop along the gold line. They keep up with you on foot and hurry when they fall behind, so if you race far ahead the group indicator shows the gap; slow down or wait and they catch up. Nobody gets lost and nothing fails. At each stop they gather and the stop's Greenville Note is filed. On Main Street, stand on the photographer's spot and press Use once for the group photo (it joins your postcards). Then Shannon lends you her e-bike: switch wheels and follow the same gold line past City Hall for the welcome bags to the delegation's trolley. Stars: finishing, keeping the group together, and the total time."

# --- objectives ---------------------------------------------------------------------------------
# phase: "wait" (the group stands at stop `at`, you are not with them), "lead" (on the way to stop at + 1),
# "stop" (arrived, the line plays), "press" (the photo is waiting), "mount" (the e-bike), "card".
const FAREWELL := "Say goodbye to the delegation"
static func objective(at: int, phase: String) -> String:
	match phase:
		"wait": return str(STOPS[at].meet)
		"press": return str(STOPS[at].press_line)
		"mount": return MOUNT_LINE
		"lead": return str(STOPS[mini(at + 1, LAST)].lead)
		"stop":   # the stop's moment: already the next thing to do, so the line never flips meaning on the way
			if at >= LAST: return FAREWELL
			if STOPS[at].get("press", false): return str(STOPS[at].press_line)
			return str(STOPS[at + 1].lead)
	return FAREWELL

static func words(text: String) -> int:
	return text.split(" ", false).size()

# --- the line ---------------------------------------------------------------------------------------
static func lengths(pts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0])
	for i in range(1, pts.size()): out.append(out[-1] + (pts[i] as Vector2).distance_to(pts[i - 1]))
	return out

static func length(pts: Array) -> float:
	return lengths(pts)[-1] if pts.size() > 1 else 0.0

static func point_at(pts: Array, s: float) -> Vector2:
	if pts.is_empty(): return Vector2.INF
	if pts.size() == 1 or s <= 0.0: return pts[0]
	var acc := 0.0
	for i in range(1, pts.size()):
		var seg: float = (pts[i] as Vector2).distance_to(pts[i - 1])
		if acc + seg >= s: return (pts[i - 1] as Vector2).lerp(pts[i], (s - acc) / maxf(seg, .001))
		acc += seg
	return pts[-1]

static func dir_at(pts: Array, s: float) -> Vector2:
	var a := point_at(pts, s - 1.0)
	var b := point_at(pts, s + 1.0)
	return (b - a).normalized() if a.distance_to(b) > .01 else Vector2(0, -1)

# Distance along the line of the point on it nearest `p`.
static func project(pts: Array, p: Vector2) -> float:
	var best := INF
	var best_s := 0.0
	var acc := 0.0
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]; var b: Vector2 = pts[i]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := q.distance_to(p)
		if d < best: best = d; best_s = acc + a.distance_to(q)
		acc += a.distance_to(b)
	return best_s

# The leg on wheels up Main Street: from `from` (by way of `via`) into the right-hand lane, along it, and off to `to`.
static func road_leg(road: Array, from: Vector2, to: Vector2, via := []) -> Array:
	var out: Array = [from] + via
	var s0 := project(road, out[-1]) + MERGE_M
	var s1 := project(road, to) - MERGE_M
	var at: Array = [s0]
	var acc := 0.0
	for i in range(1, road.size()):
		acc += (road[i] as Vector2).distance_to(road[i - 1])
		if acc > s0 + 1.0 and acc < s1 - 1.0: at.append(acc)
	at.append(s1)
	for s: float in at:
		var way := dir_at(road, s)
		out.append(point_at(road, s) + Vector2(-way.y, way.x) * LANE_M)
	out.append(to)
	return out

# The trolley parks at the Main Street curb nearest `target`, its door to the sidewalk: {xz, yaw, sidewalk, stop}.
static func trolley_spot(target := Vector2(226.0, -682.0)) -> Dictionary:
	var best := target
	var best_d := INF
	var dir := Vector2(.35, -.94)
	for k in MAIN_STREET.size() - 1:
		var a: Vector2 = MAIN_STREET[k]; var b: Vector2 = MAIN_STREET[k + 1]
		var q := Geometry2D.get_closest_point_to_segment(target, a, b)
		if q.distance_to(target) < best_d: best_d = q.distance_to(target); best = q; dir = (b - a).normalized()
	if dir.y > 0.0: dir = -dir
	var across := Vector2(-dir.y, dir.x)
	var curb := best + across * CURB_M
	if (best - across * CURB_M).distance_to(target) < curb.distance_to(target): curb = best - across * CURB_M; dir = -dir
	var side := (curb - best).normalized()
	return {"xz": curb, "yaw": atan2(-dir.x, -dir.y), "sidewalk": side, "stop": curb + dir * TROLLEY_STOP.x - side * TROLLEY_STOP.y}

# The line of leg k (to stop k). Legs on foot are authored; the two on wheels follow Main Street.
static func leg(k: int) -> Array:
	if ROUTES.has(k): return ROUTES[k]
	if k == 5: return road_leg(MAIN_STREET, STOPS[PHOTO].xz, STOPS[5].xz, PAST_THE_CARS)
	if k == 6: return road_leg(MAIN_STREET, STOPS[5].xz, trolley_spot().stop)
	return []

# --- the group ------------------------------------------------------------------------------------
# New progress kept inside the active quest (qs.gw): the stop the group last reached (`at`) and whether its
# moment is over (`done`), the tour's clock and the together tally.
static func new_progress() -> Dictionary:
	return {"at": 0, "done": false, "mounted": false, "sum": 0.0, "time": 0.0, "seconds": 0.0}

# One step of the delegation along the line: their head `s_group` walks toward TRAIL_M behind your place on the
# line `s_you` (all the way to the end once you stand at the stop) at group_pace. Never backwards, never past you.
static func group_step(s_group: float, s_you: float, line_len: float, at_stop: bool, dt: float) -> float:
	var goal := line_len if at_stop else clampf(s_you - TRAIL_M, 0.0, line_len)
	if goal <= s_group: return s_group
	return minf(goal, s_group + group_pace(goal - s_group) * dt)

# Their pace with `lag` metres still to cover: GROUP_V (your own on-foot pace) up to FAR_M, then hurrying, up to
# CATCH_V by CATCH_M (a rider on wheels far ahead; a sprint ahead on foot still shows on the indicator).
static func group_pace(lag: float) -> float:
	return lerpf(GROUP_V, CATCH_V, clampf((lag - FAR_M) / (CATCH_M - FAR_M), 0.0, 1.0))

# How far behind you the delegation is, along the line (standing beside the line or cutting a corner costs
# nothing; walking on ahead does).
static func gap(s_you: float, s_group: float) -> float:
	return maxf(0.0, s_you - s_group)

# 1 with you, 0 far apart, linear between.
static func closeness(gap: float) -> float:
	return clampf(1.0 - (gap - CLOSE_M) / (FAR_M - CLOSE_M), 0.0, 1.0)

static func indicator_words(gap: float) -> String:
	var c := closeness(gap)
	if c >= .999: return "With you"
	if c > .4: return "A little behind you"
	return "The delegation is behind you"

static func tally(state: Dictionary, together: float, dt: float) -> void:
	state.sum = float(state.get("sum", 0.0)) + together * dt
	state.time = float(state.get("time", 0.0)) + dt

static func together_avg(state: Dictionary) -> float:
	return float(state.sum) / float(state.time) if float(state.get("time", 0.0)) > .01 else 1.0

static func par_s(level: int) -> float:
	return PAR_S_BY_LEVEL[clampi(level, 0, PAR_S_BY_LEVEL.size() - 1)]

static func together_target(level: int) -> float:
	return TOGETHER_BY_LEVEL[clampi(level, 0, TOGETHER_BY_LEVEL.size() - 1)]

# The star card: one for finishing, one for keeping the group together, one for the time.
static func stars(state: Dictionary, level: int) -> int:
	return 1 + int(together_avg(state) >= together_target(level)) + int(float(state.get("seconds", 0.0)) <= par_s(level))

static func star_text(n: int) -> String:
	return "%d star%s" % [clampi(n, 0, 3), "" if clampi(n, 0, 3) == 1 else "s"]

static func clock_text(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]

# --- saves -------------------------------------------------------------------------------------------
# An active save from 2.61.0 (four beats: walk, pennants, photo, e-bike; gw_v 93) or older (the same step
# indices) lands at the matching stop, so nobody repeats what they finished and nobody is stuck:
#   old step 0 (the walk)      -> meet the delegation by the Main Street bridge (step 0)
#   old step 1 (the pennants)  -> the group waits below the Liberty Bridge, next the lawn (step 2)
#   old step 2 (the photo)     -> the group waits on Main Street for the photo (step 3)
#   old step 3 (the e-bike)    -> the photo is done: Shannon's e-bike (step 3)
# The steps' lore cards moved with their stops (old step i's card is new step LORE_MAP[i]); filed card keys
# are renamed to match, so the journal keeps exactly the same cards. Completed saves are never touched.
const LORE_MAP := [2, 1, 3, 0]
static func migrate(s: Dictionary) -> void:
	var quests = s.get("quests", {})
	var qs = quests.get(QUEST) if quests is Dictionary else null
	if not qs is Dictionary: return
	if int(qs.get("gw_v", 0)) >= VERSION: return
	var old := clampi(int(qs.get("step", 0)), 0, 3)
	var gw := new_progress()
	match old:
		0: qs.step = 0; gw.at = 0; gw.done = false
		1: qs.step = 2; gw.at = 2; gw.done = true
		2: qs.step = 3; gw.at = PHOTO; gw.done = false
		3: qs.step = 3; gw.at = PHOTO; gw.done = true
	for field in ["cargo", "via", "world_activity", "world_route", "l0"]: qs.erase(field)
	qs.n = 0.0
	qs.gw = gw
	qs.gw_v = VERSION
	var seen = s.get("mission_lore")
	if seen is Array:
		var renamed: Array = []
		for key in seen:
			var k := str(key)
			if k.begins_with(QUEST + ":"):
				var i := int(k.get_slice(":", 1))
				k = "%s:%d" % [QUEST, LORE_MAP[i] if i >= 0 and i < LORE_MAP.size() else i]
			renamed.append(k)
		s.mission_lore = renamed

# main._apply_play: Shannon's e-bike is lent once the photo is taken.
static func loans_ebike(save: Dictionary) -> bool:
	var quests = save.get("quests", {})
	var qs = quests.get(QUEST) if quests is Dictionary else null
	if not (qs is Dictionary and int(qs.get("gw_v", 0)) >= VERSION and int(qs.get("step", 0)) >= 3): return false
	var gw = qs.get("gw")
	return gw is Dictionary and (int(gw.get("at", 0)) > PHOTO or (int(gw.get("at", 0)) == PHOTO and bool(gw.get("done", false))))
