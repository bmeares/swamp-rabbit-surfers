extends Node3D
# Twelve discoveries, each worth 200 Rabbit Bucks once per save slot. The host
# validates the player's actual position; clients never edit their own wallet.
const VALUE := 200
const PICKUP_RADIUS := 1.65
const DRAW_DISTANCE := 100.0
const DATA := "res://data/content/rabbit_tokens.json"
# b35 EXPLORE: golden caches (res://explore/secrets.json "caches"): rooftops, a boulder under Liberty Bridge, the Falls
# Tower top. Explicit standing points (pos [x, y, z], y null = ground), their own value, saved in save.rabbit_caches,
# claimable from a jetpack (two need one). The twelve tokens above keep their rules, their radar and their count.
const CACHES := "res://explore/secrets.json"
const CACHE_DRAW := 260.0
const GLINT = preload("res://explore/glint.gd")
const DISCOVERY = preload("res://explore/discovery.gd")
const PARTY = preload("res://explore/party_pickup.gd")  # b52 COLLECT
var life: Node
var tokens: Array = []
var caches: Array = []
var sites: Dictionary = {}
var visuals := {}
var positions := {}
var refresh_at := {}
var elapsed := 0.0
var tick := 0.0
var request_at := {}
var gold: StandardMaterial3D
var relief: StandardMaterial3D

func _ready():
	name = "RabbitTokens"
	tokens = JSON.parse_string(FileAccess.get_file_as_string(DATA)).tokens
	if FileAccess.file_exists(CACHES):
		var c = JSON.parse_string(FileAccess.get_file_as_string(CACHES))
		if c is Dictionary:
			for e in c.get("caches", []): caches.append(e.merged({"cache": true}))
	# Content/NPC simulation is server-only. A joining client still needs the
	# same immutable coin positions for rendering and radar guidance.
	sites = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	gold = StandardMaterial3D.new()
	gold.albedo_color = Color("ffd34d")
	gold.metallic = 0.45
	gold.roughness = 0.35
	gold.emission_enabled = true
	gold.emission = Color("8b510f")
	relief = StandardMaterial3D.new()
	relief.albedo_color = Color("fff2bb")

func collected(save_data: Dictionary, key := "rabbit_tokens") -> Array:
	var value = save_data.get(key, [])
	return value if value is Array else []

static func save_key(token: Dictionary) -> String:
	return "rabbit_caches" if token.get("cache", false) else "rabbit_tokens"

func remaining() -> int:
	var found := collected(life.main.save)
	return tokens.filter(func(t): return t.id not in found).size()

func authored_xz(token: Dictionary) -> Vector2:
	if token.has("pos"): return Vector2(float(token.pos[0]), float(token.pos[2]))
	var site: Dictionary = sites.get(token.place, {})
	return Vector2(float(site.xz[0]), float(site.xz[1])) if not site.is_empty() else Vector2.INF

func position_for(token: Dictionary, refresh := false) -> Vector3:
	if positions.has(token.id) and not refresh: return positions[token.id]
	var q := authored_xz(token)
	if not q.is_finite(): return Vector3.INF
	var at: Vector3 = (life.main.outdoor_ground(q) if life.main.has_method("outdoor_ground") else life.main.ground(q)) if not token.has("pos") or token.pos[1] == null else Vector3(q.x, float(token.pos[1]), q.y)
	if at.is_finite(): positions[token.id] = at
	return at

func _can_collect() -> bool:
	var main = life.main
	if PARTY.suspended(main): return false
	var player = main.me()
	if player == null or life.inside or get_tree().paused or main.travel_pending or main.begin_pending: return false
	if main.menus.title_ui != null or ControllerUI.blocks_gameplay(): return false
	if not life.concert_return.is_empty() or player.parked or player.mode == "plane": return false
	var ix = get_node_or_null("/root/Interact")
	if ix and ix.explore and ix.explore.photo and ix.explore.photo.active: return false
	return true

func sync_visibility() -> bool:
	var active := is_instance_valid(life) and is_instance_valid(life.main) and _can_collect()
	visible = active
	return active

func _process(dt: float):
	elapsed += dt
	if not sync_visibility(): return
	for id in visuals:
		var coin: Node3D = visuals[id]
		coin.rotation.y = elapsed * 1.3
		coin.position.y = positions[id].y + 1.05 + sin(elapsed * 2.2) * 0.15
	tick -= dt
	if tick > 0.0: return
	tick = 0.1
	var player = life.main.me()
	var found := collected(life.main.save) + collected(life.main.save, "rabbit_caches")
	for token in tokens + caches:
		# Never sample distant terrain for a collectible (or for the radar). On
		# approach, refresh heights as the streamed pedestrian surfaces arrive.
		var q := authored_xz(token)
		var draw: float = CACHE_DRAW if token.get("cache", false) else DRAW_DISTANCE
		var near: bool = q.is_finite() and PARTY.nearest_xz(life.main, q) < draw  # b52 COLLECT: any local rider
		if token.id in found or not near:
			if visuals.has(token.id):
				if not multiplayer.is_server() and near and token.id in found and request_at.has(token.id):
					DISCOVERY.pickup(self, positions[token.id], "cache" if token.get("cache", false) else "token")
				visuals[token.id].queue_free()
				visuals.erase(token.id)
			continue
		var refresh: bool = elapsed >= float(refresh_at.get(token.id, -1.0))
		var at := position_for(token, refresh)
		if refresh: refresh_at[token.id] = elapsed + 1.0
		if not at.is_finite(): continue
		if not visuals.has(token.id):
			if token.get("cache", false): _make_cache(token.id, at)
			else: _make_coin(token.id, at)
		if player.mode != "jetpack" or token.get("cache", false):
			if can_reach(player.global_position, at) and elapsed >= float(request_at.get(token.id, -1.0)):
				request_at[token.id] = elapsed + 1.0
				claim.rpc_id(1, token.id)
				continue
		# b52 COLLECT: a local co-op rider (offline only, so this instance is the host) claims into player 1's save;
		# coop.gd _share() hands the Bucks on to the joined slots
		for r in PARTY.riders(life.main):
			if PARTY.index_of(r) <= 0 or r.parked or r.mode == "plane" or (r.mode == "jetpack" and not token.get("cache", false)): continue
			if can_reach(r.global_position, at) and multiplayer.is_server():
				if _claim_for(multiplayer.get_unique_id(), token.id, r):
					PARTY.announce(life.main, r, str(token.name) if token.get("cache", false) else "a hidden rabbit")
				break

static func can_reach(player_at: Vector3, ground_at: Vector3) -> bool:
	return ground_at.is_finite() and absf(player_at.y - ground_at.y) < 1.8 and Vector2(player_at.x - ground_at.x, player_at.z - ground_at.z).length() <= PICKUP_RADIUS

@rpc("any_peer", "call_local", "reliable")
func claim(id: String):
	if not multiplayer.is_server() or PARTY.suspended(life.main): return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0: peer = multiplayer.get_unique_id()
	_claim_for(peer, id, life.main.players.get_node_or_null(str(peer)))

# b52 COLLECT: the claim body; `player` is the rider that reached the token (a local co-op rider pays into peer's save)
func _claim_for(peer: int, id: String, player) -> bool:
	var main = life.main
	# Check again at the authoritative mutation, including remote/queued claims.
	# A client may have sent this while its previous Story scene was still visible.
	if PARTY.suspended(main): return false
	if player == null or not main.econ.has(peer): return false
	# Local menu/photo/travel state is authoritative for the host's own avatar.
	if peer == multiplayer.get_unique_id() and not _can_collect(): return false
	var matches := (tokens + caches).filter(func(t): return t.id == id)
	if matches.is_empty(): return false
	var token: Dictionary = matches[0]
	var cache: bool = token.get("cache", false)
	if player.parked or player.mode == "plane" or (player.mode == "jetpack" and not cache): return false
	if not can_reach(player.global_position, position_for(token, true)): return false
	var account: Dictionary = main.econ[peer]
	var key := save_key(token)
	var found := collected(account, key).duplicate()
	if id in found: return false
	found.append(id)
	account[key] = found
	var value: int = int(token.get("value", VALUE)) if cache else VALUE
	account.bucks = int(account.get("bucks", 0)) + value
	if cache:
		main.set_save.rpc_id(peer, account, "Golden cache! +%d Rabbit Bucks · %s" % [value, token.name])
		var sec := get_tree().get_first_node_in_group("secrets")
		if sec and peer == multiplayer.get_unique_id(): sec.toast("Golden cache", str(token.name), "+%d Rabbit Bucks" % value)
	else:
		main.set_save.rpc_id(peer, account, "Hidden rabbit! +200 Rabbit Bucks · %d/%d discovered" % [found.size(), tokens.size()])
	if peer == multiplayer.get_unique_id():
		DISCOVERY.pickup(self, positions[id], "cache" if cache else "token", int(account.bucks))
	return true

# The same reading feeds the map pin and the distance text. Never expose
# treasure positions without the perk, across save slots or in a Party.
func radar_target(player_at: Vector3) -> Vector2:
	if PARTY.suspended(life.main) or not "perk_rabbit_radar" in life.main.save.get("owned", []):
		return Vector2.INF
	var nearest := Vector2.INF
	var distance_sq := 150. * 150.
	var found := collected(life.main.save)
	var here := Vector2(player_at.x,player_at.z)
	for token in tokens:
		if token.id in found: continue
		var at := authored_xz(token)
		if not at.is_finite(): continue
		var d := here.distance_squared_to(at)
		if d < distance_sq:
			nearest = at
			distance_sq = d
	return nearest

static func radar_label(player_at: Vector3, nearest: Vector2) -> String:
	if not nearest.is_finite(): return ""
	var delta := nearest - Vector2(player_at.x,player_at.z)
	var angle := atan2(delta.x,-delta.y)
	var bearing: String = ["N","NE","E","SE","S","SW","W","NW"][posmod(roundi(angle / (PI / 4.)), 8)]
	return "Hidden rabbit  ·  %s %s" % [bearing,preload("res://ui/units.gd").distance(delta.length())]

func nearest_hint(player_at: Vector3) -> String:
	return radar_label(player_at,radar_target(player_at))

func _make_cache(id: String, at: Vector3):
	var coin := Node3D.new()
	coin.position = at + Vector3.UP * 1.05
	add_child(coin)
	visuals[id] = coin
	GLINT.cache_mesh(coin)
	GLINT.star(coin, Vector3.UP * 0.55, Color(1.0, 0.84, 0.42), CACHE_DRAW + 20.0, 0.6)
	var sec := get_tree().get_first_node_in_group("secrets")
	if sec and sec.revealed(id): GLINT.beam(coin, Vector3.DOWN * 1.05, Color(1.0, 0.8, 0.35), 22.0, CACHE_DRAW + 20.0)

func _make_coin(id: String, at: Vector3):
	var coin := Node3D.new()
	coin.position = at + Vector3.UP * 1.05
	add_child(coin)
	visuals[id] = coin
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.42; mesh.bottom_radius = 0.42; mesh.height = 0.1
	mesh.radial_segments = 16; mesh.rings = 1
	disc.mesh = mesh; disc.rotation.x = PI / 2.0
	disc.material_override = gold
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	coin.add_child(disc)
	# An embossed rabbit silhouette on both faces, visible without a texture.
	for side in [-1.0, 1.0]:
		for part in [[Vector3(0,-0.07,side * 0.065), Vector3(0.20,0.22,0.035)], [Vector3(0,0.10,side * 0.065), Vector3(0.12,0.12,0.035)], [Vector3(-0.067,0.25,side * 0.065), Vector3(0.045,0.13,0.035)], [Vector3(0.067,0.25,side * 0.065), Vector3(0.045,0.13,0.035)]]:
			var mark := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 1.0; sphere.height = 2.0; sphere.radial_segments = 8; sphere.rings = 3
			mark.mesh = sphere; mark.scale = part[1]; mark.position = part[0]
			mark.material_override = relief
			mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			coin.add_child(mark)
	GLINT.star(coin, Vector3.UP * .50, Color(1.0, 0.84, 0.42), DRAW_DISTANCE + 10.0, .45)      # seen from the saddle
