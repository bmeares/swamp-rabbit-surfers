extends Node3D
# b36 HOME: your own cottage to decorate with Rabbit Bucks (Animal Crossing / MySims for Greenville).
# docs/CHECKPOINT-b36-home.md. One node under Main ("Home", groups "home" + "collection_provider"). It owns:
#   the exterior   a fictional little cottage on Pinckney Street in Hampton-Pinckney (b40; b36: Traction Street), on an empty lot
#                  (probed clear of roads, buildings and trees), with a porch, a door and seasonal touches
#   the interior   home/room.gd, a separate room under lifestyle.room (ROOM_Y): the city is suspended while inside
#                  (lifestyle.enter / leave, so every "inside" rule in the game applies, and teleports / the title exit it)
#   the key        a gift from Main St Mike after the first pizza shift (q_mike_pizza), auto-granted on older saves;
#                  SOCIAL can also call get_tree().call_group("home", "grant_key")
#   decor          home/decor.json (53 pieces + 11 trophies), drawn by home/decor_kit.gd; bought here (the Cottage Catalog
#                  by the door) or in Reedy Rides' Home tab; placed on a 0.5 m grid (home/placement.gd)
#   rating         a gentle cosiness score with four tiers that pay Rabbit Bucks once each, the last a trophy
#   map            home_marker() -> {pos, label, travel} for ui/map_overlay.gd (a ⌂ pin + fast travel to the porch)
# State: save.home {key, key_seen, owned {id: n}, placed [rec], next_uid, wall, floor, tiers [], trophies [], best}.
# A placed rec: {uid, id, x, z, rot, on (-1 floor, -2 mantel, else the surface's uid), wall (-1, or 0 back 1 left 2 right), u}.
const DECOR := "res://home/decor.json"
const MAIL := "res://data/content/home_mail.json"   # b40: letters from the cast after story chapters
const KIT = preload("res://home/decor_kit.gd")
const ROOM = preload("res://home/room.gd")
const HOME_ID := "b36_home"
# b40: moved from Traction St (Village of West Greenville, 2.6 km out) to an empty lot on Pinckney Street in the
# Hampton-Pinckney historic district, ~0.7 km from N Main St and ~1.3 km from Falls Park (tools/probe_b40_home_lot.gd
# probed it clear of roads, footprints, house kits, props, lamps and trees, with houses either side).
const SITE := Vector2(-293.66, -1188.22) # the lot centre: 2 m back and 1 m right of the first probe so the porch clears the
# sidewalk and the back-left neighbour's footprint (Pinckney St's sidewalk runs 5.85..7.6 m out along FACE, the street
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
const WALK_END := 5.85                    # b40: the front walk ends at the sidewalk's inner edge (lot local z)
const MAILBOX := Vector3(STEP_X + 1.2, 0.0, 8.1)   # b40: the mailbox on the verge past the sidewalk (lot local)
const MANTEL := -2

var main: Node
var data: Dictionary = {}
var items := {}
var lot_xf := Transform3D.IDENTITY
var exterior: Node3D
var porch_light: OmniLight3D
var ext_glass: StandardMaterial3D
var _season_node: Node3D
var _season := ""
var room: Node3D
var inside := false
var _layer := CanvasLayer.new()
var _fade := ColorRect.new()
var _tick := 0.0
var _busy := false
var placing: Control                     # home/placement.gd while open
var place_cam: Camera3D
var outside_view: Node
var view_controls: RefCounted
var _weather_was := true
var _toasts: Array = []
var nodes := {}                          # uid -> decor Node3D (inside)
# placement state (home/placement.gd drives it)
var cursor := {"wall": -1, "c": Vector2i(9, 7), "u": 0}
var held := {}                           # the rec being moved / placed
var held_from := {}                      # where it came from (cancel puts it back); {} = from storage
var rot := 0
var _ghost: Node3D
var _ghost_id := ""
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

func _ready():
	name = "Home"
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

# --- save ------------------------------------------------------------------------------------------------------------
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
	else:
		main.save = s
		if text != "": main.msg = text
		if not bool(main.get("party_session")):
			FileAccess.open(main.SAVE, FileAccess.WRITE).store_string(JSON.stringify(main.save))

func has_key() -> bool:
	return bool(state().get("key", false))

func owned_n(id: String) -> int:
	return int(state().owned.get(id, 0))

func placed_n(id: String) -> int:
	var n := 0
	for r in state().placed:
		if str(r.id) == id: n += 1
	return n

func stored_n(id: String) -> int:  # the held piece (new or being moved) is in neither list
	return maxi(0, owned_n(id) - placed_n(id) - (1 if not held.is_empty() and str(held.id) == id else 0))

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
	commit("")
	if from == "free_play":
		_toasts.append(["Your cottage", "A little cottage on %s" % STREET_SHORT, "Decorate it any way you like. Look for ⌂ on the map."])
	else:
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

func _new_uid() -> int:
	var h := state()
	var u := int(h.next_uid)
	h.next_uid = u + 1
	return u

# SOCIAL: friendship keepsakes (friend_<npc>_keepsake / _special). Idempotent: one piece per id, placed by itself
# like a trophy. Its look comes from friends.gift_info(id) {name, desc, kind wall|shelf|rug, color}, kept in the save.
func grant_item(id: String):
	var h := state()
	if not h.get("gifts") is Dictionary: h.gifts = {}
	if h.gifts.has(id) and owned_n(id) > 0: return
	var info := {}
	var fr := get_tree().get_first_node_in_group("friends")
	if fr and fr.has_method("gift_info"): info = fr.gift_info(id)
	if info.is_empty(): info = {"id": id, "name": "A keepsake", "desc": "A gift from a friend.", "kind": "shelf", "color": "c8a060"}
	h.gifts[id] = info
	_gift_item(id, info)
	h.owned[id] = maxi(1, int(h.owned.get(id, 0)))
	if has_key(): _auto_place(id)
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
	if not items.has(id): data.items.append(it)
	items[id] = it

func _restore_gifts():
	var g = state().get("gifts")
	if g is Dictionary:
		for id in g:
			if not items.has(id): _gift_item(str(id), g[id])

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
	if placing and is_instance_valid(placing):
		_update_place_visuals()

func _life_inside_mine() -> bool:
	var life = main.get("lifestyle")
	return life != null and life.inside and str(life.current.get("id", "")) == HOME_ID and is_instance_valid(room)

func _slow_tick():
	if main.get("party_session")==true or preload("res://party/input_guard.gd").competition_active(main): return
	if main.get("world_ready") == false and main.get_node_or_null("World") == null: return
	_restore_gifts()
	if not has_key() and _key_due(): grant_key("free_play" if main.free_play() else "mike")
	if has_key() and int(state().get("site", 1)) < SITE_V:  # an older slot loaded after start-up (_ready did the first)
		state().site = SITE_V
		_toasts.append(["Your cottage", "Now on %s" % STREET_SHORT, "Closer to Main Street, in %s. Look for ⌂ on the map." % HOOD])
	_check_trophies()
	_check_mail()
	_exterior_tick()
	if not _toasts.is_empty() and _quiet():
		var t: Array = _toasts.pop_front()
		toast(t[0], t[1], t[2])
		main.msg = "%s · %s" % [t[1], t[2]]
		state().key_seen = true

func _quiet() -> bool:
	if main.get("party_session")==true or preload("res://party/input_guard.gd").competition_active(main): return false
	if main.me() == null or main.begin_pending or main.travel_pending: return false
	if main.menus and main.menus.title_ui != null: return false
	if main.cutscenes and main.cutscenes.active(): return false
	var c = main.get("content")
	if c and is_instance_valid(c.get("mission_complete")) and c.mission_complete.has_method("active") and c.mission_complete.active(): return false
	var life = main.get("lifestyle")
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
	beacon.text = "⌂\nYour cottage"
	beacon.position = Vector3(0, 9.0, 0)
	beacon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	beacon.font_size = 64
	beacon.pixel_size = 0.025
	beacon.modulate = Color("8de5cf")
	beacon.outline_size = 12
	beacon.no_depth_test = false
	beacon.visibility_range_end = 650.0
	exterior.add_child(beacon)
	preload("res://explore/glint.gd").beam(exterior, Vector3(0, 5.4, -1.0), Color("8de5cf"), 18.0, 650.0)
	var k := KIT.new()
	var siding := Color("efdc9c")      # butter-yellow lap siding
	var trim := Color("f4f1e8")
	var brick := Color("94503a")
	var roof := Color("6d777c")        # a standing-seam metal roof, as many mill houses wear
	var body_top := FL + 2.9
	# brick piers and dark lattice skirting
	for x in [-3.9, -1.3, 1.3, 3.9]:
		for z in [-4.4, -1.0, 2.4]: k.box(Vector3(x, FL * 0.5, z), Vector3(0.36, FL, 0.36), brick)
	for side in [[Vector3(0, FL * 0.5, 2.42), Vector3(7.8, FL - 0.06, 0.03)], [Vector3(0, FL * 0.5, -4.42), Vector3(7.8, FL - 0.06, 0.03)], [Vector3(3.92, FL * 0.5, -1.0), Vector3(0.03, FL - 0.06, 6.8)], [Vector3(-3.92, FL * 0.5, -1.0), Vector3(0.03, FL - 0.06, 6.8)]]:
		k.box(side[0], side[1], Color("2f4a3a"))
	# the house body with lap siding lines
	k.box(Vector3(0, FL + 1.45, -1.0), Vector3(8.0, 2.9, 7.0), siding)
	for i in 14:
		var y := FL + 0.12 + i * 0.205
		k.box(Vector3(0, y, 2.505), Vector3(8.0, 0.025, 0.012), siding.darkened(0.12))
		k.box(Vector3(0, y, -4.505), Vector3(8.0, 0.025, 0.012), siding.darkened(0.12))
		k.box(Vector3(4.005, y, -1.0), Vector3(0.012, 0.025, 7.0), siding.darkened(0.12))
		k.box(Vector3(-4.005, y, -1.0), Vector3(0.012, 0.025, 7.0), siding.darkened(0.12))
	for c in [Vector3(4.0, 0, 2.5), Vector3(-4.0, 0, 2.5), Vector3(4.0, 0, -4.5), Vector3(-4.0, 0, -4.5)]:
		k.box(c + Vector3(0, FL + 1.45, 0), Vector3(0.14, 2.9, 0.14), trim)  # corner boards
	k.box(Vector3(0, FL + 0.04, -1.0), Vector3(8.1, 0.08, 7.1), trim)
	k.box(Vector3(0, body_top - 0.08, -1.0), Vector3(8.12, 0.16, 7.12), trim)
	# a side-gable roof: two pitched planes, gable ends, a ridge cap and seams
	var pitch := atan2(1.5, 3.5)
	var run := 4.25
	for s in [-1, 1]:
		var b := Basis(Vector3.RIGHT, s * pitch)
		var c := Vector3(0, body_top + 0.665, -1.0 + s * 1.95)
		k.box(c + Vector3(0, 0.06, 0), Vector3(8.9, 0.1, run), roof, 3, b)
		for i in 18: k.box(c + b * Vector3(-4.3 + i * 0.5, 0.13, 0), Vector3(0.035, 0.04, run), roof.lightened(0.12), 3, b)
	k.box(Vector3(0, body_top + 1.55, -1.0), Vector3(8.95, 0.12, 0.3), roof.darkened(0.15), 3)
	for sx in [-1, 1]:
		var x: float = sx * 4.0
		if sx > 0: k._tri(0, Vector3(x + 0.01, body_top, 2.5), Vector3(x + 0.01, body_top, -4.5), Vector3(x + 0.01, body_top + 1.5, -1.0), siding)
		else: k._tri(0, Vector3(x - 0.01, body_top, -4.5), Vector3(x - 0.01, body_top, 2.5), Vector3(x - 0.01, body_top + 1.5, -1.0), siding)
		k.box(Vector3(x + sx * 0.03, body_top + 0.85, -1.0), Vector3(0.05, 0.42, 0.36), Color("3a4f42"))  # a gable vent
	# the chimney (left side), the front windows with shutters, the door
	k.box(Vector3(-3.4, body_top + 0.6, -1.6), Vector3(0.7, 3.6, 0.7), brick)
	k.box(Vector3(-3.4, body_top + 2.45, -1.6), Vector3(0.82, 0.12, 0.82), brick.darkened(0.2))
	var glass := []
	for wx in [-2.0, 0.3]:
		k.box(Vector3(wx, FL + 1.5, 2.52), Vector3(1.0, 1.5, 0.05), trim)
		glass.append([Vector3(wx, FL + 1.5, 2.55), Vector2(0.84, 1.34)])
		k.box(Vector3(wx, FL + 1.5, 2.57), Vector3(0.04, 1.34, 0.02), trim)
		k.box(Vector3(wx, FL + 1.5, 2.57), Vector3(0.84, 0.04, 0.02), trim)
		for sx in [-1, 1]: k.box(Vector3(wx + sx * 0.66, FL + 1.5, 2.55), Vector3(0.32, 1.5, 0.04), Color("2f5a46"))
		k.box(Vector3(wx, FL + 0.72, 2.6), Vector3(1.1, 0.06, 0.16), trim)
	for wz in [-3.0, 0.4]:
		for sx in [-1, 1]:
			k.box(Vector3(sx * 4.02, FL + 1.5, wz), Vector3(0.05, 1.5, 1.0), trim)
			glass.append([Vector3(sx * 4.05, FL + 1.5, wz), Vector2(0.84, 1.34), sx])
	k.box(Vector3(DOOR_LOCAL.x, FL + 1.08, 2.52), Vector3(1.1, 2.2, 0.06), trim)
	k.box(Vector3(DOOR_LOCAL.x, FL + 1.04, 2.56), Vector3(0.92, 2.08, 0.05), Color("5d7f6a"))  # a green door
	for py in [0.55, 1.5]:
		for px in [-0.22, 0.22]: k.box(Vector3(DOOR_LOCAL.x + px, FL + py, 2.59), Vector3(0.3, 0.62, 0.02), Color("6c8f79"))
	k.ball(Vector3(DOOR_LOCAL.x - 0.34, FL + 1.0, 2.6), 0.035, Color("c9a14a"), 3)
	# the front porch: deck, steps, posts, rails, a shed roof with a haint-blue ceiling, a porch light
	k.box(Vector3(0, FL - 0.06, 3.55), Vector3(6.4, 0.12, 2.1), Color("8f9590"))
	for i in 12: k.box(Vector3(-3.2 + i * 0.55 + 0.27, FL + 0.001, 3.55), Vector3(0.01, 0.002, 2.1), Color("7e847f"))
	k.box(Vector3(0, FL * 0.5 - 0.06, 3.55), Vector3(6.3, FL - 0.12, 2.0), Color("3c4a40"))
	for st_i in 2:
		var top := FL - 0.2 * (st_i + 1)
		k.box(Vector3(STEP_X, top - 0.1, 4.78 + st_i * 0.34), Vector3(1.7, 0.2, 0.34 + 0.02), Color("8f9590").darkened(0.05 * st_i))
	for px in [-3.05, -1.0, 1.0, 3.05]:
		k.box(Vector3(px, FL + 1.25, 4.5), Vector3(0.16, 2.5, 0.16), trim)
	for seg in [[-2.03, 1.9], [2.03, 1.9]]:
		if absf(seg[0] - STEP_X) < 1.0: continue
		k.box(Vector3(seg[0], FL + 0.85, 4.5), Vector3(seg[1], 0.07, 0.07), trim)
		k.box(Vector3(seg[0], FL + 0.1, 4.5), Vector3(seg[1], 0.05, 0.05), trim)
		for i in 12: k.box(Vector3(seg[0] - seg[1] * 0.5 + 0.08 + i * (seg[1] - 0.16) / 11.0, FL + 0.47, 4.5), Vector3(0.04, 0.72, 0.04), trim)
	for sz in [-1, 1]:
		k.box(Vector3(sz * 3.05, FL + 0.85, 3.5), Vector3(0.07, 0.07, 1.9), trim)
		for i in 10: k.box(Vector3(sz * 3.05, FL + 0.47, 2.7 + i * 0.18), Vector3(0.04, 0.72, 0.04), trim)
	var pr := Basis(Vector3.RIGHT, 0.17)
	k.box(Vector3(0, FL + 2.62, 3.6), Vector3(6.8, 0.08, 2.4), roof, 3, pr)
	k.box(Vector3(0, FL + 2.54, 3.6), Vector3(6.6, 0.02, 2.3), Color("a9d3d6"), 0, pr)      # haint blue
	k.box(Vector3(0, FL + 2.42, 4.55), Vector3(6.5, 0.18, 0.1), trim)
	k.box(Vector3(DOOR_LOCAL.x + 0.75, FL + 1.85, 2.56), Vector3(0.14, 0.24, 0.1), Color("2a2a2a"), 3)
	k.box(Vector3(DOOR_LOCAL.x + 0.75, FL + 1.83, 2.62), Vector3(0.1, 0.16, 0.04), Color(1.0, 0.85, 0.55), 1)
	# the yard: a walk to the street, a mailbox, boxwoods and an azalea bed, a clothesline post out back
	var walk := Color("c9c3b6")
	# b40: a straight walk from the steps to the sidewalk, each slab on its own ground height (the lot sits at its high point)
	var z0 := 5.1
	while z0 < WALK_END - 0.05:
		var z1 := minf(z0 + 0.6, WALK_END)
		var gy := _local_ground(STEP_X, (z0 + z1) * 0.5)
		k.box(Vector3(STEP_X, gy + 0.02, (z0 + z1) * 0.5), Vector3(1.1, 0.08, z1 - z0 - 0.02), walk)
		z0 = z1
	var my := _local_ground(MAILBOX.x, MAILBOX.z)
	k.box(Vector3(MAILBOX.x, my + 0.55, MAILBOX.z), Vector3(0.09, 1.1, 0.09), Color("6a4a30"))
	k.box(Vector3(MAILBOX.x, my + 1.15, MAILBOX.z), Vector3(0.22, 0.22, 0.46), Color("2f4a5a"), 3)
	for bx in [-3.4, -2.4, -1.4, -0.4, 3.45]:
		if absf(bx - STEP_X) < 1.0: continue
		k.ball(Vector3(bx, 0.32, 4.95), 0.42, Color("3f6b39"), 0, Vector3(1.1, 0.8, 0.9))
	for sx in [-1, 1]:
		k.box(Vector3(sx * 2.2, 1.0, -5.8), Vector3(0.08, 2.0, 0.08), Color("8a8a8a"), 3)
		k.box(Vector3(sx * 2.2, 1.95, -5.8), Vector3(0.7, 0.05, 0.05), Color("8a8a8a"), 3)
	for i in 3: k.box(Vector3(-0.8 + i * 0.8, 1.6, -5.8), Vector3(0.5, 0.6, 0.01), [Color("f2efe6"), Color("c75b4a"), Color("6f9fb8")][i])
	var house: Node3D = k.finish()
	house.name = "House"
	var fk := KIT.new()   # b40: the mailbox flag, up while a letter waits
	fk.box(Vector3(0, 0.07, 0), Vector3(0.02, 0.14, 0.05), Color("c43a2a"))
	_mail_flag = fk.finish()
	_mail_flag.name = "MailFlag"
	_mail_flag.position = Vector3(MAILBOX.x + 0.13, my + 1.18, MAILBOX.z - 0.08)
	exterior.add_child(_mail_flag)
	_update_flag()
	exterior.add_child(house)
	for c in house.find_children("*", "GeometryInstance3D", true, false):
		c.visibility_range_end = 420.0
	# window glass: its own material, warm at night
	ext_glass = StandardMaterial3D.new()
	ext_glass.albedo_color = Color("3d5260")
	ext_glass.roughness = 0.12
	ext_glass.metallic_specular = 0.8
	ext_glass.emission_enabled = true
	ext_glass.emission = Color("ffcf8a")
	ext_glass.emission_energy_multiplier = 0.0
	for g in glass:
		var q := QuadMesh.new()
		q.size = g[1]
		var m := MeshInstance3D.new()
		m.mesh = q
		m.material_override = ext_glass
		m.position = g[0]
		if g.size() > 2: m.rotation.y = PI * 0.5 * float(g[2])
		m.visibility_range_end = 420.0
		exterior.add_child(m)
	# porch furniture from the catalog's own kit: two rockers and a hanging fern
	for rx in [-2.3, -0.9]:
		var r: Node3D = KIT.build(items.porch_rocker)
		r.position = Vector3(rx, FL, 3.7)
		r.rotation.y = 0.15 * rx
		exterior.add_child(r)
	var fern: Node3D = KIT.build(items.fern)
	fern.position = Vector3(-3.0, FL + 1.55, 4.3)
	fern.scale = Vector3.ONE * 0.8
	exterior.add_child(fern)
	porch_light = OmniLight3D.new()
	porch_light.position = Vector3(DOOR_LOCAL.x + 0.75, FL + 1.75, 2.9)
	porch_light.omni_range = 6.0
	porch_light.light_color = Color("ffd59a")
	porch_light.light_energy = 0.0
	porch_light.visible = false
	exterior.add_child(porch_light)
	_colliders()
	_season = ""
	_exterior_tick()

func _colliders():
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
	ext_glass.emission_energy_multiplier = 1.4 * night if has_key() else 0.0
	ext_glass.albedo_color = Color("3d5260").lerp(Color("6a5638"), night if has_key() else 0.0)
	var s := str(main.env.season)
	if s != _season:
		_season = s
		if is_instance_valid(_season_node): _season_node.queue_free()
		var k := KIT.new()
		match s:
			"fall":
				for p in [Vector3(STEP_X - 1.0, 0.14, 4.9), Vector3(STEP_X + 1.0, 0.14, 4.95), Vector3(STEP_X + 0.55, FL + 0.14, 4.3)]:
					k.ball(p, 0.16, Color("dc7a2a"), 0, Vector3(1.2, 0.85, 1.2), 8, 4)
					k.box(p + Vector3(0, 0.14, 0), Vector3(0.03, 0.08, 0.03), Color("5a4a2a"))
				k.ball(Vector3(-2.6, FL + 0.12, 4.2), 0.2, Color("c9a03a"), 0, Vector3(1.0, 0.8, 1.0))
			"winter":
				for i in 10:
					var a := TAU * i / 10.0
					k.ball(Vector3(DOOR_LOCAL.x + cos(a) * 0.24, FL + 1.5 + sin(a) * 0.24, 2.62), 0.08, Color("2f5a33"))
				k.ball(Vector3(DOOR_LOCAL.x, FL + 1.27, 2.66), 0.05, Color("c43a2a"))
			_:
				for i in 9:
					var x := -3.6 + i * 0.33
					k.ball(Vector3(x, 0.55, 4.85 + 0.12 * (i % 2)), 0.08, [Color("e47aa8"), Color("f2f0f0"), Color("e05a7a")][i % 3])
		_season_node = k.finish()
		_season_node.name = "Seasonal"
		exterior.add_child(_season_node)

# --- prompts and Use (main.gd calls these; see the main.gd hooks in the checkpoint) ------------------------------------
# b40: the same door zone as every other enterable building (content/lifestyle.gd DOOR_DEPTH / DOOR_HALF): on the porch,
# up to 1.5 m out from the door and 1.3 m either side of it.
func near_door(p: Node3D) -> bool:
	if p == null or not is_instance_valid(exterior): return false
	var l := lot_xf.affine_inverse() * p.global_position
	var out := l.z - DOOR_LOCAL.z
	return out >= -0.5 and out <= 1.5 and absf(l.x - DOOR_LOCAL.x) <= 1.3 and absf(l.y - DOOR_LOCAL.y) < 1.4

func _local(p: Node3D) -> Vector3:
	return room.to_local(p.global_position) if is_instance_valid(room) else Vector3.INF

func near_exit(p: Node3D) -> bool:
	var l := _local(p)
	return l.is_finite() and Vector2(l.x - ROOM.DOOR.x, l.z - ROOM.DOOR.z).length() < 1.25

func near_catalog(p: Node3D) -> bool:
	var l := _local(p)
	return l.is_finite() and Vector2(l.x - ROOM.CATALOG.x, l.z - ROOM.CATALOG.z).length() < 1.3

func prompt(p: Node3D) -> String:
	if p == null or _busy or placing: return ""
	if inside and _life_inside_mine():
		if near_exit(p): return "F: Step out onto the porch"
		if near_catalog(p): return "F: Browse the Cottage Catalog"
		return "F: Decorate your cottage"
	if p.get("mode") == "walk" and near_mailbox(p):
		var n := unread_n()
		if n > 0: return "F: Check the mailbox · %d new letter%s" % [n, "" if n == 1 else "s"]
		if not delivered().is_empty(): return "F: Read your letters"
	if p.get("mode") != "walk" or not near_door(p): return ""
	return "F: Go inside your cottage" if has_key() else "A little cottage · locked"

func use(p: Node3D) -> bool:
	if p == null or _busy or placing: return false
	if inside and _life_inside_mine():
		if near_exit(p): leave_home()
		elif near_catalog(p): open_catalog()
		else: begin_placement()
		return true
	if p.get("mode") == "walk" and near_mailbox(p):
		if delivered().is_empty(): main.msg = "The mailbox is empty. Friends write when there's news."
		else: open_catalog("Mail")
		return true
	if p.get("mode") != "walk" or not near_door(p): return false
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
	if life == null or p == null or _busy or not has_key(): return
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
	p.global_basis = Basis.looking_at(Vector3(0, 0, -1), Vector3.UP)
	p.velocity = Vector3.ZERO
	if p.get("cam"):
		p.cam.global_position = p.global_position + Vector3(0, 2.0, 2.4)
		p.cam.look_at(p.global_position + Vector3.UP * 1.0)
	if "_cam_fresh" in p: p._cam_fresh = true
	outside_view = preload("res://home/outside_view.gd").new()
	add_child(outside_view)
	outside_view.setup(main, room, lot_xf)
	var w := get_node_or_null("/root/Weather")
	if w and w.get("rig"):
		_weather_was = w.rig.visible
		w.rig.visible = false
	main.msg = "Home sweet home · F to decorate, or browse the Cottage Catalog by the door"
	if not instant: await _fade_to(0.0, 0.45)
	_busy = false

func leave_home(instant := false):
	var life = main.get("lifestyle")
	if life == null or _busy: return
	_busy = true
	if placing: end_placement()
	if not instant: await _fade_to(1.0, 0.3)
	_close_outside_view()
	if life.inside: life.leave()
	_on_left()
	main.msg = "Back on the porch."
	if not instant: await _fade_to(0.0, 0.45)
	_busy = false

func _on_left():
	_close_outside_view()
	if placing: end_placement()
	inside = false
	if is_instance_valid(exterior): exterior.visible = true
	room = null
	nodes.clear()
	var w := get_node_or_null("/root/Weather")
	if w and w.get("rig"): w.rig.visible = _weather_was
	if not is_instance_valid(exterior): _build_exterior()
	_check_rating()

func _close_outside_view():
	if is_instance_valid(outside_view): outside_view.close()
	outside_view = null

# --- decor ---------------------------------------------------------------------------------------------------------------
func _pal(list_key: String, id: String) -> Dictionary:
	for e in data[list_key]:
		if e.id == id: return e
	return data[list_key][0]

func _apply_colors():
	if not is_instance_valid(room): return
	var h := state()
	room.apply_colors(Color(_pal("walls", str(h.wall)).color), Color(_pal("floors", str(h.floor)).color))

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
	if wall_id != "": h.wall = wall_id
	if floor_id != "": h.floor = floor_id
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
			if u0 < int(o.u) + int(oi.w) and int(o.u) < u0 + width: return "Something already hangs there."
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
				if c in cells: return "Something's already there."
		return ""
	for c in cells:
		if fixed.has(c): return "Keep clear of %s." % fixed[c]
	for o in placed:
		var op := str(items.get(str(o.id), {}).get("place", ""))
		if op in ["rug", "wall"] or int(o.get("on", -1)) != -1: continue
		for c in rec_cells(o):
			if c in cells: return "Something's in the way."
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
	for c in room.decor_root.get_children(): c.free()
	nodes.clear()
	var lights := []
	for r in state().placed:
		var it: Dictionary = items.get(str(r.id), {})
		if it.is_empty(): continue
		var n: Node3D = KIT.build(it)
		n.transform = rec_xf(r)
		room.decor_root.add_child(n)
		nodes[int(r.uid)] = n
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
		m[str(l.id)] = {"read": false, "n": m.size() + 1}
		var g := str(l.get("gift", ""))
		if items.has(g): h.owned[g] = int(h.owned.get(g, 0)) + 1
		got.append(l)
	if got.is_empty(): return
	commit("")
	if got.size() == 1:
		_toasts.append(["Mail at your cottage", "A letter from %s" % got[0].from_name, "It's waiting in the mailbox, with a little something."])
	else:
		_toasts.append(["Mail at your cottage", "%d letters from friends" % got.size(), "They're waiting in the mailbox, with a few little somethings."])
	_update_flag()
	if inside: _refresh_memories()

func read_letter(id: String):
	var m := mail()
	if m.has(id) and not bool(m[id].get("read", false)):
		m[id].read = true
		commit("")
		_update_flag()

func _update_flag():
	if is_instance_valid(_mail_flag): _mail_flag.rotation.z = 0.0 if unread_n() > 0 else -PI * 0.5

func near_mailbox(p: Node3D) -> bool:
	if p == null or not is_instance_valid(exterior) or not has_key(): return false
	var l := lot_xf.affine_inverse() * p.global_position
	return Vector2(l.x - MAILBOX.x, l.z - MAILBOX.z).length() < 1.6 and absf(l.y) < 2.5 + FL

# The memory board's cards: letters' postcards (newest first), then your own newest postcards from photo mode.
func memory_cards() -> Array:
	var out: Array = []
	for l in delivered():
		var cd: Dictionary = l.get("card", {})
		out.append({"kind": str(cd.get("kind", "falls")), "color": str(cd.get("color", "c43a2a")), "id": str(l.id)})
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	if ex and ex.has_method("journal"):
		var pc: Array = ex.journal().get("postcards", [])
		for i in range(pc.size() - 1, -1, -1):
			if out.size() >= 8: break
			var m = pc[i]
			if not m is Dictionary: continue
			var path := str(m.get("thumb", m.get("file", "")))
			if not _thumbs.has(path):
				_thumbs[path] = preload("res://ui/postcards.gd")._texture(m)
			out.append({"texture": _thumbs[path], "color": "f2b830", "id": path})
	return out.slice(0, 8)

func _refresh_memories():
	if not (inside and is_instance_valid(room)) or not room.has_method("set_memories"): return
	var cards := memory_cards()
	var sig := ",".join(cards.map(func(c): return str(c.id)))
	if sig == _mem_sig and room.memory_root and room.memory_root.get_child_count() > 0: return
	_mem_sig = sig
	room.set_memories(cards)

# b40 HOME: lamp-lit nights. By day the lamps are a soft accent; after dark they carry the room with the fire.
func _lamp_tune():
	if not is_instance_valid(room): return
	var nk: float = room.night_k if ROOM.LOOK_B40 else 0.0
	for l in _lamps:
		if not is_instance_valid(l): continue
		l.light_energy = lerpf(0.75, 1.35, nk)
		l.omni_range = lerpf(3.4, 4.6, nk)
		l.light_color = Color("ffcf8f").lerp(Color("ffb468"), nk * 0.6)

# --- placement (home/placement.gd is the b48 editor: drawer, legend and input; the 3D cursor, ghost and camera live here) --------------------
func begin_placement(item_id := ""):
	if not (inside and _life_inside_mine()) or placing: return
	var life = main.lifestyle
	life.close_panel()
	var p: Node3D = main.me()
	if p: p.parked = true
	place_cam = Camera3D.new()
	place_cam.name = "PlaceCam"
	place_cam.fov = 48.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1c2622")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff3e0")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	place_cam.environment = env
	room.add_child(place_cam)
	view_turn = 0
	view_controls = preload("res://home/inspect_camera.gd").new()
	view_controls.setup(place_cam, Vector3(0, 0.2, -0.4), Vector3(0, 7.4, 8.4), true)
	place_cam.make_current()
	room.show_front(false)
	_make_place_visuals()
	held = {}
	held_from = {}
	rot = 0
	cursor = {"wall": -1, "c": Vector2i(9, 7), "u": 0}
	if item_id != "" and stored_n(item_id) > 0: hold_new(item_id)   # b48: before the editor builds, so it opens holding it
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

func end_placement():
	if placing == null: return
	var pl := placing
	placing = null
	if not held.is_empty(): cancel()
	if is_instance_valid(pl) and not pl.is_queued_for_deletion():
		var life = main.get("lifestyle")
		if life and life.panel == pl: life.panel = null
		pl.queue_free()
	if is_instance_valid(place_cam): place_cam.queue_free()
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
		if p.get("cam"): p.cam.make_current()
		if is_instance_valid(room) and _player_blocked(p): p.global_position = room.to_global(ROOM.SPAWN)
	_check_rating(true)
	commit("")

func _player_blocked(p: Node3D) -> bool:
	var l := room.to_local(p.global_position)
	var c := ROOM.cell_of(l)
	for r in state().placed:
		if str(items.get(str(r.id), {}).get("place", "")) in ["floor"] and c in rec_cells(r): return true
	return false

func _make_place_visuals():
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
	_ghost_mat.albedo_color = Color(1, 1, 1, 0.72)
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
	var placed: Array = state().placed
	if int(cursor.wall) >= 0:
		var w := int(cursor.wall)
		var best := {}
		for r in placed:
			if int(r.get("wall", -1)) != w: continue
			var it: Dictionary = items[str(r.id)]
			if int(cursor.u) >= int(r.u) and int(cursor.u) < int(r.u) + int(it.w):
				if best.is_empty() or str(it.get("band", "mid")) == "mid": best = r
		return best
	var c: Vector2i = cursor.c
	for r in placed:
		if int(r.get("on", -1)) != -1 and c in rec_cells(r): return r
	for r in placed:
		if int(r.get("wall", -1)) < 0 and int(r.get("on", -1)) == -1 and str(items[str(r.id)].place) != "rug" and c in rec_cells(r): return r
	for r in placed:
		if str(items[str(r.id)].place) == "rug" and c in rec_cells(r): return r
	return {}

func hold_new(id: String) -> bool:
	if stored_n(id) <= 0: return false
	if not held.is_empty(): cancel()
	held = {"uid": 0, "id": id, "x": 0, "z": 0, "rot": 0, "on": -1, "wall": -1, "u": 0}
	held_from = {}
	rot = 0
	last_reason = ""
	return true

# A / click / Enter: pick up what's under the cursor, or put the held item down.
func primary() -> bool:
	if held.is_empty():
		var r := hovered()
		if r.is_empty():
			last_reason = "Nothing here. Pick something from storage (◀ ▶)."
			return false
		if is_surface(r):
			for o in state().placed:
				if int(o.get("on", -1)) == int(r.uid):
					last_reason = "Clear the top of the %s first." % str(items[str(r.id)].name).to_lower()
					return false
		state().placed.erase(r)
		held = r.duplicate()
		held_from = r.duplicate()
		rot = int(r.rot)
		rebuild_decor()
		last_reason = ""
		return true
	var c := candidate()
	var why := can_place(c, int(held.get("uid", -1)))
	if why != "":
		last_reason = why
		return false
	if int(c.uid) <= 0: c.uid = _new_uid()
	state().placed.append(c)
	var id := str(c.id)
	held = {}
	held_from = {}
	rebuild_decor()
	commit("")
	last_reason = ""
	if stored_n(id) > 0: hold_new(id)  # placing several of the same piece in a row
	return true

func rotate_held(step := 1):
	if held.is_empty():
		var r := hovered()
		if r.is_empty() or int(r.get("wall", -1)) >= 0: return
		var t := r.duplicate()
		t.rot = posmod(int(t.rot) + step, 4)
		if can_place(t, int(r.uid)) == "":
			r.rot = t.rot
			rebuild_decor()
			commit("")
		else: last_reason = "No room to turn it here."
		return
	rot = posmod(rot + step, 4)

# Put the held (or hovered) piece back into storage.
func store() -> bool:
	if not held.is_empty():
		held = {}
		held_from = {}
		rebuild_decor()
		commit("")
		return true
	var r := hovered()
	if r.is_empty(): return false
	if is_surface(r):
		for o in state().placed:
			if int(o.get("on", -1)) == int(r.uid):
				last_reason = "Clear the top first."
				return false
	state().placed.erase(r)
	rebuild_decor()
	commit("")
	return true

# Esc / B while holding: put it back where it was (or back into storage).
func cancel() -> bool:
	if held.is_empty(): return false
	if not held_from.is_empty(): state().placed.append(held_from)
	held = {}
	held_from = {}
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
	var w := int(cursor.wall)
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

# Mouse / touch: the floor, a surface top or a wall under the screen point.
func cursor_from_screen(pos: Vector2) -> bool:
	if not is_instance_valid(place_cam): return false
	var o := room.to_local(place_cam.project_ray_origin(pos))
	var dir := room.global_basis.inverse() * place_cam.project_ray_normal(pos)
	var best := INF
	var out := {}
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
		if absf(den) < 1e-4: continue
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
	var c := candidate()
	var box_size := Vector3(ROOM.CELL, 0.02, ROOM.CELL)
	var box_xf := Transform3D()
	var ok := true
	if c.is_empty():
		var hv := hovered()
		if int(cursor.wall) >= 0:
			var w := int(cursor.wall)
			var tmp := {"id": "mirror", "wall": w, "u": int(cursor.u)}
			var xf := rec_xf(tmp)
			box_xf = Transform3D(xf.basis, xf.origin + xf.basis * Vector3(-0.5 + ROOM.CELL * 0.5, 0, 0.02))
			box_size = Vector3(ROOM.CELL, 0.8, 0.02)
		else:
			box_xf = Transform3D(Basis(), ROOM.cell_center(cursor.c) + Vector3(0, 0.02, 0))
		ok = not hv.is_empty()
		_hl.material_override = _hl_ok if ok else _hl_bad
		_hl.material_override.albedo_color.a = 0.38 if ok else 0.18
		if _ghost: _ghost.visible = false
	else:
		var it: Dictionary = items[str(c.id)]
		ok = can_place(c, int(held.get("uid", -1))) == ""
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
				if m is MeshInstance3D: m.material_override = _ghost_mat
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			room.add_child(_ghost)
		_ghost.visible = true
		_ghost.transform = xf * Transform3D(Basis(), Vector3(0, 0.03 if int(c.wall) < 0 else 0.0, 0.02 if int(c.wall) >= 0 else 0.0))
		_ghost_mat.albedo_color = Color(1, 1, 1, 0.78) if ok else Color(1.0, 0.55, 0.5, 0.6)
		_hl.material_override = _hl_ok if ok else _hl_bad
		_hl.material_override.albedo_color.a = 0.38 if ok else 0.42
	(_hl.mesh as BoxMesh).size = box_size
	_hl.transform = box_xf

func status() -> Dictionary:
	var c := candidate()
	var hv := hovered()
	var out := {"held": "", "hover": "", "reason": last_reason, "ok": true, "storage": storage().size()}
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

func buy(id: String) -> String:
	var it: Dictionary = items.get(id, {})
	if it.is_empty() or it.has("trophy") or it.has("gift"): return "That isn't for sale."
	if not has_key(): return lock_reason()
	var s := st()
	var price := int(it.price)
	var free: bool = main.free_play()
	if not free and int(s.get("bucks", 0)) < price: return "Save up %d Rabbit Bucks for the %s." % [price, str(it.name).to_lower()]
	if not free: s.bucks = int(s.get("bucks", 0)) - price
	var h := state()
	h.owned[id] = int(h.owned.get(id, 0)) + 1
	commit("%s · delivered to your cottage storage." % it.name)
	return ""

func open_catalog(tab := ""):
	var life = main.get("lifestyle")
	if life == null: return
	life.close_panel()
	var cp: Control = load("res://home/catalog_panel.gd").new()
	cp.home = self
	if tab != "": cp.tab = tab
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
		if total >= int(tiers[i].score): tier = i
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
		commit("Home rating: %s · +%d Rabbit Bucks" % [newest, paid])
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
	if main.get("party_session")==true: return
	var party=main.get_node_or_null("Party")
	if party and party.engaged(): return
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
	if has_key() and _auto_place(id): where = "on show in your cottage"
	commit("")
	_toasts.append(["New trophy", str(items[id].name), "%s · %s" % [str(items[id].desc), where[0].to_upper() + where.substr(1) + "."]])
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
			if is_surface(s):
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
		trophies.rows.append({"label": str(it.name) if got else "???", "value": "On show" if placed_n(str(it.id)) > 0 else ("In storage" if got else ""), "done": got, "hint": str(it.desc)})
	var gifts := {"title": "Keepsakes", "text": "Gifts from Greenville friends, on show by themselves.", "rows": []}
	for it in data.items:
		if it.has("gift"): gifts.rows.append({"label": str(it.name), "value": "On show" if placed_n(str(it.id)) > 0 else "In storage", "done": true, "hint": str(it.desc)})
	return [cottage, decor, trophies, gifts] if not gifts.rows.is_empty() else [cottage, decor, trophies]
