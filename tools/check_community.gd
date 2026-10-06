extends SceneTree

const RULES = preload("res://content/community_rules.gd")

class Rider extends Node3D:
	var mode := "walk"

class Host extends Node3D:
	var players := Node3D.new()
	var save := {"bucks": 0}
	var econ := {1: save}
	func me(): return players.get_node("1")
	func ground(xz: Vector2): return Vector3(xz.x, 0, xz.y)
	func _award(peer: int, bucks: int, _text: String): econ[peer].bucks += bucks

func _initialize():
	call_deferred("run")

func run():
	var host := Host.new()
	root.add_child(host)
	host.add_child(host.players)
	var rider := Rider.new()
	rider.name = "1"
	host.players.add_child(rider)
	var care: Node = load("res://content/community.gd").new()
	care.main = host
	host.add_child(care)
	care.set_process(false)
	var data: Dictionary = care.data
	assert(data.plots.size()==6,"McHan must have exactly six usable beds")
	var s: Dictionary = care.state(host.save)
	care.request("plot_1")
	assert(s.plots.is_empty(), "Remote planting must be refused")
	rider.position = host.ground(Vector2(data.plots[0].xz[0], data.plots[0].xz[1]))
	rider.mode = "bike"
	care.request("plot_1")
	assert(s.plots.is_empty(), "Gardening requires walking")
	rider.mode = "walk"
	assert(not care.target(rider).is_empty())
	assert(care.prompt(rider).contains("plant"))
	care.request("plot_1")
	assert(RULES.stage(s, "plot_1", data) == "water")
	care.request("plot_1")
	care.request("plot_1")
	assert(host.save.bucks == 0, "An early harvest cannot earn bucks")
	s.elapsed += data.grow_seconds
	var restored: Dictionary = JSON.parse_string(JSON.stringify(s))
	assert(RULES.stage(restored, "plot_1", data) == "harvest", "Growth persists in a save")
	care.request("plot_1")
	assert(host.save.bucks == data.harvest_bucks)
	assert(s.harvests == 1 and RULES.stage(s, "plot_1", data) == "plant")
	for p in data.litter:
		rider.position = host.ground(Vector2(p.xz[0], p.xz[1]))
		care.request(p.id)
		var earned: int = host.save.bucks
		care.request(p.id)
		assert(host.save.bucks == earned, "Litter pays only once")
	assert(host.save.bucks == data.harvest_bucks + data.litter.size() * data.litter_bucks + data.cleanup_bonus)
	assert(s.cleanupDone)
	assert(host.save.minigames.progress.community_garden.plot_1)
	assert(host.save.minigames.completed.mchan_cleanup, "Permanent litter counts before selecting its activity")
	care._build()
	assert(care.crops.size() == data.plots.size() and care.litter.size() == data.litter.size())
	print("COMMUNITY PASS: proximity, walking, garden cycle, save, litter, bonus, visuals")
	quit()
