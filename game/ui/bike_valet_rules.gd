extends RefCounted
# Bike Valet rules: pure state with no nodes, so a whole shift runs headless.
# bike_valet.gd feeds it input and time; bike_valet_board.gd draws it. Anything
# presentation should react to (sounds, pops, banners) is appended to `events`.
#
# A shift: festival riders queue at DROP-OFF. Tag a bike, park it in any open rack
# (its matching colour rack pays a bonus). Owners soon come back to PICKUP holding a
# claim ticket; find that bike in the racks and hand it over before patience runs
# out. Taking the wrong bike to PICKUP is a mix-up. Every clean handoff grows the
# streak multiplier; walkouts and mix-ups reset it. Arrivals speed up in waves.
# Nothing is a hard fail mid-shift: the shift always plays out, and passing only
# needs a handful of returns.

const W := 9
const H := 6
const DROP := Vector2i(0, 3)
const PICKUP := Vector2i(8, 3)
const START := Vector2i(4, 3)

# ---- Tuning (one row per difficulty tier: Easy, Medium, Hard) -------------------
# racks: parking bays. customers: riders per shift (incl. the untimed first one).
# goal: returns needed to pass. drop_patience / patience: seconds a rider waits in
# the drop-off line / an owner waits at pickup. visit: owner away time [min, max].
# gap: seconds between arrivals [first, last] (tempo rises across the shift).
# hint: seconds before the requested bike's rack glows. rush: chance of a ★ rider.
const TIERS := [
	{"racks": 3, "customers": 12, "goal": 4, "drop_patience": 18.0, "patience": 22.0, "visit": [4.0, 8.0], "gap": [6.0, 3.4], "hint": 0.0, "rush": 0.15},
	{"racks": 4, "customers": 14, "goal": 5, "drop_patience": 15.0, "patience": 18.0, "visit": [4.0, 7.0], "gap": [5.2, 2.8], "hint": 3.0, "rush": 0.2},
	{"racks": 6, "customers": 16, "goal": 6, "drop_patience": 13.0, "patience": 15.0, "visit": [3.0, 6.0], "gap": [4.6, 2.4], "hint": 5.0, "rush": 0.25},
]
const DURATION_CAP := 150.0        # safety stop; a played shift ends well before this
const DROP_QUEUE_MAX := 4          # arrivals wait off-screen while the line is this long
const RUSH_PATIENCE := 0.65        # ★ riders wait this fraction of normal patience
const RUSH_MULTIPLIER := 2         # ...and pay double
const PARK_POINTS := 20
const MATCH_POINTS := 30           # parked in the rack of the bike's own colour
const RETURN_POINTS := 100
const TIP_POINTS := 60             # scaled by the owner's remaining patience
const STREAK_STEP := 0.25          # multiplier gained per clean handoff
const STREAK_CAP := 8              # streak beyond this keeps counting but caps at x3
const QUICK_FRACTION := 0.6        # a "quick" return leaves at least this much patience
const LOW_PATIENCE := 0.3          # tickets turn red, a hurry cue plays, the hint shows
const CHALLENGE_BONUS := 250
const HELP_PER_WALKOUT := 0.4      # struggling? arrivals slow by this share per walkout...
const HELP_MAX := 1.2              # ...up to +120% gap
const HELP_RECOVERY := 0.15        # ...and tighten again with every return
const GOLD_PER_RIDER := 450        # 3-star score per rider (clean streaky runs land ~480-600)
const SILVER_SHARE := 0.7          # 2 stars: this share of riders returned
const WAVES := [[0.0, "Morning trickle"], [0.34, "LUNCH RUSH!"], [0.7, "ENCORE RUSH!"]]
const CHALLENGES := {
	"color": {"text": "Color-match %d parked bikes", "need": 4},
	"streak": {"text": "Reach a %d-handoff streak", "need": 6},
	"quick": {"text": "%d quick returns", "need": 3},
	"clean": {"text": "No mix-ups or walkouts", "need": 1},
}

var tier := 0
var config: Dictionary
var rng := RandomNumberGenerator.new()
var courier := START
var carrying := -1
var jobs: Array = []
var racks: Array = []
var served := 0
var mixups := 0
var walkouts := 0
var score := 0
var combo := 0
var best_combo := 0
var elapsed := 0.0
var running := false
var finished := false
var tutorial := true
var spawned := 0
var next_arrival := 0.0
var wave := 0
var help := 0.0                    # Mary pitches in: extra arrival gap after walkouts
var challenge := ""
var challenge_progress := 0
var challenge_done := false
var feedback := ""
var events: Array = []

var mistakes: int:
	get: return mixups + walkouts

static func config_for(level: int) -> Dictionary:
	var row: Dictionary = TIERS[clampi(level, 0, TIERS.size() - 1)].duplicate(true)
	row.duration = DURATION_CAP
	return row

func setup(level: int, seed_value := -1):
	tier = clampi(level, 0, TIERS.size() - 1)
	config = config_for(tier)
	if seed_value >= 0: rng.seed = seed_value
	else: rng.randomize()
	racks.resize(int(config.racks)); racks.fill(-1)
	challenge = CHALLENGES.keys()[rng.randi_range(0, CHALLENGES.size() - 1)]
	feedback = "Collect at DROP-OFF, park in a rack, return the right bike at PICKUP."

func begin():
	if running or finished: return
	running = true
	tick(0.0)

func stop():
	running = false; finished = true

# ---- Grid ------------------------------------------------------------------------
func rack_cell(slot: int) -> Vector2i:
	return Vector2i(2 + (slot % 3) * 2, 0 if slot < 3 else 5)

func is_rack(at: Vector2i) -> bool:
	for slot in racks.size():
		if at == rack_cell(slot): return true
	return false

func walkable(at: Vector2i) -> bool:
	return at.x >= 0 and at.x < W and at.y >= 0 and at.y < H and not is_rack(at)

func move(direction: Vector2i) -> bool:
	if not running or finished: return false
	var target := courier + direction
	# Racks are stations, approached from the aisle instead of walked through.
	if not walkable(target): return false
	courier = target
	return true

func near(at: Vector2i) -> bool:
	return courier.distance_to(at) <= 1.0

func rack_near() -> int:
	for slot in racks.size():
		if near(rack_cell(slot)): return slot
	return -1

# The aisle cell from which a rack is worked.
func rack_front(slot: int) -> Vector2i:
	return rack_cell(slot) + (Vector2i.DOWN if slot < 3 else Vector2i.UP)

func path_to(target: Vector2i) -> Array[Vector2i]:
	var frontier: Array[Vector2i] = [courier]
	var visited := {courier: courier}
	while not frontier.is_empty():
		var at: Vector2i = frontier.pop_front()
		if at == target: break
		for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + direction
			if visited.has(next) or not walkable(next): continue
			visited[next] = at; frontier.append(next)
	var path: Array[Vector2i] = []
	if not visited.has(target): return path
	var at := target
	while at != courier: path.push_front(at); at = visited[at]
	return path

# ---- Jobs ------------------------------------------------------------------------
func job(id: int) -> Dictionary:
	for j in jobs:
		if int(j.id) == id: return j
	return {}

static func tag(j: Dictionary) -> String:
	return ("★" if j.get("rush", false) else "") + "#%02d" % (int(j.id) + 1)

func active(j: Dictionary) -> bool:
	return j.state not in ["done", "missed"]

func open_racks() -> int:
	var count := 0
	for r in racks:
		if int(r) < 0: count += 1
	return count

func patience_fraction(j: Dictionary) -> float:
	if tutorial or not (j.state == "drop" or j.get("waiting", false)): return 1.0
	return clampf((float(j.deadline) - elapsed) / maxf(.01, float(j.patience_total)), 0.0, 1.0)

# Pickup tickets name their rack outright on Easy, after a short search on harder
# tiers, and always once the owner is running out of patience.
func hint_visible(j: Dictionary) -> bool:
	if not j.get("waiting", false) or j.state != "pickup": return false
	return tutorial or elapsed - float(j.called_at) >= float(config.hint) or patience_fraction(j) <= LOW_PATIENCE

func waiting_owners() -> Array:
	var out := []
	for j in jobs:
		if j.get("waiting", false) and j.state in ["pickup", "carry_out"]: out.append(j)
	out.sort_custom(func(a, b): return float(a.deadline) < float(b.deadline))
	return out

func drop_line() -> Array:
	return jobs.filter(func(j): return j.state == "drop")

# ---- Scoring ---------------------------------------------------------------------
func multiplier() -> float:
	return 1.0 + STREAK_STEP * float(mini(combo, STREAK_CAP))

func award(base: int) -> int:
	var points := roundi(float(base) * multiplier())
	score += points
	return points

func streak_up():
	combo += 1
	best_combo = maxi(best_combo, combo)
	if challenge == "streak": progress_challenge(combo, true)

func streak_break():
	if combo >= 3: emit("streak_lost", courier, "Streak lost")
	combo = 0

func progress_challenge(amount: int, absolute := false):
	if challenge_done: return
	challenge_progress = amount if absolute else challenge_progress + amount
	if challenge_progress >= int(CHALLENGES[challenge].need):
		challenge_done = true
		score += CHALLENGE_BONUS
		emit("challenge", courier, "Challenge +%d" % CHALLENGE_BONUS)

func challenge_text() -> String:
	var c: Dictionary = CHALLENGES[challenge]
	var need := int(c.need)
	var label := str(c.text) % need if "%d" in str(c.text) else str(c.text)
	if challenge_done: return "✓ " + label
	if challenge == "clean": return label
	return "%s  %d/%d" % [label, mini(challenge_progress, need), need]

func passed() -> bool:
	return served >= int(config.goal)

func stars() -> int:
	if not passed(): return 0
	var riders := int(config.customers)
	if served >= riders - 1 and score >= GOLD_PER_RIDER * riders: return 3
	if served >= ceili(SILVER_SHARE * riders): return 2
	return 1

func rating_title() -> String:
	return ["Shift over", "Got it done", "Smooth operator", "Valet legend"][stars()]

func wave_name() -> String:
	return "Practice" if tutorial else str(WAVES[wave][1]).capitalize().replace("!", "")

func emit(kind: String, at: Vector2i, text := "", extra := {}):
	var e := {"kind": kind, "cell": at, "text": text}
	e.merge(extra)
	events.append(e)

func take_events() -> Array:
	var out := events
	events = []
	return out

# ---- Actions ---------------------------------------------------------------------
func interact():
	if not running or finished: return
	if near(DROP): at_drop()
	elif near(PICKUP): at_pickup()
	else:
		var slot := rack_near()
		if slot >= 0: at_rack(slot)
	check_end()

func at_drop():
	if carrying >= 0:
		feedback = "Hands full. Park %s first." % tag(job(carrying)); emit("deny", DROP); return
	var line := drop_line()
	if line.is_empty():
		feedback = "Nobody in line. Watch PICKUP for owners."; emit("deny", DROP); return
	if open_racks() == 0:
		feedback = "Racks are full! Hand back a bike to free a rack."; emit("deny", DROP); return
	var j: Dictionary = line[0]
	carrying = int(j.id); j.state = "carry_in"
	feedback = "Tagged %s. Park it. Its own color rack pays a bonus!" % tag(j)
	emit("collect", DROP, tag(j), {"color": int(j.color)})

func at_pickup():
	if carrying < 0:
		var owners := waiting_owners()
		feedback = ("Owner %s wants their bike. Find it in the racks." % tag(owners[0])) if not owners.is_empty() else "No owners waiting yet."
		emit("deny", PICKUP); return
	var j := job(carrying)
	if j.state == "carry_in":
		feedback = "Park %s first. Its owner just went into the festival." % tag(j); emit("deny", PICKUP); return
	if j.get("waiting", false):
		serve(j); return
	# The owner at the counter shakes their head: this ticket is still out.
	mixups += 1
	streak_break()
	feedback = "Mix-up! %s's owner is still at the festival. Re-park it and check the claim tags." % tag(j)
	emit("mixup", PICKUP, "Not mine!")

func serve(j: Dictionary):
	var fraction := patience_fraction(j)
	var base := RETURN_POINTS + roundi(TIP_POINTS * fraction)
	if j.get("rush", false): base *= RUSH_MULTIPLIER
	streak_up()
	var points := award(base)
	j.state = "done"; j.waiting = false; carrying = -1; served += 1
	help = maxf(0.0, help - HELP_RECOVERY)
	var quick := fraction >= QUICK_FRACTION and not tutorial
	feedback = ("Quick handoff! " if quick else "Right bike! ") + "%s is back with its owner." % tag(j)
	emit("serve", PICKUP, "+%d" % points, {"quick": quick, "rush": j.get("rush", false), "color": int(j.color)})
	if quick and challenge == "quick": progress_challenge(1)
	if tutorial:
		tutorial = false; next_arrival = elapsed
		emit("go", PICKUP, "SHIFT START!")

func at_rack(slot: int):
	if carrying >= 0:
		if int(racks[slot]) >= 0:
			feedback = "Rack %d is full. Choose an open rack." % (slot + 1); emit("deny", rack_cell(slot)); return
		park(job(carrying), slot)
	elif int(racks[slot]) >= 0:
		take(job(int(racks[slot])), slot)
	else:
		feedback = "Rack %d is empty." % (slot + 1); emit("deny", rack_cell(slot))

func park(j: Dictionary, slot: int):
	racks[slot] = int(j.id); j.slot = slot; carrying = -1
	if j.state == "carry_in":
		j.state = "parked"
		j.ready_at = elapsed + (0.0 if tutorial else rng.randf_range(float(config.visit[0]), float(config.visit[1])))
		var matched := int(j.color) == slot
		streak_up()
		var points := award(PARK_POINTS + (MATCH_POINTS if matched else 0))
		feedback = ("Color match! " if matched else "Parked. ") + "%s is in rack %d." % [tag(j), slot + 1]
		emit("park", rack_cell(slot), ("Color match +%d" if matched else "+%d") % points, {"match": matched})
		if matched and challenge == "color": progress_challenge(1)
	else:
		j.state = "pickup" if j.get("waiting", false) else "parked"
		feedback = "%s moved to rack %d." % [tag(j), slot + 1]
		emit("repark", rack_cell(slot))

func take(j: Dictionary, slot: int):
	racks[slot] = -1; carrying = int(j.id); j.state = "carry_out"
	feedback = ("Owner %s is waiting at PICKUP. Go!" if j.get("waiting", false) else "Got %s. Is its owner at PICKUP yet?") % tag(j)
	emit("take", rack_cell(slot), tag(j))

# ---- Time ------------------------------------------------------------------------
func tick(dt: float):
	if not running or finished: return
	if not tutorial: elapsed += dt
	for j in jobs:
		if not active(j): continue
		if j.state in ["parked", "carry_out"] and not j.get("waiting", false) and elapsed >= float(j.ready_at):
			call_owner(j)
		elif (j.state == "drop" or j.get("waiting", false)) and not tutorial:
			if elapsed > float(j.deadline): walk_out(j)
			elif not j.get("warned", false) and patience_fraction(j) <= LOW_PATIENCE:
				j.warned = true; emit("hurry", DROP if j.state == "drop" else PICKUP, "Hurry " + tag(j))
	spawn_due()
	check_end()

func call_owner(j: Dictionary):
	j.waiting = true; j.called_at = elapsed; j.warned = false
	if j.state == "parked": j.state = "pickup"
	j.patience_total = float(config.patience) * (RUSH_PATIENCE if j.rush else 1.0)
	j.deadline = elapsed + float(j.patience_total)
	feedback = "Owner back with claim tag %s!" % tag(j)
	emit("call", PICKUP, tag(j), {"color": int(j.color)})

func walk_out(j: Dictionary):
	walkouts += 1
	streak_break()
	help = minf(HELP_MAX, help + HELP_PER_WALKOUT)
	next_arrival += HELP_PER_WALKOUT * float(config.gap[1])
	if j.state == "drop":
		feedback = "%s gave up waiting and locked up on a lamppost." % tag(j)
		emit("walkout", DROP, "Walked off")
	else:
		# Mary covers the return so the bike never strands a rack.
		if int(j.slot) >= 0 and int(racks[int(j.slot)]) == int(j.id): racks[int(j.slot)] = -1
		if carrying == int(j.id): carrying = -1
		feedback = "Mary handed %s back for you. Keep the line moving!" % tag(j)
		emit("walkout", PICKUP, "Mary covered")
	j.state = "missed"; j.waiting = false

func spawn_due():
	if spawned >= int(config.customers) or elapsed < next_arrival or (tutorial and spawned > 0): return
	if drop_line().size() >= DROP_QUEUE_MAX:
		next_arrival = elapsed + 1.0; return
	var rush := not tutorial and rng.randf() < float(config.rush)
	var patience := float(config.drop_patience) * (RUSH_PATIENCE if rush else 1.0)
	jobs.append({"id": spawned, "slot": -1, "state": "drop", "color": rng.randi_range(0, racks.size() - 1), "rush": rush,
		"deadline": elapsed + patience, "patience_total": patience, "ready_at": 0.0, "waiting": false, "called_at": 0.0, "warned": false})
	spawned += 1
	var share := float(spawned - 1) / float(maxi(1, int(config.customers) - 1))
	var gap: Array = config.gap
	next_arrival = elapsed + lerpf(float(gap[0]), float(gap[1]), share) * rng.randf_range(.85, 1.15) * (1.0 + help)
	for w in range(WAVES.size() - 1, wave, -1):
		if share >= float(WAVES[w][0]):
			wave = w; emit("wave", DROP, str(WAVES[w][1])); break
	if rush: emit("rush", DROP, "★ Rush rider")

func check_end():
	if finished: return
	var busy := jobs.any(active)
	if elapsed >= DURATION_CAP or (spawned >= int(config.customers) and not busy):
		finished = true; running = false
		if challenge == "clean" and mixups == 0 and walkouts == 0 and served > 0: progress_challenge(1)
		emit("finish", courier, rating_title(), {"stars": stars()})

# ---- Guidance --------------------------------------------------------------------
# One suggested task keeps the screen readable; it never decides for the player
# during the timed shift (Y only walks there), and pickups wait for their hint.
func next_task() -> Dictionary:
	if carrying >= 0:
		var j := job(carrying)
		if j.state == "carry_in":
			var slot := best_rack(int(j.color))
			if slot >= 0:
				return {"cell": rack_cell(slot), "text": ("Park %s in its color rack %d" if slot == int(j.color) else "Park %s in rack %d") % [tag(j), slot + 1]}
		if j.get("waiting", false): return {"cell": PICKUP, "text": "Hand %s to its owner →" % tag(j)}
		var spare := best_rack(-1)
		return {"cell": rack_cell(spare) if spare >= 0 else PICKUP, "text": "Wrong ticket? Re-park %s" % tag(j)}
	for j in waiting_owners():
		if j.state != "pickup": continue
		if hint_visible(j): return {"cell": rack_cell(int(j.slot)), "text": "Fetch %s from rack %d" % [tag(j), int(j.slot) + 1]}
		return {"cell": Vector2i(-1, -1), "text": "Owner shows tag %s. Find that bike in the racks!" % tag(j)}
	var line := drop_line()
	if not line.is_empty(): return {"cell": DROP, "text": "← Tag the next bike (%d waiting)" % line.size()}
	return {"cell": Vector2i(-1, -1), "text": "All parked. Owners will be back soon."}

# Matching colour if open, else the open rack nearest the courier.
func best_rack(color: int) -> int:
	if color >= 0 and color < racks.size() and int(racks[color]) < 0: return color
	var best := -1
	for slot in racks.size():
		if int(racks[slot]) >= 0: continue
		if best < 0 or courier.distance_to(rack_front(slot)) < courier.distance_to(rack_front(best)): best = slot
	return best
