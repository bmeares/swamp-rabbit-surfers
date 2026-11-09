extends Node
# b32 progression: permanent upgrades, worn gear stats, timed snack buffs from fictional Greenville vendors,
# milestone unlock rules, an odometer, and the unlock toast. Data: res://data/lifestyle.json "progression".
# Everything a save earns lives in save["progression"] {ridden_m, snacks, festivals, unlocked, photo_club};
# items live in save.owned like every other Reedy Rides purchase, so an old save keeps all it owns.
# Stat model (applied twice a second to player.gd's gear_* multipliers):
#   regen       gear_regen          *= 1 + sum            (Trail Flask's legacy x1.2 is the base)
#   endurance   gear_endurance      *= 1 - sum            (wheels; Smooth-Roll Bearings' x0.8 base)
#               gear_walk_endurance  = 1 - (endurance + walk_endurance)
#   fuel        gear_fuel           *= 1 - sum            (Flight Reserve's x0.8 base)
#   speed       gear_speed           = 1 + sum            (never during a Trick Jam: it has its own speed cap)
#   jump        gear_jump            = 1 + sum
#   swim        refunds that share of sprint-swim drain
#   tricks      adds that share of each banked Trick Jam score
#   magnet      metres from which a hidden rabbit coin comes to you (largest source wins)
# Each key is capped (progression.caps). Snack buffs: one per group; buying the same group again keeps the
# stronger effect and restarts the timer; different groups stack; at most max_active at once, and an extra
# snack replaces the buff closest to running out. Restaurant / cafe buffs (content.gd) stack on top.
const WHEELS := ["bike", "ebike", "cargo_bike", "scooter", "skates", "bmx", "longboard", "trishaw"]
const SWIM_DRAIN := 1.0 / 8.0  # interact/swim.gd DRAIN
const TOKEN_VALUE := 200       # content/rabbit_tokens.gd VALUE
const MAGNET_MAX := 6.2
var life: Node
var data: Dictionary
var buffs := {}                # group -> {id, name, amount, until, seconds}
var stats := {}                # the last computed totals (tests, HUD, collection)
var carts := {}
var _tick := 0.0
var _slow := 0.0
var _save_t := 0.0
var _last_pos := Vector3.INF
var _party_clock := -1.0
var _content_buff_seen := 0.0
var _trick_seen := -1
var _postcards_seen := -1
var _magnet_req := {}
var _dirty := false
var _toasts: Array = []
var _toast: PanelContainer
var _toast_t := 0.0

func _ready():
	name = "Progression"
	data = life.catalog.get("progression", {})

func main() -> Node:
	return life.main

func st() -> Dictionary:
	var m := main()
	return m.econ.get(multiplayer.get_unique_id(), m.save)

func prog(s: Dictionary = {}) -> Dictionary:
	if s.is_empty(): s = st()
	if not s.get("progression") is Dictionary: s.progression = {}
	var p: Dictionary = s.progression
	for k in ["snacks", "festivals", "unlocked"]:
		if not p.get(k) is Array: p[k] = []
	if not p.get("photo_club") is Dictionary: p.photo_club = {}
	p.ridden_m = float(p.get("ridden_m", 0.0))
	return p

func owned(s: Dictionary = {}) -> Array:
	if s.is_empty(): s = st()
	var o = s.get("owned", [])
	return o if o is Array else []

func item(id: String) -> Dictionary:
	for it in life.catalog.store:
		if it.id == id: return it
	return {}

func rule(id: String) -> Dictionary:
	for r in data.get("unlock_rules", []):
		if r.id == id: return r
	return {}

func snack(id: String) -> Dictionary:
	for s in data.get("snacks", []):
		if s.id == id: return s
	return {}

func rule_items(id: String) -> Array:
	return life.catalog.store.filter(func(it): return str(it.get("unlock", "")) == id)

# --- milestones ----------------------------------------------------------------------------------------
func _completed(s: Dictionary, quest: String) -> bool:
	return quest in s.get("story_completed", []) or quest in s.get("done", [])

func metric(r: Dictionary, s: Dictionary = {}) -> float:
	if s.is_empty(): s = st()
	var m := main()
	match str(r.get("metric", "")):
		"world_missions":
			var n := 0
			if m.content:
				for q in m.content.data.quests.values():
					if q.get("world_mission", false) and _completed(s, q.id): n += 1
			return n
		"quest": return 1.0 if _completed(s, str(r.get("quest", ""))) else 0.0
		"trick_best":
			var best := 0
			var records = s.get("world_mission_arena", {})
			if records is Dictionary:
				for k in records:
					if records[k] is Dictionary: best = maxi(best, int(records[k].get("best_score", 0)))
			return best
		"ridden_m": return float(prog(s).ridden_m)
		"parks_found": return s.get("found", []).filter(func(f): return str(f).begins_with("park:")).size()
		"species":
			var j = s.get("journal", {})
			return (j.get("species", {}) as Dictionary).size() if j is Dictionary and j.get("species") is Dictionary else 0.0
		"postcards":
			var j = s.get("journal", {})
			return (j.get("postcards", []) as Array).size() if j is Dictionary and j.get("postcards") is Array else 0.0
		"festivals": return prog(s).festivals.size()
		"tokens":
			var t = s.get("rabbit_tokens", [])
			return t.size() if t is Array else 0.0
		"snacks": return prog(s).snacks.size()
	return 0.0

func rule_met(r: Dictionary, s: Dictionary = {}) -> bool:
	return not r.is_empty() and metric(r, s) >= float(r.get("at", 1))

func progress_text(r: Dictionary, s: Dictionary = {}) -> String:
	if r.is_empty(): return ""
	var have := metric(r, s)
	var at := float(r.get("at", 1))
	if r.get("metric", "") == "quest": return r.label + (" · done" if have >= 1 else "")
	if r.get("unit", "") == "km": return "%s · %s / %s mi" % [r.label, UNITS.miles_num(minf(have, at)), UNITS.miles_num(at)]
	return "%s · %d / %d" % [r.label, int(minf(have, at)), int(at)]

func progress_short(r: Dictionary, s: Dictionary = {}) -> String:
	var have := metric(r, s)
	var at := float(r.get("at", 1))
	if r.get("metric", "") == "quest": return "Not yet" if have < 1 else "Done"
	if r.get("unit", "") == "km": return "%s / %s mi" % [UNITS.miles_num(minf(have, at)), UNITS.miles_num(at)]
	return "%d / %d" % [int(minf(have, at)), int(at)]

# Why an item cannot be bought right now ("" when it can be bought or is owned). Also the server-side purchase rule
# (lifestyle.gd purchase_item refuses whatever has a reason).
func lock_reason(it: Dictionary, s: Dictionary = {}) -> String:
	if s.is_empty(): s = st()
	if it.id in owned(s): return ""
	var fuel: int = int(it.get("fuel_tier", 0))
	if fuel > 1 and fuel_level(owned(s)) < fuel - 1: return "Buy Flight Reserve Tier %d first." % (fuel - 1)
	if it.has("unlock"): return "Earn it: " + progress_text(rule(str(it.unlock)), s)
	if it.has("requires") and not rule_met(rule(str(it.requires)), s):
		var rr := rule(str(it.requires))
		if rr.has("note"): return str(rr.note)  # b37: a gentle one-line reason (the jetpack, after the final chapter)
		return "Unlocks after: " + progress_text(rr, s)
	return vehicle_lock(it, s)

# b40 MOVE (Bennett): a perk or ride kit for a vehicle can't be bought before that vehicle is unlocked. The vehicles
# come from the item's "needs_vehicle" (perks) or its "modes" (ride kit); on foot never needs one. Any one of them
# unlocks the item.
const RIDE_NAMES := {"bike": "a bike", "ebike": "the e-bike", "cargo_bike": "the cargo bike", "scooter": "the scooter",
	"skates": "skates", "bmx": "the BMX", "longboard": "the longboard", "trishaw": "the trishaw", "jetpack": "the jetpack"}
func vehicle_need(it: Dictionary) -> Array:
	var need: Array = it.get("needs_vehicle", [])
	if need.is_empty() and it.get("kind", "") == "accessory": need = it.get("modes", [])
	return need.filter(func(m): return str(m) != "walk")

# The same rides main.gd lets a save use (owned, the B-cycle e-bike, Mike's bike, or Free play).
func has_vehicle(id: String, s: Dictionary = {}) -> bool:
	if s.is_empty(): s = st()
	if bool(s.get("free_play", false)): return true
	if id in owned(s): return true
	if id == "ebike" and bool(s.get("bcycle_rented", false)): return true
	var q = s.get("quests", {})
	return id == "bike" and q is Dictionary and q.has("q_mike_pizza")

func vehicle_lock(it: Dictionary, s: Dictionary = {}) -> String:
	var need := vehicle_need(it)
	if need.is_empty(): return ""
	for m in need:
		if has_vehicle(str(m), s): return ""
	if need.size() == 1: return "Unlock %s first." % RIDE_NAMES.get(str(need[0]), str(need[0]).replace("_", " "))
	if need.size() >= 5: return "Unlock a ride with wheels first."
	var names: Array = need.map(func(m): return RIDE_NAMES.get(str(m), str(m)))
	return "Unlock %s or %s first." % [", ".join(names.slice(0, names.size() - 1)), names[-1]]

# b40 MOVE (Bennett: "perks must make a more noticeable difference, shown with clear numbers"). The three classic
# perks multiply the base (b39: x0.8 / x0.8 / x1.2): [stat, multiplier].
const LEGACY := {"perk_swamp_tank": ["fuel", 0.65], "perk_bwg_bearings": ["endurance", 0.65], "perk_trail_flask": ["regen", 1.5]}
const FUEL_TIERS := ["perk_swamp_tank", "perk_swamp_tank_2", "perk_swamp_tank_3", "perk_swamp_tank_4"]
const CLIMB_BURN := [1.0, 0.65, 0.50, 0.40, 0.30]

static func fuel_level(own: Array) -> int:
	var level := 0
	for id in FUEL_TIERS:
		if id not in own: break
		level += 1
	return level
const PLAYER := preload("res://player/player.gd")
const UNITS := preload("res://ui/units.gd")

# Before -> after lines for one item on its own (from the base game, not the current kit), e.g.
# "Sprint on wheels: 8.0 s → 12.3 s". The store and the collection show them under the description.
func effect_lines(it: Dictionary) -> Array:
	var out: Array = []
	var p = main().me() if main().has_method("me") else null
	var rings: int = maxi(1, int(p.get("stamina_rings"))) if p else 1
	var foot_s: float = rings / PLAYER.STAMINA_DRAIN                 # 6 s on foot
	var wheel_s: float = rings / (PLAYER.STAMINA_DRAIN * 0.75)       # 8 s on wheels
	var refill_s: float = rings / PLAYER.STAMINA_REGEN               # 4 s empty to full
	var fly_s: float = 1.0 / PLAYER.JET_BURN                        # 6.25 s
	var fly_0: float = snappedf(fly_s, 0.1)                         # shown as 6.3 (%.1f would round it to 6.2)
	var swim_s: float = rings / SWIM_DRAIN
	var modes: Array = it.get("modes", [])
	var foot_only: bool = modes == ["walk"]
	var id := str(it.get("id", ""))
	var tier := clampi(int(it.get("fuel_tier", 0)), 0, 4)
	if tier > 0:
		out.append("Powered climb: %.1f s → %.1f s" % [snappedf(fly_s / CLIMB_BURN[tier - 1], 0.1), fly_s / CLIMB_BURN[tier]])
		if tier > 1: out.append("Level flight: unchanged · refill on the ground")
	if LEGACY.has(id) and tier == 0:
		var l: Array = LEGACY[id]
		match str(l[0]):
			"fuel": out.append("Jetpack flight: %.1f s → %.1f s" % [fly_0, fly_s / float(l[1])])
			"endurance": out.append("Sprint on wheels: %.1f s → %.1f s" % [wheel_s, wheel_s / float(l[1])])
			"regen": out.append("Energy refill: %.1f s → %.1f s" % [refill_s, refill_s / float(l[1])])
	match id:
		"perk_reedy_lens": out.append("Photo zoom: up to 70 mm → 120 mm")
		"perk_falls_tripod": out.append("Photo camera reach: 46 ft → 72 ft")
		"perk_rabbit_radar": out.append("Hidden coin hints: none → within 500 ft")
	var e: Dictionary = it.get("effect", {})
	for k in e:
		var v := float(e[k])
		match str(k):
			"regen": out.append("Energy refill%s: %.1f s → %.1f s" % [" on foot" if foot_only else (" riding" if not modes.is_empty() else ""), refill_s, refill_s / (1.0 + v)])
			"endurance":
				if modes.is_empty(): out.append("Sprint on foot: %.1f s → %.1f s" % [foot_s, foot_s / (1.0 - v)])
				out.append("Sprint on %s: %.1f s → %.1f s" % ["skates" if modes == ["skates"] else "wheels", wheel_s, wheel_s / (1.0 - v)])
			"walk_endurance": out.append("Sprint on foot: %.1f s → %.1f s" % [foot_s, foot_s / (1.0 - v)])
			"fuel": out.append("Jetpack flight: %.1f s → %.1f s" % [fly_0, fly_s / (1.0 - v)])
			"swim": out.append("Sprint-swim: %.1f s → %.1f s" % [swim_s, swim_s / (1.0 - v)])
			"jump": out.append("Jump: %s → %s · wheel hop %s → %s" % [UNITS.feet_1(PLAYER.JUMP_H), UNITS.feet_1(PLAYER.JUMP_H * (1.0 + v)), UNITS.feet_1(PLAYER.HOP_H), UNITS.feet_1(PLAYER.HOP_H * (1.0 + v))])
			"speed":
				var m: String = str(modes[0]) if not modes.is_empty() else "bike"
				var base: float = float(PLAYER.MODES[m].speed)
				var label: String = {"walk": "On foot", "skates": "Skates", "scooter": "Scooter", "bike": "Bike"}.get(m, m.capitalize())
				if modes.is_empty(): label = "Every ride (bike)"
				out.append("%s: %s → %s · sprint %s → %s" % [label, UNITS.mph(base, true), UNITS.mph(base * (1.0 + v), true), UNITS.mph(base * PLAYER.sprint_mult(m), true), UNITS.mph(base * PLAYER.sprint_mult(m) * (1.0 + v), true)])
			"tricks": out.append("Trick Jam points: ×1.00 → ×%.2f" % (1.0 + v))
			"magnet": out.append("Rabbit coins come to you: %s → %s" % [UNITS.feet(1.65), UNITS.feet(v)])
			"buff_time": out.append("Snack and treat time: 4:00 → %s" % clock_text(240.0 * (1.0 + v)))
			"postcard_bucks": out.append("Each new postcard: +0 → +%d Rabbit Bucks" % int(v))
	return out

# Grants every reward whose rule is met, once. Never removes anything; rewards already owned are skipped,
# so a repaired or replayed save cannot be granted twice. Returns the names granted this call.
func evaluate_unlocks(announce := true) -> Array:
	var s := st()
	var p := prog(s)
	var got: Array = []
	if not s.get("owned") is Array: s.owned = []
	for r in data.get("unlock_rules", []):
		if not (r.id in p.unlocked or rule_met(r, s)): continue
		for it in rule_items(r.id):
			if it.id not in s.owned:
				s.owned.append(it.id)
				got.append(it.name)
		if r.id not in p.unlocked:
			p.unlocked.append(r.id)
			if int(r.get("bucks", 0)) > 0: s.bucks = int(s.get("bucks", 0)) + int(r.bucks)
			_dirty = true
	if not got.is_empty():
		commit("Unlocked! " + ", ".join(got))
		if announce:
			for n in got: toast("Unlocked!", n)
		life.apply_gear()
	return got

func commit(text: String):
	var m := main()
	_dirty = false
	if multiplayer.is_server():
		m.set_save.rpc_id(multiplayer.get_unique_id(), st(), text)
	else:
		m.hello.rpc_id(1, st())
		m.msg = text

# --- stats ---------------------------------------------------------------------------------------------
func _add(out: Dictionary, effect: Dictionary):
	for k in effect:
		if k == "magnet": out.magnet = maxf(float(out.get("magnet", 0.0)), float(effect[k]))
		elif k == "postcard_bucks": out[k] = maxi(int(out.get(k, 0)), int(effect[k]))
		else: out[k] = float(out.get(k, 0.0)) + float(effect[k])

func compute_stats(p: Node = null) -> Dictionary:
	var out := {}
	var s := st()
	var own := owned(s)
	var mode: String = p.mode if p else "walk"
	for it in life.catalog.store:
		if it.get("kind", "") == "upgrade" and it.id in own: _add(out, it.get("effect", {}))
	var look = p.appearance if p else s.get("appearance", {})
	var gear = look.get("gear", {}) if look is Dictionary else {}
	if gear is Dictionary:
		for slot in gear:
			var it := item(str(gear[slot]))
			if it.is_empty() or it.id not in own or it.get("slot", "") != slot: continue
			var modes: Array = it.get("modes", [])
			if modes.is_empty() or mode in modes: _add(out, it.get("effect", {}))
	for g in buffs:
		var b: Dictionary = buffs[g]
		if g == "magnet": _add(out, {"magnet": float(b.amount)})
		else: _add(out, {g: float(b.amount) / 100.0})
	var caps: Dictionary = data.get("caps", {})
	for k in caps:
		if out.has(k): out[k] = minf(float(out[k]), float(caps[k]))
	return out

func apply(p: Node):
	var own := owned()
	stats = compute_stats(p)
	var legacy_fuel: float = LEGACY.perk_swamp_tank[1] if "perk_swamp_tank" in own else 1.0
	var legacy_end: float = LEGACY.perk_bwg_bearings[1] if "perk_bwg_bearings" in own else 1.0
	var legacy_regen: float = LEGACY.perk_trail_flask[1] if "perk_trail_flask" in own else 1.0
	var e := float(stats.get("endurance", 0.0))
	var we := minf(float(stats.get("walk_endurance", 0.0)) + e, float(data.get("caps", {}).get("walk_endurance", 0.45)))
	p.gear_fuel = legacy_fuel * (1.0 - float(stats.get("fuel", 0.0))) if stats.has("fuel") else legacy_fuel
	if p.get("gear_climb_fuel") != null:
		p.gear_climb_fuel = CLIMB_BURN[fuel_level(own)] / legacy_fuel
	p.gear_endurance = legacy_end * (1.0 - e) if stats.has("endurance") else legacy_end
	p.gear_regen = legacy_regen * (1.0 + float(stats.get("regen", 0.0))) if stats.has("regen") else legacy_regen
	p.gear_walk_endurance = 1.0 - we
	p.gear_jump = 1.0 + float(stats.get("jump", 0.0))
	p.gear_speed = 1.0 if _trick_jam() != null else 1.0 + float(stats.get("speed", 0.0))

func _trick_jam():
	var wm = main().get("world_missions")
	var arena = wm.arena if wm and wm.get("arena") else null
	return arena if arena and arena.active() and str(arena.run.get("kind", "")) == "tricks" else null

# --- snacks and buffs ----------------------------------------------------------------------------------
func open_vendor(v: Dictionary):
	var lines := PackedStringArray()
	for g in buffs: lines.append("%s · %s left" % [buffs[g].name, clock_text(float(buffs[g].until) - main().clock)])
	life.show_panel(v.name, "%s\n%d Rabbit Bucks · Snacks last a few minutes; different kinds stack (up to %d), the same kind refreshes.%s" % [v.get("blurb", ""), int(st().get("bucks", 0)), int(data.get("buff_rules", {}).get("max_active", 3)), ("\nActive: " + ", ".join(lines)) if not lines.is_empty() else ""])
	for id in v.get("menu", []):
		var sn := snack(str(id))
		if sn.is_empty(): continue
		life.button("%s · %d Rabbit Bucks — %s" % [sn.name, int(sn.price), sn.get("description", "")], func():
			if buy_snack(sn): life.close_panel())
	life.button("Maybe later", life.close_panel)
	ControllerUI.focus_screen(life.panel)

func buy_snack(sn: Dictionary) -> bool:
	var s := st()
	var p = main().me()
	if p == null: return false
	if int(s.get("bucks", 0)) < int(sn.price):
		main().msg = "%s costs %d Rabbit Bucks." % [sn.name, int(sn.price)]
		return false
	s.bucks = int(s.get("bucks", 0)) - int(sn.price)
	var pr := prog(s)
	if sn.id not in pr.snacks: pr.snacks.append(sn.id)
	add_buff(sn)
	if float(sn.get("restore", 0)) > 0: p.stamina = minf(1.0, p.stamina + float(sn.restore) / 100.0)
	apply(p)
	commit("%s! %s" % [sn.name, sn.get("description", "")])
	evaluate_unlocks()
	return true

# A restaurant or food-truck dish counts toward "different snacks" too (content.gd buy()).
func on_food(rid: String, dish: String):
	var pr := prog(st())
	var key := "%s:%s" % [rid, dish]
	if key in pr.snacks: return
	pr.snacks.append(key)
	evaluate_unlocks()

func add_buff(sn: Dictionary):
	var b: Dictionary = sn.buff
	var g := str(b.group)
	var clock: float = main().clock
	var secs := float(b.seconds) * (1.0 + float(compute_stats(main().me()).get("buff_time", 0.0)))
	var fresh := {"id": sn.id, "name": sn.name, "amount": float(b.amount), "until": clock + secs, "seconds": secs}
	if buffs.has(g):
		var cur: Dictionary = buffs[g]
		if float(cur.amount) > fresh.amount:
			fresh.amount = cur.amount
			fresh.name = cur.name
			fresh.id = cur.id
		fresh.until = maxf(float(cur.until), fresh.until)
	elif buffs.size() >= int(data.get("buff_rules", {}).get("max_active", 3)):
		var soonest := ""
		for k in buffs:
			if soonest == "" or float(buffs[k].until) < float(buffs[soonest].until): soonest = k
		buffs.erase(soonest)
	buffs[g] = fresh

static func clock_text(secs: float) -> String:
	var t := maxi(0, ceili(secs))
	return "%d:%02d" % [t / 60, t % 60]

const BUFF_WORDS := {"speed": "+%d%% speed", "regen": "+%d%% recovery", "endurance": "-%d%% sprint drain", "swim": "-%d%% swim drain",
	"jump": "+%d%% jump", "tricks": "+%d%% trick points", "fuel": "+%d%% jet fuel", "magnet": "coin magnet %d ft"}
# HUD rows: [{name, effect, left}] soonest last; includes the restaurant/cafe buff kept by content.gd.
func buff_rows() -> Array:
	var rows: Array = []
	var clock: float = main().clock
	for g in buffs:
		var b: Dictionary = buffs[g]
		rows.append({"name": b.name, "effect": BUFF_WORDS.get(g, "%d") % int(float(b.amount) * (UNITS.FT_PER_M if g == "magnet" else 1.0)), "left": float(b.until) - clock, "group": g})
	var c = main().content
	var p = main().me()
	if c and float(c.buff_until) > clock and p:
		rows.append({"name": "Restaurant treat", "effect": ("+%d%% speed" % roundi((p.speed_mult - 1.0) * 100.0)) if p.speed_mult > 1.001 else "2x recovery", "left": float(c.buff_until) - clock, "group": "restaurant"})
	rows.sort_custom(func(a, b): return a.left > b.left)
	return rows

# --- per frame -----------------------------------------------------------------------------------------
func _process(dt: float):
	var m := main()
	if m == null: return
	if preload("res://explore/party_pickup.gd").suspended(m):
		if _party_clock < 0.0: _party_clock = float(m.clock)
		if is_instance_valid(_toast): _toast.hide()
		_last_pos = Vector3.INF
		return
	if _party_clock >= 0.0:
		var paused_for := maxf(0.0,float(m.clock)-_party_clock)
		for group in buffs: buffs[group].until = float(buffs[group].until) + paused_for
		if is_instance_valid(_toast): _toast.show()
		_party_clock = -1.0
	var p = m.me()
	if p == null: return
	if m.menus and m.menus.title_ui: return
	# expiry
	var clock: float = m.clock
	for g in buffs.keys():
		if float(buffs[g].until) <= clock:
			m.msg = "%s wore off." % buffs[g].name
			buffs.erase(g)
			apply(p)
	_odometer(p, dt)
	_swim_refund(p, dt)
	_trick_bonus()
	_foodie_restaurant(clock)
	_toast_tick(dt)
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.25
		_magnet(p)
	_slow -= dt
	if _slow <= 0.0:
		_slow = 2.0
		_festivals()
		_photo_club()
		_strip_unowned(p)
		evaluate_unlocks()
		_carts(p)
	_save_t += dt
	if _save_t > 45.0 and _dirty:
		_save_t = 0.0
		_dirty = false
		life.save()

func _odometer(p: Node, dt: float):
	var here: Vector3 = p.global_position
	if p.mode in WHEELS and _last_pos.is_finite() and not main().travel_pending and not life.inside:
		var d := Vector2(here.x - _last_pos.x, here.z - _last_pos.z).length()
		if d < 30.0 * maxf(dt, 0.016) + 0.5:  # ignore teleports and fast travel
			var pr := prog()
			pr.ridden_m = float(pr.ridden_m) + d
			if d > 0.01: _dirty = true
	_last_pos = here

func _swim_refund(p: Node, dt: float):
	var share := float(stats.get("swim", 0.0))
	if share <= 0.0 or not p.sprinting: return
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.get("swim") and ix.swim.get("swimming"):
		p.stamina = minf(1.0, p.stamina + SWIM_DRAIN * share * dt / p.stamina_rings)

func _trick_bonus():
	var arena = _trick_jam()
	if arena == null:
		_trick_seen = -1
		return
	var score := int(arena.run.get("score", 0))
	if _trick_seen < 0 or score < _trick_seen:
		_trick_seen = score
		return
	var share := float(stats.get("tricks", 0.0))
	if score > _trick_seen and share > 0.0:
		var bonus := roundi((score - _trick_seen) * share)
		arena.run.score = score + bonus
		arena.run["perk_bonus"] = int(arena.run.get("perk_bonus", 0)) + bonus
		score += bonus
	_trick_seen = score

func _foodie_restaurant(clock: float):
	var c = main().content
	if c == null: return
	var until := float(c.buff_until)
	if until <= 0.0:
		_content_buff_seen = 0.0
		return
	if until > _content_buff_seen + 0.5 and until > clock:
		var share := float(stats.get("buff_time", 0.0))
		if share > 0.0:
			c.buff_until = until + (until - clock) * share
		_content_buff_seen = float(c.buff_until)

func _festivals():
	var ev := get_node_or_null("/root/Events")
	if ev == null or not ev.get("active") is Array: return
	var pr := prog()
	for id in ev.active:
		if str(id) in ev.FESTIVALS and str(id) not in pr.festivals:
			pr.festivals.append(str(id))
			_dirty = true

func _photo_club():
	var j = st().get("journal", {})
	var n: int = (j.postcards as Array).size() if j is Dictionary and j.get("postcards") is Array else 0
	if _postcards_seen < 0 or n < _postcards_seen:
		_postcards_seen = n
		return
	var per := int(stats.get("postcard_bucks", 0))
	if n > _postcards_seen and per > 0:
		var pr := prog()
		var day := str(main().env.day if main().env else 0)
		var today := int(pr.photo_club.get(day, 0))
		var paid := mini(n - _postcards_seen, int(data.get("photo_club_daily", 10)) - today)
		if paid > 0:
			pr.photo_club = {day: today + paid}
			st().bucks = int(st().get("bucks", 0)) + paid * per
			commit("Photo Club · +%d Rabbit Bucks for your postcard" % (paid * per))
	_postcards_seen = n

# Gear equipped through a settings mirror or another slot never shows unless this save owns it.
func _strip_unowned(p: Node):
	var s := st()
	var look = s.get("appearance", {})
	if not look is Dictionary or not look.get("gear") is Dictionary or s.get("free_play", false): return
	var own := owned(s)
	var gear: Dictionary = look.gear
	var changed := false
	for slot in gear.keys():
		if str(gear[slot]) not in own:
			gear.erase(slot)
			changed = true
	if changed:
		if gear.is_empty(): look.erase("gear")
		p.appearance = main().PLAYER.normalize(look)
		p._build_visual()

# --- rabbit coin magnet --------------------------------------------------------------------------------
func _magnet(p: Node):
	var radius := minf(float(stats.get("magnet", 0.0)), MAGNET_MAX)
	var tokens = life.rabbit_tokens
	if radius <= 0.0 or tokens == null or not tokens._can_collect(): return
	var found: Array = tokens.collected(main().save)
	var now := Time.get_ticks_msec()
	for t in tokens.tokens:
		if t.id in found or not tokens.positions.has(t.id): continue
		var at: Vector3 = tokens.positions[t.id]
		if absf(p.global_position.y - at.y) > 2.5: continue
		var d := Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length()
		if d > radius or d <= tokens.PICKUP_RADIUS: continue
		if tokens.visuals.has(t.id):  # the coin hops toward you
			var coin: Node3D = tokens.visuals[t.id]
			coin.global_position = coin.global_position.lerp(p.global_position + Vector3.UP, 0.5)
		if now >= int(_magnet_req.get(t.id, 0)):
			_magnet_req[t.id] = now + 1000
			magnet_claim.rpc_id(1, str(t.id), radius)

@rpc("any_peer", "call_local", "reliable")
func magnet_claim(id: String, radius: float):
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0: peer = multiplayer.get_unique_id()
	var m := main()
	if preload("res://explore/party_pickup.gd").suspended(m): return
	var player = m.players.get_node_or_null(str(peer))
	var tokens = life.rabbit_tokens
	if player == null or not m.econ.has(peer) or tokens == null: return
	if player.parked or player.mode in ["plane", "jetpack"]: return
	var account: Dictionary = m.econ[peer]
	var own: Array = account.get("owned", [])
	var source: bool = "upg_token_magnet" in own or "back_cape_rabbit" in own or "trail_cookie" in prog(account).snacks
	if not source: return
	radius = minf(radius, MAGNET_MAX)
	var matches: Array = tokens.tokens.filter(func(t): return t.id == id)
	if matches.is_empty(): return
	var at: Vector3 = tokens.position_for(matches[0], true)
	if not at.is_finite() or absf(player.global_position.y - at.y) > 2.5: return
	if Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() > radius + 0.2: return
	var found: Array = tokens.collected(account).duplicate()
	if id in found: return
	found.append(id)
	account.rabbit_tokens = found
	account.bucks = int(account.get("bucks", 0)) + TOKEN_VALUE
	m.set_save.rpc_id(peer, account, "Coin magnet! Hidden rabbit +%d Rabbit Bucks · %d/%d discovered" % [TOKEN_VALUE, found.size(), tokens.tokens.size()])

# --- vendor carts --------------------------------------------------------------------------------------
func vendors() -> Array:
	return life.catalog.venues.filter(func(v): return v.get("kind", "") == "vendor")

func _carts(p: Node):
	var hide_all: bool = life.inside or not life.concert_return.is_empty()
	for v in vendors():
		var xz := Vector2(float(v.x), float(v.z))
		var near: bool = Vector2(p.global_position.x, p.global_position.z).distance_squared_to(xz) < 150.0 * 150.0
		if carts.has(v.id):
			var cart: Node3D = carts[v.id]
			cart.visible = near and not hide_all
			if cart.visible:
				var g: Vector3 = main().ground(xz)
				if g.is_finite(): cart.global_position = g
			continue
		if not near or hide_all: continue
		var at: Vector3 = main().ground(xz)
		if not at.is_finite(): continue
		carts[v.id] = build_cart(v, at)

func build_cart(v: Dictionary, at: Vector3) -> Node3D:
	var G := preload("res://player/gear_visuals.gd")
	var root := Node3D.new()
	root.name = "Cart_" + str(v.id)
	add_child(root)
	root.global_position = at
	root.rotation.y = float(hash(str(v.id)) % 628) / 100.0
	var c := Color(str(v.get("color", "d9b46a")))
	G.box(root, Vector3(1.5, 0.75, 0.8), Vector3(0, 0.72, 0), c)
	G.box(root, Vector3(1.6, 0.06, 0.9), Vector3(0, 1.12, 0), Color("efe3c8"))
	G.box(root, Vector3(1.3, 0.3, 0.02), Vector3(0, 0.75, -0.41), c.lightened(0.35))
	for x in [-0.55, 0.55]:
		G.cyl(root, 0.2, 0.2, 0.06, Vector3(x, 0.2, 0.42), Color("2b2b2b"), Vector3(90, 0, 0))
	G.cyl(root, 0.025, 0.025, 1.4, Vector3(0.6, 1.8, 0.2), Color("dddddd"))
	G.cyl(root, 0.04, 1.05, 0.32, Vector3(0.6, 2.55, 0.2), c.lightened(0.15), Vector3.ZERO, 0.0, 8)
	G.cyl(root, 0.0, 0.5, 0.14, Vector3(0.6, 2.76, 0.2), Color("f6f0e2"), Vector3.ZERO, 0.0, 8)
	for i in 3:
		G.ball(root, 0.09, Vector3(-0.4 + i * 0.22, 1.24, 0.1), [Color("f0955a"), Color("e8c35a"), Color("8a4f8f")][i])
	G.box(root, Vector3(0.7, 0.45, 0.04), Vector3(-0.35, 1.45, 0.38), Color("2a3b33"))
	var sign := Label3D.new()
	sign.text = str(v.name)
	sign.position = Vector3(0, 3.15, 0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.font_size = 44
	sign.pixel_size = 0.006
	sign.outline_size = 10
	sign.modulate = Color("ffe2a6")
	sign.outline_modulate = Color(0.07, 0.045, 0.03, 0.9)
	sign.visibility_range_end = 60.0
	root.add_child(sign)
	return root

# --- unlock toast --------------------------------------------------------------------------------------
func toast(title: String, line: String):
	_toasts.append([title, line])

func _toast_tick(dt: float):
	if is_instance_valid(_toast):
		_toast_t += dt
		_toast.modulate.a = clampf(_toast_t / 0.3, 0.0, 1.0) * clampf((4.5 - _toast_t) / 0.6, 0.0, 1.0)
		if _toast_t > 4.6:
			_toast.queue_free()
			_toast = null
		return
	if _toasts.is_empty() or is_instance_valid(life.panel): return  # celebrate once the menus are closed
	var t: Array = _toasts.pop_front()
	_toast_t = 0.0
	_toast = preload("res://ui/collection_screen.gd").make_toast(life, str(t[0]), str(t[1]))
	life.layer.add_child(_toast)
