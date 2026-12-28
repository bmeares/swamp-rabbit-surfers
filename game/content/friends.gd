# b36 SOCIAL: friendship with Greenville's named residents (data/content/friends.json; source data/npc/friends.json).
# A child of content/content.gd. Gentle by design: no decay, never negative, a disliked gift still counts a little.
#   talk      content/small_talk.gd picks what they say; this file shows it. An invented neighbor's whole talk is built here
#             (speaks()): their first sentence, what she can ask, one more thing a day, a gift. The ten real people keep
#             their pages in content.gd show_node and only get their own old sentences in a better order (first_words()).
#   points    the first meeting (a whole heart), a chat once a game day, a finished gig or chapter (first time), a gift once
#             a day per resident (loved / liked / neutral / disliked by their own tastes), a delivered photo request
#             (content/photo_requests.gd). Best friends after about six evenings, sooner with gifts.
#   levels    0..5 hearts at levels[i].at points; each level is granted once, in order, whatever raised it:
#             1 they know her, 2 a secret (the secrets group's gossip_pick + reveal: a ? on the map),
#             3 a keepsake for your home (home group grant_item), 4 something to wear (a wardrobe store item, free),
#             5 a special keepsake and a short personal moment (a cutscene after the conversation, then a card)
#   gifts     save.gift_bag {gift id: count}; bought "to go" at shop counters (content.open_menu), market tents on
#             Saturdays, a wrapped gift anywhere; found in parks once a game day (up to 3); a postcard print from any
#             saved postcard (free, never runs out)
# Save: save.friends {npc: {pts, lvl, talk_day, gift_day, gifts, hint, hint_told, asked, chat_day, loved, and the memory of
# small_talk.gd}}, save.gift_bag, save.friend_items (home keepsake
# ids granted), save.home_pending (granted while no home node existed; flushed once HOME is up), save.forage {day, parks}.
# Groups: "friends" (this API) and "collection_provider" (collection_sections()).
# HOME hooks: get_tree().call_group("home", "grant_item", id) for keepsakes (gift_info(id) describes one) and
# call_group("home", "grant_key") once q_mike_pizza is complete (at completion and on load).
extends Node
const WALLET := preload("res://ride_wallet.gd")

const DATA := "res://data/content/friends.json"
const MAX := 5
var content: Node
var data: Dictionary = {}
var gifts: Dictionary = {}       # gift id -> row
var levels: Array = []
var points: Dictionary = {}
var _moment := ""                # npc whose max-level moment plays when the conversation closes
var _talked := ""                # who she is talking with: a moment that had to wait is told at the end of such a talk
var _key_save = null             # the save the HOME key was last granted for
var _flush_t := 0.0
var _forage_t := 0.0
var small_talk: RefCounted       # content/small_talk.gd
var hellos: Node                 # content/hellos.gd: the hello in passing, the goodbye
var whereabouts: Node            # content/whereabouts.gd: who is where, and the way there
var mateo_race: Node             # content/mateo_race.gd: a race on foot to Honor Tower, only for fun
var guest: Node3D                # a driver she talks with beside the cab (talk_to_driver()): they are not in content.npcs
var _got_out := false            # she has just left that cab
var _now := {}                   # the page that is up: {id, text, buttons}
var _before := {}                # the page under the gift bag, so that "Never mind" goes back to it
var _first := {}                 # {id, text}: the first sentence of this talk with one of the ten
var _asked_now: Array = []       # topics of this talk
var _bye_from := ""              # whom she is talking to for the first time today: they call something after her
var last_level_up := {}          # checks / the header: {npc, level, rewards}

func _ready():
	name = "Friends"
	add_to_group("friends")
	add_to_group("collection_provider")
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else {}
	data = d if d is Dictionary else {}
	for g in data.get("gifts", []): gifts[g.id] = g
	levels = data.get("levels", [{"at": 0}])
	points = data.get("points", {})
	small_talk = preload("res://content/small_talk.gd").new(self)
	hellos = preload("res://content/hellos.gd").new()
	hellos.friends = self
	add_child(hellos)
	whereabouts = preload("res://content/whereabouts.gd").new()
	whereabouts.friends = self
	add_child(whereabouts)
	mateo_race = preload("res://content/mateo_race.gd").new()
	mateo_race.friends = self
	add_child(mateo_race)

func main() -> Node:
	return content.get("main") if content else null   # a check may stand in for the content

func st() -> Dictionary:
	return content.st()

func today() -> int:
	var m := main()
	return int(m.env.day) if m and m.get("env") else 0

func npc_row(id: String) -> Dictionary:
	return data.get("npcs", {}).get(id, {})

func has_friend(id: String) -> bool:
	return data.get("npcs", {}).has(id)

func rec(id: String) -> Dictionary:
	var all: Dictionary = st().get_or_add("friends", {})
	if not all.get(id) is Dictionary: all[id] = {"pts": 0, "lvl": 0}
	return all[id]

func pts(id: String) -> int:
	var all = st().get("friends", {})
	return int(all.get(id, {}).get("pts", 0)) if all is Dictionary and all.get(id) is Dictionary else 0

func has_met(id: String) -> bool:
	var all = st().get("friends", {})
	return all is Dictionary and all.get(id) is Dictionary and all[id].has("talk_day")

# The very first talk with somebody, for as long as it lasts.
func just_met(id: String) -> bool:
	return small_talk._talk.get("id", "") == id and small_talk._talk.get("kind", "") == "first"

static func level_for(levels_: Array, p: int) -> int:
	var l := 0
	for i in levels_.size():
		if p >= int(levels_[i].get("at", 0)): l = i
	return mini(l, MAX)

func level(id: String) -> int:
	return level_for(levels, pts(id))

func level_name(id: String) -> String:
	return str(levels[level(id)].get("name", "")) if level(id) < levels.size() else ""

# 0..1 toward the next heart (0 at max).
func progress(id: String) -> float:
	var l := level(id)
	if l >= MAX or l + 1 >= levels.size(): return 0.0
	var a := int(levels[l].at)
	var b := int(levels[l + 1].at)
	return clampf(float(pts(id) - a) / float(maxi(1, b - a)), 0.0, 1.0)

# --- points ---------------------------------------------------------------------------------------------------------
var _mission_quiet := false

# Adds friendship and grants every level reached, in order, once. Returns the levels newly reached.
func add(id: String, amount: int, why := "") -> Array:
	if not has_friend(id) or amount <= 0: return []
	var r := rec(id)
	var before := level(id)
	r.pts = int(r.get("pts", 0)) + amount
	var reached: Array = []
	var granted := int(r.get("lvl", 0))
	for l in range(granted + 1, level(id) + 1):
		_grant_level(id, l)
		reached.append(l)
	r.lvl = maxi(granted, level(id))
	if not reached.is_empty():
		var name_ := npc_name(id)
		last_level_up = {"npc": id, "level": reached[-1], "rewards": reached.map(func(l): return reward_text(l)), "shown": false}
		if reached[-1] > 1 and not _mission_quiet: _toast("Friendship · %s" % name_, "%s  ·  %s" % [levels[reached[-1]].get("name", ""), reward_text(reached[-1])])  # the first heart comes with every first hello
	if content and content.talk.visible and content.talk_npc == id: header(id)
	return reached

func reward_text(l: int) -> String:
	return str(data.get("rewards", {}).get(str(l), ""))

# A talk begins, or a ride with a driver. True when it is the first one today, and only that one counts for the friendship.
func on_talk(id: String) -> bool:
	_bye_from = ""
	if not has_friend(id): return false
	_talked = id
	whereabouts.met(id)
	var r := rec(id)
	var first := not r.has("talk_day")
	var again := not first and int(r.talk_day) == today()
	small_talk.begin(id, "first" if first else ("again" if again else "day"), str(content.talk.was_mode) if content else "")
	_asked_now = []
	_first = {}
	if again: return false
	_bye_from = id
	r.talk_day = today()
	add(id, int(points.get("first" if first else "talk_daily", 8)), "talk")
	if _owes_moment(id): r.moment_wait = int(r.get("moment_wait", 0)) + 1
	return true

# A finished gig / chapter / World Mission (content.advance, first completion).
func on_mission(giver: String):
	_mission_quiet = true
	add(giver, int(points.get("mission", 40)), "mission")
	_mission_quiet = false

# --- level rewards ----------------------------------------------------------------------------------------------------
func _grant_level(id: String, l: int):
	var row := npc_row(id)
	var r := rec(id)
	var sc: Dictionary = row.get("shortcut", {})  # SEASONS: a resident mends a shortcut at a friendship level
	if not sc.is_empty() and int(sc.get("level", 0)) == l:
		r.shortcut_line = str(sc.get("line", ""))
		_open_shortcut(str(sc.get("id", "")))
	match l:
		2:
			var sec := get_tree().get_first_node_in_group("secrets") if is_inside_tree() else null
			if sec and sec.has_method("gossip_pick"):
				var p: Node3D = main().me() if main() else null
				var here := Vector2(p.global_position.x, p.global_position.z) if p else Vector2.ZERO
				var pick = sec.gossip_pick(here)
				if pick is Dictionary and not pick.is_empty():
					if sec.has_method("reveal"): sec.reveal(str(pick.id))
					r.hint = str(pick.get("line", ""))
			if str(r.get("hint", "")) == "":
				r.hint = "Keep your eyes open on the trail. Greenville hides little things for people who look."
		3:
			var k: Dictionary = row.get("keepsake", {})
			if not k.is_empty(): grant_home_item(keepsake_id(id))
		4: _grant_outfit(id)
		5:
			if not row.get("special", {}).is_empty(): grant_home_item(special_id(id))
			_moment = id

func keepsake_id(id: String) -> String: return "friend_%s_keepsake" % id
func special_id(id: String) -> String: return "friend_%s_special" % id

# HOME: what a friendship keepsake is ({} for an unknown id): {id, name, desc, kind (wall / shelf / rug), color, npc, special}
func gift_info(item_id: String) -> Dictionary:
	if not item_id.begins_with("friend_"): return {}
	var special := item_id.ends_with("_special")
	var npc := item_id.trim_prefix("friend_").trim_suffix("_special").trim_suffix("_keepsake")
	var k: Dictionary = npc_row(npc).get("special" if special else "keepsake", {})
	if k.is_empty(): return {}
	return {"id": item_id, "name": str(k.get("name", "")), "desc": str(k.get("desc", "")), "kind": str(k.get("kind", "shelf")),
		"color": str(k.get("color", "c8a060")), "npc": npc, "npc_name": npc_name(npc), "special": special}

func grant_home_item(item_id: String):
	var s := st()
	var got: Array = s.get_or_add("friend_items", [])
	if item_id not in got: got.append(item_id)
	if not _homes("grant_item").is_empty():
		for h in _homes("grant_item"): h.grant_item(item_id)
	else:
		var pend: Array = s.get_or_add("home_pending", [])
		if item_id not in pend: pend.append(item_id)
	var info := gift_info(item_id)
	if not info.is_empty() and not _mission_quiet: _toast("Keepsake from " + info.npc_name, "%s · for your home" % info.name)

func _flush_home():
	var s := st()
	var pend = s.get("home_pending", [])
	if not pend is Array or pend.is_empty() or _homes("grant_item").is_empty(): return
	for item_id in pend.duplicate():
		for h in _homes("grant_item"): h.grant_item(str(item_id))
	s.home_pending = []

func _open_shortcut(sid: String) -> bool:
	if sid == "" or not is_inside_tree(): return false
	var any := false
	for n in get_tree().get_nodes_in_group("shortcuts"):
		if n.has_method("open"):
			if n.has_method("is_open") and n.is_open(sid): continue
			n.open(sid)
			any = true
	return any

# A save whose friendship already passed a shortcut level (older save, or SEASONS' node came up later): open it.
func _sync_shortcuts():
	for id in data.get("npcs", {}):
		var sc: Dictionary = data.npcs[id].get("shortcut", {})
		if not sc.is_empty() and level(id) >= int(sc.get("level", 99)): _open_shortcut(str(sc.get("id", "")))

# The home nodes that implement a hook (HOME may not have every one yet: nothing is lost, items wait in home_pending).
func _homes(method: String) -> Array:
	if not is_inside_tree(): return []
	return get_tree().get_nodes_in_group("home").filter(func(n): return n.has_method(method))

func _grant_outfit(id: String):
	var s := st()
	var owned: Array = s.get_or_add("owned", [])
	var store: Array = []
	var m := main()
	if m and m.get("lifestyle") and m.lifestyle and m.lifestyle.get("catalog"): store = m.lifestyle.catalog.get("store", [])
	var by_id := {}
	for it in store: by_id[str(it.get("id", ""))] = it
	var pick := ""
	for it_id in npc_row(id).get("outfit", []):
		if it_id not in owned and (by_id.is_empty() or by_id.has(it_id)): pick = it_id; break
	if pick == "":  # everything they'd pick is already yours: any wardrobe piece you don't have yet
		for it in store:
			if str(it.get("kind", "")) in ["accessory", "outfit", "hair", "helmet_colour"] and int(it.get("price", 0)) > 0 and not it.has("unlock") and it.id not in owned:
				pick = it.id; break
	var r := rec(id)
	if pick == "":
		s.bucks = int(s.get("bucks", 0)) + 150
		r.outfit = ""
		_toast("Gift from " + npc_name(id), "+150 Rabbit Bucks")
		return
	owned.append(pick)
	r.outfit = pick
	var nm := str(by_id.get(pick, {}).get("name", pick.replace("_", " ").capitalize()))
	_toast("Gift from " + npc_name(id), "%s · in your wardrobe" % nm)

func outfit_name(id: String) -> String:
	var pick := str(rec(id).get("outfit", ""))
	var m := main()
	if pick != "" and m and m.get("lifestyle") and m.lifestyle and m.lifestyle.get("progression"):
		var it: Dictionary = m.lifestyle.progression.item(pick)
		if not it.is_empty(): return str(it.name)
	return pick

# --- gifts ------------------------------------------------------------------------------------------------------------
func bag() -> Dictionary:
	if not st().get("gift_bag") is Dictionary: st().gift_bag = {}
	return st().gift_bag

func add_gift(gid: String, n := 1):
	if not gifts.has(gid): return
	var b := bag()
	b[gid] = int(b.get(gid, 0)) + n

func gift_name(gid: String) -> String:
	return str(gifts.get(gid, {}).get("name", gid))

func postcard_count() -> int:
	var j = st().get("journal", {})
	return (j.get("postcards", []) as Array).size() if j is Dictionary and j.get("postcards") is Array else 0

# What you could give right now: [[gift id, count]] (a postcard print when you have postcards: it never runs out).
func giftable() -> Array:
	var out: Array = []
	for gid in bag():
		if int(bag()[gid]) > 0 and gifts.has(gid): out.append([gid, int(bag()[gid])])
	out.sort_custom(func(a, b): return gift_name(a[0]) < gift_name(b[0]))
	if postcard_count() > 0: out.append(["postcard_print", -1])
	return out

# "love" / "like" / "neutral" / "dislike" for this resident and gift.
func taste(id: String, gid: String) -> String:
	var row := npc_row(id)
	var g: Dictionary = gifts.get(gid, {})
	var keys: Array = [gid] + g.get("tags", [])
	for k in keys: if k in row.get("dislikes", []): return "dislike"
	for k in keys: if k in row.get("loves", []): return "love"
	for k in keys: if k in row.get("likes", []): return "like"
	if gid == "wrapped_gift": return "like"  # everybody likes a surprise (unless they said otherwise)
	return "neutral"

func gifted_today(id: String) -> bool:
	return int(rec(id).get("gift_day", -999)) == today()

# Gives a gift: {ok, tier, line, points}. Once a day per resident; the item is used up (a postcard print is not).
func give(id: String, gid: String) -> Dictionary:
	if not has_friend(id) or not gifts.has(gid): return {"ok": false, "line": ""}
	if gifted_today(id): return {"ok": false, "tier": "already", "line": str(data.get("reactions", {}).get("already", ""))}
	if gid == "postcard_print":
		if postcard_count() <= 0: return {"ok": false, "line": ""}
	elif int(bag().get(gid, 0)) <= 0: return {"ok": false, "line": ""}
	else:
		bag()[gid] = int(bag()[gid]) - 1
		if int(bag()[gid]) <= 0: bag().erase(gid)
	var tier := taste(id, gid)
	var r := rec(id)
	r.gift_day = today()
	r.gifts = int(r.get("gifts", 0)) + 1
	r.got = gid   # they thank her for it the next time (small_talk.gd)
	var line := ""
	if tier == "love":
		var loved: Array = r.get_or_add("loved", [])
		line = small_talk.love_line(id, gid)     # about exactly this gift
		if line == "": line = _reaction("love_again" if gid in loved else ("love" if knows_real(id) else "love_first"), gid, int(r.gifts))
		if gid not in loved: loved.append(gid)
		for k in gifts.get(gid, {}).get("tags", []):
			if k in npc_row(id).get("loves", []) and k not in loved: loved.append(k)
	else: line = _reaction(tier, gid, int(r.gifts))
	var amount := int(points.get("gift_" + tier, 8))
	add(id, amount, "gift")
	return {"ok": true, "tier": tier, "line": line, "points": amount}

func _reaction(kind: String, gid: String, n: int) -> String:
	var lines: Array = data.get("reactions", {}).get(kind, ["Thank you!"])
	return str(lines[n % lines.size()]).replace("{item}", gift_name(gid))

# What they love, once she has found out: by giving it, or with the second heart.
func known_loves(id: String) -> Array:
	if not has_met(id): return []
	var row := npc_row(id)
	return (row.get("loves", []) if level(id) >= 2 else row.get("loves", []).filter(func(g): return g in rec(id).get("loved", []))).map(gift_name)

# Shop counters (content.open_menu): the gifts this restaurant / tent / truck sells, [gift row].
const CUISINE := {
	"coffee_beans": ["coffee", "crepe"],
	"pastry_box": ["bakery", "breakfast", "toast", "belgian", "french", "crepe"],
	"ice_cream": ["ice_cream", "frozen_yogurt"],
	"bubble_tea": ["bubble_tea", "juice"],
	"pizza_box": ["pizza", "italian"],
	"bbq_plate": ["barbecue", "southern", "regional", "chicken", "cajun", "wings"],
	"picnic_sandwich": ["sandwich", "american", "burger", "diner"],
}
const STALLS := {"Blue Ridge Peaches": "peaches", "Upstate Honey": "honey", "Reedy Greens": "greens", "Paris Mountain Bakery": "bread",
	"Travelers Rest Pickles": "pickles", "Mill Village Flowers": "flowers", "Foothills Cheese": "cheese", "Swamp Rabbit Jams": "jam"}
func shop_gifts(rid: String) -> Array:
	var r: Dictionary = content.data.restaurants.get(rid, {}) if content else {}
	if r.is_empty(): return []
	var out: Array = []
	var cuisine := str(r.get("cuisine", "")).to_lower()
	if rid.begins_with("market_tent_"):
		var g: String = STALLS.get(str(r.get("name", "")), "")
		if g != "": out.append(gifts[g])
	elif cuisine == "bar":
		return []
	else:
		var hit := false
		for gid in CUISINE:
			for word in CUISINE[gid]:
				if word in cuisine and gifts.has(gid) and gifts[gid] not in out:
					out.append(gifts[gid])
					hit = true
		if not hit and gifts.has("takeout_box"): out.append(gifts.takeout_box)
	if gifts.has("wrapped_gift"): out.append(gifts.wrapped_gift)
	return out

func buy_gift(gid: String) -> bool:
	var g: Dictionary = gifts.get(gid, {})
	if g.is_empty(): return false
	var s := st()
	if WALLET.available(main(), s) < int(g.price):
		main().msg = "Need %d Rabbit Bucks." % int(g.price)
		return false
	WALLET.adjust(main(), s, -int(g.price))
	add_gift(gid)
	content.commit("%s wrapped to go · a gift for a friend (%d in your bag)" % [g.name, int(bag().get(gid, 0))])
	return true

# Found in parks: once per park per game day, up to 3 a day.
const FORAGE_MAX := 3
func _forage():
	var m := main()
	if m and (bool(m.get("begin_pending")) or preload("res://ui/input_guard.gd").competition_active(m)): return
	var p: Node3D = m.me() if m else null
	if p == null or content == null or not content.is_free_exploration(): return
	var s := st()
	var f = s.get("forage", {})
	if not f is Dictionary or int(f.get("day", -1)) != today():
		f = {"day": today(), "parks": []}
		s.forage = f
	if (f.parks as Array).size() >= FORAGE_MAX: return
	var here := Vector2(p.global_position.x, p.global_position.z)
	for pk in content.places.get("parks", []):
		if pk.name in f.parks or not content.in_rings(pk.rings, here): continue
		f.parks.append(pk.name)
		var gid := forage_pick(str(pk.get("display", pk.name)), today(), str(m.env.season) if m.get("env") else "fall")
		add_gift(gid)
		_toast(str(pk.get("display", pk.name)) + " · Friendship gift", gift_name(gid))
		content.commit("")
		return

static func forage_pick(park: String, day: int, season: String) -> String:
	var low := park.to_lower()
	var opts: Array = ["wildflowers", "wildflowers", "pinecone"]
	if season == "fall": opts += ["autumn_leaf", "autumn_leaf"]
	if season == "winter": opts = ["pinecone", "river_stone"]
	for w in ["falls", "reedy", "unity", "cleveland", "river", "lake", "creek"]:
		if w in low: opts.append("river_stone"); opts.append("river_stone"); break
	if "mountain" in low or "forest" in low: opts.append("pinecone")
	return opts[absi(hash(park + str(day))) % opts.size()]

# --- conversation ------------------------------------------------------------------------------------------------------
func npc_name(id: String) -> String:
	return str(content.npc(id).get("name", id)) if content else id

# The header over the dialogue: name, hearts, level name (ui/conversation.gd set_friend). A new heart beats once, with a chime.
func header(id: String):
	if content == null or not content.talk.has_method("set_friend"): return
	if not has_friend(id):
		content.talk.set_friend(npc_name(id), -1, 0.0, "", "")
		return
	var note := ""
	var fresh := false
	if not last_level_up.is_empty() and last_level_up.npc == id:
		if int(last_level_up.level) > 1: note = "New: " + ", ".join(PackedStringArray(last_level_up.rewards.filter(func(w): return w != ""))).to_lower()
		fresh = not last_level_up.shown and content.talk.visible
		last_level_up.shown = last_level_up.shown or fresh
	content.talk.set_friend(npc_name(id), level(id), progress(id), level_name(id), note, fresh)

func knows_real(id: String) -> bool:   # one of the ten real people
	return content != null and content.NEIGHBORS.STOPS.has(id)

# content.gd show_node asks first: true when this is an invented neighbor, and the page is up.
func speaks(id: String, node_id) -> bool:
	if node_id == null or knows_real(id) or not small_talk.has(id): return false
	var tree: Dictionary = content.data.dialogue.get(content.npc(id).get("dialogue_id", id), {})
	if not tree.get("nodes", {}).has(node_id): return false
	if node_id == tree.start:
		var usual: Dictionary = tree.nodes[node_id]
		_say(id, small_talk.opener(id, str(usual.text) if small_talk.fits(id, {"at": usual.get("at", "any"), "when": usual.get("when", [])}) else ""))   # content.gd open_talk writes the save afterwards
		content.talk.visible = true
		content.talk.change_shot()
		header(id)
		return true
	var node: Dictionary = tree.nodes[node_id]
	content.node_effects(node_id, node)
	_note_topic(id, str(node_id))
	var text := str(node.text)
	for other in node.get("text_if", []):
		if small_talk.holds(id, str(other.condition)): text = str(other.text)
	_page(id, text, _buttons(id, node))
	return true

# The first sentence of one of the ten: usual the first time, later one of their own other sentences. In the story only once
# nothing of theirs is open: what they say about a mission comes first, and so does "that mission is complete", once.
func first_words(id: String, usual: String) -> String:
	if _first.get("id", "") != id:   # else "Back" in the same talk: the same sentence
		_first = {"id": id, "text": str(small_talk.opener(id, usual).get("t", usual)) if small_talk.has(id) and _at_leisure(id) else usual}
	return _first.text

func _at_leisure(id: String) -> bool:
	if main().free_play(): return true
	for q in content.data.quests.values():
		if content.gives(q, id) and not content._quest_over(q.id): return false
	if not content.giver_done(id) or rec(id).get("done_told", false): return true
	rec(id).done_told = true
	return false

# One line of small_talk.gd with its replies, or with what she can ask.
func _say(id: String, l: Dictionary):
	var buttons: Array = []
	for reply in l.get("re", []): buttons.append([str(reply[0]), _reply.bind(id, reply)])
	_page(id, str(l.get("t", "")), buttons if not buttons.is_empty() else _buttons(id))

func _reply(id: String, reply: Array):
	if reply.size() > 2:
		rec(id)[str(reply[2]).get_slice("=", 0)] = str(reply[2]).get_slice("=", 1)
		content.commit("")
	_page(id, str(reply[1]), _buttons(id))

func _note_topic(id: String, node_id: String):
	_asked_now.append(node_id)
	var asked: Array = rec(id).get_or_add("asked", [])
	if node_id not in asked: asked.append(node_id)

# What she can ask here and now. A question of dialogue.json may carry at / when / lvl / cond (the "if") of a small_talk.gd
# line, "once" (never offered again), "always" (offered every time), and "starts" in place of an answer: "race" is Mateo's.
func _questions(id: String, node: Dictionary) -> Array:
	var asked: Array = rec(id).get("asked", [])
	return content.choices(node).filter(func(c): return (c.get("next") != null or c.has("starts")) and (c.next == null or c.next not in _asked_now) and not (c.get("once", false) and c.next in asked) \
		and small_talk.fits(id, {"at": c.get("at", "any"), "when": c.get("when", []), "lvl": c.get("lvl", 0), "if": c.get("cond", [])}))

# What she can ask and do: what follows from this answer, then up to two questions she has not asked yet (when she has asked
# them all, one old one a day), one more thing from them, a secret, a gift. Pressing A again and again leads to the end of the
# talk, never into the gift bag.
func _buttons(id: String, after := {}) -> Array:
	if is_driver(id): return _driver_buttons(id)
	var open: Array = _questions(id, after) if not after.is_empty() else []
	var tree: Dictionary = content.data.dialogue.get(content.npc(id).get("dialogue_id", id), {})
	var all: Array = _questions(id, tree.nodes[tree.start]) if tree.has("start") else []
	var asked: Array = rec(id).get("asked", [])
	var fresh: Array = all.filter(func(c): return c.get("always", false) or c.next not in asked)
	if fresh.is_empty() and _asked_now.is_empty() and not all.is_empty(): fresh = [all[(today() + absi(id.hash())) % all.size()]]
	for c in fresh:
		if open.size() < 2 and not open.any(func(o): return o.next == c.next): open.append(c)
	var out: Array = open.map(func(c): return [str(c.text), content.show_node.bind(c.next) if not c.has("starts") else mateo_race.start])
	out += _small_buttons(id)
	if out.is_empty(): out.append(["Bye", content.close_talk])
	if _can_give(id): out.append(["Give a gift", show_gifts.bind(id)])
	return out

func _small_buttons(id: String) -> Array:
	var out: Array = []
	var r := rec(id)
	if str(r.get("hint", "")) != "" and not r.get("hint_told", int(r.get("heard", 0)) >= 2): out.append(["What’s the secret?", _secret.bind(id)])
	if int(r.get("chat_day", -1)) != today() and not small_talk.one_more(id).is_empty():
		out.append(["How have you been?" if int(r.get("gifts", 0)) > 0 or level(id) > 1 else "What’s new around here?", show_more.bind(id)])
	return out

func _can_give(id: String) -> bool:
	return not gifted_today(id) and not giftable().is_empty()

# Extra buttons at the start of a talk with one of the ten: [[text, Callable]].
func choices(id: String) -> Array:
	if not has_friend(id): return []
	return _small_buttons(id) + ([["Give a gift", show_gifts.bind(id)]] if _can_give(id) else [])

func _page(id: String, text: String, buttons: Array):
	var talk = content.talk
	for c in talk.get_children():
		talk.remove_child(c)
		c.queue_free()
	_now = {"id": id, "text": text, "buttons": buttons}
	var l := Label.new()
	l.text = "%s: %s" % [npc_name(id), text]
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	talk.add_child(l)
	for b in buttons:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		talk.add_child(btn)
	talk.reset_scroll()
	talk.layout.call_deferred()
	header(id)
	if talk.get_child_count() > 1: (talk.get_child(1) as Control).grab_focus.call_deferred()

# Back to the talk after "Never mind" (photo_requests.gd uses it too): the page she came from, or their first page.
func back_to(id: String):
	if _before.get("id", "") == id:
		_page(id, _before.text, _before.buttons)
		_before = {}
		return
	var n: Dictionary = content.npc(id)
	content.show_node(content.data.dialogue[n.dialogue_id].start)

func _after(id: String) -> Array:   # under an answer: the rest of what she can say
	return _buttons(id) if not knows_real(id) else _small_buttons(id) + [["Back", back_to.bind(id)], ["Bye", content.close_talk]]

# One more thing a day that they have not told her yet.
func show_more(id: String):
	var r := rec(id)
	r.chat_day = today()
	if str(r.get("shortcut_line", "")) != "" and not r.get("shortcut_told", false):   # a way she has just opened comes first
		r.shortcut_told = true
		content.commit("")
		return _page(id, str(r.shortcut_line), _after(id))
	var l: Dictionary = small_talk.one_more(id)
	if l.is_empty(): return back_to(id)
	small_talk.say(id, l)
	content.commit("")
	if l.has("re"): _say(id, l)
	else: _page(id, str(l.t), _after(id))

# The second heart: something hidden in town, now a ? on her map.
func _secret(id: String):
	var r := rec(id)
	r.hint_told = true
	content.commit("")
	_page(id, str(r.hint), _after(id))

func show_gifts(id: String):
	_before = _now
	var buttons: Array = []
	for g in giftable():
		var gid: String = g[0]
		var label := gift_name(gid) + ("" if int(g[1]) < 0 else "  ×%d" % int(g[1]))
		buttons.append([label, _give_pressed.bind(id, gid)])
	buttons.append(["Never mind", back_to.bind(id)])
	_page(id, "Oh? What've you got there?", buttons)

func _give_pressed(id: String, gid: String):
	var res := give(id, gid)
	content.commit("")
	_before = {}
	_page(id, str(res.get("line", "")), _after(id))
	content.talk.delight(str(res.get("tier", "")))

# After the conversation closes (content.close_talk): the max-level moment, once.
func after_talk():
	small_talk.end()
	var left := _bye_from
	var id := _moment if _moment != "" else _talked
	_bye_from = ""
	_moment = ""
	_talked = ""
	_now = {}
	_before = {}
	guest = null
	if _owes_moment(id) and _moment_fits(id):
		play_moment(id)
	elif left != "" and hellos and has_friend(left): hellos.call_after(left, small_talk.bye(left))

# Best friends whose moment has not been yet. (A driver's comes with the next ride: ride_moment().)
func _owes_moment(id: String) -> bool:
	return id != "" and not is_driver(id) and level(id) >= MAX and not rec(id).get("moment_played", false)

# It waits until they stand where they tell it ("moment_if" in friends.json: Priya by the lake, Rosa in the morning at
# Falls Park), but not longer than three more days of talking: then it is told where they are.
const MOMENT_WAITS := 3
func _moment_fits(id: String) -> bool:
	return small_talk.fits(id, npc_row(id).get("moment_if", {})) or int(rec(id).get("moment_wait", 0)) > MOMENT_WAITS

func best_friends(id: String):   # the card after the moment
	var row := npc_row(id)
	var vc = content.victory() if content else null
	var sp: Dictionary = row.get("special", {})
	if vc: vc.celebrate({"id": "friend_" + id, "title": npc_name(id), "kicker": "♥  Best friends  ♥", "bucks": 0,
		"rewards": ["Keepsake: " + str(sp.get("name", ""))] if not sp.is_empty() else [], "lore": [],
		"line": "%s: “%s”" % [npc_name(id), str(row.get("moment", [""])[-1])], "next": "Your keepsake is waiting at home"})

func play_moment(id: String):
	var row := npc_row(id)
	var cs = main().get("cutscenes") if main() else null
	var r := rec(id)
	if r.get("moment_played", false): return
	r.moment_played = true
	var finish := best_friends.bind(id)
	if cs == null or row.get("moment", []).is_empty() or main().me() == null:
		finish.call()
		return
	var lines: Array = []
	for i in row.moment.size():
		lines.append({"speaker": id, "text": str(row.moment[i]), "anim": "wave" if i == 0 else "talk"})
	cs.scenes["friend:" + id] = {"title": npc_name(id), "actors": [id], "lines": lines}
	cs.play("friend:" + id, finish, true)

# --- the drivers (crowd/pedicab.gd, crowd/trolley.gd; what they say on the way: crowd/ride_talk.gd) ------------------------------
static func is_driver(id: String) -> bool:
	return id.begins_with("cab_") or id == "trolley_driver"

func driven() -> bool:   # she sits in a Bike Taxi
	var crowd := get_node_or_null("/root/Crowd") if is_inside_tree() else null
	return crowd != null and crowd.pedicab != null and crowd.pedicab.job.get("state", "") == "ride"

# Beside the cab: a talk like any other. after: she has just got out.
func talk_to_driver(id: String, cab: Node3D, after: bool):
	if content.talk.visible: content.close_talk()
	guest = cab
	_got_out = after
	content.talk_npc = id
	content.talk.begin(content)
	last_level_up = {}
	on_talk(id)
	var words: String = small_talk.turn(id, "curb") if after else ""
	if words == "": words = str(small_talk.opener(id).get("t", ""))
	content.commit(main().msg)
	content.talk.visible = true
	_page(id, words, _buttons(id))
	content.talk.change_shot()

func _driver_buttons(id: String) -> Array:
	var ride: Array = [["I need a ride", _another_ride]]
	var rest: Array = _small_buttons(id) + ([["Give a gift", show_gifts.bind(id)]] if _can_give(id) else [])
	return (rest + ride if _got_out else ride + rest) + [["Bye", content.close_talk]]

func _another_ride():
	content.close_talk()
	get_node("/root/Crowd").pedicab.toggle_phone.call_deferred()

# Best friends with a driver: what they say then belongs on the way, not into a scene at the curb. Once.
func ride_moment(id: String) -> Array:
	var r := rec(id)
	if level(id) < MAX or r.get("moment_played", false): return []
	r.moment_played = true
	return npc_row(id).get("moment", [])

# --- per frame (cheap) --------------------------------------------------------------------------------------------------
func _process(dt: float):
	if content == null or main() == null: return
	_flush_t -= dt
	if _flush_t <= 0.0:
		_flush_t = 3.0
		_flush_home()
		_home_key()
		_sync_shortcuts()
	if not _held.is_empty() and not (is_instance_valid(content.mission_complete) and content.mission_complete.active()):
		var t: Array = _held.pop_front()
		_show_toast(t[0], t[1])
	_forage_t -= dt
	if _forage_t <= 0.0:
		_forage_t = 2.0
		if content.get("zones_enabled"): _forage()

# HOME: the house key once the first story mission is done (at completion, and on every load of such a save).
func _home_key():
	var s := st()
	if is_same(s, _key_save) or not content.quest_completed("q_mike_pizza"): return
	if _homes("grant_key").is_empty(): return
	_key_save = s
	for h in _homes("grant_key"): h.grant_key()

func on_quest_done(id: String):
	if id == "q_mike_pizza":
		_key_save = null
		if not _homes("grant_key").is_empty():
			_key_save = st()
			for h in _homes("grant_key"): h.grant_key()

var _held: Array = []  # toasts held while a victory card is up (they sat on top of it)
func _toast(title: String, line: String):
	var vc = content.mission_complete if content else null
	if is_instance_valid(vc) and vc.active():
		_held.append([title, line])
		return
	_show_toast(title, line)

func _show_toast(title: String, line: String):
	var m := main()
	var prog = m.lifestyle.progression if m and m.get("lifestyle") and m.lifestyle and m.lifestyle.get("progression") else null
	if prog: prog.toast(title, line)
	elif m: m.msg = "%s · %s" % [title, line]

# --- collection screen (FIXES renders every collection_provider) -----------------------------------------------------------
func met() -> Array:
	var out: Array = []
	var all = st().get("friends", {})
	if not all is Dictionary: return out
	for id in all:
		if has_friend(id) and int(all[id].get("pts", 0)) > 0: out.append(id)
	out.sort_custom(func(a, b): return pts(a) > pts(b))
	return out

func hearts_text(id: String) -> String:
	return "♥".repeat(level(id)) + "·".repeat(MAX - level(id))

func collection_sections() -> Array:
	var rows: Array = []
	for id in met():
		rows.append({"label": npc_name(id), "value": "%s  %s" % [hearts_text(id), level_name(id)], "done": level(id) >= MAX})
	var best := met().filter(func(id): return level(id) >= MAX).size()
	if rows.is_empty(): rows.append({"label": "Say hello to a neighbor", "value": "Chat once a day, bring gifts, take photos they ask for", "done": false})
	var bag_rows: Array = []
	for g in giftable():
		bag_rows.append({"label": gift_name(g[0]), "value": ("×%d" % int(g[1])) if int(g[1]) >= 0 else "from your postcards", "done": false})
	var out: Array = [{"title": "Friends · %d met · %d best friends" % [met().size(), best], "rows": rows}]
	if not bag_rows.is_empty(): out.append({"title": "Gift bag", "rows": bag_rows})
	return out

# The journal's Friends section: [{id, name, level, frac, level_name, likes, next}]
func journal_rows() -> Array:
	var out: Array = []
	for id in met():
		var row := npc_row(id)
		var known: Array = []
		if level(id) >= 1: known = row.get("loves", []).map(func(k): return gift_name(k) if gifts.has(k) else str(k))
		out.append({"id": id, "name": npc_name(id), "level": level(id), "frac": progress(id), "level_name": level_name(id),
			"likes": known, "next": reward_text(level(id) + 1) if level(id) < MAX else "Best friends", "gifted": gifted_today(id)})
	return out
