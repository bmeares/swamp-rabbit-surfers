# SRS-CHECK: fixture
extends RefCounted
const SF = preload("res://save_file.gd")

class Pipe extends MultiplayerPeerExtension:
	var who: int
	var partner: Pipe
	var packets: Array = []
	var chan := 0
	var target := 0
	var mode := TRANSFER_MODE_RELIABLE
	func _init(which: int): who = which
	func _get_unique_id() -> int: return who
	func _is_server() -> bool: return who == 1
	func _get_connection_status() -> ConnectionStatus: return CONNECTION_CONNECTED
	func _get_available_packet_count() -> int: return packets.size()
	func _poll(): pass
	func _close(): pass
	func _is_server_relay_supported() -> bool: return true
	func _is_refusing_new_connections() -> bool: return false
	func _set_refuse_new_connections(_v: bool): pass
	func _set_target_peer(p: int): target = p
	func _set_transfer_channel(ch: int): chan = ch
	func _get_transfer_channel() -> int: return chan
	func _set_transfer_mode(m: TransferMode): mode = m
	func _get_transfer_mode() -> TransferMode: return mode
	func _get_max_packet_size() -> int: return 1048000
	func _put_packet_script(buf: PackedByteArray) -> Error:
		if (target == 0 or target == partner.who) and not buf.is_empty():
			partner.packets.append([who, chan, mode, buf.duplicate()])
		return OK
	func _get_packet_script() -> PackedByteArray: return packets.pop_front()[3]
	func _get_packet_peer() -> int: return packets[0][0] if not packets.is_empty() else 0
	func _get_packet_channel() -> int: return packets[0][1] if not packets.is_empty() else 0
	func _get_packet_mode() -> TransferMode: return packets[0][2] if not packets.is_empty() else TRANSFER_MODE_RELIABLE
	func _disconnect_peer(_p: int, _force: bool): pass

class Link extends Pipe:
	var live := true
	func _get_connection_status() -> ConnectionStatus:
		return CONNECTION_CONNECTED if live else CONNECTION_DISCONNECTED
	func _close(): live = false
	func _poll():
		if not live: return

class Rider extends Node3D:
	var free_play := false
	var allowed := []
	var outfit := "casual"
	var parked := false
	var indoors := false
	var _last_ride := "bike"

class ClientRider extends CharacterBody3D:
	var free_play := false
	var allowed := []
	var outfit := "casual"
	var appearance := {}
	var parked := false
	var indoors := false
	var _last_ride := "walk"
	var cam: Camera3D
	var coop_index := 0
	var mode := "walk"
	var hold_clip := ""
	var gear_fuel := 1.0
	var gear_endurance := 1.0
	var gear_walk_endurance := 1.0
	var gear_jump := 1.0
	var gear_speed := 1.0
	var gear_regen := 1.0
	var stamina := 1.0
	var stamina_rings := 1
	var cam_yaw := 0.0
	var cam_pitch := 0.0
	var _cam_fresh := false
	var speed_mult := 1.0
	var regen_mult := 1.0
	func _build_visual(): pass
	func select_vehicle(id: String): mode = id

class MinimalContent extends "res://content/content.gd":
	func _ready():
		data.quests = {}
		for n in [_street_labels, ui, talk, menu, log_panel, banner]:
			n.free()
		friends = preload("res://content/friends.gd").new()
		friends.content = self
		add_child(friends)

class MinimalGame extends "res://main.gd":
	func _ready():
		players.name = "Players"
		add_child(players)
		spawner.free()
		lmx.swamp_rabbit_cafe = Transform3D.IDENTITY
		var p := Rider.new()
		p.name = "2"
		players.add_child(p)
		p.global_position = counter()
		trishaw = preload("res://content/trishaw_ride.gd").new()
		trishaw.main = self
		add_child(trishaw)
		content = MinimalContent.new()
		content.name = "Content"
		content.main = self
		add_child(content)
	func _process(_dt): pass
	func _physics_process(_dt): pass

class ClockStub extends Node3D:
	var season := "fall"
	var hour := 13.0
	var day := 3
	var frozen := false
	var stopped := false
	func state(): return {"season": season, "hour": hour, "day": day, "frozen": frozen}

class BookOnly extends "res://interact/fishing/fishing.gd":
	func _ready():
		main = get_parent()
		signs.free()

class SecretsOnly extends "res://explore/secrets.gd":
	func _ready():
		main = get_parent()
		add_to_group("secrets")

class Spot extends RefCounted:
	var spot := {"place": "lake"}
	var p: Node3D

class FastWorld extends Node3D:
	const STREAM_BUDGET_MS := 2.0
	var pump_budget_ms := 2.0
	var anchors := {}
	func ring_progress(_at: Vector2, _radius: float, _scenery: bool): return 1.0
	func ground_y(_xz: Vector2, _under := false, _lift := true, _near_y := NAN) -> float: return 0.0

class ClockForLoading extends ClockStub:
	func load_state(_data: Dictionary): pass

class SmallMenus extends CanvasLayer:
	var title_ui: Control
	var _travel_cover: Control
	var progress_src: Callable
	var main: Node
	func show_loading():
		var card := Control.new()
		card.name = "Loading"
		add_child(card)
		return card
	func present_loading(): pass
	func show_title():
		if is_instance_valid(title_ui): title_ui.queue_free()
		title_ui = Control.new()
		title_ui.name = "Title"
		add_child(title_ui)
	func hide_title():
		if title_ui: title_ui.queue_free()
		title_ui = null
	func slot_problem(detail: String): print("PROBLEM ", detail)

class LoopNet extends "res://net/net.gd":
	var game: Node
	var wire: MultiplayerPeer
	func main() -> Node: return game
	func ev() -> Node: return null
	func _needs_build() -> bool: return false
	func _connect(_ip: String, generation := -1) -> Error:
		if generation >= 0 and not _join_current(generation): return ERR_SKIP
		_join_peer = wire
		multiplayer.multiplayer_peer = wire
		_session_received = true
		wire.peer_connected.emit(1)
		return OK
	func _process(_dt): pass
	func _physics_process(_dt): pass

class PrepLoopNet extends "res://net/net.gd":
	var game: Node
	var wire: MultiplayerPeer
	var connect_calls := 0
	var connected_generations: Array[int] = []
	func main() -> Node: return game
	func ev() -> Node: return null
	func _connect(_ip: String, generation := -1) -> Error:
		if generation >= 0 and not _join_current(generation): return ERR_SKIP
		connect_calls += 1
		connected_generations.append(generation)
		_join_peer = wire
		multiplayer.multiplayer_peer = wire
		_session_received = true
		wire.peer_connected.emit(1)
		return OK
	func _process(_dt): pass
	func _physics_process(_dt): pass

class GuestAtTitle extends MinimalGame:
	func _ready():
		super._ready()
		env = ClockForLoading.new()
		add_child(env)
		menus = MENUS.new()
		menus.main = self
		add_child(menus)
		menus.show_title()
	func begin(_new_game: bool, _joining := false):
		menus.hide_title()

class HostRider extends Rider:
	var cam: Camera3D

class SlowStartupGame extends MinimalGame:
	var waiting := false
	var hold_frames := 0
	func _wait_startup_ring(_world: Node, _at: Vector2, radius: float, _scenery: bool, _timeout_ms: int, _peer: MultiplayerPeer = null) -> bool:
		if radius == STARTUP_RADIUS and hold_frames > 0:
			waiting = true
			var n := hold_frames
			hold_frames = 0
			for i in n: await get_tree().process_frame
			waiting = false
		return true

class SlowPrepGame extends MinimalGame:
	var start_calls := 0
	var pre_world_frames := 8
	var post_world_frames := 4
	func _ready():
		super._ready()
		menus = SmallMenus.new()
		menus.main = self
		add_child(menus)
		menus.show_title()
	func _boot_wait():
		await get_tree().process_frame
	func _start(_responsive := false):
		if has_node("World"): return
		start_calls += 1
		for i in pre_world_frames: await get_tree().process_frame
		var w := FastWorld.new()
		w.name = "World"
		add_child(w)
		for i in post_world_frames: await get_tree().process_frame
		world_ready = true

var checks := 0
var failures := 0
var fail_tag := "SYNC FAIL"

func require(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		print(fail_tag, " ", label)

static func side(tree: SceneTree, label: String, api: SceneMultiplayer) -> Node:
	var scope := Node.new()
	scope.name = label
	scope.process_mode = Node.PROCESS_MODE_DISABLED
	tree.root.add_child(scope)
	tree.set_multiplayer(api, scope.get_path())
	var game := MinimalGame.new()
	game.name = "Main"
	scope.add_child(game)
	return game

static func flush(server: SceneMultiplayer, guest: SceneMultiplayer):
	for i in 8:
		server.poll()
		guest.poll()

func wallet(c: Node, h: Node, expected: int, label: String):
	var disk = SF.read(c.SAVE)
	var totals := [int(c.save.bucks), int(h.econ[2].bucks), int(disk.get("bucks", -1))]
	require(totals == [expected, expected, expected], "%s: wanted %d, got rider / host / disk %s" % [label, expected, totals])
	require(not disk.has("_ride_adjustment"), "session bookkeeping stays off disk")
