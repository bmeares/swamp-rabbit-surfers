# b48 online co-op: a MultiplayerPeer that tunnels Godot's high-level multiplayer through the room relay
# (server/relay/relay.py, wss://bmeares.com/greenville/relay/). RPCs, the spawner and sync run unchanged; the host
# is still the server (peer 1). Every packet goes over one WebSocket (TLS through nginx), so it works behind home
# routers, on phones and on every desktop with no port forwarding. Unreliable packets ride TCP too: fine for 8 riders.
# Frames: int32 LE peer + u8 channel + u8 transfer mode + payload. The relay rewrites the peer (see relay.py).
# Server relay is on (like ENet): guests only ever talk to the host; SceneMultiplayer forwards guest-to-guest.
extends MultiplayerPeerExtension

const PROTO := 1
const HEAD := 6
const MAX_PACKET := 1048000
const BUFFER := 8 << 20

signal room_ready(code: String)
signal failed(why: String)

var ws := WebSocketPeer.new()
var url := ""
var hosting := false
var code := ""
var game := ""
var op := ""                 # host | join | check
var my_id := 0
var state := CONNECTION_DISCONNECTED
var error := ""              # why the link ended: no_room, version, proto, full, busy, rate, idle, host_left, unreachable, closed
var host_game := ""          # the host's game version on a version error
var riders := 0              # check: riders in the room
var guests := {}             # host: guest ids
var inbox: Array = []        # [peer, channel, mode, PackedByteArray]
var _target := 0
var _channel := 0
var _mode := TRANSFER_MODE_RELIABLE
var _refusing := false
var _hello := false
var _t0 := 0

func _init(relay_url: String, game_version: String):
	url = relay_url
	game = game_version
	ws.inbound_buffer_size = BUFFER
	ws.outbound_buffer_size = BUFFER
	ws.max_queued_packets = 16384
	ws.heartbeat_interval = 0.0  # the relay pings us

func start_host() -> Error:
	hosting = true
	op = "host"
	return _open()

func start_join(room: String) -> Error:
	op = "join"
	code = room
	return _open()

func start_check(room: String) -> Error:  # ask the relay if the room exists and fits us, then close
	op = "check"
	code = room
	return _open()

func _open() -> Error:
	var tls: TLSOptions = TLSOptions.client() if url.begins_with("wss://") else null
	var err := ws.connect_to_url(url, tls)
	if err != OK:
		error = "unreachable"
		return err
	state = CONNECTION_CONNECTING
	_t0 = Time.get_ticks_msec()
	return OK

func _end(why: String):
	if state == CONNECTION_DISCONNECTED: return
	if error == "": error = why
	var was := state
	state = CONNECTION_DISCONNECTED
	ws.close()
	if was == CONNECTION_CONNECTED:
		if hosting:
			for id in guests.keys():
				peer_disconnected.emit(id)
			guests.clear()
		else:
			peer_disconnected.emit(1)
	failed.emit(error)

func _control(m: Dictionary):
	match str(m.get("op", "")):
		"room":
			code = str(m.code)
			state = CONNECTION_CONNECTED
			room_ready.emit(code)
		"joined":
			my_id = int(m.id)
			code = str(m.get("code", code))
			state = CONNECTION_CONNECTED
			peer_connected.emit(1)
		"ok":
			riders = int(m.get("riders", 0))
			error = "ok"
			_end("ok")
		"peer":
			var id := int(m.id)
			if _refusing:
				ws.send_text(JSON.stringify({"op": "kick", "id": id}))
			else:
				guests[id] = true
				peer_connected.emit(id)
		"gone":
			var id := int(m.id)
			if guests.erase(id):
				peer_disconnected.emit(id)
		"host_left":
			_end("host_left")
		"error":
			host_game = str(m.get("host", ""))
			_end(str(m.get("why", "closed")))

func _poll():
	if state == CONNECTION_DISCONNECTED:
		if ws.get_ready_state() != WebSocketPeer.STATE_CLOSED: ws.poll()  # finish the close handshake
		return
	ws.poll()
	var rs := ws.get_ready_state()
	if rs == WebSocketPeer.STATE_OPEN and not _hello:
		_hello = true
		ws.send_text(JSON.stringify({"op": op, "proto": PROTO, "game": game, "code": code}))
	while state != CONNECTION_DISCONNECTED and ws.get_available_packet_count() > 0:
		var pkt := ws.get_packet()
		if ws.was_string_packet():
			var m = JSON.parse_string(pkt.get_string_from_utf8())
			if m is Dictionary: _control(m)
		elif pkt.size() >= HEAD and state == CONNECTION_CONNECTED:
			var from := pkt.decode_s32(0)
			if hosting and not guests.has(from): continue
			inbox.append([from, pkt[4], pkt[5], pkt.slice(HEAD)])
	if state == CONNECTION_DISCONNECTED: return
	if rs == WebSocketPeer.STATE_CLOSED:
		# Godot drops frames that arrive with the close, so the relay repeats the reason (no_room, host_left...) in it.
		var why := ws.get_close_reason()
		if why.contains(":"):
			host_game = why.get_slice(":", 1)
			why = why.get_slice(":", 0)
		_end(why if why != "" else ("unreachable" if not _hello or (state == CONNECTION_CONNECTING and ws.get_close_code() == -1) else "closed"))
	elif state == CONNECTION_CONNECTING and Time.get_ticks_msec() - _t0 > 20000:
		_end("unreachable")

func _put_packet_script(buf: PackedByteArray) -> Error:
	if state != CONNECTION_CONNECTED: return ERR_UNCONFIGURED
	var pkt := PackedByteArray()
	pkt.resize(HEAD)
	pkt.encode_s32(0, _target if hosting else 1)
	pkt[4] = _channel
	pkt[5] = _mode
	pkt.append_array(buf)
	return ws.send(pkt)

func _get_available_packet_count() -> int: return inbox.size()
func _get_packet_script() -> PackedByteArray: return inbox.pop_front()[3] if not inbox.is_empty() else PackedByteArray()
func _get_packet_peer() -> int: return inbox[0][0] if not inbox.is_empty() else 0
func _get_packet_channel() -> int: return inbox[0][1] if not inbox.is_empty() else 0
func _get_packet_mode() -> TransferMode: return inbox[0][2] if not inbox.is_empty() else TRANSFER_MODE_RELIABLE
func _get_max_packet_size() -> int: return MAX_PACKET
func _set_transfer_channel(c: int): _channel = c
func _get_transfer_channel() -> int: return _channel
func _set_transfer_mode(m: TransferMode): _mode = m
func _get_transfer_mode() -> TransferMode: return _mode
func _set_target_peer(p: int): _target = p
func _get_unique_id() -> int: return 1 if hosting else my_id
func _is_server() -> bool: return hosting
func _is_server_relay_supported() -> bool: return true
func _set_refuse_new_connections(v: bool): _refusing = v
func _is_refusing_new_connections() -> bool: return _refusing
func _get_connection_status() -> ConnectionStatus: return state

func _disconnect_peer(p: int, force: bool):
	if hosting:
		if state == CONNECTION_CONNECTED: ws.send_text(JSON.stringify({"op": "kick", "id": p}))
		if force and guests.erase(p): peer_disconnected.emit(p)
	elif p == 1:
		_close()

func _close():
	if state == CONNECTION_DISCONNECTED: return
	error = "closed" if error == "" else error
	state = CONNECTION_DISCONNECTED
	ws.close()
	guests.clear()
	inbox.clear()
