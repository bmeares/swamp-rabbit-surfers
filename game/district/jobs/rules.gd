extends RefCounted
# Knox White's finale (b93, Bennett: "Redesign the Knox White mission too"). Every rule and tuning number of
# q_knox_district, free of nodes and scenes, so fixtures test them directly. One quest step per act:
#   0 convoy        Rally the crew: ride the downtown loop; each friend you pass falls in behind you
#   1 break_ground  wreck (swing the ball onto the kiosks and old buildings), dozer (drive the asphalt into the
#                   trucks, low end first), dig (scoop and dump on the beat)
#   2 raise_center  crane drops: Junior Ballroom, Grand Ballroom, Hotel Annex (and its sky bridge)
#   3 raise_homes   crane drops: Office 2, Office 1, Multifamily
#   4 park          turf (ride the lawns), trees (plant where the kids point), paths (ride a 1:12 line)
#   5 talk_to Knox  the ribbon-cutting
# save.district (district.gd) is the source of truth for what is built. Nothing here fails: a weak player
# always finishes every job. Presentation: jobs/*_job.gd; coordinator: jobs/finale.gd.
const QUEST := "q_knox_district"
const STEP_TYPE := "district_finale"
const VERSION := 93                       # qs.df_v: the step layout this save was migrated to
const SAVE_KEY := "district_finale"       # save-level record: each job's result and time (kept after the quest)
const TASKS := ["convoy", "break_ground", "raise_center", "raise_homes", "park"]
const JOBS := {"convoy": ["convoy"], "break_ground": ["wreck", "dozer", "dig"], "raise_center": ["crane"], "raise_homes": ["crane"], "park": ["turf", "trees", "paths"]}
const DROPS := {"raise_center": ["junior_ballroom", "grand_ballroom", "hotel_annex"], "raise_homes": ["office_2", "office_1", "multifamily"]}
const STAGES := ["clear", "dig", "conference", "hotel", "offices", "homes", "park", "done"]
# The crew in the order the loop meets them (Ty and Calin ride together off the trail).
const CREW := ["ty_houck", "calin_owens", "mary_mcgowan", "steve_eager", "shannon_lavrine", "main_st_mike", "tima_belge"]

# --- Act 1 · Rally the crew -------------------------------------------------------------------------------------
const PICKUP_R := 10.0          # m: ride this close past a friend and they join (no stopping, no hold)
const ARRIVE_R := 16.0          # m from the site gate with the whole crew: the groundbreaking
const BELL_ZONE := 32.0         # m: ring the bell this close before a pickup and they whoop
const CATCH_R := 3.6            # m: ride through Mike's pizza box to catch it
const PIZZA_AHEAD := 30.0       # m along the route the box lands ahead of you
const PIZZA_HOLD := 9.0         # s it hovers before Mike calls it a gift to the street
const GOLD_PACE := [7.5, 8.0, 8.8]      # m/s along the loop by difficulty: a decent bike ride
const SILVER_PACE := [5.0, 5.5, 6.0]
const FOLLOW_FIRST := 7.5       # m behind the leader for the first follower (clear of the chase camera)
const FOLLOW_GAP := 3.1         # m between followers
const MERGE_S := 1.4            # s a friend takes to roll from the curb into the parade

# --- Act 2 · Break ground -------------------------------------------------------------------------------------
# Wrecking ball: the ball swings on its own; steer the boom onto the target and press Use while the ball is at the
# forward end of its swing (the gold sweet spot). A press anywhere in the forward half still lands.
const SWING_PERIOD := [1.9, 1.7, 1.5]   # s per swing, by difficulty
const SWEET := [0.22, 0.17, 0.13]       # share of the period around the forward peak: a PERFECT hit
const GOOD := 0.5                       # share of the period around the forward peak: a hit
const AIM_TOL_DEG := [12.0, 9.0, 7.0]   # boom within this of the target
const SLEW_DEG_S := 55.0
const AIM_START_DEG := 26.0             # the boom starts this far off the target, alternating sides
const ASSIST_AFTER := 2                 # misses on one target before the window and aim widen
const ASSIST_SWEET := 0.1
const ASSIST_AIM_DEG := 6.0
const STRIKE_COOLDOWN := 0.45
const REWIND_SWINGS := 1.0              # after a hit the ball winds back one full swing before it can strike again
const STAND_OFF := 15.0                 # m from the crane to its target (the ball reaches about 13 m * scale)
# Bulldozer: drive the asphalt slabs into the friends' dump trucks, lowest zones first (rain drains to the Reedy).
const GROUPS := 3                       # drainage groups of asphalt zones, low end first
const SLABS_PER_GROUP := [1, 1, 1]     # one big pile of torn-up asphalt per zone
const DOZER_SPEED := 8.0                # m/s forward
const DOZER_REVERSE := 4.5
const DOZER_TURN := 1.9                 # rad/s
const DOZER_ACCEL := 9.0
const BLADE_AHEAD := 3.9                # m: blade face ahead of the dozer's center
const BLADE_HALF := 2.6                 # m: half the blade's width
const BLADE_REACH := 2.4                # m: a slab this close in front of the blade gets pushed
const TRUCK_R := 6.0                    # m: a slab this close to a truck's bed is loaded
const MAGNET_R := 14.0                  # m: a pushed slab this close to the truck is pulled in
const MAGNET_PULL := 7.0                # m/s
const TRUCK_HELP_S := 18.0              # s without a load: the truck backs up toward the nearest slab
const TRUCK_HELP_M := 7.0
# Dig: two inputs on a beat. Scoop (Use) then dump (Jump); on the beat each load digs deeper.
const BEAT_S := [0.8, 0.7, 0.62]
const BEAT_WINDOW := [0.2, 0.16, 0.13]  # s either side of a beat
const LOADS_PER_BAY := [4.0, 5.0, 6.0]  # on-beat loads (a load is a scoop and a dump)
const OFF_BEAT_LOAD := 0.6              # an off-beat load digs this share of an on-beat one
const BAY_ORDER_FALLBACK := ["g_b", "g_a", "g_d", "g_c"]

# --- Act 3 · Raise the district -------------------------------------------------------------------------------
const HOOK_SPEED := 0.22                # share of the building's size per second (big loads move faster)
const HOOK_SPEED_MIN := 9.0             # m/s
const SWAY_AMP := [1.4, 2.3, 3.2]       # m of pendulum sway at the first drop, by difficulty
const SWAY_GROW := 0.35                 # m more for each later drop
const SWAY_PERIOD := 3.4                # s
const GUST_M := [0.0, 1.4, 2.4]         # m a gust shoves the load (the flags show it first)
const GUST_EVERY := 5.0                 # s between gusts
const GUST_WARN := 1.2                  # s the flags stream before the shove
const TWIST_DEG := [0.0, 4.0, 7.0]      # the load twists this much on its hook
const LOWER_S := 1.1                    # s from the press to touchdown (the sway keeps going)
const MAGNET_M := 1.6                   # m: a centered, squared drop this close settles exactly (a gold fit)
const SQUARE_DEG := 3.0
const FLOOR_M := 4.0                    # m per storey when the building stacks up
const FLOOR_S := 0.16                   # s per storey

# --- Act 4 · Grow the Open Park --------------------------------------------------------------------------------
const CELL := 4.0                       # m turf cell
const ROLL_R := 5.0                     # m either side of the rider the turf unrolls
const COVER_NEED := 0.55                # share of a lawn's cells: the rest rolls out on its own
const PLANT_R := 3.6                    # m: ride past a pointing child to plant their tree
const KIDS := 3
const TREES_TO_PLANT := [6, 8, 9]       # the kids plant the rest with Tina
const COMBO_S := 6.0                    # s between plants to keep a combo
const NODE_STEP := 5.0                  # m between path nodes
const NODE_MAX := 12.0                  # m: farther than this from the path end, the red line asks you back
const GRADE_TOL := 0.004                # rounding allowance on the 1:12 rule
const END_R := 9.0                      # m from a path's end point: connected
const DEFAULT_MAX_GRADE := 0.0833       # district.json park.max_grade (1:12)

# --- Victory lap -------------------------------------------------------------------------------------------------
const LAP_OFFSET := 12.0                # m outside the site ring (corners rounded: no curb to wedge on)
const LAP_GATE_R := 9.0
const LAP_RINGS := 8                    # gold rings round the lap, ridden in order
const LAP_RING_R := 12.0                # m: ride this close to a ring to pass it
const LAP_MISS_OK := 1                  # rings that may be missed (a cut corner, a nudge, a fall)
const LAP_LEAVE_M := 150.0              # m from the loop: the lap is abandoned (and offered again at the gate)

# --- medals and difficulty -----------------------------------------------------------------------------------------
static func lv(level: int, table: Array):
	return table[clampi(level, 0, table.size() - 1)]

static func help(job: String) -> String:
	match job:
		"convoy": return "Ride the gold loop through downtown. Each friend waits at the curb: ride past them (no need to stop) and they hop on their ride and follow you. Ring your bell as you come up for a whoop. Mike tosses a pizza box ahead of you: ride through it to catch it. Lead the whole crew back to Knox at the district gate. The pace readout shows a gold or silver pace; nothing fails and there is no timer."
		"wreck": return "Steer (left / right, the stick or the touch stick) to swing the boom onto the target, then press Use (F, gamepad X, the touch Use button) or Jump while the ball is at the far end of its swing: the gold sweet spot is a PERFECT hit, anywhere in the forward half still lands. A miss just swings past; the sweet spot and aim widen after a couple of misses."
		"dozer": return "Drive the bulldozer (forward / back to drive, left / right to turn) and push the asphalt slabs into your friends' dump trucks. The lit zone comes up first: the lot is torn up from its low end so rain keeps draining toward the Reedy. A slab near a truck is pulled in; a truck waits patiently and backs up closer if you need it."
		"dig": return "Dig the garage on the beat: Use (F, gamepad X, touch Use) to scoop, then Jump (Space, gamepad A, touch Jump) to dump into the truck. Pressing with the pulse digs a full load; off the beat still digs a little. Four bays make the 1,250-space garage."
		"crane": return "Move the hanging load with the stick or movement keys and press Use (or Jump) to lower it onto the planners' gold outline. The load sways, and on harder levels wind gusts (the flags stream first) shove it: time the drop. A centered, square drop is a gold fit; anything else still seats and is nudged onto the plan, with fewer stars."
		"turf": return "Ride over the green outlines of the Open Park lawns: the turf unrolls behind you. When most of a lawn is down the rest rolls out on its own."
		"trees": return "Tina's daycare kids run to a tree spot and wave. Ride past a waving child to plant their tree; quick plants in a row build a combo. The kids plant the rest with Tina."
		"paths": return "Ride from the plaza to each gold flag: the path is laid where you ride. Green means the grade is 1:12 or gentler, so strollers and wheelchairs can use it; red means too steep: swing wider or find another line. The path to the Reedy opens the river overlook."
		"lap": return "An optional victory lap: ride the gold ring around the finished district with the whole crew behind you."
	return ""

# Convoy pace at `seconds` over `length` meters: "gold", "silver" or "bronze" (never a fail).
static func pace_medal(seconds: float, length: float, level := 0) -> String:
	if seconds <= 0.0: return "gold"
	var speed := length / seconds
	if speed >= float(lv(level, GOLD_PACE)): return "gold"
	if speed >= float(lv(level, SILVER_PACE)): return "silver"
	return "bronze"

# The pace readout while riding: how the clock compares with a gold rider at the same point of the loop.
static func pace_now(seconds: float, s_done: float, level := 0) -> String:
	if s_done < 30.0: return "gold"
	return pace_medal(seconds, s_done, level)

# --- route geometry (Vector2 polylines, node-free) ---------------------------------------------------------------
# Corners rounded (Chaikin, twice): the loop rides like streets do, without wedging a rider on a curb.
static func smooth(route: Array, passes := 2) -> Array:
	var pts: Array = route.duplicate()
	for k in passes:
		var out: Array = [pts[0]]
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]; var b: Vector2 = pts[i + 1]
			if a.distance_to(b) < 6.0:
				out.append(b); continue
			out.append(a.lerp(b, .25)); out.append(a.lerp(b, .75))
		out.append(pts[-1])
		pts = out
	return pts

static func length(route: Array) -> float:
	var total := 0.0
	for i in range(1, route.size()): total += (route[i - 1] as Vector2).distance_to(route[i])
	return total

static func at(route: Array, s: float) -> Vector2:
	var left := maxf(0.0, s)
	for i in range(1, route.size()):
		var seg := (route[i - 1] as Vector2).distance_to(route[i])
		if left <= seg: return (route[i - 1] as Vector2).lerp(route[i], left / maxf(seg, .001))
		left -= seg
	return route[-1]

static func tangent(route: Array, s: float) -> Vector2:
	var a := at(route, s - 1.5); var b := at(route, s + 1.5)
	return (b - a).normalized() if a.distance_to(b) > .01 else Vector2(0, -1)

# Arc length of the point of the route nearest q (searched from `from_s` onward when given, so a loop that passes
# a street twice keeps counting forward).
static func project(route: Array, q: Vector2, from_s := -1.0) -> float:
	var best := INF; var best_s := 0.0; var acc := 0.0
	for i in range(1, route.size()):
		var a: Vector2 = route[i - 1]; var b: Vector2 = route[i]
		var seg := a.distance_to(b)
		var t := clampf((q - a).dot(b - a) / maxf(seg * seg, 1e-6), 0.0, 1.0)
		var s := acc + seg * t
		var d := q.distance_to(a.lerp(b, t))
		if from_s >= 0.0 and (s < from_s - 25.0 or s > from_s + 140.0): d += 1000.0
		if d < best: best = d; best_s = s
		acc += seg
	return best_s

# The site ring pushed `by` meters outward (vertex normals), for the victory lap.
static func offset_ring(ring: Array, by: float) -> Array:
	var out: Array = []
	var n := ring.size()
	var area := 0.0
	for i in n: area += (ring[i] as Vector2).cross(ring[(i + 1) % n])
	var sgn := 1.0 if area > 0.0 else -1.0
	for i in n:
		var p: Vector2 = ring[i]
		var a: Vector2 = ((p - ring[(i - 1 + n) % n]) as Vector2).normalized()
		var b: Vector2 = ((ring[(i + 1) % n] - p) as Vector2).normalized()
		var normal := (Vector2(a.y, -a.x) + Vector2(b.y, -b.x)).normalized() * sgn
		out.append(p + normal * by)
	return out

# --- victory lap -------------------------------------------------------------------------------------------------
# A ring was reached: the next ring to look for. Rings are taken in order; reaching one further on skips the ones
# between (they count as missed).
static func lap_pass(next: int, hit: int) -> int:
	return maxi(next, hit + 1)

# Back at the gate having passed all but LAP_MISS_OK rings: the lap counts.
static func lap_complete(passed: int, total := LAP_RINGS) -> bool:
	return passed >= total - LAP_MISS_OK

# --- wrecking ball -----------------------------------------------------------------------------------------------
# The ball's swing at time t: +1 at the forward peak (striking), -1 pulled back.
static func swing(t: float, period: float) -> float:
	return sin(TAU * t / period)

# Distance from the forward peak in shares of a period (0 at the peak, 0.5 at the back).
static func swing_offset(t: float, period: float) -> float:
	var phase := fposmod(t / period, 1.0)
	return absf(fposmod(phase - 0.25 + 0.5, 1.0) - 0.5)

static func strike(t: float, period: float, aim_deg: float, level := 0, misses := 0) -> String:
	var assist := misses >= ASSIST_AFTER
	var tol: float = float(lv(level, AIM_TOL_DEG)) + (ASSIST_AIM_DEG if assist else 0.0)
	if absf(aim_deg) > tol: return "wide"
	var off := swing_offset(t, period)
	var sweet: float = float(lv(level, SWEET)) + (ASSIST_SWEET if assist else 0.0)
	if off <= sweet * 0.5: return "perfect"
	if off <= GOOD * 0.5: return "good"
	return "early"

static func wreck_stars(perfects: int, hits: int, misses: int) -> int:
	if hits <= 0: return 1
	return 3 if perfects * 2 >= hits and misses <= 2 else (2 if perfects >= 1 or misses <= hits else 1)

# Each light-pole stand falls with the wrecking-ball target nearest to it: [{id, xz, kind, poles: [group ids]}].
# Pole stands with no kiosk or old building left are targets themselves.
static func wreck_targets(site: Dictionary, done: Dictionary) -> Array:
	var out: Array = []
	for k in site.get("kiosks", []):
		if not done.has(k.id): out.append({"id": k.id, "xz": k.xz, "kind": "kiosk", "poles": []})
	for o in site.get("olds", []):
		if not done.has(o.id): out.append({"id": o.id, "xz": o.xz, "kind": "old", "poles": []})
	for g in site.get("pole_groups", []):
		var left: Array = g.members.filter(func(m): return not done.has(m))
		if left.is_empty(): continue
		if out.is_empty() or out.all(func(t): return t.kind == "poles"):
			out.append({"id": g.id, "xz": g.xz, "kind": "poles", "poles": [g.id]})
			continue
		var best: Dictionary = {}
		for t in out:
			if t.kind != "poles" and (best.is_empty() or (t.xz as Vector2).distance_to(g.xz) < (best.xz as Vector2).distance_to(g.xz)): best = t
		best.poles.append(g.id)
	# a path that sweeps the lot instead of zig-zagging: start nearest the gate side, then the nearest next
	var ordered: Array = []
	var here: Vector2 = site.get("gate", Vector2.ZERO)
	while not out.is_empty():
		var k := 0
		for i in out.size():
			if (out[i].xz as Vector2).distance_to(here) < (out[k].xz as Vector2).distance_to(here): k = i
		here = out[k].xz
		ordered.append(out[k]); out.remove_at(k)
	return ordered

# --- bulldozer ---------------------------------------------------------------------------------------------------
# Asphalt zones in drainage order (lowest first, ties by id), split into GROUPS lit one after another. A zone's
# downhill neighbour is always lower, so it is in the same group or an earlier one: the drainage rule holds.
static func dozer_groups(zones: Array, done: Dictionary) -> Array:
	var left: Array = zones.filter(func(z): return not z.patches.all(func(p): return done.has(p)))
	left.sort_custom(func(a, b): return [snappedf(float(a.y), 0.01), str(a.id)] < [snappedf(float(b.y), 0.01), str(b.id)])
	var n := mini(GROUPS, left.size())
	var out: Array = []
	for g in n:
		var a := int(floor(float(g) * left.size() / n)); var b := int(floor(float(g + 1) * left.size() / n))
		out.append(left.slice(a, b))
	return out

# Is the slab in front of the blade? (dozer position, unit heading, slab position; all ground xz)
static func blade_hits(dozer: Vector2, heading: Vector2, slab: Vector2) -> bool:
	var rel := slab - dozer
	var ahead := rel.dot(heading)
	var side := absf(rel.cross(heading))
	return ahead > BLADE_AHEAD - 1.2 and ahead < BLADE_AHEAD + BLADE_REACH and side < BLADE_HALF + 0.4

# Where a pushed slab rides: against the blade, keeping its sideways place on it.
static func on_blade(dozer: Vector2, heading: Vector2, slab: Vector2) -> Vector2:
	var side := clampf((slab - dozer).cross(heading), -BLADE_HALF + 0.6, BLADE_HALF - 0.6)
	return dozer + heading * (BLADE_AHEAD + 1.2) + heading.orthogonal() * side

static func dozer_stars(seconds: float, slabs: int) -> int:
	var per := seconds / maxf(1.0, float(slabs))
	return 3 if per <= 9.0 else (2 if per <= 16.0 else 1)

# --- dig ----------------------------------------------------------------------------------------------------------
static func beat_error(t: float, beat: float) -> float:
	var phase := fposmod(t, beat)
	return minf(phase, beat - phase)

static func on_beat(t: float, level := 0) -> bool:
	return beat_error(t, float(lv(level, BEAT_S))) <= float(lv(level, BEAT_WINDOW))

# How much one load digs (a share of a bay), from whether its scoop and its dump were on the beat.
static func load_share(scoop_on: bool, dump_on: bool, level := 0) -> float:
	var full := 1.0 / float(lv(level, LOADS_PER_BAY))
	return full * (1.0 if scoop_on and dump_on else (0.8 if scoop_on or dump_on else OFF_BEAT_LOAD))

# Bays reachable from the ramp first, then each bay that joins a dug one (district.json garage.links).
static func bay_order(sections: Array, links: Dictionary) -> Array:
	var order: Array = []
	var guard := 0
	while order.size() < sections.size() and guard < 20:
		guard += 1
		for s in sections:
			var id := str(s.id)
			if id in order: continue
			if links.get(id, ["ramp"]).any(func(l): return str(l) == "ramp" or str(l) in order):
				order.append(id); break
	for s in sections:
		if str(s.id) not in order: order.append(str(s.id))
	return order

static func dig_stars(on_beat_loads: int, loads: int) -> int:
	if loads <= 0: return 1
	var share := float(on_beat_loads) / float(loads)
	return 3 if share >= 0.75 else (2 if share >= 0.4 else 1)

# --- crane ---------------------------------------------------------------------------------------------------------
# The load's sway around the hook at time t for the drop index, plus its twist (degrees).
static func sway(t: float, level: int, drop_index: int) -> Vector2:
	var amp: float = float(lv(level, SWAY_AMP)) + SWAY_GROW * drop_index
	var w := TAU / SWAY_PERIOD
	return Vector2(sin(t * w), sin(t * w * 0.71 + 1.3) * 0.6) * amp

static func twist(t: float, level: int) -> float:
	return sin(t * TAU / (SWAY_PERIOD * 1.37)) * float(lv(level, TWIST_DEG))

# Footprint overlap with the planners' pad: area(intersection) / area(union), orientation included.
static func fit_iou(spec: Dictionary, u: float, v: float, rot: float) -> float:
	var KIT = load("res://district/district_kit.gd")
	var pad := Vector2(float(spec.pad.u), float(spec.pad.v))
	var a := deg_to_rad(rot)
	var ai := 0.0; var aa := 0.0
	for poly in KIT.footprints(spec):
		var placed := PackedVector2Array(); var planned := PackedVector2Array()
		for c in poly:
			placed.append(Vector2(u, v) + c.rotated(a))
			planned.append(pad + c.rotated(deg_to_rad(float(spec.pad.rot))))
		aa += poly_area(planned)
		for inter in Geometry2D.intersect_polygons(placed, planned): ai += poly_area(inter)
	return clampf(ai / maxf(1.0, 2.0 * aa - ai), 0.0, 1.0)

static func poly_area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size(): a += p[i].x * p[(i + 1) % p.size()].y - p[(i + 1) % p.size()].x * p[i].y
	return absf(a) * 0.5

static func fit_medal(iou: float, thresholds: Dictionary) -> String:
	if iou >= float(thresholds.get("gold", 0.92)): return "gold"
	if iou >= float(thresholds.get("silver", 0.75)): return "silver"
	if iou >= float(thresholds.get("bronze", 0.4)): return "bronze"
	return ""

# One drop: where it touched down (site uv) and its twist. A centered, square drop settles exactly on the pad.
static func drop_result(spec: Dictionary, at: Vector2, rot: float, thresholds: Dictionary) -> Dictionary:
	var pad := Vector2(float(spec.pad.u), float(spec.pad.v))
	var off := at.distance_to(pad)
	var turned := absf(angle_difference(deg_to_rad(rot), deg_to_rad(float(spec.pad.rot))))
	if off <= MAGNET_M and rad_to_deg(turned) <= SQUARE_DEG:
		return {"iou": 1.0, "medal": "gold", "magnet": true, "off_m": snappedf(off, 0.01)}
	var iou := fit_iou(spec, at.x, at.y, rot)
	var medal := fit_medal(iou, thresholds)
	return {"iou": snappedf(iou, 0.001), "medal": medal if medal != "" else "bronze", "magnet": false, "off_m": snappedf(off, 0.01)}

static func storeys(height: float) -> int:
	return maxi(2, roundi(height / FLOOR_M))

# --- park ------------------------------------------------------------------------------------------------------------
# Turf cell centres inside a lawn polygon (site uv).
static func lawn_cells(poly: PackedVector2Array) -> Array:
	var lo := poly[0]; var hi := poly[0]
	for q in poly: lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y)); hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var out: Array = []
	var u := lo.x + CELL * 0.5
	while u < hi.x:
		var v := lo.y + CELL * 0.5
		while v < hi.y:
			if Geometry2D.is_point_in_polygon(Vector2(u, v), poly): out.append(Vector2(u, v))
			v += CELL
		u += CELL
	return out

# Mark the cells within ROLL_R of `at`; returns the newly covered indices.
static func roll(cells: Array, covered: Dictionary, at: Vector2) -> Array:
	var fresh: Array = []
	for i in cells.size():
		if covered.has(i): continue
		if (cells[i] as Vector2).distance_to(at) <= ROLL_R:
			covered[i] = true; fresh.append(i)
	return fresh

static func coverage(cells: Array, covered: Dictionary) -> float:
	return float(covered.size()) / maxf(1.0, float(cells.size()))

# Tree spots in a walking order for the kids: nearest-first from `start` (site uv), skipping planted ones.
static func tree_order(trees: Array, done: Dictionary, start: Vector2) -> Array:
	var left: Array = []
	for i in trees.size():
		if not done.has("tree_%d" % i): left.append(i)
	var out: Array = []
	var here := start
	while not left.is_empty():
		var k := 0
		for j in left.size():
			if (trees[left[j]] as Vector2).distance_to(here) < (trees[left[k]] as Vector2).distance_to(here): k = j
		here = trees[left[k]]
		out.append(left[k]); left.remove_at(k)
	return out

static func trees_stars(best_combo: int, planted: int) -> int:
	return 3 if best_combo >= 4 else (2 if best_combo >= 2 or planted >= 6 else 1)

# A path leg's grade: rise over run between its two ends.
static func leg_grade(y0: float, y1: float, run: float) -> float:
	return absf(y1 - y0) / maxf(run, 0.01)

static func leg_ok(grade: float, max_grade := DEFAULT_MAX_GRADE) -> bool:
	return grade <= max_grade + GRADE_TOL

# The planners' gentle line from `start` to `goal` (world xz): A* over a `step`-metre grid of the ground (height(xz) ->
# float), moving only along legs at 1:12 or gentler. [] when none exists. Shown as a hint after a few red tries.
static func gentle_line(start: Vector2, goal: Vector2, height: Callable, step := 4.0, max_grade := DEFAULT_MAX_GRADE, margin := 40.0) -> Array:
	var lo := Vector2(minf(start.x, goal.x), minf(start.y, goal.y)) - Vector2.ONE * margin
	var hi := Vector2(maxf(start.x, goal.x), maxf(start.y, goal.y)) + Vector2.ONE * margin
	var w := int(ceil((hi.x - lo.x) / step)) + 1; var h := int(ceil((hi.y - lo.y) / step)) + 1
	var cell := func(q: Vector2) -> Vector2i: return Vector2i(clampi(roundi((q.x - lo.x) / step), 0, w - 1), clampi(roundi((q.y - lo.y) / step), 0, h - 1))
	var pos := func(c: Vector2i) -> Vector2: return lo + Vector2(c) * step
	var heights := {}
	var y := func(c: Vector2i) -> float:
		if not heights.has(c): heights[c] = float(height.call(pos.call(c)))
		return heights[c]
	var a: Vector2i = cell.call(start); var b: Vector2i = cell.call(goal)
	var open := [[0.0, a]]; var cost := {a: 0.0}; var came := {}
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	var guard := 0
	while not open.is_empty() and guard < 20000:
		guard += 1
		var k := 0
		for i in open.size():
			if open[i][0] < open[k][0]: k = i
		var cur: Vector2i = open[k][1]; open.remove_at(k)
		if cur == b:
			var out: Array = [goal]
			while came.has(cur):
				cur = came[cur]; out.push_front(pos.call(cur))
			out[0] = start
			return out
		for d in dirs:
			var nb: Vector2i = cur + d
			if nb.x < 0 or nb.y < 0 or nb.x >= w or nb.y >= h: continue
			var run := Vector2(d).length() * step
			if not leg_ok(leg_grade(y.call(cur), y.call(nb), run), max_grade - 0.006): continue
			var c := float(cost[cur]) + run
			if c < float(cost.get(nb, INF)):
				cost[nb] = c; came[nb] = cur
				open.append([c + (pos.call(nb) as Vector2).distance_to(goal), nb])
	return []

static func paths_stars(red_tries: int) -> int:
	return 3 if red_tries <= 1 else (2 if red_tries <= 4 else 1)

static func overall(stars: Dictionary) -> int:
	var total := 0; var n := 0
	for k in stars:
		total += clampi(int(stars[k]), 1, 3); n += 1
	return clampi(roundi(float(total) / maxf(1.0, float(n))), 1, 3)

static func stars_text(n: int) -> String:
	return "%d star%s" % [clampi(n, 0, 3), "" if clampi(n, 0, 3) == 1 else "s"]

# --- the district's saved state (save.district, district.gd) -------------------------------------------------------
# `site`: {kiosks [{id, xz}], olds [{id, xz}], pole_groups [{id, members, xz}], patches [ids], zones [{id, patches, y}],
#          sections [{id}], buildings {id: stage}, lawns [ids], trees n, paths {id: node count}}
static func job_done(job: String, d: Dictionary, site: Dictionary, task := "") -> bool:
	var done: Dictionary = d.get("done", {})
	if bool(d.get("built", false)): return true
	var need: Array = []
	match job:
		"wreck":
			for k in site.get("kiosks", []): need.append(k.id)
			for o in site.get("olds", []): need.append(o.id)
			for g in site.get("pole_groups", []): need.append_array(g.members)
		"dozer": need = site.get("patches", [])
		"dig": return site.get("sections", []).all(func(s): return float(d.get("dig", {}).get(s.id, 0.0)) >= 1.0)
		"crane": return DROPS.get(task, []).all(func(id): return d.get("placed", {}).has(id))
		"turf": need = site.get("lawns", [])
		"trees":
			for i in int(site.get("trees", 0)): need.append("tree_%d" % i)
		"paths":
			var counts: Dictionary = site.get("paths", {})
			return done.has("overlook") and counts.keys().all(func(id): return int(d.get("paths", {}).get(id, 0)) >= int(counts[id]) - 1)
	return need.all(func(id): return done.has(id))

static func task_done(task: String, d: Dictionary, site: Dictionary) -> bool:
	if task == "convoy": return false
	for job in JOBS.get(task, []):
		if not job_done(job, d, site, task): return false
	return true

# The furthest district stage the saved work supports (old stage names kept for the collection and the view).
static func stage_for(d: Dictionary, site: Dictionary) -> String:
	if bool(d.get("built", false)): return "done"
	if not (job_done("wreck", d, site) and job_done("dozer", d, site)): return "clear"
	if not job_done("dig", d, site): return "dig"
	var placed: Dictionary = d.get("placed", {})
	for pair in [["conference", ["grand_ballroom", "junior_ballroom"]], ["hotel", ["hotel_annex"]], ["offices", ["office_1", "office_2"]], ["homes", ["multifamily"]]]:
		for id in pair[1]:
			if not placed.has(id) and site.get("buildings", {}).has(id): return pair[0]
	if not (job_done("turf", d, site) and job_done("trees", d, site) and job_done("paths", d, site)): return "park"
	return "done"

# --- saves -----------------------------------------------------------------------------------------------------------
# An active Knox save from before b93 keeps its step (the six steps map one to one: the timed crew ride is now the
# convoy, the four district steps are the same acts, the last talk is unchanged) and the district's work. The old
# timed-route state goes; placements move onto their own pads (pads never overlap, so every later crane drop fits)
# keeping their fit medals. Completed saves are never touched. Idempotent.
static func migrate(s: Dictionary) -> void:
	var quests = s.get("quests", {})
	var qs = quests.get(QUEST) if quests is Dictionary else null
	if not qs is Dictionary or int(qs.get("df_v", 0)) >= VERSION: return
	qs.step = clampi(int(qs.get("step", 0)), 0, 5)
	qs.n = 0.0
	for field in ["world_route", "world_activity", "cargo", "via"]: qs.erase(field)
	qs.erase("elapsed")
	qs.df = {}
	qs.df_v = VERSION
	var d = s.get("district")
	if d is Dictionary and not bool(d.get("built", false)) and d.get("placed") is Dictionary:
		snap_to_pads(d)

static func snap_to_pads(d: Dictionary) -> void:
	for b in buildings():
		var pl = d.placed.get(b.id)
		if not pl is Dictionary: continue
		pl.u = float(b.pad.u); pl.v = float(b.pad.v); pl.rot = float(b.pad.rot)

static var _buildings: Array = []
static func buildings() -> Array:
	if _buildings.is_empty():
		var data = JSON.parse_string(FileAccess.get_file_as_string("res://district/district.json"))
		if data is Dictionary: _buildings = data.get("buildings", [])
	return _buildings
