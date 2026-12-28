extends SceneTree
## The wildlife journal measures time looking, including on slower phones.
class Outing extends Node:
	const SPECIES := ["mallard"]
	var content = null
	var wildlife: Node
	var main: Node
	var player := Node3D.new()
	var bird := Node3D.new()
	var page := {"species":{}}
	var saves := 0
	var busy := false
	func _ready():
		main = self
		content = self
		wildlife = self
		add_child(player)
		add_child(bird)
		bird.position = Vector3(0,1,-5)
	func bind(): return true
	func in_a_task(): return busy
	func rider(): return player
	func journal(): return page
	func when(): return {}
	func place_name(_at): return "Unity Park"
	func commit(): saves += 1
	func show_toast(_k,_t,_d): pass
	func species(_sp): return {"name":"Mallard"}
	func sightable(): return [["mallard",bird]]

var failures := 0
func _initialize(): run.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		print("SIGHTINGS FAIL ",label)
		failures += 1

func run():
	var ex := Outing.new()
	root.add_child(ex)
	for fps in [8,12,15,24,30,48,60,90,120]:
		var s = load("res://interact/sightings.gd").new()
		s.ex = ex
		ex.add_child(s)
		ex.saves = 0
		ex.page.species.clear()
		var dt: float = 1.0 / fps
		for f in fps: s._process(dt)
		for f in 240: s._process(0.)
		check(ex.saves == 0, "%d fps, pausing the camera doesn't stamp the bird" % fps)
		ex.busy = true
		for f in fps: s._process(dt)
		ex.busy = false
		for f in fps: s._process(dt)
		check(ex.saves == 0, "%d fps, a mission breaks the count" % fps)
		ex.bird.visible = false
		for f in fps: s._process(dt)
		ex.bird.visible = true
		var seen := 0.
		for f in fps*3:
			s._process(dt)
			if seen == 0. and ex.saves > 0: seen = (f+1)*dt
		check(seen >= 1.4 and seen <= 1.65 and ex.saves == 1, "%d fps, one stamp after 1.5s of continuous looking (got %.3f s)" % [fps,seen])
		s.free()
	print("SIGHTINGS ",failures," failures")
	quit(1 if failures else 0)
