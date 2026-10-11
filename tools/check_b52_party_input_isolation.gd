extends SceneTree
class MainHost extends Node:
	func me(): return null
	func ground(_point): return Vector3.ZERO
class PartyStub extends Node:
	var on := false
	func engaged() -> bool: return on
func dispose(node: Node):
	# Nodes created outside the scene tree own some pre-ready UI members without
	# parents; free those fixture resources before destroying the script node.
	for property in node.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0: continue
		if property.name in ["main", "ex", "crowd", "sec", "ix"]: continue
		var value = node.get(property.name)
		if value is Node and is_instance_valid(value) and value != node and value.get_parent() == null:
			value.free()
	node.free()
func _initialize(): call_deferred("run")
func run():
	var host := MainHost.new()
	root.add_child(host)
	var party := PartyStub.new()
	party.name = "Party"
	host.add_child(party)
	assert(not preload("res://party/input_guard.gd").competition_active(host))
	assert(not preload("res://party/input_guard.gd").competition_active(null))
	party.on = true
	assert(preload("res://party/input_guard.gd").competition_active(host))
	# Bare hosts lack economy/world/rider fields. Guarded actions must return before
	# dereferencing them, proving they cannot create exploration state during a round.
	var content = load("res://content/content.gd").new()
	content.main = host
	assert(not content.use(null))
	assert(not content.tree_use(null))
	content.open_talk("test")
	content._quest_tick(null, 1.0)
	content.zones(null)
	dispose(content)
	var secrets = load("res://explore/secrets.gd").new()
	secrets.main = host
	assert(not secrets.can_collect(null))
	dispose(secrets)
	var explore = load("res://interact/explore.gd").new()
	explore.main = host
	assert(not explore.bind())
	var photo = load("res://ui/photo_mode.gd").new()
	photo.ex = explore
	assert(not photo.can_enter())
	photo._process(1.0)
	dispose(photo)
	var sit = load("res://interact/sit.gd").new()
	sit.ex = explore
	sit._process(1.0)
	dispose(sit)
	dispose(explore)
	var life = load("res://content/lifestyle.gd").new()
	life.main = host
	assert(not life.quick_trick())
	life._process(1.0)
	dispose(life)
	var crowd = load("res://crowd/crowd.gd").new()
	crowd.main = host
	var taxi = load("res://crowd/pedicab.gd").new()
	taxi.crowd = crowd
	assert(not taxi.use(null))
	assert(taxi.call_cab("test") != "")
	taxi.toggle_phone()
	dispose(taxi)
	dispose(crowd)
	var rabbit = load("res://explore/race.gd").new()
	rabbit.main = host
	rabbit.start_race()
	rabbit._process(1.0)
	assert(rabbit.phase == "idle")
	dispose(rabbit)
	party.on = false
	assert(not preload("res://party/input_guard.gd").competition_active(host))
	assert(not paused)
	host.free()
	print("PASS: competitive results/countdown/playing helper blocks exploration actions without changing pause")
	quit()
