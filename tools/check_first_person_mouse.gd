extends SceneTree
# Real pointer events, camera transforms and menu ownership, without a city boot.
class Host extends Node3D:
	var world_ready := true
	var players := Node3D.new()
	var menus: Node
	var content: Node
	var lifestyle: Node
	var map: Node
	var travel: Node
	var menu: Node
	var shop: Node
	var freecam: Node
	func _ready(): add_child(players)
	func me() -> Node: return players.get_node_or_null("1")
	func local_riders() -> Array: return players.get_children()
class Menus extends Node:
	var main: Node
	var title_ui: Control
	var pause_ui: Control
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	print("FIRST_PERSON_MOUSE ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func move(mask := 0, emulated := false):
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(36, 14)
	event.screen_relative = event.relative
	event.button_mask = mask
	if emulated: event.device = InputEvent.DEVICE_ID_EMULATION
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	for frame in 3: await process_frame
func run():
	for child in root.get_children(): child.process_mode = Node.PROCESS_MODE_DISABLED
	var host := Host.new()
	host.name = "Main"
	root.add_child(host)
	host.menus = Menus.new()
	host.menus.main = host
	host.add_child(host.menus)
	var prefs = load("res://ui/display_prefs.gd").new()
	host.menus.add_child(prefs)
	var player = load("res://../tools/party_bots_fixture.gd").Human.new()
	player.name = "1"
	host.players.add_child(player)
	player.cam = Camera3D.new()
	player.add_child(player.cam)
	player.cam.make_current()
	var feel = load("res://player/feel_prefs.gd")
	feel.set_first_person(true)
	player._follow_cam(1.0/60.0)
	var before: Basis = player.cam.global_basis
	await move()
	player._follow_cam(1.0/60.0)
	check(not before.is_equal_approx(player.cam.global_basis), "unbuttoned mouse movement turns first-person view")
	check(prefs.session_rider() == player and player.first_person_mouse_look(), "active first-person rider owns gameplay pointer")
	var pitch: float = player.cam_pitch
	await move(0, true)
	player._follow_cam(1.0/60.0)
	check(is_equal_approx(pitch, player.cam_pitch), "touch-emulated mouse does not double camera movement")
	host.menus.pause_ui = Panel.new()
	host.menus.add_child(host.menus.pause_ui)
	before = player.cam.global_basis
	await move()
	player._follow_cam(1.0/60.0)
	check(before.is_equal_approx(player.cam.global_basis) and prefs.session_rider() == null, "pause menu releases pointer and blocks mouse look")
	host.menus.pause_ui.free()
	host.menus.pause_ui = null
	player.parked = true
	check(not player.first_person_mouse_look(), "parked and design cameras do not capture the mouse")
	player.parked = false
	feel.set_first_person(false)
	player._follow_cam(1.0/60.0)
	pitch = player.cam_pitch
	await move()
	check(player._mouse_look == Vector2.ZERO, "third-person motion keeps right-drag behavior")
	await move(MOUSE_BUTTON_MASK_RIGHT)
	check(player._mouse_look != Vector2.ZERO, "right-drag still looks around in third person")
	player.coop_index = 1
	player._mouse_look = Vector2.ZERO
	await move(MOUSE_BUTTON_MASK_RIGHT)
	check(player._mouse_look == Vector2.ZERO, "mouse belongs to the first local player")
	host.free()
	quit(int(failures > 0))
