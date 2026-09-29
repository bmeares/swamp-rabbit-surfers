# v2 content from res://data/content/*.json (docs/CONTENT.md, copied there by tools/osm/osm_to_world.py) and
# res://data/places.json (Godot x/z for everything with lat/lon): NPCs + dialogue, quests + log (J),
# restaurants, hammocks, Greenlink buses, BCycle, seats (sit and watch: interact/sit.gd); photo mode is
# ui/photo_mode.gd (toggle_photo stays as its compat entry).
# ponytail: runs on the peer that is also the server (offline / host) and edits main.econ for that peer;
# remote clients get none of this until v2 multiplayer is revived (DESIGN.md: single-player first).
extends Node3D
const FOCUS = preload("res://world/focus.gd")
var _ground_diag_count := 0

func _ground_diagnostic(stage: String, at: Vector2, drawn: Vector3, terrain_y: float) -> void:
	if "--profile-ground" not in OS.get_cmdline_user_args() or _ground_diag_count >= 64:
		return
	_ground_diag_count += 1
	var camera := get_viewport().get_camera_3d()
	var t3d: Node3D = main.get_node("World").terrain.t3d
	var collision = t3d.get_collision() if t3d else null
	print("NPC_GROUND_NONFINITE stage=%s xz=%s drawn=%s terrain_y=%s inside_focus=%s camera=%s collision_radius=%s collision_shape_size=%s" % [
		stage, at, drawn, terrain_y, FOCUS.contains(at), camera.global_position if camera else Vector3.INF,
		collision.get_radius() if collision else -1, collision.get_shape_size() if collision else -1])

const WANDER = {"srt_downtown": "falls_park", "downtown": "main_street", "reedy_river": "falls_park",
	"srt_north": "trailblazer_park", "srt_furman": "furman_bell_tower", "west_end": "fluor_field",
	"mill_villages": "judson_mill", "east_side": "cultural_corridor", "village_of_west_greenville": "brandon_mill",
	"greenlink_routes": "hughes_main_library"}  # wander:<area> -> anchor landmark (ponytail: no area polygons yet)
const NPC_MESH = "res://assets/v2/npc/%s.glb"
const NPC_SHADER = preload("res://content/npc_tint.gdshader")
const TALK_R = 3.0
const USE_R = 6.0
const BUFF_S = 180.0      # restaurant buffs last 3 game minutes (coordinator; data "minutes" not used yet)
const RENTAL_S = 300.0    # BCycle rental
const BUS_V = 10.0
const BUS_PAUSE = 10.0  # build 3: long enough to walk up to a stopping bus and press E (was 5 s)
const BUS_HALF = Vector2(1.3, 6.05)  # footprint half width / half length (greenlink_bus.glb: 2.55 x 12 m, origin in the middle)
const BUS_BOARD_R = 4.5  # m from the bus's footprint edge: beside it is close enough to board
const RING_R = 6.0
const VISITS = {  # landmark id -> [marker empty, bucks, message, repeat message]
	"childrens_museum_upstate": ["entrance", 25, "Visited the Children's Museum of the Upstate!", "Come back tomorrow for another visit."],
	"upcountry_history_museum": ["entrance", 25, "Visited the Upcountry History Museum!", "Come back tomorrow for another visit."],
	"greenville_county_museum_of_art": ["entrance", 25, "Visited the Greenville County Museum of Art!", "Come back tomorrow for another visit."],
	"sigal_music_museum": ["entrance", 25, "Visited the Sigal Music Museum!", "Come back tomorrow for another visit."],
	"hughes_main_library": ["book_return", 10, "Returned a library book.", "The book return is full until tomorrow."]}
const TRUCK_MENU = [
	[{"item": "Brisket taco", "price": 7, "buff": {"stat": "stamina", "amount": 30, "minutes": 10}}, {"item": "Horchata", "price": 4, "buff": {"stat": "speed", "amount": 4, "minutes": 10}}, {"item": "Elote", "price": 5, "buff": {"stat": "stamina", "amount": 20, "minutes": 10}}],
	[{"item": "Pimento cheese dog", "price": 6, "buff": {"stat": "stamina", "amount": 25, "minutes": 10}}, {"item": "Lemonade", "price": 3, "buff": {"stat": "speed", "amount": 3, "minutes": 10}}, {"item": "Fries", "price": 4, "buff": {"stat": "stamina", "amount": 15, "minutes": 10}}],
	[{"item": "Peach ice cream", "price": 5, "buff": {"stat": "speed", "amount": 5, "minutes": 10}}, {"item": "Waffle cone", "price": 6, "buff": {"stat": "stamina", "amount": 20, "minutes": 10}}, {"item": "Milkshake", "price": 6, "buff": {"stat": "stamina", "amount": 25, "minutes": 10}}],
	[{"item": "Ham crepe", "price": 7, "buff": {"stat": "stamina", "amount": 30, "minutes": 10}}, {"item": "Nutella crepe", "price": 6, "buff": {"stat": "speed", "amount": 4, "minutes": 10}}, {"item": "Iced coffee", "price": 4, "buff": {"stat": "speed", "amount": 5, "minutes": 10}}]]
const MARKET_STALLS = ["Blue Ridge Peaches", "Upstate Honey", "Reedy Greens", "Paris Mountain Bakery", "Travelers Rest Pickles", "Mill Village Flowers", "Foothills Cheese", "Swamp Rabbit Jams"]
var market := {}          # market tent id -> counter xz
const HAMMOCK = "res://assets/v2/props/hammock.glb"
const BUS = "res://assets/v2/vehicles/greenlink_bus.glb"
const BUS_WHEEL_R = 0.48  # Codex greenlink_bus
const BUS_BOARD = Vector3(1.9, 0.1, -4.7)  # board_point socket (curb side, front door)
static var BUS_LAMP := _glow(Color(1.0, 0.95, 0.85), 4.0)
static var BUS_CABIN := _glow(Color(1.0, 0.85, 0.6), 0.6)

static func _glow(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m

var main: Node
var data := {}            # npcs, dialogue, quests (id -> quest), restaurants (id -> r), hammock_spots, tips
var places := {}
var _npc_access := {}      # static focus membership; never run polygon/ground scans each physics tick
var _quest_access := {}
var npcs := {}            # id -> Node3D (spawned for the current hour)
var ui := CanvasLayer.new()
var talk := VBoxContainer.new()
var talk_npc := ""
var menu := VBoxContainer.new()   # restaurant menu
var log_panel := Label.new()
var rings := []           # [Node3D, quest id]
var last_pos = null
var buff_until := 0.0
var rental_until := 0.0
var rented_bike: Node3D
var sitting := false
var seat_kind := ""       # "bench" / "patio" / "hammock" while seated (interact/sit.gd watches from it)
var seat_name := ""       # what the rider sits on, for the sit-and-watch caption
var _seats := []          # world.seats + landmark `seat*` empties, [position, yaw, what]
var hammock := {}         # {cloth, near} while resting
var tree_a = null         # first tree picked for a hammock
var buses := []           # {node, route, s, pause, next, len}
var stop_signs: Array[Node3D] = []
var _stop_quality := ""
var riding = null         # bus dict while aboard
var alight_next := false
var photo_cam: Camera3D
var photos := 0

func _ready():
	name = "Content"
	for n in ["npcs", "dialogue", "quests", "restaurants", "hammock_spots", "tips", "profiles", "parks"]:
		data[n] = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/%s.json" % n))
	data.quests = _by_id(data.quests.quests)
	data.restaurants = _by_id(data.restaurants.restaurants)
	data.hammock_spots = _by_id(data.hammock_spots.hammock_spots)
	data.tips = data.tips.tips
	places = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	for rid in places.restaurants:  # a restaurant with its own v2 landmark serves at the glb's `counter` empty
		var ctr: Vector3 = main.anchor(rid, "counter", Vector3.INF)
		if ctr != Vector3.INF:
			places.restaurants[rid] = [ctr.x, ctr.z]
	var w: Node3D = main.get_node("World")
	for i in w.food_trucks.size():  # food trucks: fictional vendors with their own small menus
		var ft: Array = w.food_trucks[i]
		var rid := "food_truck_%d" % i
		places.restaurants[rid] = [ft[2].x, ft[2].z]
		data.restaurants[rid] = {"id": rid, "name": ft[0], "cuisine": "food truck", "menu": TRUCK_MENU[i % TRUCK_MENU.size()]}
	for i in w.market_tents.size():  # Saturday Market stalls: only while the tents are up
		var c3: Vector3 = w.anchors.get("market_tent_%d" % i, {}).get("counter", w.market_tents[i].global_position)
		market[("market_tent_%d" % i)] = [c3.x, c3.z]
		data.restaurants["market_tent_%d" % i] = {"id": "market_tent_%d" % i, "name": MARKET_STALLS[i % MARKET_STALLS.size()], "cuisine": "Saturday Market",
			"menu": [{"item": "Peaches", "price": 3, "buff": {"stat": "stamina", "amount": 15, "minutes": 10}}, {"item": "Boiled peanuts", "price": 4, "buff": {"stat": "stamina", "amount": 20, "minutes": 10}}, {"item": "Sweet tea", "price": 2, "buff": {"stat": "speed", "amount": 3, "minutes": 10}}]}
	add_child(ui)
	for c in [talk, menu]:
		c.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		c.position.y -= 220
		c.custom_minimum_size.x = 560
		c.visible = false
		ui.add_child(c)
	log_panel.position = Vector2(18, 172)  # the top-left column under ui/hud.gd's card
	log_panel.theme_type_variation = "HudPill"
	log_panel.add_theme_font_size_override("font_size", 15)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.position += Vector2(-300, 90)
	banner.custom_minimum_size = Vector2(600, 0)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD
	banner.add_theme_font_size_override("font_size", 26)
	banner.self_modulate.a = 0.0  # data only (checks read it): ui/hud.gd draws it as its title card
	banner.visible = false
	ui.add_child(banner)
	log_panel.visible = false
	ui.add_child(log_panel)
	_slot_hour = int(main.hour)
	spawn_npcs()
	_markers()
	_buses()
	_sync_stop_quality()

static func _by_id(rows: Array) -> Dictionary:
	var d := {}
	for r in rows:
		d[r.id] = r
	return d

func st() -> Dictionary:
	var s: Dictionary = main.econ.get(multiplayer.get_unique_id(), main.save)
	for k in ["flags", "done", "tips"]:
		if not s.has(k): s[k] = []
	if not s.has("quests"): s.quests = {}
	return s

func commit(text: String):
	if multiplayer.is_server():
		main.set_save.rpc_id(multiplayer.get_unique_id(), st(), text)
	else:  # co-op client (net/): hand the state to the server, show the text locally
		main.hello.rpc_id(1, st())
		main.msg = text

func xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func _inside(q: Vector2) -> bool:
	return FOCUS.contains(q)

# Place id (docs/CONTENT.md) -> ground point, or null for neighborhood:<x>.
func place(id: String):
	if id.begins_with("wander:"):
		id = WANDER.get(id.trim_prefix("wander:"), "main_street")
	if main.lm.has(id):
		var at: Vector3 = main.lm[id]
		return at if _inside(xz(at)) else null
	for k in ["hammock_spots", "restaurants"]:
		if places[k].has(id):
			var q := Vector2(places[k][id][0], places[k][id][1])
			return main.ground(q) if _inside(q) else null
	var nid := norm(id.trim_prefix("park:"))
	for pk in places.get("parks", []):  # parks count as places (go_to steps, fast travel)
		if norm(pk.name) == nid or norm(pk.display) == nid:
			var q := Vector2(pk.c[0], pk.c[1])
			return main.ground(q) if _inside(q) else null
	if id.begins_with("neighborhood:"):  # a random point inside the neighborhood polygon
		var np = neighborhood(id.trim_prefix("neighborhood:"))
		if np != null:
			var q: Vector2 = _point_in(np)
			return main.ground(q) if _inside(q) else null
	return null

static func norm(s: String) -> String:
	var out := ""
	for ch in s.to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out

# neighborhood:<snake_name> -> profile polygon by profile key / aka / display name, else a plat by name
func neighborhood(name: String):
	var n := norm(name)
	var alias: String = {"EASTSIDE": "EASTSIDE", "FURMANAREA": "FURMAN", "NORTHERNCOUNTY": "TRAVELERSREST"}.get(n, n)
	for np in places.get("neighborhoods", []):
		var prof: Dictionary = data.profiles.get(np.key, {})
		if norm(np.key) == alias or norm(np.name) == alias or prof.get("aka", []).any(func(a): return norm(a) == alias):
			return np
	for pl in places.get("plats", []):
		if norm(pl.name) == alias:
			return {"name": pl.name, "rings": [], "c": pl.c}
	return null

func _point_in(np: Dictionary) -> Vector2:
	if np.rings.is_empty():
		return Vector2(np.c[0], np.c[1])
	var ring := PackedVector2Array(np.rings[0].map(func(q): return Vector2(q[0], q[1])))
	var r := Rect2(ring[0], Vector2.ZERO)
	for q in ring:
		r = r.expand(q)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(np.name) + int(main.hour)
	for i in 30:
		var q := r.position + Vector2(rng.randf(), rng.randf()) * r.size
		if Geometry2D.is_point_in_polygon(q, ring) and _inside(q):
			return q
	var centre := Vector2(np.c[0], np.c[1])
	return centre if _inside(centre) else Vector2.INF

# --- NPCs ----------------------------------------------------------------------------------

func slot(n: Dictionary) -> String:
	for s in n.schedule:
		if main.hour >= s.start_hour and main.hour < s.end_hour:
			return s.place
	return n.home

var _npc_settle := false
# Spawned standing residents stood on main.ground, which is the falls pool's surface under the Liberty Bridge deck (five of
# them in the water in the title vista): once the colliders are queryable, each goes to its _walk_y footing.
func _settle_npcs():
	for id in npcs:
		var node: Node3D = npcs[id]
		if node.get_meta("sit", false) or node.has_meta("anchor_ok"):
			continue
		node.set_meta("anchor_ok", true)
		var q := _walk_y(xz(node.position))
		if not q.is_finite():
			continue  # retain the finite spawn point when this ground query is unavailable
		for k in 24:  # in the water: the nearest dry footing round it (rings of 2-12 m)
			if _dry(q):
				break
			q = _walk_y(xz(node.position) + Vector2.from_angle(k * 2.4) * (2.0 + k * 0.45))
			if not q.is_finite():
				break
		if not q.is_finite():
			continue
		node.position = q
		node.set_meta("anchor", q)
		node.set_meta("goal", q)
		node.set_meta("gxz", xz(q))
		node.set_meta("gy", q.y)

func spawn_npcs():
	_npc_settle = true
	for k in npcs:
		npcs[k].queue_free()
	npcs.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(main.hour * 10)
	var taken := {}
	for n in data.npcs.npcs:
		if n.id.begins_with("cab_") or n.id == "trolley_driver":
			continue  # crowd/ drives these
		var at = place(slot(n))
		if at == null:
			continue  # at home in a neighborhood: off the map
		var node := Node3D.new()
		node.name = "npc_" + n.id
		var body := npc_body(n)
		node.add_child(body)
		if body.has_meta("lod1"):
			node.add_child(body.get_meta("lod1"))
		var l := Label3D.new()
		l.text = n.name
		l.position.y = 2.2
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		node.add_child(_tag(l, 14.0))
		var spawn_xz := xz(at) + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
		var ground: Vector3 = main.ground(spawn_xz)
		if not ground.is_finite():
			var terrain_y: float = main.get_node("World").terrain.height(spawn_xz.x, spawn_xz.y)
			_ground_diagnostic("spawn", spawn_xz, ground, terrain_y)
			if is_nan(terrain_y) or is_inf(terrain_y):
				node.free()
				continue
			ground = Vector3(spawn_xz.x, terrain_y, spawn_xz.y)
		node.position = ground
		node.set_meta("anchor", node.position)
		node.set_meta("goal", node.position)
		node.set_meta("sit", places.restaurants.has(slot(n)))  # at a restaurant: seated on a stool
		var patio: Vector3 = main.anchor(slot(n), "patio", Vector3.INF)
		if node.get_meta("sit") and patio != Vector3.INF:  # the Cafe patio: sit around the picnic tables
			node.position = patio + Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-3, 3))
			node.set_meta("anchor", node.position)
		if not node.get_meta("sit") and rng.randf() < 0.35:  # some residents take a nearby bench / picnic seat
			for seat in main.get_node("World").seats:
				if seat[0].distance_to(node.position) < 12.0 and _inside(xz(seat[0])) and not taken.has(seat[0]):
					taken[seat[0]] = true
					node.position = seat[0] + Vector3.DOWN * 0.58
					node.rotation.y = seat[1]
					node.set_meta("sit", true)
					node.set_meta("bench", true)
					break
		if not _inside(xz(node.position)):
			node.free()
			continue
		if node.get_meta("sit") and not node.get_meta("bench", false):
			var stool := MeshInstance3D.new()
			stool.mesh = CylinderMesh.new()
			stool.mesh.top_radius = 0.22
			stool.mesh.bottom_radius = 0.18
			stool.mesh.height = 0.46
			stool.position = Vector3(0, 0.23, 0.05)
			node.add_child(stool)
		add_child(node)
		npcs[n.id] = node

# Codex NPC glbs. v2b (re-delivery): <body_type>_<sex>.glb, child.glb (age_band child), elder.glb (senior),
# each with one `body` plus face_*/hair_*/outfit_* meshes (exactly one of each shown; npc field or seeded
# from the id) and COLOR_0 RGB masks (R outfit, G skin, B hair). v2a (current): <body_type>.glb, body
# only, R outfit mask. Fallback: a tinted capsule.
const SKIN = [Color("#F3D5BD"), Color("#E3B690"), Color("#C99064"), Color("#A06C46"), Color("#7A4A2C"), Color("#4F2F1D")]
const HAIR = [Color("#2A1D15"), Color("#4B3223"), Color("#7C5A3A"), Color("#B8925E"), Color("#B9B6B0")]
const NPC_CLIPS = ["idle", "walk", "talk", "sit", "wave"]
const WALK_V = {"child": 1.0, "senior": 0.85}  # m/s to match child.glb / elder.glb gait; adults 1.2

static func npc_glb(n: Dictionary) -> String:
	var ab: String = n.get("age_band", "adult")
	var full: String = NPC_MESH % ("child" if ab == "child" else ("elder" if ab == "senior" else "%s_%s" % [n.body_type, n.get("sex", "female")]))
	# the Android pack drops some libraries' LOD0 (export_presets.cfg, docs/CHECKPOINT-pack.md): their LOD1 draws near too
	for p in [full, full.get_basename() + "_lod1.glb", NPC_MESH % n.body_type]:
		if ResourceLoader.exists(p):
			return p
	return ""

static func npc_body(n: Dictionary) -> Node3D:
	var col := Color.from_hsv(float(hash(n.get("outfit", n.id)) % 1000) / 1000.0, 0.55, 0.85)
	var path := npc_glb(n)
	if path == "":
		var m := MeshInstance3D.new()
		m.mesh = CapsuleMesh.new()
		m.position.y = 0.9
		m.material_override = StandardMaterial3D.new()
		m.material_override.albedo_color = col
		return m
	var lod1 := "" if path.ends_with("_lod1.glb") else path.get_basename() + "_lod1.glb"  # Codex ~8k-tri version, drawn beyond 40 m
	var g := _dress(path, n, col, [0.0, 40.0 if lod1 != "" and ResourceLoader.exists(lod1) else 120.0])
	if lod1 != "" and ResourceLoader.exists(lod1):
		g.set_meta("lod1", _dress(lod1, n, col, [40.0, 120.0]))  # spawn_npcs parents it beside g
	return g

# One NPC glb: pick parts (same seed -> same choices for LOD0 and LOD1), tint, visibility range, idle.
static func _dress(path: String, n: Dictionary, col: Color, vis: Array) -> Node3D:
	var g: Node3D = load(path).instantiate()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(n.id)
	var rgb := false
	for part in ["face", "hair", "outfit"]:
		var opts := g.find_children(part + "_*", "MeshInstance3D", true, false)
		if opts.is_empty():
			continue
		rgb = true
		var want: String = part + "_" + str(n.get("outfit_style" if part == "outfit" else part, ""))
		var pick: Node = opts.filter(func(o): return o.name == want).front() if opts.any(func(o): return o.name == want) else opts[rng.randi() % opts.size()]
		for o in opts:
			o.visible = o == pick
	var side = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".json")) if FileAccess.file_exists(path.get_basename() + ".json") else {}
	var skins: Array = side.get("skin_palette_srgb", []).map(func(h): return Color(h)) if side is Dictionary else []
	var hairs: Array = side.get("hair_palette_srgb", []).map(func(h): return Color(h)) if side is Dictionary else []
	if skins.is_empty(): skins = SKIN
	if hairs.is_empty(): hairs = HAIR
	var skin: Color = skins[rng.randi() % skins.size()]
	var hair: Color = hairs[-1] if n.get("age_band") == "senior" and rng.randf() < 0.7 else hairs[rng.randi() % maxi(1, hairs.size() - 1)]
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		var src := mi.get_active_material(0) as BaseMaterial3D
		var mat := ShaderMaterial.new()
		mat.shader = NPC_SHADER
		if src:
			mat.set_shader_parameter("albedo_tex", src.albedo_texture)
			mat.set_shader_parameter("normal_tex", src.normal_texture)
			mat.set_shader_parameter("orm_tex", src.roughness_texture)
		mat.set_shader_parameter("outfit_tint", col)
		mat.set_shader_parameter("skin_tint", skin if rgb else Color.WHITE)
		mat.set_shader_parameter("hair_tint", hair if rgb else Color.WHITE)
		mi.material_override = mat
		mi.visibility_range_begin = vis[0]
		mi.visibility_range_end = vis[1]  # ~36k visible tris each at LOD0: only nearby residents draw
	var ap: AnimationPlayer = g.find_children("*", "AnimationPlayer", true, false).front() if g.find_children("*", "AnimationPlayer", true, false) else null
	if ap:
		for c in ap.get_animation_list():
			ap.get_animation(c).loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")
	g.set_meta("anim", ap)
	return g

# World-content round (the M1's Mobile High frame was CPU bound on animation: residents all over the city and 16 buses
# posed every frame, drawn only within ~60 m): every 0.5 s a resident's AnimationPlayer runs only within ANIM_R of the
# camera, a bus's wheels / doors likewise; out of range they hold their pose (invisible at that distance anyway).
const ANIM_R := 90.0
var _anim_t := 0.0
func _anim_cull(dt: float):
	_anim_t -= dt
	if _anim_t > 0.0:
		return
	_anim_t = 0.5
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	for id in npcs:
		var node: Node3D = npcs[id]
		var on := node.global_position.distance_squared_to(at) < ANIM_R * ANIM_R
		for ch in node.get_children():
			var ap: AnimationPlayer = ch.get_meta("anim") if ch.has_meta("anim") else null
			if ap and ap.active != on:
				ap.active = on
	for b in buses:
		b.near = is_instance_valid(b.node) and b.node.global_position.distance_squared_to(at) < 150.0 * 150.0

func _clip(node: Node3D, c: String):
	for ch in node.get_children():
		var ap: AnimationPlayer = ch.get_meta("anim") if ch.has_meta("anim") else null  # get_meta(k, null) errors when missing
		if ap and ap.has_animation(c) and ap.current_animation != c:
			ap.play(c, 0.3)

# A greeting: the resident's own three plus their neighborhood's resident_lines (profiles.json).
func greeting(n: Dictionary) -> String:
	var lines: Array = n.get("greetings", []).duplicate()
	var home: String = n.get("home", "")
	if home.begins_with("neighborhood:"):
		var np = neighborhood(home.trim_prefix("neighborhood:"))
		if np != null and np.has("key"):
			lines += data.profiles.get(np.key, {}).get("resident_lines", [])
	return lines.pick_random() if lines else "Hi!"

func npc(id: String) -> Dictionary:
	for n in data.npcs.npcs:
		if n.id == id:
			return n
	return {}

# Clips by state: talk in dialogue, sit at restaurants, wave at a player within 6 m, walk while
# wandering (15 m around the anchor), idle for a few seconds at each goal.
# The drawn surface under a walker / bus, re-sampled once it has moved 0.6 m (world-content round: main.ground reads the
# ribbon lift and the decks now; per frame for 16 buses and every walking resident it was ~2 ms of the M1's frame).
func _ground_cached(node: Node3D, at: Vector2, walker := false) -> Vector3:
	var last: Vector2 = node.get_meta("gxz", Vector2.INF)
	if last.distance_squared_to(at) > 0.36:
		node.set_meta("gxz", at)
		node.set_meta("gy", _walk_y(at).y if walker else main.ground(at).y)
	return Vector3(at.x, float(node.get_meta("gy")), at.y)

# A resident's footing: main.ground, or a walkable collider above it within 12 m (the Liberty Bridge deck: residents
# anchored there stood in the falls pool once main.ground followed the falls surface).
func _walk_y(at: Vector2) -> Vector3:
	var g: Vector3 = main.ground(at)
	if not g.is_finite():
		var terrain_y: float = main.get_node("World").terrain.height(at.x, at.y)
		_ground_diagnostic("walk", at, g, terrain_y)
		if is_nan(terrain_y) or is_inf(terrain_y):
			return g  # defer this resident; a ray with a nonfinite endpoint is invalid
		g = Vector3(at.x, terrain_y, at.y)
	var ray_from := g + Vector3.UP * 12.0
	var ray_to := g + Vector3.UP * 0.3
	if not ray_from.is_finite() or not ray_to.is_finite() or ray_from.distance_squared_to(ray_to) < 0.000001:
		var fallback_y: float = main.get_node("World").terrain.height(at.x, at.y)
		_ground_diagnostic("degenerate_ray", at, g, fallback_y)
		if is_finite(fallback_y):
			g = Vector3(at.x, fallback_y, at.y)
			ray_from = g + Vector3.UP * 12.0
			ray_to = g + Vector3.UP * 0.3
		if not ray_from.is_finite() or not ray_to.is_finite() or ray_from.distance_squared_to(ray_to) < 0.000001:
			return g
	# Terrain3D keeps physics shapes around its proxy camera. Distant residents have
	# only analytical ground available until a rider brings collision into range.
	var terrain_camera: Camera3D = main.get_node("World").terrain.cam
	if terrain_camera and Vector2(terrain_camera.global_position.x,
			terrain_camera.global_position.z).distance_squared_to(at) > 200.0 * 200.0:
		return g
	var ss: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state if main.is_inside_tree() else null
	if ss:
		var h: Dictionary = preload("res://world/ground_ray.gd").intersect(ss,
			PhysicsRayQueryParameters3D.create(ray_from, ray_to))
		if h and h.normal.y > 0.6 and not h.collider.is_class("Terrain3D"):  # Terrain3D's collider spans the falls hole
			return h.position
	return g

# Not standing in the Reedy, the falls pool or a lake (a deck over them is fine).
func _dry(q: Vector3) -> bool:
	var w: Node = main.get_node_or_null("World")
	if w and w._in_falls(xz(q)) and q.y < w.terrain.height(q.x, q.z) - 1.0:
		return false  # in the falls glb's gorge (its pool and the reach under the Liberty Bridge: swim.gd has no volume there)
	var ix := get_node_or_null("/root/Interact")
	if ix == null or ix.get("swim") == null:
		return true
	var wa: Dictionary = ix.swim.water_at(xz(q))
	return wa.depth < 0.2 or q.y > float(wa.surface) + 0.5

func _wander(dt: float):
	var me_pos: Vector3 = main.me().global_position if main.me() else Vector3.INF
	for id in npcs:
		var node: Node3D = npcs[id]
		if node.get_meta("talking", false):
			_clip(node, "talk")
			continue
		if node.get_meta("sit", false):
			_clip(node, "sit")
			continue
		if node.position.distance_to(me_pos) < 6.0:
			var to := me_pos - node.position
			node.rotation.y = atan2(-to.x, -to.z)
			_clip(node, "wave")
			if not node.get_meta("greeted", false):
				node.set_meta("greeted", true)
				main.msg = "%s: %s" % [npc(id).name, greeting(npc(id))]
			continue
		node.set_meta("greeted", false)
		var wait: float = node.get_meta("wait", 0.0)
		if wait > 0.0:
			node.set_meta("wait", wait - dt)
			_clip(node, "idle")
			continue
		var goal: Vector3 = node.get_meta("goal")
		if xz(node.position).distance_to(xz(goal)) < 0.5:
			if not node.has_meta("anchor_ok"):  # the spawn ran before the colliders were queryable: settle the anchor now
				node.set_meta("anchor_ok", true)
				node.set_meta("anchor", _walk_y(xz(node.get_meta("anchor"))))
			var a: Vector3 = node.get_meta("anchor")
			node.set_meta("wait", randf_range(2.0, 6.0))
			for k in 4:  # a goal on the anchor's level (on a bridge deck: not over its rail into the water below)
				var q := _walk_y(xz(a) + Vector2.from_angle(randf() * TAU) * randf() * 15.0)
				if absf(q.y - a.y) < 1.5 and _dry(q):
					node.set_meta("goal", q)
					break
		else:
			var d: Vector2 = xz(goal - node.position).normalized() * WALK_V.get(npc(id).get("age_band", "adult"), 1.2) * dt
			node.position = _ground_cached(node, xz(node.position) + d, true)
			node.rotation.y = atan2(-d.x, -d.y)
			_clip(node, "walk")

# --- dialogue ------------------------------------------------------------------------------

func open_talk(id: String):
	var n := npc(id)
	talk_npc = id
	npcs[id].set_meta("talking", true)
	event("talk_to", id)
	show_node(data.dialogue[n.dialogue_id].start)

func show_node(node_id):
	for c in talk.get_children():  # called from a child button's signal: detach, free later
		talk.remove_child(c)
		c.queue_free()
	var n := npc(talk_npc)
	if node_id == null or not data.dialogue[n.dialogue_id].nodes.has(node_id):
		close_talk()
		return
	var node: Dictionary = data.dialogue[n.dialogue_id].nodes[node_id]
	for e in node.effects:
		effect(e)
	var l := Label.new()
	l.text = "%s: %s" % [n.name, node.text]
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	talk.add_child(l)
	var shown := choices(node)
	for c in shown:
		var b := Button.new()
		b.text = c.text
		b.pressed.connect(show_node.bind(c.get("next")))
		talk.add_child(b)
	if shown.is_empty():
		var b := Button.new()
		b.text = "Bye"
		b.pressed.connect(close_talk)
		talk.add_child(b)
	talk.visible = true
	talk.get_child(1).grab_focus()

func choices(node: Dictionary) -> Array:
	return node.choices.filter(func(c): return not c.has("if") or c["if"].trim_prefix("unlocked:") in main.save.get("owned", []))

func choose(i: int):  # checks and keyboard: pick the i-th visible choice
	(talk.get_child(i + 1) as Button).pressed.emit()

func close_talk():
	talk.visible = false
	if npcs.has(talk_npc):
		npcs[talk_npc].set_meta("talking", false)
	talk_npc = ""

func effect(e: String):
	var s := st()
	var k := e.get_slice(":", 0)
	var v := e.substr(k.length() + 1)
	match k:
		"give_quest": start_quest(v)
		"give_bucks":
			s.bucks += int(v)
			commit("+%s Rabbit Bucks" % v)
		"set_flag":
			if v not in s.flags: s.flags.append(v)
		"unlock": unlock(v)
		"teach":
			if v not in s.tips: s.tips.append(v)
			main.msg = "Tip: " + tip(v)

func unlock(thing: String):
	var s := st()
	if thing not in s.owned:
		s.owned.append(thing)
	commit("Unlocked: " + thing.replace("_", " "))

func tip(id := "") -> String:
	for t in data.tips:
		if t.id == id:
			return t.text
	return data.tips.pick_random().text

# --- quests --------------------------------------------------------------------------------

# A quest is offered only when every required destination exists in the playable
# corridor. NPC schedules can change by hour, so any in-focus slot is reachable.
func npc_reachable(id: String) -> bool:
	if _npc_access.has(id):
		return _npc_access[id]
	var reachable := false
	for n in data.npcs.npcs:
		if n.id == id:
			if place(n.home) != null:
				reachable = true
			for s in n.schedule:
				if place(s.place) != null:
					reachable = true
			break
	_npc_access[id] = reachable
	return reachable

func quest_reachable(q: Dictionary) -> bool:
	if _quest_access.has(q.id):
		return _quest_access[q.id]
	var reachable := true
	if not npc_reachable(q.giver):
		reachable = false
	if reachable:
		for sp in q.steps:
			for key in ["place", "near", "from", "to", "business"]:
				if sp.has(key) and place(sp[key]) == null:
					reachable = false
			if sp.type == "talk_to" and not npc_reachable(sp.npc):
				reachable = false
	_quest_access[q.id] = reachable
	return reachable

func start_quest(id: String):
	var s := st()
	var q: Dictionary = data.quests.get(id, {})
	if q.is_empty() or id in s.done or s.quests.has(id):
		return
	if not quest_reachable(q):
		main.msg = "That quest travels beyond the current map."
		return
	if q.requires and q.requires not in s.done:
		main.msg = "Finish \"%s\" first." % data.quests[q.requires].title
		return
	s.quests[id] = {"step": 0, "n": 0.0}
	_step_begin(id)
	commit("New quest: %s (J for the log)" % q.title)

func step(id: String) -> Dictionary:
	return data.quests[id].steps[int(st().quests[id].step)]

func _step_begin(id: String):
	if not data.quests.has(id) or not quest_reachable(data.quests[id]):
		return  # legacy save with a newly out-of-focus destination
	var sp := step(id)
	var qs: Dictionary = st().quests[id]
	if sp.type == "fly_through":
		var c: Vector3 = place(sp.near)
		for i in int(sp.rings):
			var a: float = TAU * i / sp.rings
			var r := MeshInstance3D.new()
			r.mesh = TorusMesh.new()
			r.mesh.inner_radius = RING_R - 0.6
			r.mesh.outer_radius = RING_R
			var at: Vector3 = main.ground(xz(c) + Vector2.from_angle(a) * (80.0 + 20.0 * (i % 3)))
			r.position = at + Vector3.UP * (25.0 + 5.0 * (i % 4))
			r.rotation = Vector3(PI / 2, -a, 0)  # ring faces along the circle
			r.material_override = StandardMaterial3D.new()
			r.material_override.albedo_color = Color("#DFA63D")
			r.material_override.emission_enabled = true
			r.material_override.emission = Color("#DFA63D")
			add_child(r)
			rings.append([r, id])
	if sp.type == "land_at":
		qs.l0 = main.me().landings if main.me() else 0

func advance(id: String):
	var s := st()
	var qs: Dictionary = s.quests[id]
	qs.step += 1
	qs.n = 0.0
	var q: Dictionary = data.quests[id]
	if qs.step < q.steps.size():
		_step_begin(id)
		main.msg = "%s: next, %s" % [q.title, describe(q.steps[qs.step])]
		return
	s.quests.erase(id)
	s.done.append(id)
	s.bucks += int(q.reward_bucks)
	if q.unlock and q.unlock not in s.owned:
		s.owned.append(q.unlock)
	commit("Quest complete: %s! +%d Rabbit Bucks%s" % [q.title, q.reward_bucks, (", unlocked " + q.unlock) if q.unlock else ""])

# Event-driven steps: talk_to npc, photo place, eat_at restaurant, hang_hammock near.
func event(type: String, what: String):
	var ev := get_node_or_null("/root/Events")
	if ev:
		ev.step(type, what)
	for id in st().quests.keys():
		if not data.quests.has(id) or not quest_reachable(data.quests[id]):
			continue
		var sp := step(id)
		if sp.type != type:
			continue
		var key: String = {"talk_to": "npc", "eat_at": "business", "photo": "place", "hang_hammock": "near"}[type]
		var ok: bool = sp[key] == what
		if type in ["photo", "hang_hammock"]:  # `what` is unused; the rider must be near the place
			var at = place(sp[key])
			ok = at != null and xz(main.me().global_position).distance_to(xz(at)) < (60.0 if type == "photo" else 400.0)
		if ok:
			advance(id)

func describe(sp: Dictionary) -> String:
	match sp.type:
		"go_to": return "go to " + _name(sp.place)
		"talk_to": return "talk to " + npc(sp.npc).get("name", sp.npc)
		"photo": return "photograph " + _name(sp.place) + " (P)"
		"ride_mode_distance": return "%s %d m" % [sp.mode if sp.mode != "bus" else "ride the bus", sp.meters]
		"deliver": return "take the %s from %s to %s" % [sp.item.replace("_", " "), _name(sp.from), _name(sp.to)]
		"eat_at": return "eat at " + _name(sp.business)
		"hang_hammock": return "hang a hammock near " + _name(sp.near)
		"fly_through": return "fly through %d rings near %s" % [sp.rings, _name(sp.near)]
		"land_at": return "land at " + _name(sp.place)
	return sp.type

func _name(id: String) -> String:
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		if l.id == id:
			return l.name
	for k in ["restaurants", "hammock_spots"]:
		if data[k].has(id):
			return data[k][id].name
	return id.replace("_", " ")

func _quest_tick(p: Node3D, dt: float):
	var here := xz(p.global_position)
	var moved := 0.0 if last_pos == null else minf(here.distance_to(last_pos), 60.0 * dt)  # teleports don't count
	last_pos = here
	var mode: String = "bus" if riding else p.mode
	for id in st().quests.keys():
		if not data.quests.has(id) or not quest_reachable(data.quests[id]):
			continue
		var sp := step(id)
		var qs: Dictionary = st().quests[id]
		match sp.type:
			"go_to":
				var pk = park(sp.place)
				if pk != null and in_rings(pk.rings, here) or pk == null and place(sp.place) != null and here.distance_to(xz(place(sp.place))) < 20.0: advance(id)
			"ride_mode_distance":
				if mode == sp.mode:
					qs.n += moved
					if qs.n >= sp.meters: advance(id)
			"deliver":
				var target: String = sp.from if qs.n == 0.0 else sp.to
				var dest = place(target)
				if dest != null and here.distance_to(xz(dest)) < 12.0:
					if qs.n == 0.0:
						qs.n = 1.0
						main.msg = "Picked up the %s. Deliver it to %s." % [sp.item.replace("_", " "), _name(sp.to)]
					else:
						advance(id)
			"land_at":
				var dest = place(sp.place)
				if dest != null and p.landings > qs.get("l0", 0) and here.distance_to(xz(dest)) < 1500.0: advance(id)
	for r in rings.duplicate():
		if r[0].global_position.distance_to(p.global_position) < RING_R and st().quests.has(r[1]):
			r[0].queue_free()
			rings.erase(r)
			var qs: Dictionary = st().quests[r[1]]
			qs.n += 1
			main.msg = "Ring %d/%d" % [qs.n, step(r[1]).rings]
			if qs.n >= step(r[1]).rings: advance(r[1])

func quest_log() -> String:
	var s := st()
	var out := "QUESTS (J)\n"
	var pf := parks_found()
	out += "Parks found %d / %d (pocket %d / %d)%s\n" % [pf[0], places.parks.size(), pf[1], places.parks.filter(func(k): return k["class"] == "pocket").size(), "  Pocket Park Hunter!" if "achievement:pocket_park_hunter" in s.flags else ""]
	for id in s.quests:
		if data.quests.has(id):
			out += "- %s: %s\n" % [data.quests[id].title, describe(step(id)) if quest_reachable(data.quests[id]) else "destination beyond current map"]
	var avail: Array = data.quests.values().filter(func(q): return q.id not in s.done and not s.quests.has(q.id) and (q.requires == null or q.requires in s.done) and quest_reachable(q))
	for q in avail.slice(0, 5):
		out += "  available: %s (ask %s)\n" % [q.title, npc(q.giver).get("name", q.giver)]
	return out + "done: %d / %d" % [s.done.size(), data.quests.size()]

# --- restaurants, BCycle, hammock markers ---------------------------------------------------

func _markers():
	for rid in places.restaurants:
		_sign(places.restaurants[rid], data.restaurants[rid].name + " (F: menu)", Color("#C8553D"), 80.0)
	var named := {}
	for rid in data.restaurants:
		named[norm(str(data.restaurants[rid].name))] = true
	for f in places.ambient_food:  # OSM food places not already in restaurants.json (now the same source): no doubles
		if not named.has(norm(str(f.name))):
			_sign(f.xz, f.name, Color(0, 0, 0, 0), 40.0)
	for b in places.bcycle:
		_sign(b.xz, "BCycle: " + b.name + " (F: rent)", Color("#2E86C1"), 80.0)
	for hid in places.hammock_spots:
		_sign(places.hammock_spots[hid], data.hammock_spots[hid].name + " (F: hammock)", Color("#7DAA4D"), 60.0)

func _sign(q: Array, text: String, c: Color, range_m: float):
	var at: Vector3 = main.ground(Vector2(q[0], q[1]))
	if c.a > 0:
		var m := MeshInstance3D.new()
		m.mesh = CylinderMesh.new()
		m.mesh.top_radius = 0.08
		m.mesh.bottom_radius = 0.08
		m.mesh.height = 2.2
		m.position = at + Vector3.UP * 1.1
		m.material_override = StandardMaterial3D.new()
		m.material_override.albedo_color = c
		m.visibility_range_end = range_m
		add_child(m)
	var l := Label3D.new()
	l.text = text
	l.position = at + Vector3.UP * 2.6
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_tag(l, minf(range_m, 24.0)))

# Floating Label3D tags (sign names, NPC names, bus lines, and world_builder's landmark / placeholder names via
# floating_tag) stay out of the view until the player is close and looking at them: alpha = near (full inside
# 60% of the range, 0 at the range) x facing (0 beyond ~35 deg off the view axis, full within ~18 deg), eased
# every 0.1 s. Invisible with no player (title vista, loading, stills without a rider in front of a sign).
# style_tag dresses any Label3D like the menus (ui/menus.gd): Source Sans 3 semibold small caps, cream with a soft
# warm-brown outline, on a rounded warm-brown backing card (tag_backing.gdshader: billboarded, sized to the text,
# a thin gold inner edge) that fades with the text. Other systems' labels can call CONTENT.style_tag(l) too.
const TAG_GROUP := "floating_tag"
const TAG_SIZE := 40          # font px; world height = px * TAG_PX (0.17 m caps, the old default size, crisper)
const TAG_PX := 0.0042
const TAG_PAD := Vector2(0.2, 0.11)   # backing card padding around the text, m
const MENUS = preload("res://ui/menus.gd")
const TAG_BACK = preload("res://content/tag_backing.gdshader")
static var _tag_font: FontVariation
static var _tag_mat: ShaderMaterial
static var _tag_quad: QuadMesh
var _tag_t := 0.0

static func tag_font() -> Font:
	if _tag_font == null:
		_tag_font = MENUS._face(MENUS.SOURCE_SANS, {"wght": 620}, 2, {"smcp": 1, "c2sc": 1})  # all small caps, text unchanged
	return _tag_font

# The theme look for a Label3D (billboarded; cream text, INK outline, backing card). a: starting alpha.
static func style_tag(l: Label3D, a := 1.0, backing := true, size := TAG_SIZE) -> Label3D:
	l.font = tag_font()
	l.font_size = size
	l.pixel_size = TAG_PX
	l.outline_size = 9
	l.modulate = Color(MENUS.TEXT, a)
	l.outline_modulate = Color(MENUS.INK, a * 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.line_spacing = 2.0
	l.render_priority = 2
	l.outline_render_priority = 1
	l.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF
	var old := l.get_node_or_null("Backing")
	if old:
		old.free()
	if backing and l.text.strip_edges() != "" and not OS.has_feature("web"):  # web: instance uniforms are capped (4096) in Compatibility
		if _tag_mat == null:
			_tag_mat = ShaderMaterial.new()
			_tag_mat.shader = TAG_BACK
			_tag_quad = QuadMesh.new()  # unit quad, sized per instance in the shader
		var sz := tag_font().get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, -1, size) * TAG_PX
		var q := MeshInstance3D.new()
		q.name = "Backing"
		q.mesh = _tag_quad
		q.material_override = _tag_mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.set_instance_shader_parameter("size", sz + TAG_PAD * 2.0)
		q.set_instance_shader_parameter("fade", a)
		q.visibility_range_end = l.visibility_range_end
		q.extra_cull_margin = 1.0
		l.add_child(q)
	return l

static func tag_alpha(l: Label3D, a: float):
	l.modulate.a = a
	l.outline_modulate.a = a * 0.85
	var b := l.get_node_or_null("Backing") as GeometryInstance3D
	if b:
		b.set_instance_shader_parameter("fade", a)

static func floating_tag(l: Label3D, r: float) -> Label3D:
	l.visibility_range_end = r
	style_tag(l, 0.0)
	l.no_depth_test = false
	l.set_meta("tag_r", r)
	l.add_to_group(TAG_GROUP)
	return l

func _tag(l: Label3D, r: float) -> Label3D:
	return floating_tag(l, r)

func _fade_tags(dt: float):
	_tag_t -= dt
	if _tag_t > 0.0:
		return
	_tag_t = 0.1
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var fw := -cam.global_transform.basis.z
	for l: Label3D in get_tree().get_nodes_in_group(TAG_GROUP):
		var r: float = l.get_meta("tag_r", 24.0)
		var to: Vector3 = l.global_position - at
		var d := to.length()
		var want := 0.0
		if d < r and d > 0.01:
			want = (1.0 - smoothstep(r * 0.6, r, d)) * smoothstep(0.82, 0.95, fw.dot(to / d))
		if want == 0.0 and l.modulate.a == 0.0:
			continue
		tag_alpha(l, move_toward(l.modulate.a, want, 0.34))

func near_restaurant(pos: Vector3) -> String:
	for rid in places.restaurants:
		if xz(pos).distance_to(Vector2(places.restaurants[rid][0], places.restaurants[rid][1])) < USE_R:
			return rid
	if main.get_node("World").market_tents.any(func(t): return t.visible):
		for rid in market:
			if xz(pos).distance_to(Vector2(market[rid][0], market[rid][1])) < 3.0:
				return rid
	return ""

# Saturday Market: Saturdays (game day % 7 == 5) 8:00-12:00
func market_open() -> bool:  # Events autoload owns the calendar (saturday_market)
	var ev := get_node_or_null("/root/Events")
	return ev.is_active("saturday_market") if ev else (main.env != null and main.env.day % 7 == 5 and main.hour >= 8.0 and main.hour < 12.0)

func open_menu(rid: String):
	for c in menu.get_children():
		menu.remove_child(c)
		c.queue_free()
	var r: Dictionary = data.restaurants[rid]
	var l := Label.new()
	l.text = "%s (%s)" % [r.name, r.cuisine]
	menu.add_child(l)
	for i in r.menu.size():
		var it: Dictionary = r.menu[i]
		var b := Button.new()
		b.text = "%s  %d bucks  (+%d %s)" % [it.item, it.price, it.buff.amount, it.buff.stat]
		b.pressed.connect(func(): buy(rid, i); menu.visible = false)
		menu.add_child(b)
	var x := Button.new()
	x.text = "Leave"
	x.pressed.connect(func(): menu.visible = false)
	menu.add_child(x)
	menu.visible = true
	menu.get_child(1).grab_focus()

# stamina: restore amount points (of 100) now + double regen; speed: +amount% top speed; both BUFF_S.
func buy(rid: String, i: int) -> bool:
	var s := st()
	var it: Dictionary = data.restaurants[rid].menu[i]
	var p: Node3D = main.me()
	if s.bucks < it.price:
		main.msg = "Need %d Rabbit Bucks." % it.price
		return false
	s.bucks -= int(it.price)
	if it.buff.stat == "speed":
		p.speed_mult = 1.0 + it.buff.amount / 100.0
	else:
		p.stamina = minf(1.0, p.stamina + it.buff.amount / 100.0)
		p.regen_mult = 2.0
	buff_until = main.clock + BUFF_S
	commit("%s! %s buff for 3 minutes." % [it.item, it.buff.stat])
	event("eat_at", rid)
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.get("explore") and ix.explore.get("minigames"):
		ix.explore.minigames.notify_purchase(rid, String(it.item))
	return true

func near_bcycle(pos: Vector3) -> String:
	for b in places.bcycle:
		if xz(pos).distance_to(Vector2(b.xz[0], b.xz[1])) < USE_R:
			return b.name
	return ""

func rent(p: Node3D):
	rental_until = main.clock + RENTAL_S
	var best = null
	for d in main.get_node("World").bcycle_docks:  # hide one docked bike at this station while it is out
		if d[0].distance_to(xz(p.global_position)) < USE_R + 2.0 and d[1].any(func(b): return b.visible):
			best = d[1].filter(func(b): return b.visible)[0]
	if best:
		best.visible = false
		rented_bike = best
	if "bike" not in p.allowed:
		p.allowed.append("bike")
	p.mode = "bike"
	main.msg = "BCycle rented for 5 minutes. Return it anywhere."

# --- hammock -------------------------------------------------------------------------------

func nearest_tree(pos: Vector3, r: float):
	var best = null
	var w := main.get_node("World")
	for i in (w.trees_near(xz(pos), r) if w.has_method("trees_near") else range(w.tree_spots.size())):  # 64 m grid (perf round)
		var t: Vector2 = w.tree_spots[i]
		if t.distance_to(xz(pos)) < r and (best == null or t.distance_to(xz(pos)) < best.distance_to(xz(pos))):
			best = t
	return best

func near_spot(pos: Vector3) -> String:
	for hid in places.hammock_spots:
		if xz(pos).distance_to(Vector2(places.hammock_spots[hid][0], places.hammock_spots[hid][1])) < 10.0:
			return hid
	return ""

func tree_use(p: Node3D) -> bool:
	var t = nearest_tree(p.global_position, 2.5)
	if t == null:
		return false
	var ia := get_node_or_null("/root/Interact")
	if ia and ia.enabled and ia.world and ia.touch and tree_a == null:  # interact/: shake the tree (leaves, squirrel, a nut once a day)
		ia.touch.shake(main.get_node("World").tree_spots.find(t))
	if tree_a == null or tree_a == t:
		tree_a = t
		main.msg = "Hammock: now F at a second tree 3 to 6 m away."
	elif tree_a.distance_to(t) >= 3.0 and tree_a.distance_to(t) <= 6.0:
		hang(p, tree_a, t, "")
		tree_a = null
	else:
		main.msg = "Those trees are %.1f m apart; the hammock needs 3 to 6 m." % tree_a.distance_to(t)
		tree_a = t
	return true

# Everything sittable: world.seats (benches, picnic tables, park and porch swings: world_builder SEAT_MARKS) plus the
# `seat*` empties of placed landmarks (world.anchors, e.g. Sirrine Stadium's home and away seats). Trailhead kiosks
# carry only a read_point (no bench) in the Codex catalog.
func seats() -> Array:
	var wb: Node3D = main.get_node("World")
	if _seats.size() < wb.seats.size():
		_seats.clear()
		for seat in wb.seats:
			_seats.append([seat[0], seat[1], "bench"])
		for id in wb.anchors:
			for k in wb.anchors[id]:
				if String(k).begins_with("seat"):
					var yaw: float = main.lmx[id].basis.get_euler().y if main.lmx.has(id) else 0.0
					_seats.append([wb.anchors[id][k], yaw, _name(id)])
	return _seats

# Up from any seat (bench, patio, hammock): interact/sit.gd calls this on any key; F comes here through use().
func stand_up(p: Node3D):
	if not hammock.is_empty():
		get_up(p)
	sitting = false
	seat_kind = ""
	p.parked = false
	p.hold_clip = ""

func hang(p: Node3D, a: Vector2, b: Vector2, text: String):
	# Codex hammock.glb: spans local X, attach_a/b at (-+2, 1.1, 0), origin = lowest cloth point. Root 0.65 m up
	# (anchors at 1.75 m on the trunks), X scaled to the pair distance / 4, rider root at local (0, -0.29, 0)
	# yawed +90 deg. Fallback: a cloth box.
	var mid: Vector3 = main.ground((a + b) / 2)
	var yaw := -(b - a).angle()
	var cloth: Node3D
	if ResourceLoader.exists(HAMMOCK):
		cloth = load(HAMMOCK).instantiate()
		cloth.scale.x = a.distance_to(b) / 4.0  # ponytail: cloth-colonly scales with it (non-uniform physics scale)
	else:
		cloth = MeshInstance3D.new()
		cloth.mesh = BoxMesh.new()
		cloth.mesh.size = Vector3(a.distance_to(b), 0.05, 1.0)
		cloth.material_override = StandardMaterial3D.new()
		cloth.material_override.albedo_color = Color("#D9B78C")
	cloth.position = mid + Vector3.UP * 0.65
	cloth.rotation.y = yaw
	add_child(cloth)
	p.parked = true
	p.velocity = Vector3.ZERO
	p.global_position = cloth.position + Vector3.DOWN * 0.29
	p.rotation.y = yaw + PI / 2
	p.hold_clip = "lie"
	p.stamina = 1.0
	hammock = {"cloth": cloth}
	seat_kind = "hammock"
	seat_name = "hammock"
	if main.env: main.env.advance(1.0)  # content respawns NPCs on the hour change; past midnight it is tomorrow
	else: main.hour = fmod(main.hour + 1.0, 24.0)
	var t := tip()
	main.msg = "%s\nTip: %s\n(one hour passes; F to get up)" % [text, t] if text else "Resting. Tip: %s\n(one hour passes; F to get up)" % t
	event("hang_hammock", "")

# H (input action `hammock`, touch button): the hammock on demand. Packs up if one is out; else hangs one between the
# best tree pair (3 to 6 m apart, both within HAMMOCK_R of the rider), else pitches a free-standing two-post hammock
# in front of the rider on flat ground. Rest = hang() (one hour passes, tip, hang_hammock event).
const HAMMOCK_R := 15.0
var _got_up_frame := -10

func hammock_key(p: Node3D) -> bool:
	if not hammock.is_empty():
		get_up(p)
		return true
	if Engine.get_process_frames() - _got_up_frame < 3:
		return true  # the same H that stood the rider up (interact/sit.gd) must not pitch a fresh one
	if p.mode != "walk" or (p.get("parked") and not sitting) or riding:
		return false
	if sitting:
		return false
	var pair: Array = _best_tree_pair(p.global_position)
	if not pair.is_empty():
		hang(p, pair[0], pair[1], "")
		return true
	var f := Vector2(-p.global_basis.z.x, -p.global_basis.z.z).normalized()
	var side := Vector2(-f.y, f.x)
	var c: Vector2 = xz(p.global_position) + f * 2.5
	var a: Vector2 = c - side * 2.0
	var b: Vector2 = c + side * 2.0
	var wb: Node3D = main.get_node("World")
	var ya: float = main.ground(a).y
	var yb: float = main.ground(b).y
	var yc: float = main.ground(c).y
	if absf(ya - yb) > 0.6 or absf(ya - yc) > 0.6 or not wb._poly_at(c).is_empty():
		main.msg = "No flat spot for a hammock here."
		return true
	hang(p, a, b, "")
	if not hammock.is_empty():
		_add_hammock_posts(hammock.cloth, ya - main.ground(c).y)
	return true

# Playtest: hammock controls (touch button) show only next to trees: a valid pair within HAMMOCK_SHOW_R of the rider,
# or a hammock already up (to pack it). H still works anywhere (free-standing fallback) but nothing prompts for it.
# Cached 0.3 s so the touch layer can poll it every frame.
const HAMMOCK_SHOW_R := 6.0
var _hnear_t := -1.0
var _hnear := false
func hammock_near(p: Node3D) -> bool:
	if not hammock.is_empty():
		return true
	if p == null or p.get("mode") != "walk" or sitting or riding or p.get("parked") or main == null:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now - _hnear_t > 0.3:
		_hnear_t = now
		_hnear = not _best_tree_pair(p.global_position, HAMMOCK_SHOW_R).is_empty()
	return _hnear

func _best_tree_pair(pos: Vector3, reach := HAMMOCK_R) -> Array:
	var wb: Node3D = main.get_node("World")
	var here := xz(pos)
	var ids: Array = []
	for i in (wb.trees_near(here, reach) if wb.has_method("trees_near") else range(wb.tree_spots.size())):
		if wb.tree_spots[i].distance_to(here) < reach:
			ids.append(wb.tree_spots[i])
	var best := []
	var best_d := INF
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var d: float = ids[i].distance_to(ids[j])
			if d < 3.0 or d > 6.0:
				continue
			var md: float = ((ids[i] + ids[j]) / 2.0).distance_to(here)
			if md < best_d and absf(main.ground(ids[i]).y - main.ground(ids[j]).y) < 1.2:
				best_d = md
				best = [ids[i], ids[j]]
	return best

func _add_hammock_posts(cloth: Node3D, _drop: float) -> void:
	# hammock.glb spans local X with its attach points at (+-2, 1.1, 0) and the cloth root 0.65 m up.
	for sx in [-2.0, 2.0]:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.06
		cyl.bottom_radius = 0.08
		cyl.height = 1.9
		post.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#6B4B2E")
		mat.roughness = 1.0
		post.material_override = mat
		post.position = Vector3(sx, 0.3, 0)
		cloth.add_child(post)

func get_up(p: Node3D):
	_got_up_frame = Engine.get_process_frames()
	hammock.cloth.queue_free()
	hammock = {}
	seat_kind = ""
	p.parked = false
	p.hold_clip = ""
	p.global_position += Vector3(1.5, 0.8, 0)

# --- buses ---------------------------------------------------------------------------------

func _buses():
	for r in places.routes:
		var pts := PackedVector2Array(r.pts.map(func(q): return Vector2(q[0], q[1])))
		var cum := PackedFloat32Array([0.0])
		for i in pts.size() - 1:
			cum.append(cum[i] + pts[i].distance_to(pts[i + 1]))
		var node := Node3D.new()
		node.name = "bus_" + r.id
		var skel: Skeleton3D = null
		if ResourceLoader.exists(BUS):  # Codex greenlink_bus.glb: wheel_*/steer_front_*/door_* bones
			var g: Node3D = load(BUS).instantiate()
			node.add_child(g)
			var sk := g.find_children("*", "Skeleton3D", true, false)
			skel = sk.front() if sk else null
		else:
			var m := MeshInstance3D.new()  # box bus fallback
			m.mesh = BoxMesh.new()
			m.mesh.size = Vector3(2.6, 3.2, 12.0)
			m.position.y = 1.7
			m.material_override = StandardMaterial3D.new()
			m.material_override.albedo_color = Color(r.color)
			node.add_child(m)
		add_child(node)
		var stop_xz := []
		for stop_idx in r.stops.size():
			var s: Array = r.stops[stop_idx]
			# A compact, physical transit sign keeps stop information at eye level.
			# The project's bus livery is documented, but its stop-sign design is not.
			var stop_at: Array = _pt(pts, cum, s[0])
			var stop_i := clampi(cum.bsearch(float(s[0])) - 1, 0, pts.size() - 2)
			var along: Vector2 = (pts[stop_i + 1] - pts[stop_i]).normalized()
			var side := Vector2(-along.y, along.x)
			var curb := Vector2(stop_at[0], stop_at[1]) + side * 5.5
			_bus_stop_sign(r.id, stop_idx, main.ground(curb), -side)
			stop_xz.append(curb)
		var lights := Node3D.new()  # headlights + cabin glow, night only (emissive placeholders until Codex's map)
		lights.name = "night_lights"
		lights.visible = false
		for x in [-0.9, 0.9]:
			var hl := MeshInstance3D.new()
			hl.mesh = SphereMesh.new()
			hl.mesh.radius = 0.14
			hl.mesh.height = 0.28
			hl.position = Vector3(x, 0.85, -6.6)
			hl.material_override = BUS_LAMP
			lights.add_child(hl)
		var cabin := MeshInstance3D.new()
		cabin.mesh = BoxMesh.new()
		cabin.mesh.size = Vector3(2.3, 0.9, 10.5)
		cabin.position = Vector3(0, 2.0, -0.4)
		cabin.material_override = BUS_CABIN
		lights.add_child(cabin)
		node.add_child(lights)
		var em := []  # Codex bus emissive (head/tail lights, destination sign): driven by env.night
		if skel and TexAlias.exists(BUS.get_basename() + "_emissive.png"):
			for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
				var src := mi.get_active_material(0) as BaseMaterial3D
				if src and mi.get_parent() != lights:
					var m: BaseMaterial3D = src.duplicate()
					m.set_meta("base_e", src.emission_energy_multiplier if src.emission_enabled else 2.0)
					m.emission_enabled = true
					m.emission_texture = TexAlias.tex(BUS.get_basename() + "_emissive.png")
					m.emission_energy_multiplier = 0.0
					mi.material_override = m
					em.append(m)
			lights.queue_free()  # no placeholder spheres
			lights = Node3D.new()
			node.add_child(lights)
		buses.append({"node": node, "route": r, "pts": pts, "cum": cum, "s": 0.0, "pause": 0.0, "next": 0, "skel": skel, "stop_xz": stop_xz, "steer": 0.0, "door_angle": 0.0, "lights": lights, "em": em})

func _bus_stop_sign(route_id: String, stop_idx: int, at: Vector3, toward_road: Vector2) -> void:
	var sign := Node3D.new()
	sign.name = "BusStop_%s_%d" % [route_id, stop_idx]
	sign.position = at
	sign.basis = Basis.looking_at(Vector3(toward_road.x, 0.0, toward_road.y), Vector3.UP)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("#61727B")
	metal.metallic = 0.4
	metal.roughness = 0.55
	var pole := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.035
	tube.bottom_radius = 0.035
	tube.height = 1.9
	pole.mesh = tube
	pole.position.y = 0.95
	pole.material_override = metal
	sign.add_child(pole)
	var blue := StandardMaterial3D.new()
	blue.albedo_color = Color("#235477")
	blue.roughness = 0.8
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.45, 0.6, 0.035)
	plate.mesh = box
	plate.position.y = 2.2
	plate.material_override = blue
	sign.add_child(plate)
	for face in [-1.0, 1.0]:
		var words := Label3D.new()
		words.text = "BUS\nSTOP\n%s" % route_id
		words.font_size = 48
		words.pixel_size = 0.003
		words.modulate = Color.WHITE
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		words.position = Vector3(0.0, 2.2, face * 0.024)
		if face < 0.0: words.rotation.y = PI
		sign.add_child(words)
	add_child(sign)
	stop_signs.append(sign)

func _sync_stop_quality() -> void:
	var tier: String = main.env.quality if main.env else main.ENV.load_quality()
	if tier == _stop_quality: return
	_stop_quality = tier
	# At 720p the 0.6 m plate is only a few pixels high at 120 m; the
	# lettering stops being legible much sooner. Keep both fully visible near
	# the rider, and restore the uncapped range when quality changes live.
	var parts_range := 120.0 if tier == "Low" else 0.0
	var text_range := 24.0 if tier == "Low" else 0.0
	for sign in stop_signs:
		if not is_instance_valid(sign): continue
		for part in sign.get_children():
			if part is Label3D:
				part.visibility_range_end = text_range
			elif part is GeometryInstance3D:
				part.visibility_range_end = parts_range
	print("CONTENT bus stops tier=%s roots=%d physical_range=%.0fm text_range=%.0fm" % [
		tier, stop_signs.size(), parts_range, text_range])

func _pt(pts: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Array:
	var i := clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)
	var u := clampf((s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.001), 0, 1)
	var v := pts[i].lerp(pts[i + 1], u)
	return [v.x, v.y]

# Street closure (Events.closure_changed): a route's stretches inside a closed street are out of service (detour: no
# stops there). Unless the player can see it (or rides it) a bus is hidden while it crosses one, at BUS_CLOSED_V, and
# rejoins at the far edge; a visible bus just drives through without stopping. Recomputed on the closure signal.
const BUS_CLOSED_V := 30.0
const BUS_SPAN_PAD := 7.0   # m: route sampled every 5 m, so pad the closed spans
var _bus_ev_hooked := false

func _bus_events() -> Node:  # by the main loop, so a stub content outside the tree (checks) finds it too
	var ml := Engine.get_main_loop()
	return (ml as SceneTree).root.get_node_or_null("Events") if ml is SceneTree else null

func _bus_closure_hook():
	if _bus_ev_hooked:
		return
	var ev := _bus_events()
	if ev != null and ev.has_signal("closure_changed"):
		_bus_ev_hooked = true
		ev.closure_changed.connect(func(_p): _bus_recompute_closures())
		_bus_recompute_closures()

func _bus_recompute_closures():
	var ev := _bus_events()
	var shut: bool = ev != null and "closed" in ev and not ev.closed.is_empty()
	for b in buses:
		var spans := []
		if shut:
			var s0 := -1.0
			var s := 0.0
			var end: float = b.cum[-1]
			while s <= end + 5.0:
				var q := _pt(b.pts, b.cum, minf(s, end))
				var now: bool = ev.is_road_closed(Vector2(q[0], q[1]), ev.CLOSE_MARGIN + BUS_SPAN_PAD)
				if now and s0 < 0.0:
					s0 = s
				elif not now and s0 >= 0.0:
					spans.append([s0, s])
					s0 = -1.0
				s += 5.0
			if s0 >= 0.0:
				spans.append([s0, end + 1.0])
		b["spans"] = spans

func bus_span_at(b: Dictionary, s: float) -> bool:
	for sp in b.get("spans", []):
		if s >= sp[0] and s <= sp[1]:
			return true
	return false

func bus_stop_closed(b: Dictionary, stop_idx: int) -> bool:  # this stop is on a closed street: detour, no service
	return bus_span_at(b, float(b.route.stops[stop_idx][0]))

func _bus_seen(xz: Vector2) -> bool:
	var pl: Node = main.me()
	if pl != null and Vector2(pl.global_position.x, pl.global_position.z).distance_to(xz) < 45.0:
		return true
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and cam.global_position.distance_to(Vector3(xz.x, cam.global_position.y, xz.y)) < 220.0 \
		and cam.is_position_in_frustum(main.ground(xz) + Vector3.UP)

func _bus_tick(dt: float):
	_bus_closure_hook()
	for b in buses:
		var stops: Array = b.route.stops
		var shut: bool = riding != b and bus_span_at(b, b.s)
		if shut:
			b.pause = 0.0
		var bq := _pt(b.pts, b.cum, b.s)
		var gone: bool = shut and not _bus_seen(Vector2(bq[0], bq[1]))
		if b.node.visible == gone:
			b.node.visible = not gone
		if b.pause > 0.0:
			b.pause -= dt
		else:
			b.s += (BUS_CLOSED_V if gone else BUS_V) * dt
			while b.next < stops.size() and b.s >= stops[b.next][0] and riding != b and bus_stop_closed(b, b.next):
				b.next += 1  # a closed stop: no service
			if b.next < stops.size() and b.s >= stops[b.next][0]:
				b.s = stops[b.next][0]
				b.pause = BUS_PAUSE
				b.next += 1
			if b.s >= b.cum[-1]:  # ponytail: end of line -> back to the first stop
				b.s = 0.0
				b.next = 0
		b.steer = steer_angle(b)
		# The single hinged panel has a real front-jamb pivot. Keep its swing
		# shallow and ease it in/out so it stays visually attached at stops.
		b.door_angle = move_toward(float(b.door_angle), 0.65 if b.pause > 0.5 else 0.0, dt * 1.8)
		if b.skel and b.get("near", true):  # wheels / doors only where someone can see them (_anim_cull)
			_bus_pose(b)
		b.lights.visible = main.env != null and main.env.night > 0.2
		var q := _pt(b.pts, b.cum, b.s)
		var ahead := _pt(b.pts, b.cum, minf(b.s + 3.0, b.cum[-1]))
		var at: Vector3 = _ground_cached(b.node, Vector2(q[0], q[1]))
		b.node.position = at
		if Vector2(ahead[0] - q[0], ahead[1] - q[1]).length() > 0.1:
			b.node.rotation.y = atan2(-(ahead[0] - q[0]), -(ahead[1] - q[1]))

# Wheels spin on local Y by -distance / radius; doors (local Y hinge, + opens outward) open while stopped.
func _bus_pose(b: Dictionary):
	var sk: Skeleton3D = b.skel
	var pose := func(bone: String, axis: Vector3, ang: float):
		var i := sk.find_bone(bone)
		if i >= 0:
			sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(axis, ang))
	for w in ["wheel_front_L", "wheel_front_R", "wheel_rear_L", "wheel_rear_R"]:
		pose.call(w, Vector3.UP, -b.s / BUS_WHEEL_R)
	for st in ["steer_front_L", "steer_front_R"]:
		pose.call(st, Vector3.UP, b.steer)
	for d in ["door_front", "door_rear"]:
		pose.call(d, Vector3.UP, float(b.door_angle))  # closed for the last 0.5 s before departure

# Front-wheel angle from path curvature: heading change over the next 8 m, bicycle model with a 6 m
# wheelbase, clamped to 35 degrees. Positive = left (local Y).
func steer_angle(b: Dictionary) -> float:
	var q0 := _pt(b.pts, b.cum, b.s)
	var q1 := _pt(b.pts, b.cum, minf(b.s + 4.0, b.cum[-1]))
	var q2 := _pt(b.pts, b.cum, minf(b.s + 8.0, b.cum[-1]))
	var h1 := atan2(q1[0] - q0[0], -(q1[1] - q0[1]))
	var h2 := atan2(q2[0] - q1[0], -(q2[1] - q1[1]))
	var k := wrapf(h1 - h2, -PI, PI) / 4.0  # rad per m, positive turning left (heading measured clockwise)
	return clampf(atan(6.0 * k), -deg_to_rad(35.0), deg_to_rad(35.0))

func bus_at(pos: Vector3):
	var best = null
	var bd := BUS_BOARD_R
	for b in buses:
		if b.pause > 0.0 and b.node.visible:
			var d := bus_dist(b, pos)
			if d < bd:
				bd = d
				best = b
	return best

# Metres from a point to the edge of a bus's footprint (0 inside it).
func bus_dist(b: Dictionary, pos: Vector3) -> float:
	var l: Vector3 = b.node.global_transform.affine_inverse() * pos
	return Vector2(maxf(absf(l.x) - BUS_HALF.x, 0.0), maxf(absf(l.z) - BUS_HALF.y, 0.0)).length()

# Bus footprints within `r` m of a point, for the rider's collision (player.gd _bus_push): [[centre xz, yaw, half]].
# The buses are streamed visuals with no physics body, like the crowd's cars (Crowd.push_out has no bus in it).
func bus_footprints(at: Vector2, r: float) -> Array:
	var out := []
	for b in buses:
		var n: Node3D = b.node
		var c := Vector2(n.position.x, n.position.z)
		if n.visible and c.distance_to(at) < r + BUS_HALF.length():
			out.append([c, n.rotation.y, BUS_HALF])
	return out

# Greenlink stop within `r` m: [bus route dict, stop index, stop xz] or [].
func stop_near(pos: Vector3, r: float) -> Array:
	var here := xz(pos)
	for b in buses:
		var sx: Array = b.get("stop_xz", [])
		for i in sx.size():
			if sx[i].distance_to(here) < r:
				return [b, i, sx[i]]
	return []

# E (interact): beside a stopped bus or at a Greenlink stop, get on; aboard, get off (now at a stop, else at the next one).
# true = handled. F does the same through use().
func bus_key(p: Node3D) -> bool:
	if talk.visible or menu.visible or (_photo() and _photo().active):
		return false
	if riding:
		if riding.pause > 0.0:
			alight(p)
		else:
			alight_next = true
			main.msg = "Getting off at the next stop."
		return true
	if not hammock.is_empty() or sitting or p.get("parked") or p.mode != "walk":
		return false
	var b = bus_at(p.global_position)
	if b:
		board(p, b)
		return true
	var st := stop_near(p.global_position, 9.0)
	if st.is_empty():
		return false
	var sb: Dictionary = st[0]
	if bus_stop_closed(sb, st[1]):
		var ev := _bus_events()
		var what: String = ev.closure_name(st[2]) if ev != null and ev.has_method("closure_name") else ""
		main.msg = "Greenlink %s stop. Detour: the street is closed%s, so buses skip this stop until it reopens." % [sb.route.id, (" for " + what) if what != "" else ""]
		return true
	var eta := INF  # seconds until the nearest bus of this route reaches the stop
	var stop_s: float = float(sb.route.stops[st[1]][0])
	for o in buses:
		if o.route.id == sb.route.id:
			var d: float = stop_s - o.s
			if d < 0.0:
				d += o.cum[-1]
			eta = minf(eta, d / BUS_V + maxf(0.0, o.pause))
	main.msg = "Greenlink %s stop. %s" % [sb.route.id, ("Next bus in about %d s. Press E beside it when it stops." % int(eta)) if eta < INF else "No bus running."]
	return true

func board(p: Node3D, b: Dictionary):
	riding = b
	alight_next = false
	p.parked = true
	p.visual.visible = false
	main.msg = "Aboard Greenlink %s %s. E to get off (at the next stop)." % [b.route.id, b.route.name]

func alight(p: Node3D):
	p.global_position = riding.node.global_transform * (BUS_BOARD + Vector3(0.8, 0.9, 0))
	p.parked = false
	p.visual.visible = true
	riding = null
	main.msg = "Off the bus."

# --- photo mode (ui/photo_mode.gd; this is the compat entry events / checks use) ----------------------------

func _photo() -> Node:
	var ix := get_node_or_null("/root/Interact")
	return ix.explore.photo if ix and ix.get("explore") and ix.explore.photo else null

# First call: into photo mode. Second: a legacy snapshot to user://photos (quests, events and the shutter sound count
# `photos`), then out with the HUD back at once. The P key goes straight to photo mode, where Enter saves a postcard.
func toggle_photo(_p: Node3D):
	var ph := _photo()
	if ph == null:
		return
	if not ph.active:
		ph.enter()
	else:
		await snap()
		ph.exit(true)

func _hud(on: bool):
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = on

# Saves user://photos/photo_<timestamp>.png; headless has no framebuffer, so a 64x36 placeholder there.
func snap() -> String:
	await get_tree().process_frame  # not frame_post_draw: it never fires on the headless dummy renderer
	var img: Image = get_viewport().get_texture().get_image() if DisplayServer.get_name() != "headless" else null
	if img == null or img.is_empty():
		img = Image.create_empty(64, 36, false, Image.FORMAT_RGB8)
		img.fill(Color("#E0A030"))
	DirAccess.make_dir_recursive_absolute("user://photos")
	var path := "user://photos/photo_%s_%03d.png" % [Time.get_datetime_string_from_system().replace(":", ""), Time.get_ticks_msec() % 1000]
	img.save_png(path)
	photos += 1
	main.msg = "Photo saved: " + path
	event("photo", "")
	return path

# --- playground slides: step onto a slide top marker and ride down to its bottom marker ---------

var sliding := {}  # {from, to, t}

func _slide_tick(p: Node3D, dt: float):
	if sliding.is_empty():
		for sl in main.get_node("World").slides:
			if p.global_position.distance_to(sl[0]) < 1.2 and p.mode == "walk":
				sliding = {"from": sl[0], "to": sl[1], "t": 0.0}
				p.parked = true
				p.hold_clip = "sit"
				p.rotation.y = atan2(-(sl[1].x - sl[0].x), -(sl[1].z - sl[0].z))
				main.msg = "Wheee!"
		return
	sliding.t += dt / 1.6  # 1.6 s ride
	var u := minf(sliding.t, 1.0)
	p.global_position = sliding.from.lerp(sliding.to, u * u * (3.0 - 2.0 * u)) + Vector3.UP * 0.1
	if sliding.t >= 1.0:
		p.global_position = sliding.to + (sliding.to - sliding.from).normalized() * 1.5 * Vector3(1, 0, 1) + Vector3.UP * 0.3
		p.parked = false
		p.hold_clip = ""
		sliding = {}

# --- per frame -------------------------------------------------------------------------------

# F: returns true when content handled it (main falls back to the v1 uses otherwise).
func use(p: Node3D) -> bool:
	if talk.visible or menu.visible:
		return true
	if _photo() and _photo().active:
		return true  # F does nothing in photo mode
	if riding:
		if riding.pause > 0.0: alight(p)
		else:
			alight_next = true
			main.msg = "Getting off at the next stop."
		return true
	if not hammock.is_empty():
		get_up(p)
		return true
	var wb: Node3D = main.get_node("World")
	if sitting:  # get up from a bench / picnic seat
		stand_up(p)
		return true
	for seat in seats():
		if seat[0].distance_to(p.global_position) < 1.3:
			sitting = true
			seat_kind = "bench"
			seat_name = seat[2]
			p.parked = true
			p.hold_clip = "sit"
			p.velocity = Vector3.ZERO
			p.global_position = seat[0] + Vector3.DOWN * 0.58  # rider hip on the seat marker
			p.rotation.y = seat[1]
			p.regen_mult = maxf(p.regen_mult, 2.0)
			main.msg = "Sitting. Stay a while; any key to get up."
			return true
	for id in VISITS:  # museum visits / library book return: once per game day each
		var at: Vector3 = main.anchor(id, VISITS[id][0], Vector3.INF)
		if at != Vector3.INF and p.global_position.distance_to(at) < 3.0:
			var s := st()
			var key := "%s:%d" % [id, main.env.day if main.env else 0]
			if key in s.flags:
				main.msg = VISITS[id][3]
			else:
				s.flags.append(key)
				s.bucks += int(VISITS[id][1])
				commit("%s +%d Rabbit Bucks" % [VISITS[id][2], VISITS[id][1]])
			for qid in st().quests.keys():  # a visit counts for go_to that place
				if step(qid).type == "go_to" and step(qid).place == id:
					advance(qid)
			return true
	for e in main.get_node("World").elevators:  # Honor Tower: "take the elevator" both ways
		if p.global_position.distance_to(e[1]) < 8.0:
			p.global_position = e[0] + Vector3(0, 0.5, 4.0)
			p.velocity = Vector3.ZERO
			main.msg = "Elevator down to the plaza."
			return true
		if xz(p.global_position).distance_to(xz(e[0])) < 6.0 and p.global_position.y < e[0].y + 3.0:
			p.global_position = e[1] + Vector3.UP * 0.2
			p.velocity = Vector3.ZERO
			main.msg = "Honor Tower: 30 m up over the Reedy. F to ride down."
			return true
	for id in npcs:
		if npcs[id].global_position.distance_to(p.global_position) < TALK_R:
			open_talk(id)
			return true
	var patio: Vector3 = main.anchor("swamp_rabbit_cafe", "patio", Vector3.INF)
	if patio != Vector3.INF and p.global_position.distance_to(patio) < 2.5 or p.hold_clip == "sit" and not riding:
		if p.hold_clip == "sit":
			stand_up(p)
		else:
			p.parked = true
			p.hold_clip = "sit"
			seat_kind = "patio"
			seat_name = "patio"
			p.regen_mult = maxf(p.regen_mult, 3.0)
			main.msg = "Resting on the Cafe patio. Any key to get up."
		return true
	var rid := near_restaurant(p.global_position)
	if rid != "":
		open_menu(rid)
		return true
	var b = bus_at(p.global_position)
	if b:
		board(p, b)
		return true
	if near_bcycle(p.global_position) != "":
		rent(p)
		return true
	var hid := near_spot(p.global_position)
	if hid != "":
		var c := Vector2(places.hammock_spots[hid][0], places.hammock_spots[hid][1])
		hang(p, c - Vector2(2.2, 0), c + Vector2(2.2, 0), data.hammock_spots[hid].rest_text)
		return true
	return false

var _slot_hour := -1
var _market_was := false
var bells_rung := 0

func _physics_process(dt):
	var _pt := Time.get_ticks_usec()
	_physics_process_body(dt)
	PerfTelemetry.add(&"content_phys", Time.get_ticks_usec() - _pt)

func _physics_process_body(dt):
	_sync_stop_quality()
	if int(main.hour) != _slot_hour:  # schedules change on the hour
		_slot_hour = int(main.hour)
		spawn_npcs()
		if _slot_hour == 12 and main.me():  # noon: the bells within 800 m are counted; audio.gd rings the nearest church itself
			for b in main.get_node("World").bells:
				if b.distance_to(main.me().global_position) < 800.0:
					bells_rung += 1
	_bus_tick(dt)  # the buses run behind the title too (they waited at the origin: a bus in the falls pool in the title vista)
	if _npc_settle:  # the physics frame after a spawn: residents onto the deck / ground under them (title included)
		_npc_settle = false
		_settle_npcs()
	var p: Node3D = main.me()
	if p == null:
		return
	_wander(dt)
	if riding:
		p.global_position = riding.node.global_position + Vector3.UP * 1.5
		if alight_next and riding.pause > 0.0:
			alight(p)
		elif p.cam:
			p.cam.global_position = p.cam.global_position.lerp(riding.node.global_transform * Vector3(0, 8, 22), clampf(dt * 3, 0, 1))
			p.cam.look_at(riding.node.global_position + Vector3.UP * 2)
	if not hammock.is_empty() and p.cam:  # camera drifts around the hammock
		var o: Vector3 = hammock.cloth.global_position
		p.cam.global_position = o + Vector3(sin(main.clock * 0.1) * 6, 3, cos(main.clock * 0.1) * 6)
		p.cam.look_at(o)
	if buff_until > 0.0 and main.clock > buff_until:
		p.speed_mult = 1.0
		p.regen_mult = 1.0
		buff_until = 0.0
		main.msg = "Buff wore off."
	if rental_until > 0.0 and main.clock > rental_until:
		rental_until = 0.0
		if "bike" not in main.save.get("owned", []) and not (main.has_method("free_play") and main.free_play()):
			p.allowed.erase("bike")
			if p.mode == "bike": p.mode = "walk"
		if rented_bike:
			rented_bike.visible = true  # back in its dock
			rented_bike = null
		main.msg = "BCycle returned."
	_slide_tick(p, dt)
	var open := market_open()
	if open != _market_was:
		_market_was = open
		main.get_node("World").set_market(open)
	for b in buses:
		for m: BaseMaterial3D in b.get("em", []):
			m.emission_energy_multiplier = float(m.get_meta("base_e", 1.0)) * (main.env.night if main.env else 0.0)
	_quest_tick(p, dt)

var _zone_t := 0.0
var zones_enabled := true  # checks with exact bucks ledgers turn the discovery zones off
var seen_nb := {}       # neighborhoods entered this session
var banner := Label.new()
var _banner_until := 0.0
const PARK_BUCKS = {"pocket": 150, "neighborhood": 100, "community": 60, "regional": 40}

func park(id: String):
	var nid := norm(id.trim_prefix("park:"))
	for pk in places.get("parks", []):
		if norm(pk.name) == nid or norm(pk.display) == nid:
			return pk
	return null

func show_banner(title: String, line: String):
	banner.text = "%s\n%s" % [title, line]
	banner.visible = true
	var h: Node = main.get_node_or_null("HUD")
	if h:
		h.show_card(title, line)
	_banner_until = main.clock + 6.0

static func in_rings(rings: Array, p: Vector2) -> bool:
	for ring in rings:
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array(ring.map(func(q): return Vector2(q[0], q[1])))):
			return true
	return false

func parks_found() -> Array:
	var f: Array = st().get("found", []).filter(func(x): return x.begins_with("park:"))
	var pocket: int = places.parks.filter(func(k): return k["class"] == "pocket" and ("park:" + k.name) in f).size()
	return [f.size(), pocket]

# Once a second: "Now entering" per neighborhood per session; Park Finder per park per save.
func zones(p: Node3D):
	var here := xz(p.global_position)
	for np in places.get("neighborhoods", []):
		if not seen_nb.has(np.name) and in_rings(np.rings, here):
			seen_nb[np.name] = true
			var b: Array = data.profiles.get(np.key, {}).get("banner", ["Now entering " + np.name, ""])
			show_banner(b[0], b[1] if b.size() > 1 else "")
			break
	var s := st()
	for pk in places.get("parks", []):
		if ("park:" + pk.name) in s.found or not in_rings(pk.rings, here):
			continue
		s.found.append("park:" + pk.name)
		var bucks: int = PARK_BUCKS.get(pk["class"], 60)
		s.bucks += bucks
		var pf := parks_found()
		show_banner(pk.display, pk.blurb)
		var audio := get_node_or_null("/root/Audio")
		if audio:
			audio.play_event("park_discovered")
		else:
			_fanfare()
		var total_pocket: int = places.parks.filter(func(k): return k["class"] == "pocket").size()
		if pf[1] == total_pocket and "achievement:pocket_park_hunter" not in s.flags:
			s.flags.append("achievement:pocket_park_hunter")
			commit("Park found: %s +%d Rabbit Bucks. Achievement: Pocket Park Hunter! (%d/%d parks)" % [pk.display, bucks, pf[0], places.parks.size()])
		else:
			commit("Park found: %s +%d Rabbit Bucks (%d/%d parks)" % [pk.display, bucks, pf[0], places.parks.size()])
		event("go_to_park", pk.name)
		break

# A short rising chime (generated, no audio asset). ponytail: Codex / audio pass may replace it.
var _chime: AudioStreamPlayer
func _fanfare():
	if _chime == null:
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = 22050
		var data_b := PackedByteArray()
		for note in [523.25, 659.25, 783.99]:
			for i in 4410:
				var v := sin(TAU * note * i / 22050.0) * 0.25 * (1.0 - i / 4410.0)
				data_b.append_array(PackedByteArray([0, 0]))
				data_b.encode_s16(data_b.size() - 2, int(v * 32767))
		wav.data = data_b
		_chime = AudioStreamPlayer.new()
		_chime.stream = wav
		add_child(_chime)
	_chime.play()
	fanfares += 1
var fanfares := 0

func _process(_dt):
	var _pt := Time.get_ticks_usec()
	_process_body(_dt)
	PerfTelemetry.add(&"content", Time.get_ticks_usec() - _pt)

func _process_body(_dt):
	var p: Node3D = main.me()
	if p == null:
		return
	_anim_cull(_dt)
	_fade_tags(_dt)
	if Input.is_action_just_pressed("interact") and (not main.get("shop") or not main.shop.visible):
		bus_key(p)  # E: board / get off a Greenlink bus
	_zone_t -= _dt
	if _zone_t <= 0.0 and zones_enabled:
		_zone_t = 1.0
		zones(p)
	if banner.visible and main.clock > _banner_until:
		banner.visible = false
	if Input.is_action_just_pressed("quest_log"):
		log_panel.visible = not log_panel.visible
	if log_panel.visible:
		log_panel.text = quest_log()
