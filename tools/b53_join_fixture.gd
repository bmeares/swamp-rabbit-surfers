extends "res://net/net.gd"
class Probe:
	extends "res://net/relay_peer.gd"
	var closed := false
	func _init(): super("ws://unused.invalid", "test")
	func start_check(_room: String) -> Error:
		state = CONNECTION_CONNECTING
		return OK
	func _poll(): pass
	func _close():
		closed = true
		state = CONNECTION_DISCONNECTED
class BuildHost:
	extends Node
	var menus = null
	var world_ready := false
	signal finish
	func prepare_connection_world():
		await finish
		world_ready = true
var build_host: Node
func main() -> Node: return build_host
var probe: Probe
var connected := []
func _make_relay():
	probe = Probe.new()
	return probe
func _needs_build() -> bool: return false
func _connect_room(r: String, generation := -1) -> Error:
	if not _join_current(generation): return ERR_SKIP
	connected.append(r)
	return OK
func _ready(): super._ready()
func _process(_dt): pass
func _physics_process(_dt): pass
