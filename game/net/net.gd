# Net autoload: co-op listen server for up to 12 riders (DESIGN.md "Multiplayer").
# b51: friends join from the title (Play with Friends > Join a friend online); a game invites from Pause > Friends. b48 online (docs/CHECKPOINT-b48-online.md):
# the main path is an online room through our relay (relay_peer.gd -> wss://swamprabbitsurfers.com/relay/): the host
# gets a 5-character room code, friends type it, no router setup. LAN stays as a fallback over ENet: its join code is
# 6 Crockford base-32 characters = the host IPv4 (first octet from a small table, 24 bits verbatim), port 7777 UDP.
# Both paths shake hands on the game version first (SceneMultiplayer auth) so mismatched builds get "Update to play".
# Rides reuse main.gd's MultiplayerSpawner + player Sync (clients own their movement); the host owns time,
# season, weather, the calendar and active events, the crowd seed and every Rabbit Buck (main.econ).
# Also: name tags, party markers on the map, text chat with 5 quick phrases (1-5, T to type: the `chat` action), the trishaw
# passenger seat (F next to a friend's trishaw), races (quick phrase 3, plus race_started/finished hooks).
# Saves stay local (main.gd's hello/set_save); shared event progress lives in Events.shared on the host.
extends Node

const PORT := 7777
const MAX_PLAYERS := preload("res://coop/seat_limits.gd").MAX_PLAYERS
const PHRASES := ["On your left!", "Hammock time", "Race to the Cafe?", "Look at that view", "Wave"]
const ABC := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const FIRST := [10, 192, 172, 100, 127, 169]  # first octets a code can carry (6 bits, room for 64)
const RACE_BONUS := 50
const RACE_WINDOW := 15.0   # s: two riders starting the same activity this close together are racing
const CAFE_RACE_R := 80.0   # riders this close to the caller join the race to the Cafe
const EVENTS := preload("res://events/events.gd")
const RELAY := preload("res://net/relay_peer.gd")
const RELAY_URL := "wss://swamprabbitsurfers.com/relay/"
const ROOM_LEN := 5
const PLAYER := preload("res://player/player.gd")

var code := ""
var host_ip := ""
var room := ""              # online room code (relay), "" on LAN
var notice := ""            # why the last session ended; the title's Co-op panel opens on it
var _busy := false          # opening / checking a room
var _status_label: Label
var names := {}             # peer id -> display name (host-owned, replicated)
# b75: the display name must never come from the OS user. `OS.get_environment("USER").capitalize()` put a personal
# machine name ("Bmeares") on name tags, in chat and in the Friends list. SRS_NAME overrides; otherwise a neutral
# trail name is chosen once per session.
const RIDER_NAMES := ["Rider", "Cyclist", "Skater", "Paddler", "Wanderer", "Cruiser", "Pedaler", "Trailblazer"]
var my_name := _default_name()

static func _default_name() -> String:
	var override := OS.get_environment("SRS_NAME").strip_edges()
	if override != "": return override
	return RIDER_NAMES[randi() % RIDER_NAMES.size()]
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
	var p := multiplayer.multiplayer_peer
	return p != null and not (p is OfflineMultiplayerPeer)

static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))

static func relay_url() -> String:
	# Allow the editor to use a loopback relay for integration tests.
	if not OS.has_feature("editor"):
		return RELAY_URL
	var override := OS.get_environment("SRS_RELAY_URL")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--relay="):
			override = a.trim_prefix("--relay=")
			break
	const LOOPBACK := "ws://127.0.0.1:"
	if override.begins_with(LOOPBACK):
		var port := override.trim_prefix(LOOPBACK).trim_suffix("/")
		if port.is_valid_int() and int(port) > 0 and int(port) <= 65535:
			return override
	return RELAY_URL

static func room_code(c: String) -> String:  # "abc-de" -> "ABCDE"; "" when it isn't a room code (LAN code / IP)
	c = c.strip_edges().to_upper().replace("-", "").replace(" ", "")
	c = c.replace("O", "0").replace("I", "1").replace("L", "1").replace("U", "V")
	if c.length() != ROOM_LEN: return ""
	for ch in c:
		if ABC.find(ch) < 0: return ""
	return c

# Player-facing words for a relay peer's error (US English, tools/check_us_locale.py).
static func explain(why: String, host_game := "", c := "") -> String:
	match why:
		"no_room": return "No room %s. Check the code with your friend; rooms close when the host leaves." % c
		"version", "proto": return "Update to play together: the host has version %s, you have %s." % [host_game, game_version()] if host_game != "" else "Update to play together: this room runs a different version of the game."
		"full": return "Room %s is full (%d riders)." % [c, MAX_PLAYERS]
		"busy": return "The online server is busy right now. Try again in a few minutes."
		"rate": return "Too many tries. Wait a minute, then try again."
		"host_left": return "The host left, so the room closed."
		"kicked": return "The host closed your connection."
		"idle": return "The room closed after a long quiet spell."
		"unreachable": return "Could not reach the online server. Check your internet connection."
	return "Lost the connection to the room."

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

# Joining and hosting can start from the title, bypassing the slot picker.
func _profile_ready(m: Node) -> bool:
	if m.has_method("prepare_online_profile") and not m.prepare_online_profile():
		status = "Check your storage and choose a readable ride in Game Slots."
		return false
	return true

func host(typed_ip := "") -> Error:  # LAN (ENet, UDP 7777)
	var m := main()
	if m == null or online() or _busy or m.get("begin_pending"):
		return ERR_UNAVAILABLE
	if not _profile_ready(m): return ERR_FILE_CORRUPT
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		status = "Could not host on UDP %d (%s)" % [PORT, error_string(err)]
		return err
	host_ip = typed_ip.strip_edges() if typed_ip.strip_edges() != "" else lan_ip()
	code = encode(host_ip)
	room = ""
	status = "Hosting on your network"
	await _become_host(peer)
	print("NET host code=%s ip=%s port=%d" % [code, host_ip, PORT])
	return OK

# b48: the main path. Opens a room on the relay, then hosts exactly like LAN (the relay peer is the server, id 1).
func host_online() -> Error:
	var m := main()
	if m == null or online() or _busy or m.get("begin_pending"):
		return ERR_UNAVAILABLE
	if not _profile_ready(m): return ERR_FILE_CORRUPT
	_busy = true
	notice = ""
	status = "Opening an online room..."
	var peer := _make_relay()
	if peer.start_host() == OK:
		while peer.state == MultiplayerPeer.CONNECTION_CONNECTING:
			peer.poll()
			await get_tree().process_frame
	_busy = false
	if peer.state != MultiplayerPeer.CONNECTION_CONNECTED:
		status = explain(peer.error, peer.host_game)
		return FAILED
	room = peer.code
	code = room
	host_ip = ""
	peer.failed.connect(_on_room_lost, CONNECT_DEFERRED)  # not from inside SceneMultiplayer.poll()
	status = "Room %s is open" % room
	await _become_host(peer)
	print("NET host room=%s relay=%s" % [room, peer.url])
	return OK

func _become_host(peer: MultiplayerPeer):
	var m := main()
	multiplayer.multiplayer_peer = peer
	_auth_on()
	if not multiplayer.peer_connected.is_connected(_on_peer):
		multiplayer.peer_connected.connect(_on_peer)
		multiplayer.peer_disconnected.connect(_on_gone)
	names = {1: my_name}
	crowd_seed = randi()
	var host_spawn: Variant=1
	if m.me():
		host_spawn={"id":1,"position":m.me().global_position,"rotation":m.me().rotation}
		m.me().free()  # the offline rider becomes the replicated host rider
	m.hello.rpc_id(1, m.save)  # econ first: content.gd reads it as soon as a rider exists
	m.spawner.spawn(host_spawn)
	if m.menus and m.menus.title_ui:
		var fresh := not FileAccess.file_exists(m.SAVE)
		await m.begin(fresh)
		if fresh: m.hello.rpc_id(1, m.save)

# Host: the relay link dropped mid-session (internet out, room expired). Guests are gone (peer_disconnected already
# ran for each); carry on solo with the same rider.
func _on_room_lost(why: String):
	if not (multiplayer.multiplayer_peer is MultiplayerPeerExtension): return
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	notice = explain(why) if why in ["idle", "busy"] else "Lost the online room (internet connection?). You're riding solo now."
	status = notice
	room = ""
	code = ""
	var m := main()
	if m: m.msg = notice
	print("NET room lost: %s" % why)

# Every asynchronous continuation belongs to one Join dialog attempt. Back can
# release it immediately, including while a relay probe or world build is waiting.
var _join_generation := 0
var _join_pending := false
var _join_probe: MultiplayerPeer
var _join_peer: MultiplayerPeer
var _join_loading: Control

func _join_current(generation: int) -> bool:
	return _join_pending and generation == _join_generation

func _make_relay() -> RELAY:
	return RELAY.new(relay_url(), game_version())

func cancel_join():
	if not _join_pending: return
	_join_generation += 1
	_join_pending = false
	_busy = false
	_joining_build = false
	if _join_probe: _join_probe.close()
	_join_probe = null
	if _join_peer and multiplayer.multiplayer_peer == _join_peer:
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_join_peer.close()
		# The host spawns riders before it sends the first world update.
		# A cancelled join must leave a clean title even in that interval.
		var m := main()
		if is_instance_valid(m) and m.menus and m.menus.title_ui:
			for p in m.players.get_children(): p.queue_free()
		if ev(): ev().forced = null
		names.clear()
	_join_peer = null
	if is_instance_valid(_join_loading): _join_loading.queue_free()
	_join_loading = null
	status = ""
	notice = ""
	room = ""
	code = ""
	host_ip = ""

func join(c: String) -> Error:
	var m := main()
	if m == null or online() or _busy or m.get("begin_pending"):
		return ERR_UNAVAILABLE
	if not _profile_ready(m): return ERR_FILE_CORRUPT
	notice = ""
	var r := room_code(c)
	if r != "":
		_join_generation += 1
		_join_pending = true
		_join_room(r, _join_generation)
		return OK
	var ip := decode(c)
	if ip == "":
		status = "That code does not look right: a 5-character room code (or a LAN code / IP)."
		return ERR_INVALID_PARAMETER
	_join_generation += 1
	_join_pending = true
	# b36: from the title the world isn't built yet, and building it blocks the main loop for a long time (~50 s
	# headless). Connected through that, ENet's retransmit backoff leaves the host's packets 25-60 s late afterwards
	# (time sync, chat and rides all lag). So build first, then connect.
	if _needs_build():
		_build_then_connect(_connect.bind(ip, _join_generation), _join_generation)
		return OK
	return _connect(ip, _join_generation)

func _needs_build() -> bool:
	var m := main()
	return m.menus and m.menus.title_ui and m.has_method("_start") and (not m.has_node("World") or bool(m.get("_connection_world_pending")))

# Online: ask the relay first (room there? same version? room for one more?), so a typo or an old build never
# waits through the world build; then build, then join.
func _join_room(r: String, generation: int):
	if not _join_current(generation): return
	_busy = true
	status = "Looking for room %s..." % r
	var probe: RELAY = _make_relay()
	_join_probe = probe
	if probe.start_check(r) == OK:
		while probe.state != MultiplayerPeer.CONNECTION_DISCONNECTED:
			if not _join_current(generation): return
			probe.poll()
			await get_tree().process_frame
	if not _join_current(generation): return
	_join_probe = null
	_busy = false
	if probe.error == "version" and probe.host_game.begins_with("party-"):     # a party's room, not a ride's
		_join_pending = false
		var theirs := probe.host_game.trim_prefix("party-")
		var m := main()
		var on_title: bool = is_instance_valid(m) and m.menus != null and m.menus.title_ui != null and m.me() == null
		if theirs != game_version(): status = explain("version", theirs, r)
		elif not on_title: status = "That room is a party. Leave this ride and join it from the title."
		else:
			status = ""
			m.begin_party(m._pressed_with, r)
		return
	if probe.error != "ok":
		_join_pending = false
		status = explain(probe.error, probe.host_game, r)
		print("NET room %s: %s" % [r, probe.error])
		return
	if _needs_build():
		_build_then_connect(_connect_room.bind(r, generation), generation)
	else:
		_connect_room(r, generation)

var _joining_build := false
func _build_then_connect(then: Callable, generation: int):
	if not _join_current(generation) or _joining_build: return
	_joining_build = true
	_busy = true
	var m := main()
	status = "Getting Greenville ready..."
	var l: Control = m.menus.show_loading() if m.menus and m.menus.has_method("show_loading") else null
	_join_loading = l
	await get_tree().process_frame
	if not _join_current(generation): return
	await get_tree().process_frame
	if not _join_current(generation): return
	await m.prepare_connection_world()
	if not _join_current(generation): return
	while is_instance_valid(m) and m.is_inside_tree() and not m.world_ready:
		if not _join_current(generation): return
		await get_tree().process_frame
	if not is_instance_valid(m) or not m.is_inside_tree() or not _join_current(generation): return
	if is_instance_valid(l): l.queue_free()
	_join_loading = null
	_joining_build = false
	_busy = false
	if not online(): then.call()

func _connect(ip: String, generation := -1) -> Error:
	if generation >= 0 and not _join_current(generation): return ERR_SKIP
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err != OK:
		status = "Could not join %s (%s)" % [ip, error_string(err)]
		return err
	_join_peer = peer
	multiplayer.multiplayer_peer = peer
	_patient(peer, 1, false)  # b36: the client's world build can still block a frame for a while
	host_ip = ip
	code = encode(ip)
	room = ""
	status = "Joining %s..." % ip
	_client_hooks()
	return OK

func _connect_room(r: String, generation := -1) -> Error:
	if generation >= 0 and not _join_current(generation): return ERR_SKIP
	var peer := _make_relay()
	var err := peer.start_join(r)
	if err != OK:
		status = explain("unreachable")
		return err
	_join_peer = peer
	multiplayer.multiplayer_peer = peer
	room = r
	code = r
	host_ip = ""
	status = "Joining room %s..." % r
	_client_hooks()
	return OK

var _session_received := false

func _client_hooks():
	_session_received = false
	_auth_on()
	if not multiplayer.connected_to_server.is_connected(_on_joined):
		multiplayer.connected_to_server.connect(_on_joined)
		multiplayer.connection_failed.connect(_on_failed)
		multiplayer.server_disconnected.connect(_on_host_gone)

func _on_joined():
	if not _join_pending or not online() or multiplayer.multiplayer_peer != _join_peer: return
	var m := main()
	status = "Waiting for the host..."
	var peer := multiplayer.multiplayer_peer
	_patient(peer, 1)
	# The host's hour, weather and festivals come first.
	var deadline := Time.get_ticks_msec() + 15000
	while not _session_received and multiplayer.multiplayer_peer == peer and online() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not online() or multiplayer.multiplayer_peer != peer: return
	if not is_instance_valid(m) or not m.is_inside_tree() or m != main():
		cancel_join()
		return
	if not _session_received:
		_on_failed()
		return
	# Wait for an interrupted startup to finish unwinding before handing off the
	# new connection, while keeping Back able to cancel it.
	while is_instance_valid(m) and m == main() and bool(m.get("begin_pending")) and multiplayer.multiplayer_peer == peer and online():
		await get_tree().process_frame
	if not online() or multiplayer.multiplayer_peer != peer: return
	if not is_instance_valid(m) or not m.is_inside_tree() or m != main():
		cancel_join()
		return
	# Back is available on the title right up to this handoff. Keep the peer
	# cancellable until the world and the selected save are both ready.
	_join_pending = false
	_join_peer = null
	status = "Joined room %s" % room if room != "" else "Joined"
	m.join_profile()
	set_name_rpc.rpc_id(1, my_name)
	if m.menus and m.menus.title_ui and m.has_method("begin") and not m.get("begin_pending"):
		await m.begin(false, true)  # b36: title-first start-up: the client's world builds now (it never did: joining hid the title over nothing)
		if not online() or multiplayer.multiplayer_peer != peer or not is_instance_valid(m) or m != main(): return
	elif m.menus:
		m.menus.hide_title()
	if m.env:
		m.env.frozen = false
	print("NET joined as %d" % multiplayer.get_unique_id())

func _why(fallback: String) -> String:  # the most specific reason a client link ended
	if _mismatch == "?":
		return "Update to play together: the host runs a different version of the game."
	if _mismatch != "":
		return "Update to play together: the host has version %s, you have %s." % [_mismatch, game_version()]
	var p := multiplayer.multiplayer_peer
	if p is MultiplayerPeerExtension and p.get("error") != null and p.error != "":
		return explain(p.error, p.host_game, room)
	return fallback

func _on_failed():
	if not online(): return
	var reason := _why("Could not reach %s:%d" % [host_ip, PORT])
	cancel_join()
	status = reason
	notice = status
	print("NET join failed: %s" % status)
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_mismatch = ""

func _on_host_gone():
	if not online(): return
	_join_pending = false
	_join_peer = null
	var m := main()
	status = _why("The host left.")
	if is_instance_valid(m) and m.menus.title_ui == null:
		m.leave_activity()
		# Continue reloads the file, so a purchase that couldn't be written earlier gets one more try.
		if not m.begin_pending and not m.SAVE_FILE.write(m.SAVE, m.save): status += " " + m.SAVE_FAILED
	notice = status
	print("NET host gone: %s" % status)
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_mismatch = ""
	room = ""
	code = ""
	riding_with = null
	names.clear()
	if ev(): ev().forced = null
	if not is_instance_valid(m): return
	if m.has_method("_cancel_travel_transition"): m._cancel_travel_transition()
	for p in m.players.get_children():
		p.queue_free()
	if m.menus.title_ui == null and not m.get("begin_pending"):
		m.menus.show_title()

# --- version handshake (SceneMultiplayer auth, before any RPC or spawn) --------------------------------
# The guest sends "v:<version>"; the host answers "ok" or "update:<host version>" and drops it. Builds without the
# handshake time out (auth_timeout) instead of exchanging RPCs that no longer line up.
var _mismatch := ""

func _auth_on():
	var sm := multiplayer as SceneMultiplayer
	if sm == null: return
	_mismatch = ""
	sm.auth_callback = _auth
	sm.auth_timeout = 30.0  # a slow machine can block a frame for a while
	if not sm.peer_authenticating.is_connected(_auth_start):
		sm.peer_authenticating.connect(_auth_start)
		sm.peer_authentication_failed.connect(_auth_failed)

func _auth_start(id: int):
	if not multiplayer.is_server() and id == 1:
		(multiplayer as SceneMultiplayer).send_auth(1, ("v:" + game_version()).to_utf8_buffer())

func _auth(id: int, data: PackedByteArray):
	var sm := multiplayer as SceneMultiplayer
	var s := data.get_string_from_utf8()
	if multiplayer.is_server():
		if s == "v:" + game_version():
			sm.send_auth(id, "ok".to_utf8_buffer())
			sm.complete_auth(id)
		else:
			print("NET refused peer %d: %s (we are %s)" % [id, s, game_version()])
			sm.send_auth(id, ("update:" + game_version()).to_utf8_buffer())
			get_tree().create_timer(1.5).timeout.connect(func():
				if online() and multiplayer.is_server() and id in sm.get_authenticating_peers(): sm.disconnect_peer(id))
	elif s == "ok":
		sm.complete_auth(1)
	elif s.begins_with("update:"):
		_mismatch = s.trim_prefix("update:")
		status = _why("")
		notice = status
		print("NET version mismatch: host %s, us %s" % [_mismatch, game_version()])

func _auth_failed(id: int):
	if not multiplayer.is_server() and _mismatch == "":
		_mismatch = "?"  # an older host without the handshake
		status = "Update to play together: the host runs a different version of the game."
		notice = status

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
	main().spawner.spawn(main().online_spawn_data(id))
	world_state.rpc_id(id, _state())

func _on_gone(id: int):
	if is_instance_valid(riding_with) and str(riding_with.name) == str(id): hop_off()
	names.erase(id)
	var m := main()
	if is_instance_valid(m): m._on_left(id)

# --- host-authoritative world state ---------------------------------------------------------------

func _state() -> Dictionary:
	var e: Node = main().env
	var v := ev()
	return {"hour": e.hour if e else 12.0, "day": e.day if e else 0, "season": e.season if e else "fall", "frozen": e.still() if e else true,
		"epoch": v.epoch if v else {}, "active": v.active if v else [], "banner": v.banner if v else "", "weather": v.weather if v else "clear",
		"seed": crowd_seed, "names": names, "shared": v.shared if v else {},
		"wx": get_node("/root/Weather").snapshot() if has_node("/root/Weather") else {}}

@rpc("authority", "call_remote", "reliable")
func world_state(s: Dictionary):
	_session_received = true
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
	var revision: int = 0 if multiplayer.is_server() else m._guest_progress.changed_look()
	appearance_up.rpc_id(1, a, revision)

@rpc("any_peer", "call_local", "reliable")
func appearance_up(a: Dictionary, revision := 0):
	if not multiplayer.is_server():
		return
	var m := main()
	var id := multiplayer.get_remote_sender_id()
	if m and m.econ.has(id):
		var look: Dictionary = m.PLAYER.normalize(a)
		m.econ[id].appearance = look
		m.econ[id].outfit = look.outfit
		if id != 1: m.econ[id][m._guest_progress.LOOK_VERSION] = revision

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
	if not (e is InputEventKey and e.pressed and not e.echo): return
	var m := main()
	if m == null or m.me() == null or get_tree().paused or line.visible:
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

func race_left(id:int,kind:String):
	var race:Dictionary=races.get(kind,{})
	if not race.has("starts"): return
	race.starts.erase(id)
	if race.starts.is_empty():
		races.erase(kind)

func race_finished(id: int, kind: String):
	var r: Dictionary = races.get(kind, {})
	if r.is_empty() or r.won or not r.starts.has(id): return
	if r.starts.size()<2:
		race_left(id,kind)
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
	if typeof(riding_with) == TYPE_OBJECT and me == null: riding_with = null
	if typeof(riding_with) == TYPE_OBJECT and me:  # includes a peer freed outside _on_gone
		if not is_instance_valid(riding_with) or not riding_with.is_inside_tree() or riding_with.mode != "trishaw":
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
	var m := main()
	var me: Node3D = m.me() if is_instance_valid(m) else null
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
	# b51: a small pill while a room is open: "Room ABCDE · 3 riders"
	var n: int = m.players.get_child_count()
	var riders := "%d rider%s" % [n, "" if n == 1 else "s"]
	if online():
		info.text = ("Room %s · %s" % [room, riders]) if room != "" else ("Network code %s · %s" % [code if code else "-", riders])
		info.text += "\nT chat · 1-5 quick phrases" if not Input.get_connected_joypads().size() else ""
	else:
		info.text = ""
	if is_instance_valid(_status_label) and _status_label.text != status:
		_status_label.text = status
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
	if false and m.get("map") and overlay == null:  # b51: map_screen.gd draws every rider itself (party())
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

# b51: the title has no co-op fields of its own any more (menus.gd show_friends / show_join_friend). Back at the
# title after a session ended, open "Join a friend" so the reason shows (CoopStatus).
func _attach_title(menus: Node, t: Control):
	t.set_meta("net", true)
	if notice != "" and menus.has_method("show_join_friend"):
		status = notice
		menus.show_join_friend()
