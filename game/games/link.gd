extends Node
## A party with friends in other houses. One machine (the host) plays everything; the others send what their hands do and show what
## the host tells them. Rooms are the same as in the story's co-op (net/relay_peer.gd), under their own version name "party-2.68.0".
##   guest -> host   ["hello", [[name, look, kart], ...]]   ["i", [[move, buttons, gas, brake], ...]]
##   host -> guest   flow (in order, see show.gd follow()): ["lobby", ...] ["place", ...] ["game", ...] ["open"] ["mark", id] ["word", ...] ["end"] ["places"] ["clear"]
##                   ["seats", rows] · ["l", lobby state] · ["s", snapshot] · ["c", cue] · ["pause", on]
const RELAY := preload("res://net/relay_peer.gd")
const NET := preload("res://net/net.gd")
const SEAT := preload("res://games/seat.gd")
const PLAYER := preload("res://player/player.gd")
const BITS := ["a", "b", "x", "y", "lb", "rb", "start", "back"]

signal lost(why: String)
var show_node: Node
var peer: RELAY
var hosting := false
var code := ""
var flow := []               # guest: what to do next, in order
var snap := []               # guest: the newest picture of the game
var lobby := []              # guest: the newest state of the lobby
var waiting := {}            # host: guests that came in the middle of a game, peer -> rows
var _tick := 0
var _sent := []
var _over := false

static func game_name() -> String: return "party-" + NET.game_version()

func _ready(): process_mode = Node.PROCESS_MODE_ALWAYS

func _make():
	peer = RELAY.new(NET.relay_url(), game_name())

## Returns "" or what went wrong, in words.
func open() -> String:
	_make()
	hosting = true
	if peer.start_host() == OK:
		while peer.state == MultiplayerPeer.CONNECTION_CONNECTING and is_inside_tree():
			peer.poll()
			await get_tree().process_frame
	if not is_inside_tree(): return "Closed"
	if peer.state != MultiplayerPeer.CONNECTION_CONNECTED: return NET.explain(peer.error, peer.host_game)
	code = peer.code
	peer.peer_disconnected.connect(_gone)
	return ""

func join(c: String, mine: Array) -> String:
	_make()
	if peer.start_join(c) == OK:
		while peer.state == MultiplayerPeer.CONNECTION_CONNECTING and is_inside_tree():
			peer.poll()
			await get_tree().process_frame
	if not is_inside_tree(): return "Closed"
	if peer.state != MultiplayerPeer.CONNECTION_CONNECTED:
		if peer.error == "version" and not peer.host_game.begins_with("party-"): return "That room is a ride through town. Join it from the title."
		return NET.explain(peer.error, peer.host_game.trim_prefix("party-"), c)
	code = c
	tell(["hello", mine.map(func(s): return [s.name, s.look, s.kart])])
	return ""

func close():
	_over = true
	if peer: peer.close()

func tell(m: Array, to := 0):
	if peer == null or peer.state != MultiplayerPeer.CONNECTION_CONNECTED or hosting and peer.guests.is_empty(): return
	peer.set_target_peer(to if hosting else 1)
	peer.put_packet(var_to_bytes(m))

func _process(_dt: float):
	if peer == null or _over: return
	peer.poll()
	while peer.get_available_packet_count() > 0:
		var from := peer.get_packet_peer()
		var m = bytes_to_var(peer.get_packet())
		if m is Array and not m.is_empty() and m[0] is String:
			if hosting: _from_guest(from, m)
			else: _from_host(m)
	if peer.state == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_over = true
		lost.emit("The room is closed." if hosting else NET.explain(peer.error))

# ---- host
func _from_guest(from: int, m: Array):
	match m[0]:
		"hello":
			if m.size() < 2 or not m[1] is Array: return
			var rows := []
			for r in m[1].slice(0, 6): if r is Array and r.size() == 3: rows.append([_clean(r[0]), PLAYER.normalize(r[1]), clampi(int(r[2]) if r[2] is int else 0, 0, 5)])
			if rows.is_empty(): return
			if show_node.phase == "lobby": _seat(from, rows)
			else:
				waiting[from] = rows
				tell(["wait"], from)
		"i":
			if m.size() < 2 or not m[1] is Array: return
			var list: Array = show_node.seats.filter(func(s): return s.peer == from and s.kind == SEAT.FAR)
			for i in mini(list.size(), m[1].size()):
				var r = m[1][i]
				if r is Array and r.size() == 4 and r[0] is Vector2 and r[1] is int and r[0].is_finite(): list[i].queue.append(r)

static func _clean(n) -> String:
	var out := ""
	for ch in str(n).left(12): if ch.unicode_at(0) >= 32 and ch.unicode_at(0) < 0x250: out += ch
	return out.strip_edges() if out.strip_edges() != "" else "Guest"

func _seat(from: int, rows: Array):
	for r in rows:
		var s = show_node.add_seat(SEAT.FAR)
		if s == null: break
		s.peer = from
		s.name = r[0]; s.look = r[1]; s.kart = r[2]
		if show_node.place and show_node.place.has_method("arrive"): show_node.place.arrive(s)
	tell(["lobby"], from)

func let_in():          # back in the lobby: whoever waited takes a seat
	for p in waiting.duplicate(): if peer.guests.has(p): _seat(p, waiting[p])
	waiting.clear()

func _gone(id: int):
	waiting.erase(id)
	for s in show_node.seats.duplicate():
		if s.peer != id or s.kind != SEAT.FAR: continue
		if show_node.phase == "lobby" and show_node.place and show_node.place.has_method("arrive"): show_node.place._drop(s)
		else: s.kind = SEAT.CPU          # somebody has to hold the wheel

func rows() -> Array: return show_node.seats.map(func(s): return [s.id, s.kind == SEAT.CPU, s.peer, s.name, s.look, s.kart, s.team, s.carrots, s.get_meta("stone", 0)])

func snapshot(stage: Node):
	_tick += 1
	if _tick % 2: return
	var av := {}
	for id in stage.av: av[id] = stage.av[id].net()
	tell(["s", [stage.clock, stage.playing, stage.score, stage.team_score, av, stage.save_state()]])

# ---- guest
func _from_host(m: Array):
	match m[0]:
		"s": snap = m[1]
		"l": lobby = m[1]
		"c": if show_node.stage or show_node.place: show_node._play(m[1])
		"pause": show_node.hud.word("Break" if m[1] else "On we go", Color("fff4dc"), 60.0 if m[1] else .8)
		_: flow.append(m)

func seats_from(list: Array):
	var mine: Array = show_node.seats.filter(func(s): return s.kind == SEAT.HUMAN)
	var out := []
	for r in list:
		var s
		if r[2] == peer.get_unique_id() and not mine.is_empty(): s = mine.pop_front()
		else:
			var old: Array = show_node.seats.filter(func(q): return q.id == r[0] and q.kind != SEAT.HUMAN)
			s = old[0] if not old.is_empty() else SEAT.new()
			s.kind = SEAT.CPU if r[1] else SEAT.FAR
		s.id = r[0]; s.peer = r[2]; s.name = r[3]; s.look = r[4]; s.kart = r[5]; s.team = r[6]; s.carrots = r[7]
		s.set_meta("stone", r[8])
		out.append(s)
	show_node.seats = out

func send_hands():
	_tick += 1
	var list := []
	for s in show_node.seats:
		if s.kind != SEAT.HUMAN: continue
		var b := 0
		for i in BITS.size(): if s.held(BITS[i]): b |= 1 << i
		list.append([s.move.snapped(Vector2.ONE * .02), b, snappedf(s.gas, .05), snappedf(s.brake, .05)])
	if list != _sent or _tick % 10 == 0: tell(["i", list])
	_sent = list
