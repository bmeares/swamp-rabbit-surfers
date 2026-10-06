# Net autoload: co-op listen server over ENet for up to 8 riders (DESIGN.md "Multiplayer").
# Host / Join from the title screen (attached at runtime under New Game). The join code is 6 Crockford
# base-32 characters = the host IPv4 (first octet from a small table, 24 bits verbatim), port 7777 UDP.
# Rides reuse main.gd's MultiplayerSpawner + player Sync (clients own their movement); the host owns time,
# season, weather, the calendar and active events, the crowd seed and every Rabbit Buck (main.econ).
# Also: name tags, party markers on the map, text chat with 5 quick phrases (1-5, T to type: the `chat` action), the trishaw
# passenger seat (F next to a friend's trishaw), races (quick phrase 3, plus race_started/finished hooks).
# Saves stay local (main.gd's hello/set_save); shared event progress lives in Events.shared on the host.
extends Node

const PORT := 7777
const MAX_PLAYERS := 8
const PHRASES := ["On your left!", "Hammock time", "Race to the Cafe?", "Look at that view", "Wave"]
const ABC := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const FIRST := [10, 192, 172, 100, 127, 169]  # first octets a code can carry (6 bits, room for 64)
const RACE_BONUS := 50
const RACE_WINDOW := 15.0   # s: two riders starting the same activity this close together are racing
const CAFE_RACE_R := 80.0   # riders this close to the caller join the race to the Cafe
const EVENTS := preload("res://events/events.gd")
const PLAYER := preload("res://player/player.gd")

var code := ""
var host_ip := ""
var names := {}             # peer id -> display name (host-owned, replicated)
var my_name := OS.get_environment("USER").capitalize() if OS.get_environment("USER") != "" else "Rider"
var crowd_seed := 0
var chat := []              # [secs, from, text]
var status := ""
var races := {}             # host: kind -> {starts: {id: t}, won: bool, target?, riders?}
var riding_with: Node3D     # local rider sits in this friend's trishaw
var last_world := {}        # client: last world_state from the host
var time_delta_s := -1.0    # client: |host hour - our hour| in real seconds at the last pong
var clock := 0.0
var _state_t := 0.0
var _tag_t := 0.0
var ui := CanvasLayer.new()
var log_label := Label.new()
var line := LineEdit.new()
var info := Label.new()
var overlay: Control
signal chat_received(from: String, text: String)
signal state_received(s: Dictionary)

func _ready():
	name = "Net"
	process_mode = Node.PROCESS_MODE_ALWAYS
	ui.layer = 7
	add_child(ui)
	log_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	log_label.position += Vector2(16, -230)
	log_label.theme_type_variation = "HudPill"
	log_label.add_theme_font_size_override("font_size", 15)
	ui.add_child(log_label)
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	line.position += Vector2(16, -70)
	line.custom_minimum_size = Vector2(420, 0)
	line.placeholder_text = "Say something (Enter)"
	line.max_length = 120
	line.visible = false
	line.text_submitted.connect(func(t): say(t); _close_chat())
	ui.add_child(line)
	info.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	info.position += Vector2(-360, 84)  # under the touch chips / fps pill
	info.custom_minimum_size = Vector2(340, 0)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.theme_type_variation = "HudPillCaps"
	ui.add_child(info)

func main() -> Node:
	return get_tree().root.get_node_or_null("Main")

func ev() -> Node:
	return get_node_or_null("/root/Events")

func online() -> bool:
	return multiplayer.multiplayer_peer is ENetMultiplayerPeer

func is_host() -> bool:
	return online() and multiplayer.is_server()

# --- join codes -----------------------------------------------------------------------------------

static func encode(ip: String) -> String:
	var o := ip.strip_edges().split(".")
	if o.size() != 4 or FIRST.find(int(o[0])) < 0:
		return ""
	var v: int = (FIRST.find(int(o[0])) << 24) | (int(o[1]) << 16) | (int(o[2]) << 8) | int(o[3])
	var s := ""
	for k in 6:
		s = ABC[v & 31] + s
		v >>= 5
	return s

static func decode(c: String) -> String:  # a code, or an IP passed through
	c = c.strip_edges().to_upper()
	if c.count(".") == 3:
		return c
	c = c.replace("O", "0").replace("I", "1").replace("L", "1")
	if c.length() != 6:
		return ""
	var v := 0
	for ch in c:
		if ABC.find(ch) < 0:
			return ""
		v = v * 32 + ABC.find(ch)
	if (v >> 24) >= FIRST.size():
		return ""
	return "%d.%d.%d.%d" % [FIRST[v >> 24], (v >> 16) & 255, (v >> 8) & 255, v & 255]

static func lan_ip() -> String:
	var best := "127.0.0.1"
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and encode(a) != "":
			if a.begins_with("192.168.") or best == "127.0.0.1":
				best = a
	return best

# --- session --------------------------------------------------------------------------------------

func host(typed_ip := "") -> Error:
	var m := main()
	if m == null or online():
		return ERR_UNAVAILABLE
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		status = "Could not host on UDP %d (%s)" % [PORT, error_string(err)]
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_on_peer):
		multiplayer.peer_connected.connect(_on_peer)
		multiplayer.peer_disconnected.connect(_on_gone)
	host_ip = typed_ip.strip_edges() if typed_ip.strip_edges() != "" else lan_ip()
	code = encode(host_ip)
	names = {1: my_name}
	crowd_seed = randi()
	status = "Hosting"
	if m.me():
		m.me().free()  # the offline rider becomes the replicated host rider
	m.hello.rpc_id(1, m.save)  # econ first: content.gd reads it as soon as a rider exists
	m.spawner.spawn(1)
	if m.menus and m.menus.title_ui:
		var fresh := not FileAccess.file_exists(m.SAVE)
		await m.begin(fresh)
		if fresh: m.hello.rpc_id(1, m.save)
	print("NET host code=%s ip=%s port=%d" % [code, host_ip, PORT])
	return OK

func join(c: String) -> Error:
	var m := main()
	var ip := decode(c)
	if m == null or online():
		return ERR_UNAVAILABLE
	if ip == "":
		status = "That code does not look right (6 letters/digits, or an IP)."
		return ERR_INVALID_PARAMETER
	# b36: from the title the world isn't built yet, and building it blocks the main loop for a long time (~50 s
	# headless). Connected through that, ENet's retransmit backoff leaves the host's packets 25-60 s late afterwards
	# (time sync, chat and rides all lag). So build first, then connect.
	if m.menus and m.menus.title_ui and not m.has_node("World") and m.has_method("_start"):
		_build_then_connect(ip)
		return OK
	return _connect(ip)

var _joining_build := false
func _build_then_connect(ip: String):
	if _joining_build: return
	_joining_build = true
	var m := main()
	status = "Getting Greenville ready..."
	var l: Control = m.menus.show_loading() if m.menus and m.menus.has_method("show_loading") else null
	await get_tree().process_frame
	await get_tree().process_frame
	await m._start(true)
	while not m.world_ready:
		await get_tree().process_frame
	if is_instance_valid(l): l.queue_free()  # begin() shows its own loading screen once we're connected
	_joining_build = false
	if not online():
		_connect(ip)

func _connect(ip: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		status = "Could not join %s (%s)" % [ip, error_string(err)]
		return err
	multiplayer.multiplayer_peer = peer
	_patient(peer, 1, false)  # b36: the client's world build can still block a frame for a while
	host_ip = ip
	code = encode(ip)
	status = "Joining %s..." % ip
	if not multiplayer.connected_to_server.is_connected(_on_joined):
		multiplayer.connected_to_server.connect(_on_joined)
		multiplayer.connection_failed.connect(_on_failed)
		multiplayer.server_disconnected.connect(_on_host_gone)
	return OK

func _on_joined():
	var m := main()
	status = "Joined"
	_patient(multiplayer.multiplayer_peer, 1)
	m.hello.rpc_id(1, m.save)
	set_name_rpc.rpc_id(1, my_name)
	if m.menus and m.menus.title_ui and m.has_method("begin") and not m.get("begin_pending"):
		await m.begin(false, true)  # b36: title-first start-up: the client's world builds now (it never did: joining hid the title over nothing)
	elif m.menus:
		m.menus.hide_title()
	if m.env:
		m.env.frozen = false
	print("NET joined as %d" % multiplayer.get_unique_id())

func _on_failed():
	status = "Could not reach %s:%d" % [host_ip, PORT]
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _on_host_gone():
	var m := main()
	status = "The host left."
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if ev(): ev().forced = null
	for p in m.players.get_children():
		p.queue_free()
	m.menus.show_title()

# b36: a co-op client builds its world after connecting, and that can block one frame for up to a minute on slow
# machines; ENet's default (~5-30 s) then drops the peer. Give both sides of the link a generous timeout.
const PEER_TIMEOUT_MIN_MS := 60000
const PEER_TIMEOUT_MAX_MS := 120000
# That long block also drops ENet's packet throttle to its floor, which caps reliable data in flight, and the default
# recovery (+2/32 every 5 s) took ~80 s: world_state and a pong arrived 25+ s late. Recover in 0.5 s steps instead,
# and ping every 100 ms for the first two minutes so the round-trip estimate settles quickly too.
func _patient(peer, id: int, connected := true):
	if not (peer is ENetMultiplayerPeer): return
	var pp: ENetPacketPeer = peer.get_peer(id)
	if pp == null: return
	pp.set_timeout(32, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)
	if not connected: return  # throttle / ping settings only once the link is up (_on_joined / _on_peer)
	pp.ping_interval(100)
	pp.throttle_configure(500, 8, 2)
	get_tree().create_timer(120.0).timeout.connect(func():
		if is_instance_valid(pp) and pp.is_active(): pp.ping_interval(500))

func _on_peer(id: int):
	_patient(multiplayer.multiplayer_peer, id)
	main().spawner.spawn(id)
	world_state.rpc_id(id, _state())

func _on_gone(id: int):
	names.erase(id)
	main()._on_left(id)

# --- host-authoritative world state ---------------------------------------------------------------

func _state() -> Dictionary:
	var e: Node = main().env
	var v := ev()
	return {"hour": e.hour if e else 12.0, "day": e.day if e else 0, "season": e.season if e else "fall", "frozen": e.frozen if e else true,
		"epoch": v.epoch if v else {}, "active": v.active if v else [], "banner": v.banner if v else "", "weather": v.weather if v else "clear",
		"seed": crowd_seed, "names": names, "shared": v.shared if v else {},
		"wx": get_node("/root/Weather").snapshot() if has_node("/root/Weather") else {}}

@rpc("authority", "call_remote", "reliable")
func world_state(s: Dictionary):
	var e: Node = main().env if main() else null
	if e:
		e.day = int(s.day)
		e.frozen = bool(s.frozen)
		if e.season != s.season:
			e.set_season(s.season)
		if absf(wrapf(s.hour - e.hour, -12.0, 12.0)) * e.secs_per_hour(e.hour) > 0.5:
			e.set_hour(s.hour)
	var v := ev()
	if v:
		if not s.epoch.is_empty(): v.epoch = s.epoch
		v.forced = s.active
		v.weather = s.weather
		v.shared = s.shared
	if not s.get("wx", {}).is_empty() and has_node("/root/Weather"):
		get_node("/root/Weather").apply_remote(s.wx)
	names = s.names
	crowd_seed = int(s.seed)
	last_world = s
	state_received.emit(s)

@rpc("any_peer", "call_remote", "reliable")
func ping_rpc():
	var e: Node = main().env
	pong_rpc.rpc_id(multiplayer.get_remote_sender_id(), e.hour, e.day)

@rpc("authority", "call_remote", "reliable")
func pong_rpc(h: float, _d: int):
	var e: Node = main().env
	time_delta_s = absf(wrapf(h - e.hour, -12.0, 12.0)) * e.secs_per_hour(e.hour)

@rpc("any_peer", "call_remote", "reliable")
func set_name_rpc(n: String):
	names[multiplayer.get_remote_sender_id()] = n.strip_edges().left(20)
	_state_t = 0.0  # push names now

# --- chat -----------------------------------------------------------------------------------------

func say(text: String):
	if text.strip_edges() != "":
		chat_up.rpc_id(1, text)

func phrase(i: int):
	say(PHRASES[i])

# Wardrobe (docs/CHECKPOINT-wardrobe.md): the host keeps each rider's look in its econ copy so set_save never
# brings back an old one; peers see the rider change through player.gd's Sync (".:appearance").
func send_appearance(a: Dictionary):
	var m := main()
	if m == null or multiplayer.multiplayer_peer == null:
		return
	appearance_up.rpc_id(1, a)

@rpc("any_peer", "call_local", "reliable")
func appearance_up(a: Dictionary):
	if not multiplayer.is_server():
		return
	var m := main()
	var id := multiplayer.get_remote_sender_id()
	if m and m.econ.has(id):
		var look: Dictionary = m.PLAYER.normalize(a)
		m.econ[id].appearance = look
		m.econ[id].outfit = look.outfit

@rpc("any_peer", "call_local", "reliable")
func chat_up(text: String):
	var who := multiplayer.get_remote_sender_id()
	text = text.strip_edges().left(120)
	chat_down.rpc(names.get(who, my_name if who == 1 else "Rider %d" % who), text)
	if text == PHRASES[2]:
		_race_cafe(who)

@rpc("authority", "call_local", "reliable")
func chat_down(from: String, text: String):
	chat.append([clock, from, text])
	chat_received.emit(from, text)

func _close_chat():
	line.visible = false
	line.text = ""
	line.release_focus()
	var p: Node = main().me() if main() else null
	if p and riding_with == null: p.parked = false

func _unhandled_input(e):
	var m := main()
	if not (e is InputEventKey and e.pressed and not e.echo) or m == null or m.me() == null or get_tree().paused or line.visible:
		return
	if e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_5:
		phrase(e.physical_keycode - KEY_1)
	elif e.is_action_pressed("chat"):  # T (Bike Taxi is C / call_taxi)
		line.visible = true
		line.grab_focus.call_deferred()
		m.me().parked = true
	else:
		return
	get_viewport().set_input_as_handled()

# --- races ----------------------------------------------------------------------------------------

func _race_cafe(caller: int):
	var m := main()
	var c: Node3D = m.players.get_node_or_null(str(caller))
	if c == null: return
	var riders: Array = m.players.get_children().filter(func(p): return p.global_position.distance_to(c.global_position) < CAFE_RACE_R).map(func(p): return p.name.to_int())
	races.cafe = {"riders": riders, "t0": clock, "target": m.door(), "won": false}
	for id in riders:
		m._notify(id, "Race to the Swamp Rabbit Cafe! First to the door wins +%d." % RACE_BONUS)

# Hooks from main.gd (host): a delivery / time trial began or finished for peer id. Two riders starting the
# same kind within RACE_WINDOW race it; the first finisher gets the bonus.
func race_started(id: int, kind: String):
	var r: Dictionary = races.get(kind, {})
	if r.is_empty() or r.won or clock - r.starts.values().min() > RACE_WINDOW:
		r = {"starts": {}, "won": false}
	r.starts[id] = clock
	races[kind] = r
	if r.starts.size() >= 2:
		for p in r.starts:
			main()._notify(p, "Race on! First to finish the %s gets +%d." % [kind, RACE_BONUS])

func race_finished(id: int, kind: String):
	var r: Dictionary = races.get(kind, {})
	if r.is_empty() or r.won or not r.starts.has(id) or r.starts.size() < 2:
		return
	r.won = true
	main()._award(id, RACE_BONUS, "First to finish the %s! +%d Rabbit Bucks" % [kind, RACE_BONUS])
	for p in r.starts:
		if p != id: main()._notify(p, "%s won the %s race." % [names.get(id, "A friend"), kind])

# --- per frame --------------------------------------------------------------------------------------

func _physics_process(dt):
	clock += dt
	var m := main()
	if m == null: return
	var me: Node3D = m.me()
	if riding_with and me:  # passenger: glued to the driver's seat
		if not is_instance_valid(riding_with) or riding_with.mode != "trishaw":
			hop_off()
		else:
			me.global_transform = riding_with.global_transform * Transform3D(Basis(), PLAYER.trishaw_seat() + Vector3.DOWN * PLAYER.SEAT_HIP)  # trishaw `seat`
			me.velocity = Vector3.ZERO
	if not is_host(): return
	_state_t -= dt
	if _state_t <= 0.0:
		_state_t = 1.0
		world_state.rpc(_state())
	var r: Dictionary = races.get("cafe", {})
	if not r.is_empty() and not r.won:
		for id in r.riders:
			var p: Node3D = m.players.get_node_or_null(str(id))
			if p and Vector2(p.global_position.x - r.target.x, p.global_position.z - r.target.z).length() < 6.0:
				r.won = true
				m._award(id, RACE_BONUS, "Won the race to the Cafe! +%d Rabbit Bucks" % RACE_BONUS)
				for o in r.riders:
					if o != id: m._notify(o, "%s won the race to the Cafe." % names.get(id, "A friend"))
		if clock - r.t0 > 600.0:
			races.erase("cafe")

func hop_off():
	var me: Node3D = main().me()
	riding_with = null
	if me:
		me.parked = false
		me.hold_clip = ""
		me.global_position += me.global_basis.x * 1.5

func _process(dt):
	var m := main()
	if m == null: return
	if m.world_ready and m.menus and m.menus.title_ui and not m.menus.title_ui.has_meta("net"):
		_attach_title(m.menus, m.menus.title_ui)
	var me: Node3D = m.me()
	var photo: bool = m.content != null and m.content.photo_cam != null
	ui.visible = me != null and not photo and m.menus.title_ui == null
	var now := clock
	log_label.text = "\n".join(chat.filter(func(c): return now - c[0] < 12.0).slice(-6).map(func(c): return "%s: %s" % [c[1], c[2]]))
	info.text = ("Co-op code %s  (%s)  %d / %d riders\n" % [code if code else "-", host_ip, m.players.get_child_count(), MAX_PLAYERS] if is_host() else ("Co-op with %s\n" % host_ip if online() else "")) + ("T chat   1-5 quick phrases" if online() else "")
	log_label.visible = log_label.text != ""
	info.visible = info.text != ""
	if me and online() and Input.is_action_just_pressed("use") and not line.visible:
		if riding_with:
			hop_off()
		elif me.mode == "walk":
			for p: Node3D in m.players.get_children():
				if p != me and p.mode == "trishaw" and p.global_position.distance_to(me.global_position) < 3.0:
					riding_with = p
					me.parked = true
					me.hold_clip = "sit"
					say("hops into %s's trishaw" % names.get(p.name.to_int(), "a friend"))
					break
	_tag_t -= dt
	if _tag_t <= 0.0:
		_tag_t = 0.3
		for p: Node3D in m.players.get_children():
			if p == me: continue
			var tag: Label3D = p.get_node_or_null("NameTag")
			if tag == null:
				tag = Label3D.new()
				tag.name = "NameTag"
				tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				tag.no_depth_test = true
				tag.fixed_size = true
				tag.pixel_size = 0.0012
				tag.font_size = 28
				tag.outline_size = 8
				tag.position.y = 2.3
				tag.visibility_range_end = 400.0
				p.add_child(tag)
			var nm: String = names.get(p.name.to_int(), "Rider")
			if tag.text != nm:
				tag.text = nm
				preload("res://content/content.gd").style_tag(tag, 1.0, false, 28)
				tag.no_depth_test = true
				tag.fixed_size = true
				tag.pixel_size = 0.0012
			tag.visible = not photo
	if m.get("map") and overlay == null:
		overlay = EVENTS.MapOverlay.new()
		overlay.painter = _paint_party
		m.map.add_child(overlay)

func _paint_party(o: Control):
	var m := main()
	var mp: Control = o.get_parent()
	var font := o.get_theme_default_font()
	for p: Node3D in m.players.get_children():
		var at: Vector2 = mp.to_map(Vector2(p.global_position.x, p.global_position.z))
		var mine: bool = p == m.me()
		o.draw_circle(at, 6.0, Color("#5FB3E0") if not mine else Color.WHITE)
		o.draw_string(font, at + Vector2(8, 14), "You" if mine else names.get(p.name.to_int(), "Rider"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#CFEAFF"))

# Title screen: Co-op (Host / Join) under New Game.
func _attach_title(menus: Node, t: Control):
	if OS.has_feature("web"):
		return  # web tier: no ENet in browsers, no co-op panel
	t.set_meta("net", true)
	var boxes := t.get_children().filter(func(c): return c is VBoxContainer)
	if boxes.is_empty() or not boxes[0].has_node("NewGame"):
		return
	var box: VBoxContainer = boxes[0]
	var coop := VBoxContainer.new()
	coop.visible = false
	var ipf := LineEdit.new()
	ipf.placeholder_text = "Optional: IP friends should use (VPN / public)"
	var jf := LineEdit.new()
	jf.placeholder_text = "Join code or host IP"
	var st := Label.new()
	st.name = "CoopStatus"
	ipf.name = "HostIP"
	jf.name = "JoinCode"
	st.autowrap_mode = TextServer.AUTOWRAP_WORD
	st.custom_minimum_size.x = 360
	coop.add_child(menus._label("Host: friends join with your code"))
	coop.add_child(ipf)
	coop.add_child(menus._button("Host co-op (up to %d riders)" % MAX_PLAYERS, func(): await host(ipf.text); if is_instance_valid(st): st.text = status))  # hosting leaves the title
	coop.add_child(menus._label("Join a friend"))
	coop.add_child(jf)
	coop.add_child(menus._button("Join", func(): join(jf.text); st.text = status))
	coop.add_child(st)
	var b: Button = menus._button("Co-op", func(): coop.visible = not coop.visible; st.text = status)
	var i: int = box.get_node("NewGame").get_index() + 1
	box.add_child(b)
	box.move_child(b, i)
	box.add_child(coop)
	box.move_child(coop, i + 1)
