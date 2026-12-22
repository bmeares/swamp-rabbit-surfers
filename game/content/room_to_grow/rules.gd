extends RefCounted
# Room to Grow (b93, Bennett: "Redesign the Tina Belge mission too."): every rule and
# tuning number of Tina's chapter, free of nodes, so fixtures test them directly.
# Three beats, one quest step each (the step indices and their lore keys predate b93):
#   0 yard      Yard raising: carry four pieces into the play yard; the world shows
#               three signals (seats see play, a short pickup path, a quiet garden).
#   1 kit_run   Kit run: the play kits ride on Tina's cargo bike; rough riding wobbles
#               the stack and spills kits, which are scooped back by riding over them.
#   2 opening   Opening day: hand each child the kit they ask for, then celebrate.
# Nothing here fails: any yard can open, every ride arrives, every child gets a kit.
# Presentation: room_to_grow/*_beat.gd; coordinator: room_to_grow/mission.gd.

const QUEST := "q_tima_daycare"
const STEP_TYPE := "room_to_grow"
const BEATS := ["yard", "kit_run", "opening"]
const VERSION := 93                 # qs.rtg_v: the step layout this save was migrated to
const SAVE_KEY := "room_to_grow"    # save-level record: the yard the player built, the stars

# --- Beat 1 · yard raising -------------------------------------------------------------
const GRID := 4                     # cells per side
const CELL_M := 2.2                 # metres per cell (the yard fits the verified ±6.4 m lawn)
const GATE_CELL := 8                # row 2, column 0: the IN gate opens on its west side
const PIECES := ["play", "seat", "pickup", "garden"]
const NAMES := {"play": "Play corner", "seat": "Caregiver seats", "pickup": "Pickup desk", "garden": "Quiet garden"}
const FAN_RANGE := 3                # cells the caregivers can watch
const FAN_HALF_DEG := 50.0          # half-width of the sight-line fan
const SHORT_PATH := 2               # cells walked from the gate to the pickup desk, at most
const SIGNALS := ["sight", "path", "quiet"]
const SIGNAL_NAMES := {"sight": "Grown-ups see play", "path": "Short pickup path", "quiet": "Quiet garden"}
const TIP_AFTER_S := 35.0           # Tina offers her tip after this long without three greens
# A good layout: the default yard for saves that finished before b93, and Tina's reference.
const GOOD_LAYOUT := {"pickup": [8, 1], "play": [3, 0], "seat": [7, 0], "garden": [12, 0]}
const DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]   # north, east, south, west

# --- Beat 2 · kit run -------------------------------------------------------------------
const KITS := 6
# The game's brake is all-or-nothing (rolling.gd: about 36 m/s² on the cargo bike), so the stack judges how much
# speed one squeeze sheds: a short dab is free, a long stop from cruising speed wobbles, a stop from a sprint spills.
const BRAKE_DECEL := 6.0            # m/s²: slowing faster than this is braking (coasting is gentler)
const BRAKE_FREE_DV := 4.0          # m/s one squeeze may shed before the stack notices
const BRAKE_GAIN := 0.12            # wobble per m/s shed beyond that
const BRAKE_RESET_S := 0.5          # off the brake this long: the next squeeze starts fresh
const BRAKE_MIN_SPEED := 3.0        # m/s before the sample: a bike nudging a kerb at walking pace shakes nothing
const CRASH_DECEL := 50.0           # m/s²: harder than any brake: the bike hit something
const CRASH_KICK := 0.5
const SWERVE_LATERAL := 9.0         # m/s² sideways (speed x turn rate): a street corner at cruising speed is fine
const SWERVE_GAIN := 0.08
const HOP_KICK := 0.45              # a landing after this much air time ...
const HOP_AIR_S := 0.3              # ... (a curb hop or jump)
const WOBBLE_DECAY := 0.3           # per second of calm riding
const SPILL_AT := 1.0
const SPILL_RESET := 0.35           # the stack settles a little after a kit falls
const JOLT := 0.12                  # a gain this big in one sample breaks the smooth streak
const STREAK_STEP_S := 8.0          # seconds of smooth riding per streak level
const STREAK_MIN_SPEED := 2.5       # m/s: standing still is not a streak
const SCOOP_M := 2.8                # ride this close to a spilled kit to scoop it back
const LEAN_MAX_DEG := 22.0          # the stack leans this far at the spill point
const FAMILIES := 3                 # optional "wave to a family" beats along the route
const FAMILY_AT := [0.3, 0.55, 0.8] # share of the route
const WAVE_ZONE_M := 8.0
const WAVE_SPEED := 4.0             # m/s: slow enough to hand over a flyer
const WAVE_BELL_S := 5.0            # the bell counts this long
const ARRIVE_M := 12.0
const LEVEL_GAIN := [0.75, 1.0, 1.2] # wobble gains by difficulty (Easy is gentlest)

# --- Beat 3 · opening day ---------------------------------------------------------------
const KIT_TYPES := ["ball", "blocks", "paint", "books"]
const KIT_KEYS := {"ball": "left", "blocks": "up", "paint": "right", "books": "down"}
const KIT_NAMES := {"ball": "Ball", "blocks": "Blocks", "paint": "Paint", "books": "Books"}
const KIDS_BY_LEVEL := [6, 7, 8]
const KIDS_AT_ONCE := 3
const STAR_3_MISSES := 1
const STAR_2_MISSES := 3
const WALK_SPEED := 2.4             # m/s the first child walks up ...
const WALK_SPEED_STEP := 0.3        # ... and each later one a little faster
const MIND_CHANGES := [1, 1, 2]     # children (by level) who change their mind once, all in the later half
const MIND_AFTER_S := 0.9           # seconds after asking before such a child changes their mind

# Help text per beat (pause -> mission help).
static func help(task: String) -> String:
	match task:
		"yard": return "Walk to the drop pile and press Use to pick up a piece; press Use again to set it on the tile in front of you. You set it down facing the way you face, so turn to aim the caregiver seats. Use on a placed piece picks it back up. The yard shows three signals: a sight-line fan from the seats (green when it covers the play corner), a walking path from the IN gate to the pickup desk (green when short and clear of the play corner) and a ripple around the garden (green when it is away from the noisy play corner). With empty hands, Use asks Tina for a tip. Any finished yard can open: ring the gate bell (Use at the IN gate). Three greens open it at once. Stars count the green signals."
		"kit_run": return "Tina lends you her cargo bike: switch to it (Switch wheels) or press Use beside it. Ride the play kits to the neighborhood play space (about half a mile). Long stops on the brake, crashes, sharp swerves at speed and curb hops shake the stack (coast to slow down; a quick dab of the brake is fine); the meter shows the wobble. When it tops out a kit falls off: ride over it to scoop it back. Smooth riding builds a streak. Optional: slow down near a waving family and ring your bell to hand them a flyer. Every ride arrives; kits aboard, few spills and flyers earn stars."
		"opening": return "Children come up one at a time and show what they want: a ball, blocks, paint or books. Hand them the matching kit with the arrow keys or WASD, the D-pad or left stick, 1-4, or tap the buttons. A wrong kit just gets a shake of the head; matches in a row build a combo. Stars count the mix-ups (none or one: three stars)."
	return ""

# ---------------------------------------------------------------------------- grid
static func cell(col: int, row: int) -> int:
	return row * GRID + col if col >= 0 and col < GRID and row >= 0 and row < GRID else -1

static func col_row(c: int) -> Vector2i:
	return Vector2i(c % GRID, c / GRID)

# The cell's centre in yard-local metres (x east, z south); the yard centre is the origin.
static func cell_local(c: int) -> Vector2:
	var cr := col_row(c)
	return Vector2((float(cr.x) - (GRID - 1) * 0.5) * CELL_M, (float(cr.y) - (GRID - 1) * 0.5) * CELL_M)

static func local_cell(at: Vector2) -> int:
	return cell(int(round(at.x / CELL_M + (GRID - 1) * 0.5)), int(round(at.y / CELL_M + (GRID - 1) * 0.5)))

static func gate_local() -> Vector2:
	return cell_local(GATE_CELL) + Vector2(-CELL_M, 0)

# The facing (0..3) nearest a yard-local direction.
static func facing(dir: Vector2) -> int:
	var best := 0
	for i in DIRS.size():
		if dir.dot(Vector2(DIRS[i])) > dir.dot(Vector2(DIRS[best])): best = i
	return best

static func occupant(layout: Dictionary, c: int) -> String:
	for id in layout:
		if int(layout[id][0]) == c: return id
	return ""

# Put `piece` on cell `c` facing `f`. A piece already there swaps to where `piece` was
# (or back to the hand when `piece` came from the pile). Returns the piece now in hand ("").
static func place(layout: Dictionary, piece: String, c: int, f: int) -> String:
	var other := occupant(layout, c)
	var from: Array = layout.get(piece, [])
	layout[piece] = [c, f]
	if other == "" or other == piece: return ""
	if from.is_empty():
		layout.erase(other)
		return other
	layout[other] = [int(from[0]), int(layout.get(other, [0, 0])[1])]
	return ""

# ---------------------------------------------------------------------------- signals
# Each signal: {"state": "wait" | "green" | "red", "hint": six words at most}.
static func signals(layout: Dictionary) -> Dictionary:
	return {"sight": sight(layout), "path": path(layout), "quiet": quiet(layout)}

static func greens(layout: Dictionary) -> int:
	var n := 0
	for sig in signals(layout).values():
		if sig.state == "green": n += 1
	return n

static func yard_stars(layout: Dictionary) -> int:
	return clampi(greens(layout), 1, 3)

static func complete(layout: Dictionary) -> bool:
	for id in PIECES:
		if not layout.has(id): return false
	return true

# The caregivers on the seats must be able to see the play corner.
static func sight(layout: Dictionary) -> Dictionary:
	if not layout.has("seat"): return {"state": "wait", "hint": "Place the caregiver seats"}
	if not layout.has("play"): return {"state": "wait", "hint": "Place the play corner"}
	return {"state": "green", "hint": "Grown-ups can see play"} if sees(layout.seat, int(layout.play[0])) else {"state": "red", "hint": "Turn the seats toward play"}

static func sees(seat: Array, target: int) -> bool:
	var delta: Vector2i = col_row(target) - col_row(int(seat[0]))
	if delta == Vector2i.ZERO or maxi(absi(delta.x), absi(delta.y)) > FAN_RANGE: return false
	return rad_to_deg(absf(Vector2(DIRS[int(seat[1])]).angle_to(Vector2(delta)))) <= FAN_HALF_DEG + 0.01

# The cells the fan covers (for drawing it).
static func fan_cells(seat: Array) -> Array:
	var out: Array = []
	for c in GRID * GRID:
		if sees(seat, c): out.append(c)
	return out

# Parents walk from the IN gate to the pickup desk: short, and never through the play corner.
static func path(layout: Dictionary) -> Dictionary:
	if not layout.has("pickup"): return {"state": "wait", "hint": "Place the pickup desk", "cells": []}
	var clear := route(layout, false)
	if not clear.is_empty():
		if clear.size() <= SHORT_PATH: return {"state": "green", "hint": "Short, clear pickup path", "cells": clear}
		return {"state": "red", "hint": "Pickup closer to the gate", "cells": clear}
	var through := route(layout, true)
	if not through.is_empty(): return {"state": "red", "hint": "Path cuts through play", "cells": through}
	return {"state": "red", "hint": "Clear a way to pickup", "cells": []}

# Cells walked from the gate to the pickup desk (gate cell first, desk last); [] when walled off.
static func route(layout: Dictionary, through_play: bool) -> Array:
	var goal := int(layout.pickup[0])
	var solid := {}
	for id in layout:
		if id == "pickup" or (id == "play" and through_play): continue
		solid[int(layout[id][0])] = true
	if solid.has(GATE_CELL): return []
	var came := {GATE_CELL: -1}
	var queue: Array = [GATE_CELL]
	while not queue.is_empty():
		var at: int = queue.pop_front()
		if at == goal:
			var out: Array = []
			while at != -1:
				out.push_front(at)
				at = int(came[at])
			return out
		for d in DIRS:
			var cr: Vector2i = col_row(at) + d
			var next := cell(cr.x, cr.y)
			if next < 0 or came.has(next) or solid.has(next): continue
			came[next] = at
			queue.append(next)
	return []

# Little ones nap in the garden: keep it out of the play corner's eight neighbours.
static func quiet(layout: Dictionary) -> Dictionary:
	if not layout.has("garden"): return {"state": "wait", "hint": "Place the quiet garden"}
	if not layout.has("play"): return {"state": "wait", "hint": "Place the play corner"}
	var d: Vector2i = col_row(int(layout.garden[0])) - col_row(int(layout.play[0]))
	return {"state": "green", "hint": "Nap garden stays quiet"} if maxi(absi(d.x), absi(d.y)) > 1 else {"state": "red", "hint": "Garden away from noisy play"}

# Tina's tip: the one move that turns the most signals green ({} when nothing improves).
# {"piece", "cell", "facing", "greens"}; an unplaced piece is suggested at its good spot.
static func tip(layout: Dictionary) -> Dictionary:
	var now := greens(layout)
	var best := {}
	for piece in PIECES:
		for c in GRID * GRID:
			for f in (DIRS.size() if piece == "seat" else 1):
				var trial := layout.duplicate(true)
				place(trial, piece, c, f)
				var g := greens(trial)
				var moved := 0 if not layout.has(piece) else 1
				var score := g * 10 - moved + (2 if GOOD_LAYOUT[piece][0] == c else 0)
				if g > now and (best.is_empty() or score > int(best.score)):
					best = {"piece": piece, "cell": c, "facing": f, "greens": g, "score": score}
	if best.is_empty():
		for piece in PIECES:
			if not layout.has(piece): return {"piece": piece, "cell": int(GOOD_LAYOUT[piece][0]), "facing": int(GOOD_LAYOUT[piece][1]), "greens": now}
	return best

# ---------------------------------------------------------------------------- kit run
static func new_load() -> Dictionary:
	return {"wobble": 0.0, "aboard": KITS, "spills": 0, "scooped": 0, "streak": 0, "best_streak": 0, "smooth_t": 0.0,
		"lean": 0.0, "flyers": 0, "jolts": 0, "seconds": 0.0, "brake_dv": 0.0, "brake_gap": 0.0, "causes": {"brake": 0.0, "swerve": 0.0, "hop": 0.0}}

# One riding sample (dt seconds): speed change (m/s² signed), lateral acceleration (m/s²),
# whether the rider just landed after `air` seconds. Returns "spill" when a kit falls,
# "jolt" for a shake, "streak" when the smooth streak grows, otherwise "".
static func ride_sample(load: Dictionary, accel: float, lateral: float, speed: float, landed_air: float, dt: float, level := 0) -> String:
	var k: float = LEVEL_GAIN[clampi(level, 0, LEVEL_GAIN.size() - 1)]
	var before := speed - accel * dt
	var brake := 0.0
	if -accel > BRAKE_DECEL and before >= BRAKE_MIN_SPEED:
		var prior := float(load.get("brake_dv", 0.0))
		var total := prior + (-accel * dt)
		brake = (maxf(0.0, total - BRAKE_FREE_DV) - maxf(0.0, prior - BRAKE_FREE_DV)) * BRAKE_GAIN * k
		if -accel > CRASH_DECEL: brake += CRASH_KICK * k
		load.brake_dv = total
		load.brake_gap = 0.0
	else:
		load.brake_gap = float(load.get("brake_gap", 0.0)) + dt
		if float(load.brake_gap) > BRAKE_RESET_S: load.brake_dv = 0.0
	var swerve := (absf(lateral) - SWERVE_LATERAL) * SWERVE_GAIN * dt * k if absf(lateral) > SWERVE_LATERAL else 0.0
	var hop := HOP_KICK * k if landed_air >= HOP_AIR_S else 0.0
	var gain := brake + swerve + hop
	if gain > 0.0 and load.get("causes") is Dictionary:   # what shook the stack (fixtures and tuning)
		load.causes.brake = float(load.causes.brake) + brake
		load.causes.swerve = float(load.causes.swerve) + swerve
		load.causes.hop = float(load.causes.hop) + hop
	if absf(lateral) > 0.5: load.lean = clampf(float(load.lean) * 0.8 + signf(lateral) * 0.2, -1.0, 1.0)
	load.seconds = float(load.seconds) + dt
	if gain > 0.0:
		load.wobble = float(load.wobble) + gain
	else:
		load.wobble = maxf(0.0, float(load.wobble) - WOBBLE_DECAY * dt)
	var event := ""
	if gain >= JOLT * dt / 0.1 or landed_air >= HOP_AIR_S:
		load.jolts = int(load.jolts) + 1
		load.smooth_t = 0.0
		load.streak = 0
		event = "jolt"
	elif speed >= STREAK_MIN_SPEED:
		load.smooth_t = float(load.smooth_t) + dt
		if float(load.smooth_t) >= STREAK_STEP_S:
			load.smooth_t = 0.0
			load.streak = int(load.streak) + 1
			load.best_streak = maxi(int(load.best_streak), int(load.streak))
			event = "streak"
	if int(load.aboard) <= 0: load.wobble = minf(float(load.wobble), SPILL_AT)   # an empty deck has nothing left to shake off
	if float(load.wobble) >= SPILL_AT and int(load.aboard) > 0:
		load.aboard = int(load.aboard) - 1
		load.spills = int(load.spills) + 1
		load.wobble = SPILL_RESET
		load.streak = 0
		load.smooth_t = 0.0
		return "spill"
	return event

static func scoop(load: Dictionary) -> void:
	load.aboard = mini(KITS, int(load.aboard) + 1)
	load.scooped = int(load.scooped) + 1

# Slow and a recent bell: the parent gets a flyer.
static func wave_ok(speed: float, bell_age: float) -> bool:
	return speed <= WAVE_SPEED and bell_age <= WAVE_BELL_S

# One star for arriving; a second with at most one kit missing; a third with every kit aboard and a clean ride
# (at most one spill) or two flyers handed over.
static func kit_stars(load: Dictionary) -> int:
	var aboard := int(load.aboard)
	return 1 + int(aboard >= KITS - 1) + int(aboard >= KITS and (int(load.spills) <= 1 or int(load.flyers) >= 2))

# ---------------------------------------------------------------------------- opening day
static func kids(level: int) -> int:
	return KIDS_BY_LEVEL[clampi(level, 0, KIDS_BY_LEVEL.size() - 1)]

# What each child asks for, in order: every kit type early, never the same twice running.
static func requests(count: int, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out: Array = []
	var bag: Array = []
	while out.size() < count:
		if bag.is_empty():
			bag = KIT_TYPES.duplicate()
			for i in range(bag.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var t = bag[i]; bag[i] = bag[j]; bag[j] = t
			if not out.is_empty() and bag[0] == out[-1]: bag.push_back(bag.pop_front())
		out.append(bag.pop_front())
	return out

static func new_handout(count: int, seed_value: int, level := 0) -> Dictionary:
	var wants := requests(count, seed_value)
	# A few later children change their mind once (to a different kit): {index: new kit}.
	var switch := {}
	var rng := RandomNumberGenerator.new(); rng.seed = seed_value + 7
	var changes: int = MIND_CHANGES[clampi(level, 0, MIND_CHANGES.size() - 1)]
	var picks: Array = range(count / 2, count)
	while switch.size() < mini(changes, picks.size()):
		var i: int = picks[rng.randi_range(0, picks.size() - 1)]
		if switch.has(i): continue
		var to: String = KIT_TYPES[(KIT_TYPES.find(wants[i]) + 1 + rng.randi_range(0, 2)) % KIT_TYPES.size()]
		switch[i] = to
	return {"wants": wants, "switch": switch, "served": 0, "misses": 0, "combo": 0, "best_combo": 0, "seconds": 0.0, "changed": 0}

# The front child changes their mind (once): returns the new kit, or "" when they don't.
static func change_mind(state: Dictionary, i: int) -> String:
	var switch: Dictionary = state.get("switch", {})
	if i != int(state.served) or not switch.has(i): return ""
	var to := str(switch[i])
	switch.erase(i)
	state.wants[i] = to
	state.changed = int(state.get("changed", 0)) + 1
	return to

# Later children walk up faster: the rhythm quickens over the hand-out.
static func walk_speed(served: int) -> float:
	return WALK_SPEED + WALK_SPEED_STEP * served

# One hand-out: true when it matched (the child runs off to play).
static func hand(state: Dictionary, kit: String) -> bool:
	var i := int(state.served)
	if i >= state.wants.size(): return false
	if str(state.wants[i]) == kit:
		state.served = i + 1
		state.combo = int(state.combo) + 1
		state.best_combo = maxi(int(state.best_combo), int(state.combo))
		return true
	state.misses = int(state.misses) + 1
	state.combo = 0
	return false

static func handout_done(state: Dictionary) -> bool:
	return int(state.served) >= state.wants.size()

static func open_stars(state: Dictionary) -> int:
	var misses := int(state.misses)
	return 3 if misses <= STAR_3_MISSES else (2 if misses <= STAR_2_MISSES else 1)

static func overall(stars: Dictionary) -> int:
	var total := 0
	for beat in BEATS: total += clampi(int(stars.get(beat, 1)), 1, 3)
	return clampi(roundi(float(total) / BEATS.size()), 1, 3)

# Stars in words for pop text and the mission card (the HUD draws star shapes; the UI font has no star glyph).
static func star_text(n: int) -> String:
	return "%d star%s" % [clampi(n, 0, 3), "" if clampi(n, 0, 3) == 1 else "s"]

# ---------------------------------------------------------------------------- saves
# An active pre-b93 save (service/build, deliver, talk) lands in the matching beat; nothing
# finished is replayed. Completed saves are never touched. Idempotent.
static func migrate(s: Dictionary) -> void:
	var quests = s.get("quests", {})
	var qs = quests.get(QUEST) if quests is Dictionary else null
	if not qs is Dictionary: return
	if int(qs.get("rtg_v", 0)) >= VERSION: return
	if qs.has("rtg"):  # started under b93 before the version key was written
		qs.rtg_v = VERSION
		return
	var step := clampi(int(qs.get("step", 0)), 0, BEATS.size() - 1)
	var picked: bool = step == 1 and (float(qs.get("n", 0.0)) >= 1.0 or int(qs.get("cargo", 0)) > 0)
	for field in ["cargo", "via", "world_activity", "world_route"]: qs.erase(field)
	qs.step = step
	qs.n = 0.0
	qs.rtg = {}
	if picked: qs.rtg.kit_run = {"spawn_here": true}   # the kits were already aboard: the cargo bike meets the rider
	qs.rtg_v = VERSION

# main._apply_play: Tina's cargo bike is lent while the kits ride on it (and at opening day).
static func loans_cargo_bike(save: Dictionary) -> bool:
	var quests = save.get("quests", {})
	var qs = quests.get(QUEST) if quests is Dictionary else null
	return qs is Dictionary and int(qs.get("step", 0)) >= 1 and int(qs.get("rtg_v", 0)) >= VERSION

# The yard shown at the house once the yard beat is done (the default for older saves).
static func built_layout(s: Dictionary) -> Dictionary:
	var rec = s.get(SAVE_KEY, {})
	var layout = rec.get("layout", {}) if rec is Dictionary else {}
	if layout is Dictionary and complete(layout): return layout
	return GOOD_LAYOUT.duplicate(true)

static func yard_built(s: Dictionary) -> bool:
	if QUEST in s.get("story_completed", []) or QUEST in s.get("done", []): return true
	var qs = s.get("quests", {}).get(QUEST)
	return qs is Dictionary and int(qs.get("step", 0)) >= 1
