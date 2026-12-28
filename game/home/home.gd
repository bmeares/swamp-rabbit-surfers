extends Node3D
const WALLET := preload("res://ride_wallet.gd")
# b36 HOME: your own cottage to decorate with Rabbit Bucks (Animal Crossing / MySims for Greenville).
# docs/CHECKPOINT-b36-home.md. One node under Main ("Home", groups "home" + "collection_provider"). It owns:
#   the exterior   a fictional little cottage on Pinckney Street in Hampton-Pinckney (b40; b36: Traction Street), on an empty lot
#                  (probed clear of roads, buildings and trees), with a porch, a door and seasonal touches
#   the interior   home/room.gd, a separate room under lifestyle.room (ROOM_Y): the city is suspended while inside
#                  (lifestyle.enter / leave, so every "inside" rule in the game applies, and teleports / the title exit it)
#   the key        a gift from Main St Mike after the first pizza shift (q_mike_pizza), auto-granted on older saves;
#                  SOCIAL can also call get_tree().call_group("home", "grant_key")
#   decor          home/decor.json, drawn by home/decor_kit.gd; bought here (the Cottage Catalog
#                  by the door) or in Reedy Rides' Home tab; placed on a 0.5 m grid (home/placement.gd)
#   rating         a gentle cosiness score with four tiers that pay Rabbit Bucks once each, the last a trophy
#   map            home_marker() -> {pos, label, travel} for ui/map_overlay.gd (a ⌂ pin + fast travel to the porch)
# State: save.home {key, key_seen, owned {id: n}, placed [rec], next_uid, wall, floor, tiers [], trophies [], best}.
# A placed rec: {uid, id, x, z, rot, on (-1 floor, -2 mantel, else the surface's uid), wall (-1, or 0 back 1 left 2 right), u}.
const DECOR := "res://home/decor.json"
const MAIL := "res://data/content/home_mail.json"   # b40: letters from the cast after story chapters
const KIT = preload("res://home/decor_kit.gd")
const ROOM = preload("res://home/room.gd")
const VIEW = preload("res://home/house_view.gd")        # the open front wall, and her own eyes
const CATALOG = preload("res://home/catalog_panel.gd")
const LIVING = preload("res://home/at_home.gd")         # sit, lie down, piano, cat, postcards
const NIGHTS = preload("res://home/nights.gd")          # sleeping, and how a new day begins
const POST = preload("res://home/letters.gd")           # a letter from a neighbor for every real day
const GARDEN = preload("res://home/flower_beds.gd")
const VASES = preload("res://home/vases.gd")
const HINTS = preload("res://home/house_hints.gd")
const SOUVENIRS = preload("res://home/souvenirs.gd")
const PORCH = preload("res://home/porch_lights.gd")
const FLOWERS = preload("res://home/flowers.gd")
const FACES = preload("res://home/face.gd")
const POSES = preload("res://home/poses.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const HOME_ID := "b36_home"
# b40: moved from Traction St (Village of West Greenville, 2.6 km out) to an empty lot on Pinckney Street in the
# Hampton-Pinckney historic district, ~0.7 km from N Main St and ~1.3 km from Falls Park (tools/probe_b40_home_lot.gd
# probed it clear of roads, footprints, house kits, props, lamps and trees, with houses either side).
const SITE := Vector2(-293.66, -1188.22) # the lot centre: 2 m back and 1 m right of the first probe so the porch clears the
# sidewalk and the back-left neighbour's footprint (Pinckney St's sidewalk runs 6.9..8.3 m out along FACE, the street
# centre 12.5 m: world.json)
const FACE := Vector2(-0.630, 0.776)     # the porch faces Pinckney Street
const PLACE_NAME := "Your cottage"
const STREET := "Pinckney Street, Hampton-Pinckney"
const STREET_SHORT := "Pinckney Street"
const HOOD := "Hampton-Pinckney"
const HOOD_NAME := "Hampton-Pinckney"   # its name in data/places.json (the checks)
const FL := 0.6                          # porch / floor height over the lot
const DOOR_LOCAL := Vector3(2.3, FL, 2.5)
const STEP_X := 2.03                     # the porch steps, between the two right-hand posts
const MAX_LIGHTS := 6
const WALK_END := 6.88                    # the front walk ends at the sidewalk's inner edge (lot local z)
const MAILBOX := Vector3(STEP_X + 1.2, 0.0, 8.85)  # on the strip of grass between the sidewalk and the street
const MANTEL := -2
const TOMATO := preload("res://home/tomato_plant.gd")
const VASE := preload("res://home/flower_vase.gd")

var main: Node
var data: Dictionary = {}
var items := {}
var lot_xf := Transform3D.IDENTITY
var exterior: Node3D
var porch_light: OmniLight3D
var ext_glass: ShaderMaterial
var _rockers: Array[Node3D] = []
var _rocking := -1
const ROCKERS := [
	Transform3D(Basis(Vector3.UP,.251), Vector3(-2.267,FL+.006,3.468)),
	Transform3D(Basis(Vector3.UP,-.185), Vector3(-.624,FL+.006,3.468)),
]
var _season_node: Node3D
var _season := ""
var room: Node3D
const RECORD_PLAYER = preload("res://home/records.gd")
signal record_changed
var record_index := -1
var play_shelf := false
var _consoles: Array[Node3D] = []
var inside := false
var _layer := CanvasLayer.new()
var _fade := ColorRect.new()
var _tick := 0.0
var _busy := false
var _arriving := false
var placing: Control                     # home/placement.gd while open
var place_cam: Camera3D
var outside_view: Node
var view_controls: RefCounted
var _weather_was := true
var _toasts: Array = []
var _notice_wait := 0                    # s until the next notice may come: each one stays about six seconds
# The catalog opens where she left it, for this session: tab, shelf and piece (home/catalog_panel.gd writes them).
var catalog_tab := ""
var catalog_shelf := 0
var catalog_piece := ""
var decor_history := preload("res://home/decor_history.gd").new()
var decor_shelf := ""                    # return from the catalog to the same drawer
var decor_card := ""
var trying := false                      # trying a shop sample, with no changes to stock or wallet yet
var nodes := {}                          # uid -> decor Node3D (inside)
# placement state (home/placement.gd drives it)
var cursor := {"wall": -1, "c": Vector2i(9, 7), "u": 0}
var held := {}                           # the rec being moved / placed
var held_from := {}                      # where it came from (cancel puts it back); {} = from storage
var rot := 0
var _ghost: Node3D
var _ghost_id := ""
var _last_aim := []
var _hl: MeshInstance3D
var _grid: MeshInstance3D
var _hl_ok: StandardMaterial3D
var _hl_bad: StandardMaterial3D
var _ghost_mat: StandardMaterial3D
var last_reason := ""
var letters: Array = []                  # b40: home_mail.json letters
var _mail_flag: Node3D
var _mem_sig := ""
var _thumbs := {}                        # postcard path -> Texture2D (the memory board)
var _lamps: Array = []                   # the decor lamps' OmniLights (b40: brighter and warmer as night falls)
var view: Node3D                         # home/house_view.gd, while she is inside
var living: Node
var nights: Node
var post: Node
var garden: Node3D
var vases: Node
var hints: CanvasLayer
var _porch: MeshInstance3D
var _warmed := false
var _seed_preview: Node3D
var _signs_t := 0.0
var _mail_in := -1                       # s until a word about a letter she has not seen, -1 = none

func _ready():
	name = "Home"
	var music := get_node_or_null("/root/Audio/Music")
	if music: music.cue_finished.connect(_record_ended)
	add_to_group("home")
	add_to_group("collection_provider")
	if main == null: main = get_parent()
	data = JSON.parse_string(FileAccess.get_file_as_string(DECOR))
	for it in data.items: items[str(it.id)] = it
	data.categories.append("Keepsakes")
	var md = JSON.parse_string(FileAccess.get_file_as_string(MAIL)) if FileAccess.file_exists(MAIL) else {}
	letters = md.get("letters", []) if md is Dictionary else []
	var f := Vector3(FACE.x, 0, FACE.y).normalized()
	lot_xf = Transform3D(Basis(Vector3.UP.cross(f).normalized(), Vector3.UP, f), Vector3(SITE.x, 0, SITE.y))
	_layer.layer = 41
	add_child(_layer)
	_fade.color = Color(0.03, 0.04, 0.035, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.visible = false
	_layer.add_child(_fade)
	_build_exterior.call_deferred()
	_fix_saved_position()
	garden = GARDEN.new()
	garden.home = self                   # stands on the lot, with the house
	hints = HINTS.new()
	hints.chosen.connect(_sign_pressed)
	add_child(hints)
	vases = VASES.new()
	living = LIVING.new()
	post = POST.new()
	nights = NIGHTS.new()                # last: it may already plan where this session begins
	for part in [vases, living, post, nights]:
		part.home = self
		add_child(part)

# --- save ------------------------------------------------------------------------------------------------------------
func available_bucks() -> int:
	return WALLET.available(main, st())

func st() -> Dictionary:
	return main.econ.get(multiplayer.get_unique_id(), main.save)

func state() -> Dictionary:
	var s := st()
	if not s.get("home") is Dictionary: s.home = {}
	var h: Dictionary = s.home
	if not h.get("owned") is Dictionary: h.owned = {}
	if not h.get("placed") is Array: h.placed = []
	for k in ["tiers", "trophies"]:
		if not h.get(k) is Array: h[k] = []
	if not h.has("next_uid"): h.next_uid = 1
	if not h.has("wall"): h.wall = "cream"
	if not h.has("floor"): h.floor = "heartpine"
	return h

func commit(text := ""):
	var s := st()
	var uid := multiplayer.get_unique_id()
	if main.econ.has(uid) and main.has_method("set_save"):
		main.set_save.rpc_id(uid, s, text if text != "" else main.msg)
	elif not multiplayer.is_server():
		main.commit_guest(s, text)
	else:
		main.save = s
		if text != "": main.msg = text
		preload("res://save_file.gd").write(main.SAVE, main.save)

func has_key() -> bool:
	return bool(state().get("key", false))

func owned_n(id: String) -> int:
	return int(state().owned.get(id, 0))

func placed_n(id: String) -> int:
	var n := 0
	for r in state().placed:
		if str(r.id) == id: n += 1
	return n

func stored_n(id: String) -> int:
	var reserved := not trying and held_from.is_empty() and str(held.get("id", "")) == id
	return maxi(0, owned_n(id) - placed_n(id) - int(reserved))

# A save written while inside (an older build, a crash) must never respawn the rider in the sky over ROOM_Y.
# b40: the cottage moved from Traction St (OLD_SITES) to SITE; a keyholder saved by the old lot wakes up on the new porch,
# and hears about it once.
const OLD_SITES := [Vector2(-2599.0, -204.0)]
const SITE_V := 2
func _fix_saved_position():
	var pos = main.save.get("position")
	var h = main.save.get("home")
	var keyed: bool = h is Dictionary and bool(h.get("key", false))
	if pos is Array and pos.size() == 3:
		var move := float(pos[1]) > 3000.0
		if keyed and int(h.get("site", 1)) < SITE_V:
			for o: Vector2 in OLD_SITES:
				if Vector2(float(pos[0]), float(pos[2])).distance_to(o) < 30.0: move = true
		if move:
			var o := door_out().origin
			var g: Vector3 = main.ground(Vector2(o.x, o.z), false, false)
			main.save.position = [o.x, g.y + FL + 0.3, o.z]
	if keyed and int(h.get("site", 1)) < SITE_V:
		h.site = SITE_V
		_toasts.append(["Your cottage", "Now on %s" % STREET_SHORT, "Closer to Main Street, in %s. Look for ⌂ on the map." % HOOD])

# --- the key -----------------------------------------------------------------------------------------------------------
# SOCIAL: get_tree().call_group("home", "grant_key") after the first story mission (or any time); idempotent.
func grant_key(from := "mike"):
	var h := state()
	if bool(h.get("key", false)): return
	h.key = true
	h.key_from = from
	h.site = SITE_V
	for id in data.get("starter", []):
		h.owned[id] = int(h.owned.get(id, 0)) + 1
	_starter_layout(h)
	for t in h.trophies: _auto_place(str(t))
	if not offer_tomato(true): commit("")
	if from != "free_play" and not (main.content and main.content.going_home()):
		_toasts.append(["A gift from Main St Mike", "Keys to a little cottage", "On %s in %s. Find ⌂ on the map." % [STREET_SHORT, HOOD]])

func _key_due() -> bool:
	if main.free_play(): return true
	var c = main.get("content")
	if c == null: return false
	return c.quest_completed("q_mike_pizza") or (c.has_method("story_complete") and c.story_complete())

func _starter_layout(h: Dictionary):
	var plan := [
		{"id": "rag_rug", "x": 3, "z": 5, "rot": 0},
		{"id": "armchair", "x": 4, "z": 6, "rot": 3},
		{"id": "side_table", "x": 4, "z": 8, "rot": 0},
		{"id": "fern", "x": 0, "z": 10, "rot": 0},
		{"id": "bed", "x": 14, "z": 0, "rot": 0},
	]
	var table := -1
	for p in plan:
		if placed_n(p.id) >= owned_n(p.id): continue
		var r := {"uid": 0, "id": p.id, "x": p.x, "z": p.z, "rot": p.rot, "on": -1, "wall": -1, "u": 0}
		if can_place(r) == "":
			r.uid = _new_uid()
			h.placed.append(r)
			if p.id == "side_table": table = r.uid
	if table > 0 and placed_n("table_lamp") < owned_n("table_lamp"):
		var lamp := {"uid": 0, "id": "table_lamp", "x": 4, "z": 8, "rot": 0, "on": table, "wall": -1, "u": 0}
		if can_place(lamp) == "":
			lamp.uid = _new_uid()
			h.placed.append(lamp)

# A piece that somebody has carried in for her: with its back to a wall, or wherever there is room for it.
func make_room(id: String) -> bool:
	if placed_n(id) >= owned_n(id): return false
	for snug in [true, false]:
		for turn in [0, 3, 1, 2]:
			var f := footprint(items[id], turn)
			for z in ROOM.GZ - f.y + 1:
				for x in range(ROOM.GX - f.x, -1, -1):
					if snug and not [z == 0, x == 0, false, x == ROOM.GX - f.x][turn]: continue
					var r := {"uid": 0, "id": id, "x": x, "z": z, "rot": turn, "on": -1, "wall": -1, "u": 0}
					if can_place(r) != "": continue
					r.uid = _new_uid()
					state().placed.append(r)
					if inside: rebuild_decor()
					return true
	return false

# The Actions book (content/actions.gd) knows the cat on the cat bed as well.
func has_cat() -> bool:
	return inside and not living.has("cat").is_empty()

func pet_cat(p: Node3D):
	if not _busy and not placing: living.to_cat(p)

func _new_uid() -> int:
	var h := state()
	var u := int(h.next_uid)
	h.next_uid = u + 1
	return u

# SOCIAL: friendship keepsakes (friend_<npc>_keepsake / _special). Idempotent: one piece per id, placed by itself
# like a trophy. Its look comes from friends.gift_info(id) {name, desc, kind wall|shelf|rug, color}, kept in the save.
func grant_item(id: String, info := {}, on_display := true):
	var h := state()
	if not h.get("gifts") is Dictionary: h.gifts = {}
	if h.gifts.has(id) and owned_n(id) > 0: return
	var fr := get_tree().get_first_node_in_group("friends")
	if info.is_empty() and fr and fr.has_method("gift_info"): info = fr.gift_info(id)
	if info.is_empty(): info = {"id": id, "name": "A keepsake", "desc": "A gift from a friend.", "kind": "shelf", "color": "c8a060"}
	h.gifts[id] = info
	_gift_item(id, info)
	h.owned[id] = maxi(1, int(h.owned.get(id, 0)))
	if has_key() and on_display: _auto_place(id)
	commit("")
	if inside and is_instance_valid(room): rebuild_decor()

func _gift_item(id: String, info: Dictionary):
	var kind := str(info.get("kind", "shelf"))
	var it := {"id": id, "name": str(info.get("name", "A keepsake")), "cat": "Keepsakes", "price": 0, "gift": true,
		"desc": str(info.get("desc", "")) + (" From %s." % info.npc_name if info.has("npc_name") else ""), "color": str(info.get("color", "c8a060")),
		"cozy": 9 if bool(info.get("special", false)) else 6, "tags": ["keepsake"]}
	match kind:
		"wall": it.merge({"place": "wall", "band": "mid", "w": 2, "d": 1, "h": 0.6, "kit": "keepsake_wall"})
		"rug": it.merge({"place": "rug", "w": 4, "d": 3, "h": 0.02, "kit": "keepsake_rug"})
		_: it.merge({"place": "small", "w": 1, "d": 1, "h": 0.32, "kit": "keepsake_shelf"})
	if info.get("souvenir", false): it.kit = "souvenir"
	if id == TOMATO.ID:
		it.kit = "tomato_plant"
		it.h = .53
	elif id == VASE.ID:
		it.kit = "trail_vase"
		it.h = .46
		it.gville = true
		it.tags = ["keepsake", "plant"]
		it.desc = VASE.describe(st())
	if not items.has(id): data.items.append(it)
	items[id] = it

# New cottages get a seedling on the mantel. An established room is hers
# to arrange, so a returning player finds the same plant in Stored.
func offer_tomato(new_home: bool) -> bool:
	if not has_key() or owned_n(TOMATO.ID) > 0: return false
	if not main.free_play() and "first_door" not in st().get("flags", []):
		if "q_mike_pizza" not in st().get("done", []) and "q_mike_pizza" not in st().get("story_completed", []): return false
	grant_item(TOMATO.ID, TOMATO.GIFT, new_home)
	if not new_home:
		_toasts.append(["A gift from Walt", "A little tomato plant", "It’s in Stored at your cottage. Set it out to pick a tomato each morning."])
	return true

func _set_fruit(ripe: bool):
	var spot: Dictionary = living.has("tomato")
	if not spot.is_empty() and is_instance_valid(spot.node):
		spot.node.get_node("Ripe").visible = ripe
	living.invalidate_prompt()

func pick_tomato(spot: Dictionary) -> bool:
	if not inside or spot.is_empty() or spot != living.has("tomato") or not is_instance_valid(spot.node): return false
	if state().get("tomato_picked", false): return false
	if not st().get("gift_bag") is Dictionary: st().gift_bag = {}
	var bag: Dictionary = st().gift_bag
	bag.tomato = int(bag.get("tomato", 0)) + 1
	state().tomato_picked = true
	_set_fruit(false)
	preload("res://home/sounds.gd").play(self, "snip", -4., 1.14)
	preload("res://home/rising.gd").rise(spot.node, Vector3(0,.36,.06), "heart", Color("ff6654"))
	commit("Garden tomato in your gift bag. Who would like one?")
	return true

func offer_vase(auto_place := false) -> bool:
	if not has_key() or owned_n(VASE.ID) > 0: return false
	var h := state()
	var legacy = h.get("vase")
	var has_legacy: bool = legacy is Dictionary and not legacy.is_empty()
	var legacy_kind := str(legacy.get("kind", "")).strip_edges() if has_legacy else ""
	if str(h.get("vase_kind", "")).strip_edges().is_empty():
		var resolved := ""
		if has_legacy:
			resolved = legacy_kind if not legacy_kind.is_empty() else "mixed"
		else:
			resolved = VASE.kind_for(st())
		if not resolved.is_empty(): h.vase_kind = resolved
	grant_item(VASE.ID, VASE.GIFT.duplicate(), auto_place)
	if placed_n(VASE.ID) > 0:
		if has_legacy:
			h.vase = {}
			commit("")
			if inside and is_instance_valid(room): rebuild_decor()
	else:
		_toasts.append(["Cottage keepsake", "Trail flower vase", "It’s in Stored at your cottage. Set it out to keep your bouquet on display."])
	return true

func _flower_gift_id() -> String:
	var bag = st().get("gift_bag")
	if not bag is Dictionary: return ""
	if int(bag.get("wildflowers", 0)) > 0: return "wildflowers"
	if int(bag.get("yard_flowers", 0)) > 0: return "yard_flowers"
	return ""

func can_arrange_vase() -> bool:
	return _flower_gift_id() != ""

func arrange_vase(spot: Dictionary) -> bool:
	if not inside or spot.is_empty() or str(spot.get("kind", "")) != "vase" or not is_instance_valid(spot.get("node")): return false
	if spot != living.has("vase"): return false
	var gid := _flower_gift_id()
	if gid == "": return false
	var bag: Dictionary = st().gift_bag
	bag[gid] = int(bag.get(gid, 0)) - 1
	if int(bag[gid]) <= 0: bag.erase(gid)
	var h := state()
	var fresh := ""
	if gid == "yard_flowers":
		fresh = str(h.get("yard_bunch", "")).strip_edges()
		if fresh.is_empty():
			var b := str(h.get("bunch", "")).strip_edges()
			if not b.is_empty() and not b.begins_with("trail "): fresh = b
		if fresh.is_empty(): fresh = "mixed"
	else:
		fresh = str(h.get("bunch", "")).strip_edges()
		if fresh.is_empty():
			if h.has("bunch"):
				fresh = "mixed"  # legacy trishaw roadside mix cleared bunch to ""
			else:
				var latest: Array = VASE.BASKET.last_bouquet(st())
				if not latest.is_empty():
					var parts := PackedStringArray()
					for stem in latest: parts.append(str(stem))
					fresh = "trail " + " ".join(parts)
		if fresh.is_empty(): fresh = "mixed"
	h.vase_kind = fresh
	h.erase("vase")
	var at: Vector3 = spot.node.position + Vector3(0, .36, .04)
	rebuild_decor()
	preload("res://home/sounds.gd").play(self, "vase", -7.0)
	preload("res://home/rising.gd").rise(room, at, "heart", Color("e8645a"))
	var note := "Fresh trail flowers in your vase." if fresh.begins_with("trail ") else ("Fresh yard flowers in your vase." if gid == "yard_flowers" else "Fresh flowers in your vase.")
	commit(note)
	return true

func _restore_gifts():
	var g = state().get("gifts")
	if g is Dictionary:
		for id in g:
			if not items.has(id): _gift_item(str(id), g[id])
	if items.has(VASE.ID): items[VASE.ID].desc = VASE.describe(st())

# What she brings home from the missions (content/world_missions.gd keeps the list) gets a place in her cottage.
const ON_THE_WALL := ["souvenir_community_ride", "souvenir_unity_map", "souvenir_west_end_print", "souvenir_cleanville_kit", "souvenir_reedy_relay_map", "souvenir_srt_unity_banner"]
var _souvenirs := 0
func _check_souvenirs():
	var brought = st().get("world_souvenirs", [])
	if not has_key() or not brought is Array or brought.size() == _souvenirs or main.content == null: return
	_souvenirs = brought.size()
	var fresh := 0
	for q in main.content.data.quests.values():
		var it: Dictionary = q.get("souvenir", {})
		var id := str(it.get("id", ""))
		if id == "" or id not in brought or owned_n(id) > 0: continue
		fresh += 1
		grant_item(id, {"id": id, "name": str(it.name), "desc": str(it.description), "kind": "wall" if id in ON_THE_WALL else "shelf", "color": "c8a060", "souvenir": true})
	if fresh > 0 and not state().get("souvenirs_told", false):
		state().souvenirs_told = true

# --- per frame -------------------------------------------------------------------------------------------------------
func _process(dt: float):
	_tick -= dt
	if _tick <= 0.0:
		_tick = 1.0
		_slow_tick()
	if inside:
		if not _life_inside_mine():
			_on_left()
		elif is_instance_valid(room) and main.env:
			room.set_time(float(main.env.night), float(main.env.hour), str(main.env.season))
			_lamp_tune()
			_signs_t -= dt
			if _signs_t <= 0.0:
				_signs_t = .25
				_show_signs()
				var sun: DirectionalLight3D = main.env.get("sun")
				if view: VIEW.balance_sun(view.cam.environment, sun)
				if place_cam: VIEW.balance_sun(place_cam.environment, sun)
				_morning_sun()
			elif nights.asleep: _morning_sun()
	if placing and is_instance_valid(placing):
		if _glide < 1.0: _glide_on(dt)
		_update_place_visuals()

# How much of the morning comes through her window: from sunrise to the middle of the morning, less behind clouds.
const SUNNY := {"clear": 1.0, "hazy": .8, "fog": .2, "overcast": .12, "rain": 0.0, "storm": 0.0, "thunderstorm": 0.0, "snow": .1}
func _morning_sun():
	var height: float = main.env.sun_elevation()
	var hour: float = main.env.hour
	var weather := get_node_or_null("/root/Weather")
	var k := smoothstep(.5, 5.0, height) * (1.0 - smoothstep(9.8, 11.6, hour))
	if weather: k *= float(SUNNY.get(weather.state, 1.0))
	room.sunlight(k, height)

# Once the room and its camera are ready, Decorate can respond while
# the last of the entry fade lifts. Door and sleep transitions stay locked.
func _room_ready() -> bool:
	return not _busy or (_arriving and _fade.color.a < .75)

# Keep Decorate in the same spot as the door, catalog and seat prompts change.
func _show_signs():
	var p: Node3D = main.me()
	var say: Array = []
	var frame := get_viewport().get_camera_3d()   # another camera has the picture: a photograph, a story scene
	if p != null and view and frame in [view.cam, p.get("cam")] and not placing and _room_ready() and not nights.asleep and not ControllerUI.blocks_gameplay() and not get_tree().paused:
		if living.in_bed(p): say.append(["gear", "Get up"])
		elif not living.busy(p): say.append(["cycle_mode", "Decorate"])
		if not view.shared() and not view.leaning.get("still", false): say.append(["toggle_view", "The whole room" if view.eyes else "Your own eyes"])
	hints.say(say)

func _sign_pressed(action: String):
	if not inside or placing or not _room_ready() or nights.asleep or view == null: return
	match action:
		"cycle_mode":
			if not living.busy(main.me()): begin_placement()
		"toggle_view":
			if not view.leaning.get("still", false): view.toggle()
		"gear": living.stop(main.me())

# Decorating from anywhere in the room, and the two ways to look at it. In here the bike's and the camera's buttons are free.
func _input(e: InputEvent):
	if not inside or placing or not _room_ready() or view == null or ControllerUI.blocks_gameplay() or get_tree().paused: return
	if (e is InputEventJoypadButton or e is InputEventJoypadMotion) and Engine.has_meta("coop_pads") and e.device in Engine.get_meta("coop_pads"): return
	for action in ["cycle_mode", "toggle_view"]:
		if e.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			_sign_pressed(action)
			return

func _life_inside_mine() -> bool:
	var life = main.get("lifestyle")
	return life != null and life.inside and str(life.current.get("id", "")) == HOME_ID and is_instance_valid(room)

func _slow_tick():
	if preload("res://ui/input_guard.gd").competition_active(main): return
	if not main.me(): return  # the previous world can remain loaded behind the title
	if main.get("world_ready") == false and main.get_node_or_null("World") == null: return
	_restore_gifts()
	if not has_key() and _key_due(): grant_key("free_play" if main.free_play() else "mike")
	if has_key() and not main.begin_pending: offer_tomato(false)
	var legacy_vase = state().get("vase")
	if has_key() and not main.begin_pending and (not VASE.BASKET.last_bouquet(st()).is_empty() or (legacy_vase is Dictionary and not legacy_vase.is_empty())):
		offer_vase(false)
	if has_key() and int(state().get("site", 1)) < SITE_V:  # an older slot loaded after start-up (_ready did the first)
		state().site = SITE_V
		_toasts.append(["Your cottage", "Now on %s" % STREET_SHORT, "Closer to Main Street, in %s. Look for ⌂ on the map." % HOOD])
	_check_trophies()
	_check_mail()
	_check_souvenirs()
	if has_key(): preload("res://sunday/keepsake.gd").hang(self)
	_check_morning()
	_exterior_tick()
	var c = main.get("content")
	if c and ((is_instance_valid(c.get("mission_complete")) and c.mission_complete.has_method("active") and c.mission_complete.active()) or (c.has_method("going_home") and c.going_home())):
		_notice_wait = maxi(_notice_wait, 75)   # keep ambient home notices out of the calm after a mission
	_notice_wait = maxi(0, _notice_wait - 1)
	if _notice_wait == 0 and not _toasts.is_empty() and _quiet() and not _notice_up():
		var t: Array = _toasts.pop_front()
		toast(t[0], t[1], t[2], 4.6)
		_notice_wait = 45     # one piece of news from home, then a while of nothing but the ride
		state().key_seen = true

# The clock has passed six in the morning while she was out riding, or she comes from another day: what was watered blooms.
func _check_morning():
	if main.begin_pending or main.me() == null or main.env == null or nights.starting or nights._part != "": return
	var count: int = nights.morning_count()
	if count > int(state().get("morning", count)): new_morning()
	else: state().morning = count
	if not has_key(): return
	if not state().has("letters_used"):   # the key is new: the first letter is already in the mailbox
		state().day = nights._today()
		post.welcome()
		commit("")
		if main.free_play(): _mail_in = 240   # in the Story Cameron's letter says it
	elif nights.turn_page():              # tomorrow came while the game was open
		new_morning()
		_mail_in = 40
	if _mail_in < 0: return
	_mail_in -= 1
	if _mail_in == 0 and unread_n() > 0 and not inside:
		var newest: Dictionary = delivered()[0]
		_toasts.append(["Mail at your cottage", "A letter from %s" % newest.from_name, "It's waiting in the mailbox, with a little something."])

func new_morning():
	state().morning = nights.morning_count()
	garden.morning()
	vases.morning()
	if state().erase("tomato_picked"):
		_set_fruit(true)
		commit("")

# Somebody else's notice (a sighting, an event) is still on the screen.
func _notice_up() -> bool:
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	return ex != null and is_instance_valid(ex.get("toast")) and ex.toast.visible

func _quiet() -> bool:
	if nights._part != "": return false
	if preload("res://ui/input_guard.gd").competition_active(main): return false
	if main.me() == null or main.begin_pending or main.travel_pending: return false
	if main.menus and main.menus.title_ui != null: return false
	if main.cutscenes and main.cutscenes.active(): return false
	var c = main.get("content")
	if c and is_instance_valid(c.get("mission_complete")) and c.mission_complete.has_method("active") and c.mission_complete.active(): return false
	if c and c.has_method("in_a_task") and c.in_a_task(): return false
	var life = main.get("lifestyle")
	var notes = life.guide.get("lore_notes") if life and life.get("guide") else null
	if notes and Time.get_ticks_msec() < notes._wait_until + 1500: return false   # somebody has the word (content.notes_wait)
	if life and life.director and (is_instance_valid(life.director.panel) or not life.director.queue.is_empty()): return false
	return not ControllerUI.blocks_gameplay() and placing == null  # b48: toasts wait until decorating is done

func toast(kicker: String, title: String, line := "", secs := 4.2):
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if ex and ex.has_method("show_toast") and ex.get("toast"): ex.show_toast(kicker, title, line, secs)

# --- exterior ----------------------------------------------------------------------------------------------------------
func lot(p: Vector3) -> Vector3:
	return lot_xf * p

func door_world() -> Vector3:
	return lot_xf * DOOR_LOCAL

func door_out() -> Transform3D:
	var at := lot_xf * Vector3(DOOR_LOCAL.x, FL + 0.08, 3.5)
	var street := lot_xf.basis * Vector3(0, 0, 1)
	return Transform3D(Basis.looking_at(street, Vector3.UP), at)

# A visitor may be waiting right in front of the door: then she comes out beside them, not on top of their head.
func _step_out() -> Transform3D:
	var out := door_out()
	for aside: float in [0.0, -.9, -1.8]:
		var at := Transform3D(out.basis, out.origin + lot_xf.basis.x * aside)
		if not main.players.get_children().any(func(p): return p != main.me() and p.global_position.distance_to(at.origin) < .8): return at
	return out

func travel_xz() -> Vector2:
	var p := lot_xf * Vector3(STEP_X, 0, 6.7)   # on the sidewalk at the front walk
	return Vector2(p.x, p.z)

func _local_ground(x: float, z: float) -> float:  # terrain height under lot-local (x, z), in lot-local y
	var q := lot_xf * Vector3(x, 0, z)
	var g: Vector3 = main.ground(Vector2(q.x, q.z), false, false)
	return g.y - lot_xf.origin.y if is_finite(g.y) else 0.0

func _base_y() -> float:
	var hi := -INF
	for x in [-4.4, 0.0, 4.4]:
		for z in [-4.8, -1.0, 2.6, 5.4]:
			var q := lot_xf * Vector3(x, 0, z)
			hi = maxf(hi, float(main.ground(Vector2(q.x, q.z), false, false).y))
	return hi if is_finite(hi) else 0.0

const PINCKNEY := {
	"House":preload("res://home/pinckney_house.res"),
	"DistantHouse":preload("res://home/pinckney_distance.res"),
	"Rocker":preload("res://home/pinckney_rocker.res"),
	"FlowerBeds":preload("res://home/pinckney_garden.res"),
	"Mailbox":preload("res://home/pinckney_mailbox.res"),
	"MailFlag":preload("res://home/pinckney_flag.res"),
	"spring":preload("res://home/pinckney_spring.res"),
	"summer":preload("res://home/pinckney_summer.res"),
	"fall":preload("res://home/pinckney_fall.res"),
	"winter":preload("res://home/pinckney_winter.res"),
}

func _detail_mesh(part: String, reach: float, offset := Vector3.ZERO) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = part
	piece.mesh = PINCKNEY[part]
	piece.visibility_range_end = reach
	piece.position = offset
	exterior.add_child(piece)
	return piece

func _build_exterior():
	if main.get("lifestyle") and main.lifestyle.inside: return  # main.ground answers ROOM_Y in there; built on the way out
	if is_instance_valid(exterior): exterior.queue_free()
	lot_xf.origin.y = _base_y() + 0.02
	exterior = Node3D.new()
	exterior.name = "Cottage"
	exterior.transform = lot_xf
	add_child(exterior)
	var beacon := Label3D.new()
	beacon.name = "CottageBeacon"
	beacon.text = "Your cottage"
	beacon.position = Vector3(0,7.23,0)
	beacon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	beacon.font = preload("res://ui/ui_fonts.gd").heading()
	beacon.font_size = 58
	beacon.pixel_size = .022
	beacon.modulate = Color("ffedbe")
	beacon.outline_modulate = Color("462917")
	beacon.outline_size = 13
	beacon.visibility_range_begin = 32.
	beacon.visibility_range_end = 145.
	exterior.add_child(beacon)
	var glint := preload("res://explore/glint.gd").beam(exterior, Vector3(0,5.4,-1.), Color("ffd28a"),18.,650.)
	glint.visibility_range_begin = 105.

	# Geometry is baked at authoring time. Both distances share this home's
	# lamp state. Mail and flower colors can change independently of the shell.
	var house := _detail_mesh("House",90.)
	var distant := _detail_mesh("DistantHouse",420.)
	distant.visibility_range_begin = 90.
	ext_glass = house.mesh.surface_get_material(0).duplicate()
	house.material_override = ext_glass
	distant.material_override = ext_glass
	_detail_mesh("FlowerBeds",75.)
	_rockers.clear()
	for pose in ROCKERS:
		var chair := _detail_mesh("Rocker",48.)
		chair.transform = pose
		_rockers.append(chair)
	var mail_offset := Vector3(MAILBOX.x,_local_ground(MAILBOX.x,MAILBOX.z),MAILBOX.z)
	_detail_mesh("Mailbox",97.,mail_offset)
	_mail_flag = _detail_mesh("MailFlag",92.,mail_offset+Vector3(.213,1.147,0))
	_update_flag()

	# Set the walk on its actual grade. The last cap meets the lower step
	# above the sloping verge, the far end stops at the public sidewalk.
	var walk := KIT.new()
	var z := 5.283
	var height := _local_ground(STEP_X,WALK_END)
	var midpoint := (WALK_END+z)*.5
	var fall := .05-height
	var tilt := Basis(Vector3.RIGHT,atan2(fall,WALK_END-z))
	var length := Vector2(WALK_END-z,fall).length()
	walk.box(Vector3(STEP_X,(height+.05)*.5,midpoint),Vector3(1.29,.102,length),Color("b9926d"),0,tilt)
	for side in [-1.,1.]:
		walk.box(Vector3(STEP_X+side*.67,(height+.05)*.5,midpoint),Vector3(.105,.108,length),Color("975042"),0,tilt)
	var path := walk.finish()
	path.name = "GardenWalk"
	exterior.add_child(path)
	porch_light = OmniLight3D.new()
	porch_light.position = Vector3(DOOR_LOCAL.x - .84, FL + 1.75, 3.07)
	porch_light.omni_range = 6.0
	porch_light.light_color = Color("ffd59a")
	porch_light.light_energy = 0.0
	porch_light.visible = false
	exterior.add_child(porch_light)
	_colliders(tilt,midpoint,length,height)
	garden.build(exterior)
	_porch = PORCH.new()
	exterior.add_child(_porch)
	_season = ""
	_exterior_tick()

func _colliders(tilt: Basis, midpoint: float, length: float, height: float):
	var body := StaticBody3D.new()
	body.name = "CottageCollision"
	exterior.add_child(body)
	var add := func(center: Vector3, size: Vector3):
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = size
		c.shape = s
		c.position = center
		body.add_child(c)
	# The cast shadows, shoe contact and collision ramp share the walk's slope.
	var ramp := CollisionShape3D.new()
	var ramp_shape := BoxShape3D.new()
	ramp_shape.size = Vector3(1.44,.102,length)
	ramp.shape = ramp_shape
	ramp.transform = Transform3D(tilt, Vector3(STEP_X,(height+.05)*.5,midpoint))
	body.add_child(ramp)
	for pose in ROCKERS:
		add.call(pose*Vector3(0,.41,-.095),Vector3(.53,.755,.475))
	add.call(Vector3(0, (FL + 2.9) * 0.5, -1.0), Vector3(8.0, FL + 2.9, 7.0))
	add.call(Vector3(0, FL * 0.5, 3.55), Vector3(6.4, FL, 2.1))
	for st_i in 2:
		var top := FL - 0.2 * (st_i + 1)
		add.call(Vector3(STEP_X, top * 0.5, 4.78 + st_i * 0.34), Vector3(1.7, top, 0.34))
	for px in [-3.05, -1.0, 1.0, 3.05]: add.call(Vector3(px, FL + 1.25, 4.5), Vector3(0.16, 2.5, 0.16))
	for seg in [[-2.03, 1.9], [2.03, 1.9]]:
		if absf(seg[0] - STEP_X) < 1.0: continue
		add.call(Vector3(seg[0], FL + 0.45, 4.5), Vector3(seg[1], 0.9, 0.1))
	for sz in [-1, 1]: add.call(Vector3(sz * 3.05, FL + 0.45, 3.5), Vector3(0.1, 0.9, 1.9))
	add.call(Vector3(0, FL + 2.62, 3.6), Vector3(6.8, 0.1, 2.4))
	add.call(Vector3(-3.4, FL + 2.9 + 0.6, -1.6), Vector3(0.7, 3.6, 0.7))
	var roof := CollisionShape3D.new()
	var cv := ConvexPolygonShape3D.new()
	var t := FL + 2.9
	cv.points = PackedVector3Array([Vector3(-4.45, t, 3.0), Vector3(4.45, t, 3.0), Vector3(-4.45, t, -5.0), Vector3(4.45, t, -5.0), Vector3(-4.45, t + 1.55, -1.0), Vector3(4.45, t + 1.55, -1.0)])
	roof.shape = cv
	body.add_child(roof)

func _exterior_tick():
	if not is_instance_valid(exterior) or main.env == null: return
	var night := float(main.env.night)
	porch_light.visible = night > 0.15
	porch_light.light_energy = 1.3 * night
	ext_glass.set_shader_parameter("occupied",has_key())
	var events := get_node_or_null("/root/Events")
	_porch.visible = has_key() and events != null and int(events.date().month) == 12
	if _porch.visible: _porch.glow(night)
	var s := str(main.env.season)
	if s != _season:
		_season = s
		if is_instance_valid(_season_node): _season_node.queue_free()
		_season_node = _detail_mesh(s if s in ["spring","summer","fall","winter"] else "spring",61.)
		_season_node.name = "Seasonal"

# --- prompts and Use (main.gd calls these; see the main.gd hooks in the checkpoint) ------------------------------------
func porch_seat(p: Node3D) -> Array:
	if inside or _busy or _rockers.is_empty() or p.get("parked") or p.get("mode")!="walk": return []
	if p.global_position.distance_squared_to(lot_xf.origin)>32.: return []
	var here := lot_xf.affine_inverse()*p.global_position
	if here.z < 2.5 or here.z > 4.42 or here.x < -2.97 or absf(here.y-FL)>.29 or not has_key(): return []
	var closest := -1
	var reach := 1.24*1.24
	for i in ROCKERS.size():
		var d := here.distance_squared_to(ROCKERS[i].origin+Vector3.UP*.535)
		if d < reach:
			closest = i
			reach = d
	if closest==-1: return []
	var pose: Transform3D = lot_xf*ROCKERS[closest]
	return [pose*Vector3(0,.535,.025),pose.basis.get_euler().y+PI,"Your porch",closest]

func rock(p: Node3D, index: int, time: float):
	if index<0 or index>=_rockers.size(): return
	_rocking = index
	var angle := .075*sin(time*2.34)*smoothstep(0.,1.35,time)
	# Runner y = .344*z² near the ground. Roll about its center of
	# curvature with the same rigid transform for the chair and its rider.
	var radius := 1./(.344*2.)
	var center := Vector3.UP*radius
	var pitch := Basis(Vector3.RIGHT,angle)
	var shift := center-pitch*center+Vector3.BACK*(angle*radius)
	var pose: Transform3D = ROCKERS[index]*Transform3D(pitch,shift)
	_rockers[index].transform = pose
	p.global_transform = lot_xf*pose*Transform3D(Basis(Vector3.UP,PI),Vector3(0,-.045,.025))

func stop_rocking():
	if _rocking>=0 and _rocking<_rockers.size():
		_rockers[_rocking].transform = ROCKERS[_rocking]
	_rocking = -1

func porch_view(index: int) -> Transform3D:
	var chair: Vector3 = ROCKERS[clampi(index,0,1)].origin
	var from := Vector3(-1.695 if index==0 else .291,2.216,5.856)
	return lot_xf*Transform3D(Basis.looking_at(chair+Vector3(.126,1.009,.076)-from,Vector3.UP),from)

# b40: the same door zone as every other enterable building (content/lifestyle.gd DOOR_DEPTH / DOOR_HALF): on the porch,
# up to 1.5 m out from the door and 1.3 m either side of it.
func near_door(p: Node3D) -> bool:
	if p == null or not is_instance_valid(exterior): return false
	var l := lot_xf.affine_inverse() * p.global_position
	var out := l.z - DOOR_LOCAL.z
	return out >= -0.5 and out <= 1.5 and absf(l.x - DOOR_LOCAL.x) <= 1.3 and absf(l.y - DOOR_LOCAL.y) < 1.4

func on_ground(p: Node3D) -> bool:
	return str(p.get("mode")) not in ["plane", "jetpack"]

# On wheels the front walk counts as the door: she rides up, presses once and is inside (lifestyle.enter gets her off).
func at_door(p: Node3D) -> bool:
	if p == null or not on_ground(p) or not is_instance_valid(exterior): return false
	if near_door(p): return true
	if p.get("mode") == "walk": return false
	var l := lot_xf.affine_inverse() * p.global_position
	return l.z > 2.5 and l.z < 7.4 and absf(l.x - STEP_X) < 1.5 and absf(l.y) < 2.0

# A guest can bring the group in when the host is with them at the cottage.
func guest_door(p: Node3D) -> bool:
	if inside or _busy or not at_door(p) or not has_key(): return false
	var host: Node3D = main.me()
	return host != null and not host.parked and not host.indoors and on_ground(host) and host.global_position.distance_to(door_world()) < 9.0

func _local(p: Node3D) -> Vector3:
	return room.to_local(p.global_position) if is_instance_valid(room) else Vector3.INF

func near_exit(p: Node3D) -> bool:
	var l := _local(p)
	return l.is_finite() and Vector2(l.x - ROOM.DOOR.x, l.z - ROOM.DOOR.z).length() < 1.25

func near_catalog(p: Node3D) -> bool:
	var l := _local(p)
	return l.is_finite() and Vector2(l.x - ROOM.CATALOG.x, l.z - ROOM.CATALOG.z).length() < 1.3


func open_records():
	var life = main.lifestyle
	life.close_panel()
	var panel := RECORD_PLAYER.new()
	panel.home = self
	life.panel = panel
	life.layer.add_child(panel)
	if main.me(): main.me().parked = true

func record_count() -> int:
	# Use the existing concert log. Riders with an older save who already
	# caught a Thursday or Friday show get the sleeve on their next visit.
	var logbook: Dictionary = st().get("seasonal",{})
	var visits: Array = logbook.get("nights",{}).get("noma_concerts/catch_shows",[])
	return RECORD_PLAYER.RECORDS.size() - (1 if visits.is_empty() else 0)

func _has_console() -> bool:
	return not _consoles.is_empty() or held_from.get("id") == "record_console"

func _record_ended(path: String):
	if play_shelf and record_index >= 0 and RECORD_PLAYER.RECORDS[record_index].path == path:
		change_record((record_index + 1) % record_count(), true)

func change_record(index: int, all := false):
	var service := get_node_or_null("/root/Audio/Music")
	var records: Array = RECORD_PLAYER.RECORDS
	if service and record_index>=0: service.stop(records[record_index].path,1.15)
	record_index = -1
	play_shelf = false
	if service and inside and index >= 0 and index < record_count() and _has_console():
		var song: Dictionary = records[index]
		# Story scenes keep priority. The shelf turns over only when the
		# music actually finishes, including while the drawer is closed.
		if service.play(song.path, {"priority":15, "fade":1.15, "db":song.db, "loop":not all}):
			record_index = index
			play_shelf = all
	record_changed.emit()

func _exit_tree():
	if record_index>=0: change_record(-1)

const DECORATE := "F: Decorate your cottage"
const QUIET := " "                       # nothing to press just now; an empty line would bring back lifestyle's "room actions"
func prompt(p: Node3D) -> String:
	if inside and _life_inside_mine():
		if p == null or _busy or placing or nights.asleep: return QUIET
		if living.busy(p):
			var now: String = living.words(p)
			return now if now != "" else QUIET
		if near_exit(p): return "F: Step out onto the porch"
		if near_catalog(p): return "F: Browse the Cottage Catalog"
		var here: String = living.words(p)
		return here if here != "" else DECORATE
	if p == null or _busy or placing: return ""
	if on_ground(p) and near_mailbox(p):
		var n := unread_n()
		if n > 0: return "F: Check the mailbox · %d new letter%s" % [n, "" if n == 1 else "s"]
		if not delivered().is_empty(): return "F: Read your letters"
	var flowers: String = garden.words(p)
	if flowers != "": return flowers
	if not porch_seat(p).is_empty(): return "F: Rest on the porch"
	if not at_door(p): return ""
	return "F: Go inside your cottage" if has_key() else "A little cottage · locked"

func use(p: Node3D) -> bool:
	if p == null: return false
	if _busy or placing: return inside or at_door(p)
	if inside and _life_inside_mine():
		if nights.asleep: return true
		if living.busy(p): living.use(p)
		elif near_exit(p): leave_home()
		elif near_catalog(p): open_catalog()
		elif not living.use(p): begin_placement()
		return true
	if on_ground(p) and near_mailbox(p):
		if delivered().is_empty(): main.msg = "The mailbox is empty. The mail comes in the morning."
		else: open_catalog("Mail")
		return true
	if garden.use(p): return true
	if not at_door(p): return false
	if not has_key():
		main.msg = "Locked. Someone in town might know whose cottage this is."
		return true
	enter_home()
	return true

# --- in and out ---------------------------------------------------------------------------------------------------------
func _fade_to(a: float, secs: float):
	_fade.visible = true
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", a, secs)
	await tw.finished
	if a <= 0.0: _fade.visible = false

func enter_home(instant := false):
	var life = main.get("lifestyle")
	var p: Node3D = main.me()
	if life == null or p == null or inside or _busy or not has_key(): return
	_busy = true
	if not instant: await _fade_to(1.0, 0.3)
	life.enter({"id": HOME_ID, "kind": HOME_ID, "name": PLACE_NAME})
	if not life.inside:
		_busy = false
		_fade_to(0.0, 0.2)
		return
	for c in life.room.get_children(): c.free()   # lifestyle's generic box room: ours replaces it
	room = ROOM.new()
	life.room.add_child(room)
	life.outside = door_out()
	inside = true
	if is_instance_valid(exterior): exterior.visible = false
	_apply_colors()
	_restore_gifts()
	rebuild_decor()
	if main.env: room.set_time(float(main.env.night), float(main.env.hour), str(main.env.season))
	p.global_position = room.to_global(ROOM.SPAWN)
	p.global_basis = Basis.looking_at(ROOM.FIRE-ROOM.SPAWN+Vector3.UP*ROOM.SPAWN.y,Vector3.UP)
	p.reset_indoor_motion()
	if p.get("cam"):
		p.cam.global_position = p.global_position+p.global_basis*Vector3(0,2.0,2.4)
		p.cam.look_at(p.global_position + Vector3.UP * 1.0)
	if "_cam_fresh" in p: p._cam_fresh = true
	POSES.install(p)
	hints.main_hud = main.get_node_or_null("HUD")
	view = VIEW.new()
	view.home = self
	view.room = room
	room.add_child(view)
	_signs_t = 0.0
	outside_view = preload("res://home/outside_view.gd").new()
	add_child(outside_view)
	outside_view.setup(main, room, lot_xf)
	var w := get_node_or_null("/root/Weather")
	if w and w.get("rig"):
		_weather_was = w.rig.visible
		w.rig.visible = false
	main.msg = "Home sweet home."
	if not instant:
		if not _warmed:   # her sleeping and her happy face are drawn once in the dark, so no picture stops for them later
			_warmed = true
			CATALOG.warm_icons(get_viewport())
			for mood in ["asleep", "happy", ""]:
				FACES.wear(p, mood)
				await get_tree().process_frame
			# The welcome letter's seed packet includes a procedurally drawn bouquet.
			var mail_today := delivered()
			if not mail_today.is_empty():
				var gift := str(mail_today[0].get("gift", ""))
				if gift.begins_with("seeds:"):
					_seed_preview = FLOWERS.bunch(gift.trim_prefix("seeds:"), false)
					_seed_preview.set_meta("gift", gift)
					_seed_preview.hide()
					add_child(_seed_preview)
		_arriving = true
		await _fade_to(0.0, 0.45)
		_arriving = false
	_busy = false

# A guest may arrive on wheels, riding along or still holding an outdoor activity.
func welcome_guest(r: Node3D):
	if typeof(r.carried_by) == TYPE_OBJECT: preload("res://player/carry.gd").release(r)
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.swim: ix.swim.release(r)
	if main.lifestyle.doorstep: main.lifestyle.doorstep.let_go(r)
	if main.has_node("Fishing"): main.get_node("Fishing").let_go(r)
	get_node("/root/Crowd").dogs.let_go(r)
	var porch = get_node("/root/Events").christmas.porch
	if is_instance_valid(porch): porch.let_go(r)
	r.indoors = true
	r.parked = false
	r.hold_clip = ""
	if r.mode != "walk": r.mode = "walk"
	r.global_basis = main.me().global_basis
	living.set_down(r, ROOM.SPAWN + Vector3(-1.0, 0, -1.0))

func leave_home(instant := false):
	var life = main.get("lifestyle")
	if life == null or not inside or _busy: return
	_busy = true
	if placing: end_placement()
	if not instant: await _fade_to(1.0, 0.3)
	_close_outside_view()
	_close_view()
	if life.inside:
		life.outside = _step_out()
		life.leave()
	_on_left()
	main.msg = "Back on the porch."
	if not instant: await _fade_to(0.0, 0.45)
	_busy = false

func _on_left():
	_arriving = false
	if record_index>=0: change_record(-1)
	_consoles.clear()
	_close_outside_view()
	if placing: end_placement()
	decor_history.clear()
	decor_shelf = ""
	decor_card = ""
	_close_view()
	inside = false
	if is_instance_valid(exterior): exterior.visible = true
	room = null
	nodes.clear()
	var w := get_node_or_null("/root/Weather")
	if w and w.get("rig"): w.rig.visible = _weather_was
	if not is_instance_valid(exterior): _build_exterior()
	_check_rating()

func _close_view():
	living.clear()
	nights.break_off()
	if is_instance_valid(room):
		room.lamps = 1.0
		_lamp_tune()
	if is_instance_valid(view): view.hand_back()
	view = null
	hints.say([])

func _close_outside_view():
	if is_instance_valid(outside_view): outside_view.close()
	outside_view = null

# --- decor ---------------------------------------------------------------------------------------------------------------
func _pal(list_key: String, id: String) -> Dictionary:
	for e in data[list_key]:
		if e.id == id: return e
	return data[list_key][0]

func _apply_colors(wall_id := "", floor_id := ""):
	if not is_instance_valid(room): return
	var h := state()
	room.apply_colors(Color(_pal("walls", wall_id if wall_id != "" else str(h.wall)).color),
		Color(_pal("floors", floor_id if floor_id != "" else str(h.floor)).color))

func cycle_wall(step := 1) -> String:
	var h := state()
	var ids: Array = data.walls.map(func(e): return e.id)
	h.wall = ids[posmod(ids.find(str(h.wall)) + step, ids.size())]
	_apply_colors()
	commit("")
	return _pal("walls", h.wall).name

func cycle_floor(step := 1) -> String:
	var h := state()
	var ids: Array = data.floors.map(func(e): return e.id)
	h.floor = ids[posmod(ids.find(str(h.floor)) + step, ids.size())]
	_apply_colors()
	commit("")
	return _pal("floors", h.floor).name

func set_colors(wall_id: String, floor_id: String):
	var h := state()
	var before := {"wall": h.wall, "floor": h.floor}
	if wall_id != "": h.wall = wall_id
	if floor_id != "": h.floor = floor_id
	if inside: decor_history.record(before, {"wall": h.wall, "floor": h.floor})
	_apply_colors()
	commit("")

static func footprint(it: Dictionary, r: int) -> Vector2i:
	var f := Vector2i(int(it.get("w", 1)), int(it.get("d", 1)))
	return Vector2i(f.y, f.x) if posmod(r, 2) == 1 else f

func rec_cells(r: Dictionary) -> Array:
	var it: Dictionary = items.get(str(r.id), {})
	var out := []
	if it.is_empty() or int(r.get("wall", -1)) >= 0: return out
	var f := footprint(it, int(r.rot))
	for i in f.x:
		for j in f.y: out.append(Vector2i(int(r.x) + i, int(r.z) + j))
	return out

func rec_by_uid(uid: int) -> Dictionary:
	for r in state().placed:
		if int(r.uid) == uid: return r
	return {}

func surface_cells(uid: int) -> Array:
	if uid == MANTEL: return ROOM.mantel_cells()
	var s := rec_by_uid(uid)
	return rec_cells(s) if not s.is_empty() else []

func surface_top(uid: int) -> float:
	if uid == MANTEL: return ROOM.MANTEL_TOP
	var s := rec_by_uid(uid)
	return float(items.get(str(s.get("id", "")), {}).get("top", 0.0)) if not s.is_empty() else 0.0

func is_surface(r: Dictionary) -> bool:
	return items.get(str(r.id), {}).has("top") and int(r.get("wall", -1)) < 0 and int(r.get("on", -1)) == -1

func has_things_on_top(r: Dictionary) -> bool:
	if not is_surface(r): return false
	for other in state().placed:
		if int(other.get("on", -1)) == int(r.uid): return true
	return false

# Why rec r cannot go where it says ("" when it can). ignore: the uid being moved.
func can_place(r: Dictionary, ignore := -999) -> String:
	var it: Dictionary = items.get(str(r.get("id", "")), {})
	if it.is_empty(): return "Unknown item."
	var placed: Array = state().placed.filter(func(o): return int(o.uid) != ignore and int(o.uid) != int(r.get("uid", -1)))
	if str(it.place) == "wall":
		var w := int(r.get("wall", -1))
		if w < 0 or w > 2: return "Hang it on the back or side walls."
		var width := int(it.w)
		var u0 := int(r.get("u", 0))
		if u0 < 0 or u0 + width > ROOM.wall_len(w): return "It doesn't fit on this wall."
		var band := str(it.get("band", "mid"))
		if band == "mid":
			var win := ROOM.window_cells(w)
			for u in range(u0, u0 + width):
				if win.has(u): return "That's a window."
		for o in placed:
			var oi: Dictionary = items.get(str(o.id), {})
			if int(o.get("wall", -1)) != w or str(oi.get("band", "mid")) != band: continue
			if u0 < int(o.u) + int(oi.get("w", 1)) and int(o.u) < u0 + width:
				return "The %s hangs here." % str(oi.get("name", "art")).to_lower()
		return ""
	var cells := rec_cells(r)
	for c: Vector2i in cells:
		if c.x < 0 or c.y < 0 or c.x >= ROOM.GX or c.y >= ROOM.GZ: return "That's outside the room."
	var fixed := ROOM.fixed_cells()
	var on := int(r.get("on", -1))
	if str(it.place) == "rug":
		for c in cells:
			if fixed.get(c, "") == "the fireplace": return "Not on the hearth."
		for o in placed:
			if str(items.get(str(o.id), {}).get("place", "")) != "rug": continue
			for c in rec_cells(o):
				if c in cells: return "There's a rug there already."
		return ""
	if on != -1:
		if str(it.place) != "small": return "That can't go on a table."
		var sc := surface_cells(on)
		if sc.is_empty(): return "That table has gone."
		for c in cells:
			if c not in sc: return "It hangs over the edge."
		for o in placed:
			if int(o.get("on", -1)) != on: continue
			for c in rec_cells(o):
				if c in cells: return "The %s is here." % str(items.get(o.id, {}).get("name", "decoration")).to_lower()
		return ""
	for c in cells:
		if fixed.has(c): return "Keep clear of %s." % fixed[c]
	for o in placed:
		var op := str(items.get(str(o.id), {}).get("place", ""))
		if op in ["rug", "wall"] or int(o.get("on", -1)) != -1: continue
		for c in rec_cells(o):
			if c in cells: return "The %s is in the way." % str(items.get(o.id, {}).get("name", "furniture")).to_lower()
	return ""

# Room-local transform of a rec.
func rec_xf(r: Dictionary) -> Transform3D:
	var it: Dictionary = items.get(str(r.id), {})
	var w := int(r.get("wall", -1))
	if w >= 0:
		var width := float(it.get("w", 1)) * ROOM.CELL
		var y: float = ROOM.BAND_Y.get(str(it.get("band", "mid")), 1.6)
		var a := float(r.u) * ROOM.CELL + width * 0.5
		match w:
			0: return Transform3D(Basis(), Vector3(-ROOM.RW * 0.5 + a, y, -ROOM.RD * 0.5))
			1: return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-ROOM.RW * 0.5, y, -ROOM.RD * 0.5 + a))
			_: return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(ROOM.RW * 0.5, y, -ROOM.RD * 0.5 + a))
	var f := footprint(it, int(r.rot))
	var x := -ROOM.RW * 0.5 + (float(r.x) + f.x * 0.5) * ROOM.CELL
	var z := -ROOM.RD * 0.5 + (float(r.z) + f.y * 0.5) * ROOM.CELL
	var on := int(r.get("on", -1))
	var y := surface_top(on) if on != -1 else 0.0
	return Transform3D(Basis(Vector3.UP, PI * 0.5 * int(r.rot)), Vector3(x, y, z))

func rebuild_decor():
	if not is_instance_valid(room): return
	_restore_gifts()
	_last_aim.clear()
	for c in room.decor_root.get_children(): c.free()
	nodes.clear()
	_consoles.clear()
	room.hung = [[], [], []]
	var lights := []
	for r in state().placed:
		if int(r.uid) == int(held_from.get("uid", -1)): continue
		var it: Dictionary = items.get(str(r.id), {})
		if it.is_empty(): continue
		var n: Node3D = KIT.build(it)
		if r.id == TOMATO.ID: n.get_node("Ripe").visible = not state().get("tomato_picked", false)
		n.transform = rec_xf(r)
		room.decor_root.add_child(n)
		nodes[int(r.uid)] = n
		if str(r.id)=="record_console": _consoles.append(n)
		var on_wall := int(r.get("wall", -1))
		if on_wall >= 0:
			room.hung[on_wall].append(n)
			n.visible = not room.front_open or room.wall_parts[on_wall][0].visible
		for l in n.get_meta("lights", []): lights.append(n.transform * l)
		var place := str(it.place)
		if place == "floor" or (place == "small" and int(r.get("on", -1)) == -1 and float(it.h) > 0.3):
			var f := footprint(it, int(r.rot))
			var b := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = Vector3(maxf(0.2, f.x * ROOM.CELL - 0.12), maxf(0.2, float(it.h)), maxf(0.2, f.y * ROOM.CELL - 0.12))
			cs.shape = bx
			cs.position = Vector3(0, bx.size.y * 0.5, 0)
			b.add_child(cs)
			b.position = rec_xf(r).origin
			b.name = "Collide"
			room.decor_root.add_child(b)
	_lamps.clear()
	for i in mini(lights.size(), MAX_LIGHTS):
		var l := OmniLight3D.new()
		l.position = lights[i] + Vector3(0, 0.05, 0)
		l.omni_range = 3.4
		l.light_energy = 0.75
		l.light_color = Color("ffcf8f")
		l.omni_attenuation = 1.2
		room.decor_root.add_child(l)
		_lamps.append(l)
	_lamp_tune()
	if record_index >= 0 and not _has_console():
		change_record(-1)
	vases.draw()
	living.survey()
	_refresh_memories()

# --- b40 HOME: mail from the cast ---------------------------------------------------------------------------------------
# After each story chapter (and Shanna's first mission) a letter arrives in the mailbox by the front walk, with a gift
# put in storage and a postcard pinned to the memory board inside. Read them at the mailbox or in the catalog's Mail tab.
# State: save.home.mail {letter id: {read, n (arrival order)}}.
func mail() -> Dictionary:
	var h := state()
	if not h.get("mail") is Dictionary: h.mail = {}
	return h.mail

func letter(id: String) -> Dictionary:
	for l in letters:
		if str(l.id) == id: return l
	return {}

func delivered() -> Array:  # newest first
	var m := mail()
	var out := letters.filter(func(l): return m.has(str(l.id)))
	out.sort_custom(func(a, b): return int(m[str(a.id)].get("n", 0)) > int(m[str(b.id)].get("n", 0)))
	return out

func unread_n() -> int:
	var n := 0
	for v in mail().values():
		if v is Dictionary and not bool(v.get("read", false)): n += 1
	return n

func _letter_due(l: Dictionary) -> bool:
	var c = main.get("content")
	if c == null: return false
	if l.has("after"): return c.quest_completed(str(l.after))
	if l.has("after_giver"):
		for q in c.data.quests.values():
			if str(q.get("giver", "")) == str(l.after_giver) and c.quest_completed(str(q.id)): return true
	return false

func _check_mail():
	if not has_key() or letters.is_empty(): return
	var h := state()
	var m := mail()
	var got: Array = []
	for l in letters:
		if m.has(str(l.id)) or not _letter_due(l): continue
		var last := 0
		for note in m.values(): last = maxi(last, int(note.get("n", 0)))
		m[str(l.id)] = {"read": false, "n": last + 1}
		var g := str(l.get("gift", ""))
		if items.has(g): h.owned[g] = int(h.owned.get(g, 0)) + 1
		got.append(l)
	if got.is_empty(): return
	if not state().get("mail_told", false):      # the first time in words; from then on the flag on the mailbox says it
		state().mail_told = true
		_toasts.append(["Mail at your cottage", "A letter from %s" % got[0].from_name, "It's waiting in the mailbox, with a little something."])
	commit("")
	_update_flag()
	if inside: _refresh_memories()

func read_letter(id: String):
	var m := mail()
	if m.has(id) and not bool(m[id].get("read", false)):
		m[id].read = true
		post.open(id)
		commit("")
		_update_flag()

func letter_text(l: Dictionary) -> String:
	return post.text(l)

# What was in the envelope, for the letter's page: {name, where, id (a piece to place), preview}.
func letter_gift(l: Dictionary) -> Dictionary:
	var gift := str(l.get("gift", ""))
	if gift.begins_with("seeds:"):
		var kind := gift.trim_prefix("seeds:")
		var bouquet: Node3D
		if is_instance_valid(_seed_preview) and _seed_preview.get_meta("gift") == gift:
			bouquet = _seed_preview
			_seed_preview = null
			remove_child(bouquet)
			bouquet.show()
		else: bouquet = FLOWERS.bunch(kind, false)
		return {"name": FLOWERS.word(kind), "where": "Seeds for a bed by your porch", "id": "", "preview": _small_preview(bouquet, Vector3(0, .06, 0), .52)}
	if gift.begins_with("bag:"):
		var friends := get_tree().get_first_node_in_group("friends")
		var words: String = friends.gift_name(gift.trim_prefix("bag:")) if friends else "A small present"
		return {"name": words, "where": "In your bag, until you give it to somebody", "id": "", "preview": _small_preview(SOUVENIRS.parcel(), Vector3(0, .07, 0), .62)}
	if gift == "rod": return {"name": "A fishing rod", "where": "Yours to borrow. Stand still by any water", "id": "", "preview": preload("res://interact/fishing/lender.gd").in_the_mail()}
	if not items.has(gift): return {}
	return {"name": str(items[gift].name), "where": "In storage" if stored_n(gift) > 0 else "On display", "id": gift, "preview": preview(gift)}

func _small_preview(model: Node3D, target: Vector3, far: float) -> Dictionary:
	return {"model": model, "camera": target + Vector3(.35, .42, 1.0) * far, "target": target, "fov": 38.0, "wall": false}

func _update_flag():
	if is_instance_valid(_mail_flag): _mail_flag.rotation.x = 0.0 if unread_n() > 0 else -PI * 0.5

func near_mailbox(p: Node3D) -> bool:
	if p == null or not is_instance_valid(exterior) or not has_key(): return false
	var l := lot_xf.affine_inverse() * p.global_position
	return Vector2(l.x - MAILBOX.x, l.z - MAILBOX.z).length() < 1.6 and absf(l.y) < 2.5 + FL

const BOARD_SLOTS := 8
# The child’s drawing in Tina’s letter belongs alongside the photographs.
const LETTER_PRINTS := {
	"mail_cameron_welcome": preload("res://home/prints/court.webp"),
	"mail_steve_concert": preload("res://home/prints/stage.webp"),
	"mail_shannon_tour": preload("res://home/prints/falls.webp"),
	"mail_mary_parade": preload("res://home/prints/unity.webp"),
	"mail_knox_district": preload("res://home/prints/rooftop.webp"),
	"mail_shanna_library": preload("res://home/prints/garden.webp"),
}

func _postcards() -> Array:
	var album := get_node_or_null("/root/Interact")
	var ex = album.get("explore") if album else null
	return ex.journal().postcards if ex and ex.has_method("journal") else []

func pin_count() -> int:
	var n := 0
	for photo in _postcards():
		if photo is Dictionary and photo.get("pinned",false): n += 1
	return n

# A pin belongs to the photograph in this save slot. The image stays local.
# Removing it leaves the print in the album and out of the automatic rotation.
func pin_postcard(photo: Dictionary, value: bool) -> bool:
	if not has_key(): return false
	if value and pin_count() >= BOARD_SLOTS: return false
	for entry in _postcards():
		if is_same(entry,photo):
			entry.pinned = value
			commit()
			_refresh_memories()
			return true
	return false

# First the rider's choices, then letters and finally recent snapshots. Never
# substitute an unrelated picture for a missing photo on a second device.
func memory_cards() -> Array:
	var out: Array = []
	var cards := _postcards()
	var used := {}
	for pinned in [true,false]:
		if not pinned:
			for letter_data in delivered():
				if out.size() >= BOARD_SLOTS: break
				if not letter_data.has("card"): continue   # the morning mail comes without a postcard
				var cd: Dictionary = letter_data.card
				out.append({"texture":LETTER_PRINTS.get(str(letter_data.id)), "kind": str(cd.get("kind", "falls")), "color": str(cd.get("color", "c43a2a")), "id": str(letter_data.id)})
		for i in range(cards.size()-1,-1,-1):
			if out.size() >= BOARD_SLOTS: break
			var m = cards[i]
			if not m is Dictionary or (not pinned and m.has("pinned")) or bool(m.get("pinned",false))!=pinned: continue
			var path := str(m.get("thumb",""))
			if path.is_empty(): path = str(m.get("file",""))
			if path.is_empty() or used.has(path): continue
			var texture = _thumbs.get(path)
			if texture == null:
				texture = preload("res://ui/postcards.gd")._texture(m)
			if texture == null: continue
			used[path] = texture
			out.append({"texture":texture,"color":"cd4b36" if pinned else "f2b830","id":path,"pinned":pinned})
	_thumbs = used # retain only the pictures on the wall
	return out

func _refresh_memories():
	if not (inside and is_instance_valid(room)) or not room.has_method("set_memories"): return
	var cards := memory_cards()
	var sig := ",".join(cards.map(func(c): return str(c.id) + str(c.color)))
	if sig == _mem_sig and room.memory_root and room.memory_root.get_child_count() > 0: return
	_mem_sig = sig
	room.set_memories(cards)

# b40 HOME: lamp-lit nights. By day the lamps are a soft accent; after dark they carry the room with the fire.
func _lamp_tune():
	if not is_instance_valid(room): return
	var nk: float = room.night_k if ROOM.LOOK_B40 else 0.0
	for l in _lamps:
		if not is_instance_valid(l): continue
		l.light_energy = lerpf(0.57, 0.92, nk) * room.lamps
		l.omni_range = lerpf(3.4, 4.6, nk)
		l.light_color = Color("ffcf8f").lerp(Color("ffb468"), nk * 0.6)
	var shades: StandardMaterial3D = KIT.materials()[1]
	var shine: float = 1.6 * room.lamps
	if shades.emission_energy_multiplier != shine: shades.emission_energy_multiplier = shine

# --- placement (home/placement.gd owns the drawer and controls. The 3D cursor, preview and camera live here.) --------------------
func begin_placement(item_id := "", sample := false):
	if not (inside and _life_inside_mine()) or placing: return
	var life = main.lifestyle
	life.close_panel()
	living.clear()
	hints.say([])
	var p: Node3D = main.me()
	if p: p.parked = true
	place_cam = Camera3D.new()
	place_cam.name = "PlaceCam"
	place_cam.fov = VIEW.FOV
	place_cam.environment = VIEW.light(0., main.env.get("sun") if main.env else null)
	room.add_child(place_cam)
	view_turn = 0
	view_controls = preload("res://home/inspect_camera.gd").new()
	view_controls.setup(place_cam, Vector3(0, 0.2, -0.4), Vector3(0, 7.4, 8.4), true)
	_glide = 1.0
	if view and not view.eyes and not FEEL.reduce_motion():
		_glide = 0.0
		_glide_from = view.pose_numbers()
		_glide_on(0.0)
	place_cam.make_current()
	room.show_front(false)
	_make_place_visuals()
	held = {}
	held_from = {}
	trying = false
	rot = 0
	cursor = {"wall": -1, "c": Vector2i(9, 7), "u": 0}
	if item_id != "":
		if sample: try_piece(item_id)
		elif stored_n(item_id) > 0: hold_new(item_id)
	placing = load("res://home/placement.gd").new()
	placing.home = self
	life.layer.add_child(placing)
	life.panel = placing
	main.msg = ""
	_hide_banners(true)

# b48: banners (the key gift, mail, trophies, sightings) sit top right, over the decorating room; hide them while it is open
var _banners_hidden := false
func _hide_banners(off: bool):
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	var layer = ex.get("ui") if ex else null
	if not (layer is CanvasLayer): return
	if off:
		_banners_hidden = layer.visible
		layer.visible = false
	elif _banners_hidden:
		layer.visible = true
		_banners_hidden = false

# The picture glides from the open house up to the overview; home/house_view.gd takes it back down the same way.
var _glide := 1.0
var _glide_from := []
var _lens := Vector3(VIEW.FOV, 0, 0)     # angle and the two offsets that keep the room clear of the drawer and the legend
func frame_overview(fov: float, sideways: float, down: float):
	_lens = Vector3(fov, sideways, down)
	if _glide >= 1.0: _set_lens(_lens)

func _set_lens(lens: Vector3):
	place_cam.fov = lens.x
	place_cam.h_offset = lens.y
	place_cam.v_offset = lens.z

func _glide_on(dt: float):
	_glide = minf(1.0, _glide + dt / .42)
	var k := smoothstep(0.0, 1.0, _glide)
	var yaw := lerp_angle(_glide_from[1], view_controls.yaw, k)
	var pitch := lerpf(_glide_from[2], view_controls.pitch, k)
	var at: Vector3 = _glide_from[0].lerp(view_controls.target, k)
	place_cam.position = at + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * lerpf(_glide_from[3], view_controls.distance, k)
	place_cam.basis = Basis.looking_at(at - place_cam.position, Vector3.UP)
	_set_lens(_glide_from[4].lerp(_lens, k))
	VIEW.tune(place_cam.environment, float(main.env.night) * (1.0 - k) if main.env else 0.0)

# b40: the overview turns a little either way (Z / X, the right stick, the bar's Turn button) to see behind tall pieces;
# the front wall stays the cut-away one, so the cursor keeps the room's axes. It glides there.
const VIEW_YAW := 0.62
var view_turn := 0
var _cam_tw: Tween
func _cam_xf(turn: int) -> Transform3D:
	var at := room.to_global(Vector3(0, 0.2, -0.4))
	var from := room.to_global(Basis(Vector3.UP, -VIEW_YAW * turn) * Vector3(0.0, 7.4, 8.4))
	return Transform3D(Basis(), from).looking_at(at, Vector3.UP)

func _place_cam_pose(instant := false):
	if not is_instance_valid(place_cam): return
	if view_controls:
		view_controls.yaw = -VIEW_YAW * view_turn
		view_controls.apply()
		return
	var xf := _cam_xf(view_turn)
	if _cam_tw and _cam_tw.is_valid(): _cam_tw.kill()
	if instant:
		place_cam.global_transform = xf
		return
	_cam_tw = create_tween()
	_cam_tw.tween_property(place_cam, "global_transform", xf, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func turn_view(step: int) -> bool:
	var t := clampi(view_turn + step, -1, 1)
	if t == view_turn: return false
	view_turn = t
	_place_cam_pose()
	return true

func cycle_view():  # the bar's Turn button: front, right, left, front ...
	view_turn = [0, 1, -1][view_turn + 1]
	_place_cam_pose()

func orbit_view(delta: Vector2):
	if view_controls: view_controls.orbit(delta)

func zoom_view(amount: float):
	if view_controls: view_controls.zoom(amount)
	if placing: placing._layout()

func pan_view(delta: Vector2):
	if view_controls: view_controls.pan(delta, get_viewport().get_visible_rect().size.y)

func reset_view():
	view_turn = 0
	if view_controls: view_controls.reset()
	if placing: placing._layout()

func end_placement(visit_catalog := false):
	if placing == null: return
	var pl := placing
	placing = null
	if not held.is_empty(): cancel()
	_apply_colors() # discard a swatch being tried on, including on a forced exit
	if is_instance_valid(pl) and not pl.is_queued_for_deletion():
		var life = main.get("lifestyle")
		if life and life.panel == pl: life.panel = null
		pl.queue_free()
	var overview := []
	if is_instance_valid(place_cam):
		if _glide >= 1.0 and view_controls: overview = [view_controls.target, view_controls.yaw, view_controls.pitch, view_controls.distance, Vector3(place_cam.fov, place_cam.h_offset, place_cam.v_offset)]
		place_cam.queue_free()
	place_cam = null
	view_controls = null
	for n in [_ghost, _hl, _grid]:
		if is_instance_valid(n): n.queue_free()
	_ghost = null
	_hl = null
	_grid = null
	_ghost_id = ""
	_hide_banners(false)
	if is_instance_valid(room): room.show_front(true)
	var p: Node3D = main.me()
	if p:
		p.parked = false
		if _life_inside_mine():
			for rider in main.local_riders():
				if _player_blocked(rider): living.set_down(rider, ROOM.SPAWN)
		if is_instance_valid(view): view.resume(overview)
		elif p.get("cam"): p.cam.make_current()
	if not visit_catalog:
		decor_history.clear()
		decor_shelf = ""
		decor_card = ""
		_check_rating(true)
	commit("")

func _player_blocked(p: Node3D) -> bool:
	var l := room.to_local(p.global_position)
	return not living.standing_room(Vector3(l.x, 0, l.z), .35)

func _make_place_visuals():
	_last_aim.clear()
	_hl_ok = StandardMaterial3D.new()
	_hl_ok.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hl_ok.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hl_ok.albedo_color = Color(0.55, 0.95, 0.55, 0.38)
	_hl_ok.no_depth_test = false
	_hl_bad = _hl_ok.duplicate()
	_hl_bad.albedo_color = Color(1.0, 0.45, 0.35, 0.42)
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.vertex_color_use_as_albedo = true
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(1., .45, .4, .64)
	_ghost_mat.emission_enabled = true
	_ghost_mat.emission = Color(0.25, 0.25, 0.2)
	_hl = MeshInstance3D.new()
	_hl.mesh = BoxMesh.new()
	_hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(_hl)
	var im := ImmediateMesh.new()
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(1.0, 0.96, 0.85, 0.22)
	im.surface_begin(Mesh.PRIMITIVE_LINES, gm)
	for i in ROOM.GX + 1:
		var x := -ROOM.RW * 0.5 + i * ROOM.CELL
		im.surface_add_vertex(Vector3(x, 0.012, -ROOM.RD * 0.5))
		im.surface_add_vertex(Vector3(x, 0.012, ROOM.RD * 0.5))
	for j in ROOM.GZ + 1:
		var z := -ROOM.RD * 0.5 + j * ROOM.CELL
		im.surface_add_vertex(Vector3(-ROOM.RW * 0.5, 0.012, z))
		im.surface_add_vertex(Vector3(ROOM.RW * 0.5, 0.012, z))
	im.surface_end()
	_grid = MeshInstance3D.new()
	_grid.mesh = im
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(_grid)

# The rec the held item would become at the cursor.
func candidate() -> Dictionary:
	if held.is_empty(): return {}
	var it: Dictionary = items[str(held.id)]
	var r := held.duplicate()
	r.rot = rot
	var c: Vector2i = cursor.c
	if str(it.place) == "wall":
		var w := int(cursor.wall)
		var u := int(cursor.u)
		if w < 0:  # on the floor: the nearest decorable wall
			var d := {0: c.y, 1: c.x, 2: ROOM.GX - 1 - c.x}
			w = 0
			for k in d: if d[k] < d[w]: w = k
			u = c.x if w == 0 else c.y
		var width := int(it.w)
		r.wall = w
		r.u = clampi(u - (width - 1) / 2, 0, ROOM.wall_len(w) - width)
		r.on = -1
		r.x = 0
		r.z = 0
		return r
	r.wall = -1
	r.u = 0
	var cc := c
	if int(cursor.wall) >= 0: cc = _wall_to_cell(int(cursor.wall), int(cursor.u))
	var f := footprint(it, rot)
	r.x = clampi(cc.x - (f.x - 1) / 2, 0, ROOM.GX - f.x)
	r.z = clampi(cc.y - (f.y - 1) / 2, 0, ROOM.GZ - f.y)
	r.on = -1
	if str(it.place) == "small":
		var s := surface_at(cc, int(held.get("uid", -1)))
		if s != -1:
			var sc := surface_cells(s)
			var lo := Vector2i(999, 999)
			var hi := Vector2i(-1, -1)
			for q: Vector2i in sc:
				lo = Vector2i(mini(lo.x, q.x), mini(lo.y, q.y))
				hi = Vector2i(maxi(hi.x, q.x), maxi(hi.y, q.y))
			if f.x <= hi.x - lo.x + 1 and f.y <= hi.y - lo.y + 1:
				r.x = clampi(int(r.x), lo.x, hi.x - f.x + 1)
				r.z = clampi(int(r.z), lo.y, hi.y - f.y + 1)
				r.on = s
	return r

func _wall_to_cell(w: int, u: int) -> Vector2i:
	match w:
		0: return Vector2i(clampi(u, 0, ROOM.GX - 1), 0)
		1: return Vector2i(0, clampi(u, 0, ROOM.GZ - 1))
		_: return Vector2i(ROOM.GX - 1, clampi(u, 0, ROOM.GZ - 1))

# The surface (uid, MANTEL, or -1) whose top covers cell c.
func surface_at(c: Vector2i, ignore := -999) -> int:
	if c in ROOM.mantel_cells(): return MANTEL
	for r in state().placed:
		if int(r.uid) == ignore or not is_surface(r): continue
		if c in rec_cells(r): return int(r.uid)
	return -1

# What the cursor points at (topmost): a small on a surface, then a wall piece (cursor on a wall), a floor piece, a rug.
func hovered() -> Dictionary:
	if cursor.has("uid"):
		var selected := rec_by_uid(int(cursor.uid))
		if items.has(selected.get("id")) and int(selected.get("wall", -1)) == int(cursor.wall):
			if int(cursor.wall) < 0 and cursor.c in rec_cells(selected): return selected
			if int(cursor.wall) >= 0 and int(cursor.u) >= int(selected.u) and int(cursor.u) < int(selected.u) + int(items[str(selected.id)].w): return selected
	var placed: Array = state().placed
	if int(cursor.wall) >= 0:
		var w := int(cursor.wall)
		var best := {}
		for r in placed:
			if int(r.get("wall", -1)) != w or not items.has(r.id): continue
			var it: Dictionary = items[str(r.id)]
			if int(cursor.u) >= int(r.u) and int(cursor.u) < int(r.u) + int(it.w):
				if best.is_empty() or str(it.get("band", "mid")) == "mid": best = r
		return best
	var c: Vector2i = cursor.c
	for r in placed:
		if int(r.get("on", -1)) != -1 and c in rec_cells(r): return r
	for r in placed:
		if int(r.get("wall", -1)) < 0 and int(r.get("on", -1)) == -1 and items.has(r.id) and str(items[r.id].place) != "rug" and c in rec_cells(r): return r
	for r in placed:
		if items.has(r.id) and str(items[r.id].place) == "rug" and c in rec_cells(r): return r
	return {}

# A catalog sample is never part of the inventory. Use an available copy
# first, even from the shop, so "place" cannot accidentally buy a duplicate.
func try_piece(id: String) -> bool:
	if stored_n(id) > 0: return hold_new(id)
	if not _for_sale(id) or not has_key(): return false
	return _take(id, true)

func hold_new(id: String) -> bool:
	if not items.has(id) or stored_n(id) <= 0: return false
	return _take(id, false)

func _take(id: String, sample: bool) -> bool:
	if not held.is_empty(): cancel()
	held = {"uid": 0, "id": id, "x": 0, "z": 0, "rot": 0, "on": -1, "wall": -1, "u": 0}
	held_from = {}
	trying = sample
	rot = 0
	last_reason = ""
	find_space()
	return true

# Point at a piece by identity, even when a chair sits on a rug or a string
# of lights and a print share the same wall cells. Centering the cursor also
# means that picking something up and putting it down never nudges it.
func point_at(r: Dictionary):
	var it: Dictionary = items[str(r.id)]
	var w := int(r.get("wall", -1))
	if w >= 0:
		var u := int(r.u) + (int(it.w) - 1) / 2
		cursor = {"wall": w, "c": _wall_to_cell(w, u), "u": u}
	else:
		var f := footprint(it, int(r.rot))
		var center := Vector2i(int(r.x), int(r.z)) + (f - Vector2i.ONE) / 2
		cursor = {"wall": -1, "c": center, "u": 0}
	cursor.uid = int(r.uid)

# Start on an open spot near the cursor. This also gives the player a way
# out of a tight corner without hunting through every square of the room.
func find_space(another := false) -> bool:
	if held.is_empty(): return false
	var start := cursor.duplicate()
	var c: Vector2i = cursor.c
	var wall: bool = items[str(held.id)].place == "wall"
	var first := candidate()
	if wall:
		var w := int(first.wall)
		var u := int(first.u) + (int(items[str(held.id)].w) - 1) / 2
		start = {"wall": w, "c": _wall_to_cell(w, u), "u": u}
	else:
		start = {"wall": -1, "c": c, "u": 0}
	cursor = start
	var ready := can_place(first).is_empty()
	if ready and not another: return true
	var spots := []
	if wall:
		for w in 3:
			for u in ROOM.wall_len(w):
				var at := _wall_to_cell(w, u)
				spots.append({"wall": w, "c": at, "u": u})
	else:
		for z in ROOM.GZ:
			for x in ROOM.GX: spots.append({"wall": -1, "c": Vector2i(x, z), "u": 0})
	if ready:
		# Walk the floor or walls in order so repeated requests can reach
		# every open spot, including past a larger piece of furniture.
		var next := spots.find(start) + 1
		spots = spots.slice(next) + spots.slice(0, next)
	else:
		spots.sort_custom(func(a, b): return a.c.distance_squared_to(c) < b.c.distance_squared_to(c))
	for spot in spots:
		cursor = spot
		var here := candidate()
		if here != first and can_place(here) == "": return true
	cursor = start
	return ready

func sample_price() -> int:
	if not trying: return -1
	return 0 if main.free_play() else int(items[str(held.id)].price)

func _empty_hands():
	held = {}
	held_from = {}
	trying = false
	last_reason = ""

# A / click / Enter: pick up what's under the cursor, or put the held item down.
func primary() -> bool:
	if held.is_empty():
		var r := hovered()
		if r.is_empty():
			last_reason = "Choose a piece in the room."
			return false
		if has_things_on_top(r):
			last_reason = "Clear the top of the %s first." % str(items[str(r.id)].name).to_lower()
			return false
		# Leave the original record in the save until the move is confirmed.
		# The view skips it, and can_place ignores the candidate's own uid.
		point_at(r)
		held = r.duplicate()
		held_from = r.duplicate()
		rot = int(r.rot)
		rebuild_decor()
		last_reason = ""
		return true
	# Mail and achievement rewards can arrive while a move is pending.
	if not held_from.is_empty() and has_things_on_top(held_from):
		last_reason = "Clear the tabletop first."
		return false
	var c := candidate()
	last_reason = can_place(c)
	if last_reason != "": return false
	var price := sample_price()
	if trying:
		last_reason = _acquire(str(c.id))
		if last_reason != "": return false
	var rows: Array = state().placed
	var at := rows.size()
	if held_from.is_empty():
		c.uid = _new_uid()
		rows.append(c)
	else:
		at = rows.find(held_from)
		if at < 0:
			last_reason = "That piece has changed."
			return false
		rows[at] = c
	decor_history.record(held_from, c, price, at)
	_empty_hands()
	point_at(c)
	rebuild_decor()
	commit()
	return true

func rotate_held(step := 1):
	last_reason = ""
	if not held.is_empty():
		if str(items[str(held.id)].place) != "wall": rot = posmod(rot + step, 4)
		return
	var r := hovered()
	if r.is_empty() or int(r.get("wall", -1)) >= 0: return
	if has_things_on_top(r):
		last_reason = "Clear the tabletop first."
		return
	var t := r.duplicate()
	t.rot = posmod(int(t.rot) + step, 4)
	if can_place(t) != "":
		last_reason = "No room to turn it here."
		return
	decor_history.record(r, t, -1, state().placed.find(r))
	r.rot = t.rot
	point_at(r)
	rebuild_decor()
	commit()

# Return to storage. Nothing is sold, and a borrowed sample costs nothing.
func store() -> bool:
	last_reason = ""
	if not held.is_empty() and held_from.is_empty(): return cancel()
	var r := hovered() if held.is_empty() else held_from
	if r.is_empty(): return false
	if has_things_on_top(r):
		last_reason = "Clear the tabletop first."
		return false
	var placed: Array = state().placed
	decor_history.record(r, {}, -1, placed.find(r))
	placed.erase(r)
	_empty_hands()
	cursor.erase("uid")
	rebuild_decor()
	commit()
	return true

func cancel() -> bool:
	if held.is_empty(): return false
	var was := held_from
	_empty_hands()
	if not was.is_empty():
		point_at(was)
		rebuild_decor()
	return true

# Stored pieces (with counts), in catalog order.
func storage() -> Array:
	var out := []
	for it in data.items:
		var n := stored_n(str(it.id))
		if n > 0: out.append({"id": it.id, "name": it.name, "n": n, "cat": it.cat})
	return out

func cycle_held(step := 1) -> bool:
	var s := storage()
	if s.is_empty(): return false
	var cur := str(held.id) if not held.is_empty() and held_from.is_empty() else ""
	var at := -1
	for i in s.size(): if s[i].id == cur: at = i
	var nxt: Dictionary = s[posmod(at + step, s.size())] if at >= 0 else (s[0] if step > 0 else s[s.size() - 1])
	if not held.is_empty(): cancel()
	return hold_new(str(nxt.id))

func move_cursor(d: Vector2i):
	cursor.erase("uid")
	# Match the direction on screen even after rotating to the back of
	# the room. A wall piece slides along the wall and around corners.
	if view_controls:
		var turns := posmod(roundi(view_controls.yaw / (PI * .5)), 4)
		for i in turns: d = Vector2i(d.y, -d.x)
	var w := int(cursor.wall)
	if not held.is_empty() and str(items[held.id].place) == "wall":
		var r := candidate()
		if w < 0:
			point_at(r)
			w = int(cursor.wall)
		var delta := d.x if w == 0 else d.y
		if w == 0 and d.y > 0: next_wall(1 if cursor.u < ROOM.GX / 2 else 2); return
		if w == 1 and d.x > 0 or w == 2 and d.x < 0: next_wall(0); return
		var limit := ROOM.wall_len(w) - int(items[held.id].w)
		var next := int(r.u) + delta
		if w == 0 and (next < 0 or next > limit):
			r.wall = 1 if next < 0 else 2
			r.u = 0
		elif w != 0 and next < 0:
			r.wall = 0
			r.u = 0 if w == 1 else ROOM.GX - int(items[held.id].w)
		else: r.u = clampi(next, 0, limit)
		point_at(r)
		return
	if w < 0:
		var c: Vector2i = cursor.c + d
		if c.y < 0: cursor = {"wall": 0, "u": cursor.c.x, "c": cursor.c}; return
		if c.x < 0: cursor = {"wall": 1, "u": cursor.c.y, "c": cursor.c}; return
		if c.x >= ROOM.GX: cursor = {"wall": 2, "u": cursor.c.y, "c": cursor.c}; return
		cursor.c = Vector2i(clampi(c.x, 0, ROOM.GX - 1), clampi(c.y, 0, ROOM.GZ - 1))
		return
	var along := d.x if w == 0 else d.y
	var off := d.y > 0 if w == 0 else (d.x > 0 if w == 1 else d.x < 0)
	if off:
		cursor = {"wall": -1, "c": _wall_to_cell(w, int(cursor.u)), "u": 0}
		return
	cursor.u = clampi(int(cursor.u) + along, 0, ROOM.wall_len(w) - 1)

func next_wall(w := -1):
	var r := candidate()
	if r.is_empty() or int(r.wall) < 0: return
	if w < 0: w = (int(r.wall) + 1) % 3
	var width := int(items[r.id].w)
	var center := (ROOM.wall_len(w) - width) / 2
	r.wall = w
	r.u = center
	for offset in ROOM.wall_len(w):
		for sign in [-1, 1]:
			r.u = center + sign * offset
			if can_place(r).is_empty():
				point_at(r)
				return
	r.u = center
	point_at(r)

# Mouse / touch: the floor, a surface top or a wall under the screen point.
func cursor_from_screen(pos: Vector2) -> bool:
	if not is_instance_valid(place_cam): return false
	var o := room.to_local(place_cam.project_ray_origin(pos))
	var dir := room.global_basis.inverse() * place_cam.project_ray_normal(pos)
	var best := INF
	var out := {}
	# Pick the visible piece itself, not the floor behind the top of a
	# bookcase. A ray against each mesh's local box works for rugs, high
	# wall art and small ornaments, which have no physics body.
	if held.is_empty():
		var hit := {}
		for r in state().placed:
			var node: Node3D = nodes.get(int(r.uid))
			if not is_instance_valid(node) or not node.visible: continue
			var mesh := node.get_node_or_null("Mesh") as MeshInstance3D
			if not mesh: continue
			var local := (node.transform * mesh.transform).affine_inverse()
			var point = mesh.get_aabb().grow(.02).intersects_ray(local * o, local.basis * dir)
			if point == null: continue
			var d: float = point.distance_to(local * o)
			if d < best:
				best = d
				hit = r
		if not hit.is_empty():
			point_at(hit)
			return true
	if absf(dir.y) > 1e-4:
		var planes := [[0.0, -1]]
		for r in state().placed:
			if is_surface(r): planes.append([surface_top(int(r.uid)), int(r.uid)])
		planes.append([ROOM.MANTEL_TOP, MANTEL])
		for pl in planes:
			var t: float = (float(pl[0]) - o.y) / dir.y
			if t <= 0.0 or t >= best: continue
			var q := o + dir * t
			if absf(q.x) > ROOM.RW * 0.5 or absf(q.z) > ROOM.RD * 0.5: continue
			var c := ROOM.cell_of(q)
			if int(pl[1]) != -1 and c not in surface_cells(int(pl[1])): continue
			best = t
			out = {"wall": -1, "c": c, "u": 0}
	var walls := [[0, Vector3(0, 0, 1), -ROOM.RD * 0.5], [1, Vector3(1, 0, 0), -ROOM.RW * 0.5], [2, Vector3(-1, 0, 0), -ROOM.RW * 0.5]]
	for wd in walls:
		var n: Vector3 = wd[1]
		var den := dir.dot(n)
		if den >= -1e-4: continue # skip the wall cut away on the camera side
		var t: float = (float(wd[2]) - o.dot(n)) / den
		if t <= 0.0 or t >= best: continue
		var q := o + dir * t
		if q.y < 0.25 or q.y > ROOM.RH: continue
		var u := 0
		if int(wd[0]) == 0:
			if absf(q.x) > ROOM.RW * 0.5: continue
			u = clampi(floori((q.x + ROOM.RW * 0.5) / ROOM.CELL), 0, ROOM.GX - 1)
		else:
			if absf(q.z) > ROOM.RD * 0.5: continue
			u = clampi(floori((q.z + ROOM.RD * 0.5) / ROOM.CELL), 0, ROOM.GZ - 1)
		# only call it the wall when the hit is high enough to be a picture, or a wall piece is in hand
		var wall_item: bool = not held.is_empty() and str(items[str(held.id)].place) == "wall"
		if q.y < 0.9 and not wall_item: continue
		best = t
		out = {"wall": int(wd[0]), "u": u, "c": _wall_to_cell(int(wd[0]), u)}
	if out.is_empty(): return false
	cursor = out
	return true

func _update_place_visuals():
	if not is_instance_valid(room) or _hl == null: return
	# These meshes are room-local. Orbiting only changes the 2D outline.
	var aim := [placing.mode, held.get("id"), held.get("uid"), rot, cursor.c, cursor.wall, cursor.u]
	if aim == _last_aim: return
	_last_aim = aim
	var c := candidate()
	_grid.visible = not c.is_empty() and int(c.wall) < 0
	_hl.visible = not c.is_empty() or placing.mode == placing.ARRANGE
	var box_size := Vector3(ROOM.CELL, 0.02, ROOM.CELL)
	var box_xf := Transform3D()
	if c.is_empty():
		if int(cursor.wall) >= 0:
			var w := int(cursor.wall)
			var tmp := {"id": "mirror", "wall": w, "u": int(cursor.u)}
			var xf := rec_xf(tmp)
			box_xf = Transform3D(xf.basis, xf.origin + xf.basis * Vector3(-0.5 + ROOM.CELL * 0.5, 0, 0.02))
			box_size = Vector3(ROOM.CELL, 0.8, 0.02)
		else:
			box_xf = Transform3D(Basis(), ROOM.cell_center(cursor.c) + Vector3(0, 0.02, 0))
		_hl.material_override = _hl_ok
		_hl.material_override.albedo_color.a = 0.18
		if _ghost: _ghost.visible = false
	else:
		var it: Dictionary = items[str(c.id)]
		var ok := can_place(c).is_empty()
		var xf := rec_xf(c)
		if int(c.wall) >= 0:
			box_xf = Transform3D(xf.basis, xf.origin + xf.basis * Vector3(0, 0, 0.015))
			box_size = Vector3(float(it.w) * ROOM.CELL, maxf(0.3, float(it.h)), 0.02)
		else:
			var f := footprint(it, int(c.rot))
			box_xf = Transform3D(Basis(), Vector3(xf.origin.x, xf.origin.y + 0.02, xf.origin.z))
			box_size = Vector3(f.x * ROOM.CELL, 0.02, f.y * ROOM.CELL)
		if _ghost_id != str(c.id):
			if is_instance_valid(_ghost): _ghost.queue_free()
			_ghost = KIT.build(it)
			_ghost_id = str(c.id)
			for m in _ghost.find_children("*", "GeometryInstance3D", true, false):
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			room.add_child(_ghost)
		_ghost.visible = true
		_ghost.transform = xf * Transform3D(Basis(), Vector3(0, 0.03 if int(c.wall) < 0 else 0.0, 0.02 if int(c.wall) >= 0 else 0.0))
		# A valid preview shows the real upholstery, art and lights.
		_ghost.get_node("Mesh").material_override = null if ok else _ghost_mat
		_hl.material_override = _hl_ok if ok else _hl_bad
		_hl.material_override.albedo_color.a = 0.38 if ok else 0.42
	(_hl.mesh as BoxMesh).size = box_size
	_hl.transform = box_xf

func status(include_storage := true) -> Dictionary:
	var c := candidate()
	var hv := hovered()
	var out := {"held": "", "hover": "", "reason": last_reason, "ok": true}
	if include_storage: out.storage = storage().size()
	if not c.is_empty():
		out.held = str(items[str(c.id)].name)
		var why := can_place(c, int(held.get("uid", -1)))
		out.ok = why == ""
		if why != "": out.reason = why
		var n := stored_n(str(c.id))
		if held_from.is_empty() and n > 0: out.held += "  ×%d in storage" % n
	elif not hv.is_empty():
		out.hover = str(items[str(hv.id)].name)
	return out

# --- the shop (the Cottage Catalog inside, Reedy Rides' Home tab outside) -------------------------------------------------
func store_items() -> Array:
	return data.items.filter(func(it): return not it.has("trophy") and not it.has("gift"))

func lock_reason() -> String:
	return "" if has_key() else "Your cottage key comes from Main St Mike after your first pizza shift."

func _for_sale(id: String) -> bool:
	var it: Dictionary = items.get(id, {})
	return not it.is_empty() and not it.has("trophy") and not it.has("gift")

# Use the actual receipt, including zero in Free Play. Only the matching
# order changes, so a reward arriving after checkout is left alone.
func adjust_order(id: String, price: int, add: bool):
	var delta := 1 if add else -1
	var wallet := st()
	if price > 0:
		WALLET.adjust(main, wallet, -price * delta)
	var owned := owned_n(id) + delta
	if owned > 0: state().owned[id] = owned
	else: state().owned.erase(id)

# Shared checkout. The in-room version saves the purchase and placement
# together, only after both the position and the price have been checked.
func _acquire(id: String) -> String:
	if not _for_sale(id): return "That isn't for sale."
	if not has_key(): return lock_reason()
	var funds := available_bucks()
	var price := 0 if main.free_play() else int(items[id].price)
	if funds < price:
		return "You need %d more Rabbit Bucks." % (price - funds)
	adjust_order(id, price, true)
	return ""

func buy(id: String) -> String:
	var failure := _acquire(id)
	if failure != "": return failure
	commit("%s · delivered to your cottage storage." % items[id].name)
	return ""

# Without a tab: new mail first, then where she was last, then something to unpack, then the shop.
func open_catalog(tab := "", back_to_decorating := false):
	var life = main.get("lifestyle")
	if life == null: return
	life.close_panel()
	if tab == "":
		tab = catalog_tab
		if tab in ["", "Mail"]: tab = "Storage"
		if tab == "Storage" and storage().is_empty(): tab = "Shop"
		if unread_n() > 0: tab = "Mail"
	var cp: Control = CATALOG.new()
	cp.home = self
	cp.tab = tab
	cp.back_to_decorating = back_to_decorating
	if tab == "Shop":
		cp.shop_category = catalog_shelf
		cp.sel = catalog_piece
	elif tab == "Storage" and back_to_decorating and decor_card.begins_with("item:"):
		cp.sel = decor_card.trim_prefix("item:")
	life.panel = cp
	life.layer.add_child(cp)
	if main.me(): main.me().parked = true

# Preview for the shop panels: {model, camera, target, fov}
func preview(id: String) -> Dictionary:
	var it: Dictionary = items.get(id, {})
	var m: Node3D = KIT.build(it)
	var wall := str(it.get("place", "")) == "wall"
	var size := maxf(maxf(float(it.get("w", 1)), float(it.get("d", 1))) * ROOM.CELL, float(it.get("h", 0.5)))
	var target := Vector3(0, 0.0 if wall else float(it.get("h", 0.5)) * 0.45, 0)
	var dist := clampf(size * 1.9, 0.9, 6.0)
	return {"model": m, "camera": target + Vector3(dist * 0.35, dist * (0.12 if wall else 0.45), dist), "target": target, "fov": 38.0, "wall": wall}

# --- rating --------------------------------------------------------------------------------------------------------------
func rating() -> Dictionary:
	var h := state()
	var score := 0.0
	var seen := {}
	var tags := {}
	var gville := {}
	var lights := 0
	for r in h.placed:
		var it: Dictionary = items.get(str(r.id), {})
		if it.is_empty(): continue
		var n := int(seen.get(it.id, 0))
		score += float(it.get("cozy", 0)) * [1.0, 0.6, 0.35][mini(n, 2)]
		seen[it.id] = n + 1
		for t in it.get("tags", []): tags[t] = true
		if it.get("gville", false): gville[it.id] = true
		if it.get("light", false): lights += 1
	var variety := tags.size() * 3
	var local := gville.size() * 3
	var glow := 8 if lights >= 3 else 0
	var wall: Dictionary = _pal("walls", str(h.wall))
	var flo: Dictionary = _pal("floors", str(h.floor))
	var harmony := 8 if bool(wall.get("warm", true)) == bool(flo.get("warm", true)) else 0
	var total := int(round(score)) + variety + local + glow + harmony
	var tiers: Array = data.rating.tiers
	var tier := -1
	for i in tiers.size():
		if total >= int(tiers[i].score) or (i == 0 and str(tiers[i].name) in h.tiers): tier = i   # the first step was lower once: whoever has it keeps it
	var tips := []
	if not tags.has("light"): tips.append("A lamp or two would give the room a warm glow.")
	elif lights < 3: tips.append("Three or more lights make evenings cozier.")
	if not tags.has("plant"): tips.append("A plant brings the porch indoors.")
	if not tags.has("seat"): tips.append("Somewhere to sit makes it feel lived in.")
	if not tags.has("art"): tips.append("Something on the walls: a print, a quilt, a sign.")
	if gville.is_empty(): tips.append("A Greenville piece makes it feel like home.")
	if not tags.has("rug"): tips.append("A rug softens the boards.")
	if harmony == 0: tips.append("Warm walls with warm floors (or cool with cool) look calmer.")
	return {"score": total, "tier": tier, "tier_name": tiers[tier].name if tier >= 0 else "Just moved in",
		"next": tiers[tier + 1] if tier + 1 < tiers.size() else {}, "tips": tips, "parts": {"pieces": int(round(score)), "variety": variety, "greenville": local, "lights": glow, "colours": harmony}}

func _check_rating(announce := true):
	if not has_key(): return
	var h := state()
	var r := rating()
	h.best = maxi(int(h.get("best", 0)), int(r.score))
	var tiers: Array = data.rating.tiers
	var paid := 0
	var newest := ""
	for i in range(0, int(r.tier) + 1):
		var nm := str(tiers[i].name)
		if nm in h.tiers: continue
		h.tiers.append(nm)
		paid += int(tiers[i].bucks)
		newest = nm
	if paid > 0:
		var s := st()
		s.bucks = int(s.get("bucks", 0)) + paid
		if newest == str(tiers[tiers.size() - 1].name): _grant_trophy("trophy_home")
		commit("")
		var stars := 1
		for i in tiers.size():
			if str(tiers[i].name) == newest: stars = i + 1
		if announce: _toasts.push_front(["Home rating", "%s %s" % [newest, "★".repeat(stars)], "+%d Rabbit Bucks for your cozy cottage." % paid])

# --- trophies ------------------------------------------------------------------------------------------------------------
func _trophy_met(t: Dictionary) -> bool:
	var c = main.get("content")
	var sec := get_tree().get_first_node_in_group("secrets")
	var ears := get_tree().get_first_node_in_group("rabbit_ears")
	match str(t.kind):
		"quest": return c != null and c.quest_completed(str(t.id))
		"story": return c != null and c.has_method("story_complete") and c.story_complete()
		"fish":
			var fishing := get_tree().get_first_node_in_group("fishing")
			return fishing != null and fishing.earned(t)
		"ears":
			if ears == null or not ears.has_method("count"): return false
			var total := 14
			if sec and sec.has_method("extras"): total = int(sec.extras().get("ears_total", 14))
			return ears.count() >= (total if int(t.get("n", -1)) < 0 else int(t.n))
		"caches":
			if sec == null or not sec.has_method("collection"): return false
			var rows: Array = sec.collection().filter(func(e): return e.kind == "cache")
			var found := rows.filter(func(e): return e.found).size()
			return found >= (rows.size() if int(t.get("n", -1)) < 0 else int(t.n)) and found > 0
		"race", "overlooks", "mice", "daily":
			if sec == null or not sec.has_method("extras"): return false
			var x: Dictionary = sec.extras()
			match str(t.kind):
				"race": return int(x.get("race_wins", 0)) >= 1
				"overlooks": return int(x.get("overlooks", 0)) >= int(x.get("overlooks_total", 99)) and int(x.get("overlooks_total", 0)) > 0
				"mice": return bool(x.get("mice_prize", false))
				"daily": return int(x.get("daily_streak", 0)) >= int(t.get("n", 7))
	return false

func _check_trophies():
	var h := state()
	for it in data.items:
		if not it.has("trophy") or str(it.id) in h.trophies or str(it.trophy.kind) == "home": continue
		if _trophy_met(it.trophy): _grant_trophy(str(it.id))

func _grant_trophy(id: String):
	var h := state()
	if id in h.trophies: return
	h.trophies.append(id)
	h.owned[id] = maxi(1, int(h.owned.get(id, 0)))
	var where := "in your cottage storage"
	if has_key() and _auto_place(id): where = "on display in your cottage"
	commit("")
	if inside and is_instance_valid(room): rebuild_decor()

# Trophies appear by themselves: the mantel first, then any free table top, then a free wall or floor spot.
func _auto_place(id: String) -> bool:
	if placed_n(id) >= owned_n(id): return false
	var it: Dictionary = items[id]
	var r := {"uid": 0, "id": id, "x": 0, "z": 0, "rot": 0, "on": -1, "wall": -1, "u": 0}
	var tries := []
	if str(it.place) == "wall":
		for w in [1, 0, 2]:
			for u in ROOM.wall_len(w): tries.append({"wall": w, "u": u})
	else:
		for c: Vector2i in ROOM.mantel_cells(): tries.append({"on": MANTEL, "x": c.x, "z": c.y, "rot": 1})
		for s in state().placed:
			if is_surface(s) and s.uid != held_from.get("uid"):
				for c in rec_cells(s): tries.append({"on": int(s.uid), "x": c.x, "z": c.y})
		for j in ROOM.GZ:
			for i in [ROOM.GX - 1, 0]: tries.append({"x": i, "z": j})
	for t in tries:
		var q := r.merged(t, true)
		if can_place(q) == "":
			q.uid = _new_uid()
			state().placed.append(q)
			return true
	return false

# --- map + collection --------------------------------------------------------------------------------------------------
# ui/map_overlay.gd: {pos, label, travel}; {} until the key arrives.
func home_marker() -> Dictionary:
	if not has_key(): return {}
	var d := door_world()
	var t := travel_xz()
	return {"pos": d, "label": "Home", "travel": t, "kind": "home", "hint": STREET}

func collection_tab_title() -> String:
	return "Home"

func collection_sections() -> Array:
	var h := state()
	var r := rating()
	var cottage := {"title": "Your cottage", "text": STREET if has_key() else "A key is waiting: Main St Mike has one after your first pizza shift.", "rows": [
		{"label": "Cottage key", "value": "Yours" if has_key() else "Not yet", "done": has_key(), "hint": "From Main St Mike"},
		{"label": "Home rating", "value": "%s · %d cozy points" % [r.tier_name, r.score], "done": int(r.tier) >= 0, "fill": clampf(float(r.score) / float(data.rating.tiers[-1].score), 0.0, 1.0)},
		{"label": "Pieces placed", "value": str(h.placed.size()), "done": h.placed.size() > 0},
	]}
	var decor := {"title": "Decor", "rows": []}
	for cat in data.categories:
		if cat in ["Trophies", "Keepsakes"]: continue
		var all: Array = data.items.filter(func(it): return it.cat == cat)
		var got: int = all.filter(func(it): return owned_n(str(it.id)) > 0).size()
		decor.rows.append({"label": cat, "value": "%d / %d" % [got, all.size()], "done": got == all.size(), "fill": float(got) / maxf(1.0, all.size())})
	var trophies := {"title": "Trophies", "rows": []}
	for it in data.items:
		if not it.has("trophy"): continue
		var got: bool = str(it.id) in h.trophies
		trophies.rows.append({"label": str(it.name) if got else "???", "value": "On display" if placed_n(str(it.id)) > 0 else ("In storage" if got else ""), "done": got, "hint": str(it.desc)})
	var gifts := {"title": "Keepsakes", "text": "Gifts from Greenville friends. They find their own spot.", "rows": []}
	for it in data.items:
		if it.has("gift"): gifts.rows.append({"label": str(it.name), "value": "On display" if placed_n(str(it.id)) > 0 else "In storage", "done": true, "hint": str(it.desc)})
	return [cottage, decor, trophies, gifts] if not gifts.rows.is_empty() else [cottage, decor, trophies]
