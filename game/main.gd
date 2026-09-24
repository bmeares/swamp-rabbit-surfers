# Start screen, ENet session, Rabbit Bucks economy, Unity Park time trial, Swamp Rabbit Cafe shop, HUD.
# Server (or offline/host peer 1) owns economy + trial results; clients own their rider position.
extends Node3D

const PORT = 7777
const SAVE = "user://save.json"
const PRICES = {"bike": 500, "ebike": 2000, "skates": 300, "trishaw": 800}  # ebike needs bike
const SHOP_RADIUS = 3.0     # around the cafe counter point
const COUNTER = Vector3(-3.2, 1, -3.6)   # swamp_rabbit_cafe.glb local (Codex manifest)
const DOOR = Vector3(1, 0, -2.2)
const PHOTO_BUCKS = 100
const PHOTO_RADIUS = 3.0
const HOME = Vector3(0, 0, 43)           # fluor_field.glb local home plate (Codex)
const BALLS = 5
const FLIGHT = 4.0                       # s per fly ball
const BALL_GAP = 1.5
const CATCH_BUCKS = 60
const DELIVERY_BUCKS = 150
const DELIVERY_TIME = 90.0
const DELIVERY_RANGE = 600.0
const CP_RADIUS = 8.0
const RIDE_START = 300     # trishaw ride score, -10 per hard event, floor 50
const RIDE_PENALTY = 10
const RIDE_FLOOR = 50
const HARD_ACCEL = 4.0     # m/s^2
const HARD_TURN = 120.0    # deg/s
const TRAVEL_RADIUS = 5.0
const TUNNEL_BUCKS = 250  # hidden pickup in the Springer St tunnel, once per save
const PLAYER = preload("res://player/player.gd")

var args := OS.get_cmdline_user_args()
var check := "--check" in args        # headless test mode: see tools/check_multiplayer.sh
var dedicated := "--server" in args
var save := {"bucks": 0, "owned": [], "found": []}
var econ := {}                          # server: peer -> save dict
var trial := {}                         # server: peer -> {next, t0}
var lm := {}                            # landmark id -> Vector3 (from landmarks.json x/z)
var lmx := {}                           # landmark id -> Transform3D (position + heading)
var statues := []                       # landmark ids flagged "statue"
var fly := {}                           # server: peer -> fly ball state
var dlv := {}                           # server: peer -> delivery state
var balls := []                         # client: flying ball visuals
var target = null                       # client: delivery target Vector3 or null
var target_end := 0.0
var arrow: Polygon2D
var ride := {}                          # server: peer -> trishaw ride state
var passenger := Vector3.ZERO           # trail point by the Roger C. Peace center
var ride_points: Array[Vector3] = []    # 4 checkpoints around Unity Park
var clock := 0.0                        # game seconds (physics), all mini-game timing uses this
var travel: VBoxContainer
var freecam: Camera3D                   # F1 debug free-fly
var checkpoints: Array[Vector3] = []
var players := Node3D.new()
var spawner := MultiplayerSpawner.new()
var hud: Label
var shop: VBoxContainer
var menu: Control
var msg := ""

func _ready():
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		lm[l.id] = Vector3(l.x, 0, l.z)
		lmx[l.id] = Transform3D(Basis(Vector3.UP, deg_to_rad(-l.heading_deg)), lm[l.id])
		if l.get("statue"):
			statues.append(l.id)
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	checkpoints = _trial_points(wj)
	_ride_setup(wj)
	players.name = "Players"
	add_child(players)
	spawner.name = "Spawner"
	spawner.spawn_path = ^"../Players"
	spawner.spawn_function = _spawn_player
	add_child(spawner)
	if FileAccess.file_exists(SAVE):
		save = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if dedicated:
		_host(false)
	elif "--join" in args:
		_join(args[args.find("--join") + 1])
	else:
		_menu()

# --- session -------------------------------------------------------------------

func _menu():
	menu = VBoxContainer.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var title := Label.new()
	title.text = "Swamp Rabbit Surfers"
	var ip := LineEdit.new()
	ip.text = "127.0.0.1"
	ip.custom_minimum_size.x = 260
	menu.add_child(title)
	for b in [["Offline", func(): _offline()], ["Host", func(): _host(true)], ["Join", func(): _join(ip.text)]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.pressed.connect(b[1])
		menu.add_child(btn)
		if b[0] == "Join":
			menu.add_child(ip)
	var ui := CanvasLayer.new()
	ui.add_child(menu)
	add_child(ui)

func _start():
	if menu:
		menu.get_parent().queue_free()
	var t := Time.get_ticks_msec()
	var world: Node3D = load("res://world/world_builder.gd").new()
	world.name = "World"
	world.server = dedicated
	add_child(world)
	if dedicated:
		print("SERVER world built in %d ms, storefront colliders=%d" % [Time.get_ticks_msec() - t, world.stats.get("storefronts", 0)])
		return
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#84BCD7")
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.5
	add_child(env)
	for p in checkpoints:
		var ring := MeshInstance3D.new()
		ring.mesh = CylinderMesh.new()
		ring.mesh.top_radius = CP_RADIUS
		ring.mesh.bottom_radius = CP_RADIUS
		ring.mesh.height = 0.3
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.9, 0.8, 0.2, 0.5)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = m
		ring.position = p + Vector3.UP * 0.2
		add_child(ring)
	_hud()

func _offline():
	_start()
	players.add_child(_spawn_player(1))
	hello.rpc_id(1, save)

func _host(local_player: bool):
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT)
	if err != OK:
		push_error("create_server failed: %s" % err)
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(func(id): spawner.spawn(id))
	multiplayer.peer_disconnected.connect(_on_left)
	print("SERVER listening on %d" % PORT)
	_start()
	if local_player:
		spawner.spawn(1)
		hello.rpc_id(1, save)

func _join(ip: String):
	var peer := ENetMultiplayerPeer.new()
	peer.create_client(ip, PORT)
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(func(): hello.rpc_id(1, save))
	multiplayer.connection_failed.connect(func(): print("CLIENT connection failed"); get_tree().quit(1))
	multiplayer.server_disconnected.connect(func(): print("CLIENT server gone"); get_tree().quit(0 if check else 1))
	_start()

func _spawn_player(id) -> Node:
	var p: CharacterBody3D = PLAYER.new()
	p.name = str(id)
	p.position = lm.get("unity_park", Vector3.ZERO) + Vector3(8 + (int(id) % 7) * 2, 1, 0)
	return p

func _on_left(id):
	econ.erase(id)
	trial.erase(id)
	var p := players.get_node_or_null(str(id))
	if p:
		p.queue_free()
	if check:
		print("SERVER client left; peers seen=2")
		get_tree().quit(0)

func me() -> Node:
	return players.get_node_or_null(str(multiplayer.get_unique_id()))

# --- economy (server authoritative) --------------------------------------------

# ponytail: server trusts the client's local save on join; move saves server-side when bucks matter.
@rpc("any_peer", "call_local", "reliable")
func hello(client_save: Dictionary):
	var id := multiplayer.get_remote_sender_id()
	econ[id] = {"bucks": int(client_save.get("bucks", 0)), "owned": client_save.get("owned", []), "found": client_save.get("found", [])}
	if dedicated or check:
		print("SERVER hello from %d peers=%d" % [id, multiplayer.get_peers().size() + 1])
	set_save.rpc_id(id, econ[id], "Welcome! Ride the trail at Unity Park for Rabbit Bucks.")

@rpc("any_peer", "call_local", "reliable")
func buy(item: String):
	var id := multiplayer.get_remote_sender_id()
	var e: Dictionary = econ.get(id, {})
	var p := players.get_node_or_null(str(id))
	var why := ""
	if e.is_empty() or p == null or _flat(p.global_position, counter()) > SHOP_RADIUS:
		why = "Visit the Swamp Rabbit Cafe to shop."
	elif item not in PRICES or item in e.owned:
		why = "Already owned."
	elif item == "ebike" and "bike" not in e.owned:
		why = "Buy the bike first."
	elif e.bucks < PRICES[item]:
		why = "Need %d Rabbit Bucks." % PRICES[item]
	else:
		e.bucks -= PRICES[item]
		e.owned.append(item)
		why = "Bought %s! Tab / Y / Mode to switch." % item
	set_save.rpc_id(id, e, why)

@rpc("authority", "call_local", "reliable")
func set_save(s: Dictionary, text: String):
	save = s
	msg = text
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(save))
	if me():
		me().allowed = ["walk"] + save.owned

func counter() -> Vector3:
	return lmx.swamp_rabbit_cafe * COUNTER

func door() -> Vector3:
	return lmx.swamp_rabbit_cafe * DOOR

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _now() -> float:
	return clock

func _award(id: int, bucks: int, text: String):
	econ[id].bucks += bucks
	set_save.rpc_id(id, econ[id], text)

# --- photo hunt: 100 bucks once per statue per save -------------------------------

func near_statue(pos: Vector3) -> String:
	for sid in statues:
		if _flat(pos, lm[sid]) < PHOTO_RADIUS:
			return sid
	return ""

# F / gamepad X / touch "Use": statue photo, trishaw passenger pickup (fast travel opens client-side).
@rpc("any_peer", "call_local", "reliable")
func use_action():
	var id := multiplayer.get_remote_sender_id()
	var p := players.get_node_or_null(str(id))
	if p == null or not econ.has(id):
		return
	var sid := near_statue(p.global_position)
	if _flat(p.global_position, passenger) < 4.0:
		_ride_start(id, p)
	elif sid == "":
		note.rpc_id(id, "Get within 3 m of a bronze statue to take its photo.")
	elif "photo:" + sid in econ[id].found:
		note.rpc_id(id, "Already photographed.")
	else:
		econ[id].found.append("photo:" + sid)
		_award(id, PHOTO_BUCKS, "Photo! +%d Rabbit Bucks (%d/%d statues)" % [PHOTO_BUCKS,
			econ[id].found.filter(func(f): return f.begins_with("photo:")).size(), statues.size()])

# --- Fly Ball at Fluor Field (Codex landing formula, field-local coords) -------------

func _outfield(pos: Vector3) -> bool:
	var l: Vector3 = lmx.fluor_field.affine_inverse() * pos
	var theta := atan2(l.x, HOME.z - l.z)
	var r := Vector2(l.x, HOME.z - l.z).length()
	return absf(theta) <= PI / 4 and r >= 45 and r <= 123 - 34 * absf(theta / (PI / 4))

func _landing() -> Vector3:
	var theta := randf_range(-PI / 4, PI / 4)
	var r := randf_range(45, 123 - 34 * absf(theta / (PI / 4)))
	return lmx.fluor_field * Vector3(r * sin(theta), 0, HOME.z - r * cos(theta))

func _fly_tick(id: int, p: Node3D, now: float):
	var f: Dictionary = fly.get(id, {})
	var inside := _outfield(p.global_position)
	if f.is_empty():
		if inside:
			fly[id] = {"n": 0, "flying": false, "at": now + 1.0}
			_notify(id, "Fly Ball! Catch %d balls: be within 2 m where each lands." % BALLS)
		return
	if f.get("done"):
		if not inside:
			fly.erase(id)  # re-arm after leaving the outfield
		return
	if not f.flying and now >= f.at:
		f.flying = true
		f.t0 = now
		f.land = _landing()
		ball.rpc_id(id, lmx.fluor_field * HOME, f.land, FLIGHT)
	elif f.flying and now - f.t0 >= FLIGHT:
		f.flying = false
		f.n += 1
		f.at = now + BALL_GAP
		if _flat(p.global_position, f.land) <= 2.0:
			_award(id, CATCH_BUCKS, "Caught %d/%d! +%d Rabbit Bucks" % [f.n, BALLS, CATCH_BUCKS])
		else:
			_notify(id, "Missed %d/%d" % [f.n, BALLS])
		f.done = f.n >= BALLS

@rpc("authority", "call_local", "reliable")
func ball(from: Vector3, to: Vector3, secs: float):
	if hud == null:
		return
	var m := MeshInstance3D.new()
	m.mesh = SphereMesh.new()
	m.mesh.radius = 0.4
	m.mesh.height = 0.8
	add_child(m)
	var ring := MeshInstance3D.new()
	ring.mesh = CylinderMesh.new()
	ring.mesh.top_radius = 2.0
	ring.mesh.bottom_radius = 2.0
	ring.mesh.height = 0.1
	ring.position = to + Vector3.UP * 0.1
	add_child(ring)
	balls.append({"m": m, "ring": ring, "a": from, "b": to, "t0": _now(), "T": secs})

# --- cafe delivery: 3 in a row, 90 s each ---------------------------------------------

# Storefront modules within 600 m of the cafe door; the cafe is ~2.7 km from Main St, so fall back to
# a point just outside building footprints within 600 m. ponytail: fixed pool, recomputed per start.
func _delivery_targets() -> Array:
	var world := get_node_or_null("World")
	var out := []
	if world == null:
		return out
	for id in world.kit:
		for t: Transform3D in world.kit[id]:
			var front := t * Vector3(0, 0, -5.5)
			if _flat(front, door()) < DELIVERY_RANGE:
				out.append(front)
	if out.size() >= 3:
		return out
	for c: Vector2 in world.bld_spots:
		var v := Vector3(c.x, 0, c.y)
		if _flat(v, door()) < DELIVERY_RANGE and _flat(v, door()) > 60:
			out.append(v)
	return out

func _dlv_tick(id: int, p: Node3D, now: float):
	var d: Dictionary = dlv.get(id, {})
	if d.is_empty():
		if _flat(p.global_position, door()) < 2.5:
			var pool := _delivery_targets()
			if pool.size() < 3:
				return
			dlv[id] = {"n": 0, "pool": pool, "t0": now, "target": pool.pick_random()}
			deliver_to.rpc_id(id, dlv[id].target, DELIVERY_TIME)
			_notify(id, "Delivery 1/3: follow the arrow, %d s" % DELIVERY_TIME)
		return
	if _flat(p.global_position, d.target) < 4.0:
		d.n += 1
		_award(id, DELIVERY_BUCKS, "Delivered %d/3! +%d Rabbit Bucks" % [d.n, DELIVERY_BUCKS])
		if d.n >= 3:
			dlv.erase(id)
			deliver_to.rpc_id(id, Vector3.ZERO, -1.0)
			return
		d.t0 = now
		d.target = d.pool.pick_random()
		deliver_to.rpc_id(id, d.target, DELIVERY_TIME)
	elif now - d.t0 > DELIVERY_TIME:
		dlv.erase(id)
		deliver_to.rpc_id(id, Vector3.ZERO, -1.0)
		_notify(id, "Delivery failed: out of time.")

@rpc("authority", "call_local", "reliable")
func deliver_to(pos: Vector3, secs: float):
	target = pos if secs > 0 else null
	target_end = _now() + secs

# --- trishaw ride at Unity Park ----------------------------------------------------------

# Passenger waits at the trail point nearest the Roger C. Peace center; the loop is the trail vertex
# closest to ~106 m out at 45/135/225/315 deg around Unity Park (square of side ~150 m, ~600 m round).
func _ride_setup(w: Dictionary):
	var best := INF
	var near := []
	for line in w.trail:
		for q in line:
			var v := Vector3(q[0], 0, q[1])
			if v.distance_to(lm.get("roger_c_peace_center", Vector3.ZERO)) < best:
				best = v.distance_to(lm.roger_c_peace_center)
				passenger = v
			var d := v.distance_to(lm.unity_park)
			if d > 60 and d < 170:
				near.append(v)
	ride_points.clear()
	for k in 4:
		var ang := PI / 4 + k * PI / 2
		var want: Vector3 = lm.unity_park + Vector3(sin(ang), 0, -cos(ang)) * 106.0
		var pick := want
		for v: Vector3 in near:
			if v.distance_to(want) < pick.distance_to(want) or pick == want:
				pick = v
		ride_points.append(pick)

func ride_length() -> float:
	var pts: Array = [passenger] + ride_points + [passenger]
	var L := 0.0
	for i in pts.size() - 1:
		L += _flat(pts[i], pts[i + 1])
	return L

func _ride_start(id: int, p: Node3D):
	if p.mode != "trishaw":
		note.rpc_id(id, "Switch to the trishaw (Tab / Y / Mode) to give rides.")
	elif ride.has(id) or busy(id):
		note.rpc_id(id, "Finish your current mini-game first.")
	else:
		ride[id] = {"next": 0, "events": 0, "ts": clock, "pos": p.global_position, "speed": 0.0, "yaw": p.rotation.y}
		_notify(id, "Passenger aboard! Smooth ride through 4 checkpoints, then back here.")

# 10 Hz samples of the (client-synced) rider: speed change > 4 m/s^2 or turn > 120 deg/s = hard event.
# ponytail: samples synced positions, so network jitter can add events; sample on the client if it bites.
func _ride_tick(id: int, p: Node3D, now: float):
	var r: Dictionary = ride.get(id, {})
	if r.is_empty():
		return
	if p.mode != "trishaw":
		ride.erase(id)
		_notify(id, "Ride cancelled: passenger needs the trishaw.")
		return
	var dt: float = now - r.ts
	if dt >= 0.1:
		var spd := _flat(p.global_position, r.pos) / dt
		var turn := rad_to_deg(absf(wrapf(p.rotation.y - r.yaw, -PI, PI))) / dt
		if absf(spd - r.speed) / dt > HARD_ACCEL or turn > HARD_TURN:
			r.events += 1
		r.merge({"ts": now, "pos": p.global_position, "speed": spd, "yaw": p.rotation.y}, true)
	var goal: Vector3 = ride_points[r.next] if r.next < 4 else passenger
	if _flat(p.global_position, goal) < CP_RADIUS:
		r.next += 1
		if r.next > 4:
			ride.erase(id)
			var score: int = max(RIDE_FLOOR, RIDE_START - RIDE_PENALTY * r.events)
			_award(id, score, "Ride complete, %d bumps: +%d Rabbit Bucks" % [r.events, score])
		else:
			_notify(id, "Checkpoint %d/4, bumps so far: %d" % [r.next, r.events])

# --- fast travel ------------------------------------------------------------------------

func hubs() -> Array:
	return [["Downtown / Falls Park", lm.liberty_bridge + Vector3.UP],
		["Unity Park", lm.unity_park + Vector3(8, 1, 0)],
		["Swamp Rabbit Cafe", door() + Vector3.UP],
		["Travelers Rest", lmx.travelers_rest_main_st * Vector3(0, 1, -12)],
		["Furman", lmx.furman_bell_tower * Vector3(0, 1, -15)],
		["Paris Mountain State Park", lmx.paris_mountain_state_park * Vector3(0, 1, -10)]]

func busy(id: int) -> bool:
	return trial.get(id, {"next": 0}).next > 0 or (fly.has(id) and not fly[id].get("done")) or dlv.has(id) or ride.has(id)

func near_travel_point(pos: Vector3) -> bool:
	var world := get_node_or_null("World")
	if world:
		for t: Transform3D in world.props.get("trail_sign", []):
			if _flat(pos, t.origin) < TRAVEL_RADIUS:
				return true
	for id in lm:
		if _flat(pos, lm[id]) < TRAVEL_RADIUS:
			return true
	return false

@rpc("any_peer", "call_local", "reliable")
func fast_travel(hub: int):
	var id := multiplayer.get_remote_sender_id()
	var p := players.get_node_or_null(str(id))
	if p == null or hub < 0 or hub >= hubs().size():
		return
	if busy(id):
		note.rpc_id(id, "No fast travel during a mini-game.")
	elif not near_travel_point(p.global_position):
		note.rpc_id(id, "Fast travel from a trail sign or landmark.")
	else:
		teleport.rpc_id(id, hubs()[hub][1])
		note.rpc_id(id, "Welcome to %s" % hubs()[hub][0])

@rpc("authority", "call_local", "reliable")
func teleport(pos: Vector3):
	var p := me()
	if p:
		p.global_position = pos
		p.speed = 0.0
		p.velocity = Vector3.ZERO

func _travel_menu():
	travel.visible = not travel.visible
	if travel.visible and travel.get_child_count():
		travel.get_child(0).grab_focus()

# --- debug free-fly camera (F1, debug builds) ----------------------------------------------

func _unhandled_input(e):
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F1 and OS.is_debug_build() and hud:
		if freecam:
			freecam.queue_free()
			freecam = null
			if me(): me().set_physics_process(true)
		else:
			freecam = Camera3D.new()
			freecam.far = 6000
			add_child(freecam)
			var from: Vector3 = me().global_position if me() else Vector3.ZERO
			freecam.global_position = from + Vector3(0, 120, 120)
			freecam.look_at(from)
			freecam.make_current()
			if me(): me().set_physics_process(false)  # rider parks while flying
	elif freecam and e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		freecam.rotation.y -= e.relative.x * 0.004
		freecam.rotation.x = clampf(freecam.rotation.x - e.relative.y * 0.004, -1.5, 1.5)

# WASD / arrows move, Q/E down/up, Shift x4, right-drag to look.
func _fly_cam(dt: float):
	var v := Vector3(Input.get_axis("move_left", "move_right"), 0, Input.get_axis("move_forward", "move_back"))
	v.y = float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	var spd := 40.0 * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	freecam.global_position += freecam.global_transform.basis * v * spd * dt

# --- time trial (server authoritative) -----------------------------------------

# Three trail vertices near Unity Park: south-most, middle, north-most within 400 m.
func _trial_points(w: Dictionary) -> Array[Vector3]:
	var near := []
	for line in w.trail:
		for q in line:
			var v := Vector3(q[0], 0, q[1])
			if v.distance_to(lm.unity_park) < 400:
				near.append(v)
	near.sort_custom(func(a, b): return a.z > b.z)
	if near.size() < 3:
		return [lm.unity_park + Vector3(0, 0, 150), lm.unity_park, lm.unity_park + Vector3(0, 0, -150)]
	return [near[0], near[near.size() / 2], near[-1]]

func _physics_process(dt):
	clock += dt
	if freecam:
		_fly_cam(dt)
	if not multiplayer.is_server():
		return
	var now := clock
	for p in players.get_children():
		var id := p.name.to_int()
		if econ.has(id):
			_fly_tick(id, p, now)
			_dlv_tick(id, p, now)
			_ride_tick(id, p, now)
		if econ.has(id) and "springer_tunnel" not in econ[id].found and p.global_position.distance_to(lm.springer_street_tunnel) < 2.5:
			econ[id].found.append("springer_tunnel")
			econ[id].bucks += TUNNEL_BUCKS
			set_save.rpc_id(id, econ[id], "Secret Springer St tunnel stash! +%d Rabbit Bucks" % TUNNEL_BUCKS)
		var t: Dictionary = trial.get(id, {"next": 0, "t0": 0.0})
		if p.global_position.distance_to(checkpoints[t.next]) > CP_RADIUS:
			continue
		if t.next == 0:
			t.t0 = now
			_notify(id, "Time trial started! Checkpoint 1/3")
		elif t.next < 2:
			_notify(id, "Checkpoint %d/3  %.1fs" % [t.next + 1, now - t.t0])
		t.next += 1
		if t.next == 3 and econ.has(id):
			var secs: float = now - t.t0
			var award := clampi(int(400 - secs * 2), 50, 400)
			econ[id].bucks += award
			set_save.rpc_id(id, econ[id], "Finished in %.1fs: +%d Rabbit Bucks" % [secs, award])
			t.next = 0
		trial[id] = t

func _notify(id: int, text: String):
	note.rpc_id(id, text)

@rpc("authority", "call_local", "reliable")
func note(text: String):
	msg = text

# --- HUD / shop / touch ----------------------------------------------------------

func _hud():
	var ui := CanvasLayer.new()
	add_child(ui)
	hud = Label.new()
	hud.position = Vector2(16, 16)
	hud.add_theme_font_size_override("font_size", 22)
	ui.add_child(hud)
	shop = VBoxContainer.new()
	shop.position = Vector2(16, 120)
	for item in PRICES:
		var b := Button.new()
		b.name = item
		b.text = "%s  %d" % [item, PRICES[item]]
		b.pressed.connect(func(): buy.rpc_id(1, item))
		shop.add_child(b)
	ui.add_child(shop)
	travel = VBoxContainer.new()
	travel.position = Vector2(480, 200)
	travel.visible = false
	for i in hubs().size():
		var b := Button.new()
		b.text = "Travel: " + hubs()[i][0]
		b.pressed.connect(func(): fast_travel.rpc_id(1, i); travel.visible = false)
		travel.add_child(b)
	var close := Button.new()
	close.text = "Cancel"
	close.pressed.connect(func(): travel.visible = false)
	travel.add_child(close)
	ui.add_child(travel)
	var pm := MeshInstance3D.new()  # waiting trishaw passenger
	pm.mesh = CapsuleMesh.new()
	pm.position = passenger + Vector3.UP
	pm.material_override = StandardMaterial3D.new()
	pm.material_override.albedo_color = Color("#DF725F")
	add_child(pm)
	var pl := Label3D.new()
	pl.text = "Passenger (trishaw, F)"
	pl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pl.position = passenger + Vector3.UP * 2.6
	add_child(pl)
	arrow = Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(0, -28), Vector2(18, 18), Vector2(0, 8), Vector2(-18, 18)])
	arrow.color = Color("#DFA63D")
	arrow.position = Vector2(640, 70)
	ui.add_child(arrow)
	if DisplayServer.is_touchscreen_available():
		var ph := Button.new()
		ph.text = "Use"
		ph.custom_minimum_size = Vector2(120, 120)
		ph.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		ph.position += Vector2(-300, -160)
		ph.button_down.connect(func(): Input.action_press("use"))
		ph.button_up.connect(func(): Input.action_release("use"))
		ui.add_child(ph)
		var stick := Stick.new()
		stick.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
		stick.position += Vector2(40, -260)
		stick.size = Vector2(220, 220)
		ui.add_child(stick)
		var mode := Button.new()
		mode.text = "Mode"
		mode.custom_minimum_size = Vector2(120, 120)
		mode.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		mode.position += Vector2(-160, -160)
		mode.button_down.connect(func(): Input.action_press("cycle_mode"))
		mode.button_up.connect(func(): Input.action_release("cycle_mode"))
		ui.add_child(mode)

func _process(_dt: float):
	if check and not dedicated and me() and multiplayer.get_peers().size() + 1 == 2 and "bucks" in save and msg != "":
		print("CLIENT peers=2 own_player_spawned=true bucks=%d" % save.bucks)
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		get_tree().quit(0)
		check = false
	if hud == null:
		return
	var p := me()
	var extra := ""
	if p and Input.is_action_just_pressed("use"):
		if near_statue(p.global_position) != "" or _flat(p.global_position, passenger) < 4.0:
			use_action.rpc_id(1)
		elif near_travel_point(p.global_position):
			_travel_menu()
	if p and near_statue(p.global_position) != "" and "photo:" + near_statue(p.global_position) not in save.get("found", []):
		extra = "\nPhoto op! Press F / X / Use"
	elif p and _flat(p.global_position, passenger) < 4.0:
		extra = "\nPassenger waiting: F to pick up (trishaw only)"
	elif p and near_travel_point(p.global_position):
		extra = "\nF: fast travel"
	arrow.visible = p != null and target != null
	if arrow.visible:
		var local: Vector3 = p.global_transform.basis.inverse() * (target - p.global_position)
		arrow.rotation = atan2(local.x, -local.z)
		extra += "\nDelivery: %d m, %d s left" % [_flat(p.global_position, target), maxf(0, target_end - _now())]
	for bl in balls.duplicate():
		var u := clampf((_now() - bl.t0) / bl.T, 0, 1)
		bl.m.position = bl.a.lerp(bl.b, u) + Vector3.UP * (1 + 120 * u * (1 - u))  # apex ~31 m
		if u >= 1:
			bl.m.queue_free()
			bl.ring.queue_free()
			balls.erase(bl)
	hud.text = "Rabbit Bucks: %d   Mode: %s\n%s%s" % [save.bucks, p.mode if p else "-", msg, extra]
	var coin := get_node_or_null("World/springer_street_tunnel/pickup")
	if coin:
		coin.visible = "springer_tunnel" not in save.get("found", [])
		coin.rotation.y += _dt * 3
	shop.visible = p != null and _flat(p.global_position, counter()) < SHOP_RADIUS
	if shop.visible and Input.is_action_just_pressed("interact") and not shop.get_viewport().gui_get_focus_owner():
		for b: Button in shop.get_children():  # E / gamepad A focuses the shop; A (ui_accept) then buys
			if not b.disabled:
				b.grab_focus()
				break
	for b in shop.get_children():
		b.disabled = b.name in save.owned or (b.name == "ebike" and "bike" not in save.owned)

# On-screen joystick feeding the same input actions as keyboard/gamepad.
# ponytail: one touch at a time (emulated mouse); switch to InputEventScreenTouch indices for multitouch.
class Stick extends Control:
	var knob := Vector2.ZERO
	func _gui_input(e):
		if e is InputEventMouseButton and not e.pressed:
			knob = Vector2.ZERO
		elif e is InputEventMouseButton or (e is InputEventMouseMotion and e.button_mask):
			knob = ((e.position - size / 2) / (size.x / 2)).limit_length(1.0)
		for a in [["move_right", knob.x], ["move_left", -knob.x], ["move_back", knob.y], ["move_forward", -knob.y]]:
			if a[1] > 0.1: Input.action_press(a[0], a[1])
			else: Input.action_release(a[0])
		queue_redraw()
	func _draw():
		draw_circle(size / 2, size.x / 2, Color(1, 1, 1, 0.2))
		draw_circle(size / 2 + knob * size.x / 2, size.x / 6, Color(1, 1, 1, 0.6))
