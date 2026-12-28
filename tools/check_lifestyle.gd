extends SceneTree
class Rider extends Node3D:
	var mode := "walk"
	var allowed := ["walk", "bike"]
	var velocity := Vector3.ZERO
	var parked := false
	var indoors := false
	var cam_yaw := 0.
	var cam_pitch := 0.
	var _cam_fresh := false
	var hold_clip := ""
	var speed_mult := 1.0
	var regen_mult := 1.0
	var stamina := 1.0
	var cam := Camera3D.new()
class Content extends Node3D:
	var npcs := {}
	var buff_until := 0.0
class Host extends Node3D:
	var MENUS = load("res://ui/menus.gd")
	const SAVE = "user://lifestyle_test.json"
	var save := {"bucks": 3000}
	var econ := {1: save}
	var menus: Node
	var content := Content.new()
	var community: Node3D
	var wildlife: Node3D
	var airport: Node3D
	var zoo: Node3D
	var clock := 0.0
	var msg := ""
	var _pause_escape_frame := -1
	var p := Rider.new()
	func me(): return p
func _initialize(): call_deferred("run")
func run():
	if FileAccess.file_exists(Host.SAVE) or FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	create_timer(20.).timeout.connect(func(): quit(5))
	var host := Host.new()
	# Exercise the room controls directly. This fixture has no active city,
	# shopkeepers, weather or soundtrack to tick between actions.
	host.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(host)
	var world := Node3D.new()
	world.name = "World"
	host.add_child(world)
	host.add_child(host.content)
	host.add_child(host.p)
	host.p.add_child(host.p.cam)
	host.p.position = Vector3(10, 1, 12)
	var life: Node = load("res://content/lifestyle.gd").new()
	life.main = host
	host.add_child(life)
	life.set_process(false)
	var home: Dictionary = life.catalog.homes[0]
	life.buy_house(home)
	assert(life.inside and not world.visible)
	assert(host.p.indoors and host.p._cam_fresh)
	assert(host.save.bucks == 1800)
	assert(home.id in life.state().owned)
	assert(host.p.allowed == ["walk"])
	life.add_furniture(life.catalog.furniture[0])
	assert(host.save.bucks == 1710)
	assert(life.state().rooms[home.id].furniture.size() == 1)
	life.remove_last()
	assert(host.save.bucks == 1800)
	life.leave()
	assert(not life.inside and world.visible)
	assert(not host.p.indoors)
	assert(host.p.global_position.distance_to(Vector3(10, 1, 12)) < 0.01)
	life.enter(life.catalog.venues[0])
	life.order(life.catalog.coffee)
	assert(host.save.bucks == 1796 and host.p.speed_mult > 1)
	life.read_book()
	assert(life.actions.active == "Read a book" and host.p.parked)
	assert(life.panel == null, "Reading must be animation only")
	life.close_book()
	assert(not host.p.parked)
	life.leave()
	var restored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	assert(restored.lifestyle.owned.size() == 1)
	assert(host.econ[1].lifestyle.owned == restored.lifestyle.owned)
	print("LIFESTYLE PASS: purchase, room suspension, walking, design/refund, cafe, reading, saved ownership, exit restoration")
	quit()
