extends RefCounted
# Free Play has everything (Bennett 2026-10-10: "In Free Play, give all of the hops and perks and unlocks."). A Free
# Play save (save.free_play) is topped up from the data every time it is loaded (main.gd hello, the one door every
# save passes through, and create_slot), so the grant is idempotent and a future store item, ear or shortcut is
# picked up by old Free Play saves too. Granted quietly: no toasts, no rule rewards, no story missions marked done.
#   owned           every Reedy Rides item (rides, outfits, helmets, perks, upgrades, ride kit and wardrobe gear,
#                   milestone rewards) plus every quest unlock (the plane license, mission outfits and tools, district
#                   club access); keepsakes (souvenir_*) stay earned from World Missions
#   rabbit_ears     all available ears (story ears recorded as free_play_story_N, not as quest ids)
#   rabbit_tails    all 10 sprint rings
#   rabbit_legs     all 10 sprint speed pairs
#   shortcuts       every zip line, rope, gate, footbridge and BCycle Express open
#   secrets         every coin cache and stash shown on the map as "?" (still yours to find)
#   lifestyle       every McHan house for sale (lifestyle.json homes) owned, rooms ready to decorate
# Ears, Tails and Legs read as sold out; the cottage key and free decor are home.gd's own Free Play
# rule. Local co-op riders get the hops, rings and perks through apply_rider (main.gd _apply_play).
const EARS := preload("res://explore/rabbit_ears.gd")
const TAILS := preload("res://explore/rabbit_tails.gd")
const LEGS := preload("res://explore/rabbit_legs.gd")

static var _ids: Dictionary = {}

static func _json(path: String) -> Dictionary:
	var v = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return v if v is Dictionary else {}

static func ids() -> Dictionary:
	if not _ids.is_empty(): return _ids
	var owned: Array = []
	var add := func(id):
		if id is String and id != "" and not id.begins_with("souvenir_") and id not in owned: owned.append(id)
	var life := _json("res://data/lifestyle.json")
	for it in life.get("store", []) + life.get("progression", {}).get("items", []): add.call(it.get("id"))
	for q in _json("res://data/content/quests.json").get("quests", []):
		add.call(q.get("unlock"))
		for u in q.get("reward_unlocks", []): add.call(u)
		if q.get("district_practice") is Dictionary: add.call(q.district_practice.get("access"))
	var sec := _json("res://explore/secrets.json")
	var ears: Array = []
	for i in int(sec.get("story_ears", 6)): ears.append("free_play_story_%d" % (i + 1))
	for e in sec.get("ears", []): ears.append(str(e.id))
	for i in sec.get("shop", {}).get("prices", [300, 600, 900]).size(): ears.append("shop_%d" % (i + 1))
	var tails: Array = []
	for q in TAILS.MISSION_GIFTS: tails.append("tail_mission_" + q)
	for i in TAILS.PRICES.size(): tails.append("tail_shop_%d" % (i + 1))
	for e in sec.get("tails", []): tails.append(str(e.id))
	var legs: Array = []
	for q in LEGS.LEG_MISSION_GIFTS: legs.append("leg_mission_" + q)
	for i in LEGS.LEG_PRICES.size(): legs.append("leg_shop_%d" % (i + 1))
	for e in sec.get("legs", []): legs.append(str(e.id))
	var revealed: Array = []
	for k in ["caches", "legacy"]:
		for e in sec.get(k, []): revealed.append(str(e.id))
	var open: Array = []
	var docks: Array = []
	for d in _json("res://explore/shortcuts.json").get("shortcuts", []):
		open.append(str(d.id))
		for n in d.get("docks", []):
			if str(n) not in docks: docks.append(str(n))
	var homes: Array = []
	for h in life.get("homes", []): homes.append(str(h.id))
	_ids = {"homes": homes, "owned": owned, "ears": ears, "tails": tails, "legs": legs, "revealed": revealed, "open": open, "docks": docks}
	return _ids

static func _merge(into: Array, more: Array) -> bool:
	var changed := false
	for id in more:
		if id not in into:
			into.append(id)
			changed = true
	return changed

static func _list(d: Dictionary, key: String) -> Array:
	if not d.get(key) is Array: d[key] = []
	return d[key]

static func _dict(d: Dictionary, key: String) -> Dictionary:
	if not d.get(key) is Dictionary: d[key] = {}
	return d[key]

# Tops up a Free Play save in place; true when anything was added. A story save is never touched.
static func grant(s: Dictionary) -> bool:
	if not bool(s.get("free_play", false)): return false
	var g := ids()
	var changed := _merge(_list(s, "owned"), g.owned)
	var ears := _list(s, "rabbit_ears")
	var story_have: int = ears.filter(func(k): return not str(k).begins_with("ear_") and not str(k).begins_with("shop_")).size()
	for id in g.ears:  # an ear a story chapter already gave counts as one of the six story ears
		if str(id).begins_with("free_play_story_") and int(str(id).trim_prefix("free_play_story_")) <= story_have: continue
		if id not in ears:
			ears.append(id)
			changed = true
	changed = _merge(_list(s, "rabbit_tails"), g.tails) or changed
	changed = _merge(_list(s, "rabbit_legs"), g.legs) or changed
	var sc := _dict(s, "shortcuts")
	changed = _merge(_list(sc, "open"), g.open) or changed
	changed = _merge(_list(sc, "docks"), g.docks) or changed
	changed = _merge(_list(_dict(s, "secrets"), "revealed"), g.revealed) or changed
	var ls := _dict(s, "lifestyle")
	var rooms := _dict(ls, "rooms")
	changed = _merge(_list(ls, "owned"), g.homes) or changed
	for h in g.homes:
		if not rooms.get(h) is Dictionary: rooms[h] = {"palette": 0, "furniture": []}
	return changed

# A local co-op rider in a Free Play game: the full hops, sprint rings and perk stats (player 1's come from the
# rabbit_ears / rabbit_tails nodes and lifestyle.apply_gear, which read the topped-up save).
static func apply_rider(main: Node, p: Node):
	if p.get("air_hops_max") != null: p.air_hops_max = EARS.TOTAL
	if p.get("stamina_rings") != null: p.stamina_rings = 1 + TAILS.CAP
	if p.get("rabbit_sprint_speed") != null: p.rabbit_sprint_speed = LEGS.speed_bonus(LEGS.CAP)
	var life = main.get("lifestyle")
	if life and life.get("progression"): life.progression.apply(p)
