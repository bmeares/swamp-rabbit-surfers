extends RefCounted
class Rider extends Node3D:
	var free_play := false
	var allowed := []
	var outfit := "casual"
	var parked := false
	var indoors := false
	var _last_ride := "bike"

class MinimalContent extends "res://content/content.gd":
	func _ready():
		data.quests = {}
		for n in [_street_labels,ui,talk,menu,log_panel,banner]:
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
	func state(): return {"season":season,"hour":hour,"day":day,"frozen":frozen}

class BookOnly extends "res://interact/fishing/fishing.gd":
	func _ready():
		main = get_parent()
		signs.free()

class SecretsOnly extends "res://explore/secrets.gd":
	func _ready():
		main = get_parent()
		add_to_group("secrets")

class Spot extends RefCounted:
	var spot := {"place":"lake"}
	var p: Node3D

class FastWorld extends Node3D:
	const STREAM_BUDGET_MS := 2.0
	var pump_budget_ms := 2.0
	func ring_progress(_at: Vector2, _radius: float, _scenery: bool): return 1.0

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
	func slot_problem(detail: String): print("PROBLEM ",detail)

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

class GuestAtTitle extends MinimalGame:
	func _ready():
		super._ready()
		env = ClockForLoading.new()
		add_child(env)
		menus = MENUS.new()
		menus.main = self
		add_child(menus)
		menus.show_title()
	func begin(_new_game: bool,_joining := false):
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
