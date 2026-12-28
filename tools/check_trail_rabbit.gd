extends SceneTree
## Ring from an actual bicycle. Only a visible, resting rabbit answers.
const FEEL = preload("res://player/feel_prefs.gd")
class Trail extends Node3D:
	var phase := "wait"
class Bike extends Node3D:
	var mode := "bike"

var failures := 0
var count := 0

func _initialize(): run.call_deferred()
func check(ok: bool, msg: String):
	count += 1
	if not ok:
		failures += 1
		print("TRAIL RABBIT FAIL ",msg)

func run():
	if FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	var trail = Trail.new()
	root.add_child(trail)
	var actor = load("res://explore/rabbit_actor.gd").new()
	trail.add_child(actor)
	var body: Node3D = actor.get_child(0)
	var bike := Bike.new()
	bike.position = Vector3(2,0,-2)
	root.add_child(bike)
	var audio := root.get_node("Audio")
	var reduced := FEEL.reduce_motion()
	FEEL.set_reduce_motion(false)
	actor._process(.1)
	var at: Transform3D = actor.global_transform
	check(audio.ring_bell(bike), "bicycle rings")
	actor._process(.29)
	check(body.position.y > .05 and actor._clip == "hop","a little hop above the grass")
	audio.bell_rung.emit(bike)
	actor._process(.22)
	check(body.position.is_zero_approx() and actor._clip == "sit","both feet land even with a second bell")
	check(actor.global_transform.is_equal_approx(at) and trail.phase == "wait", "the route and the race clock belong to the guide")
	actor._process(3.)
	for blocked in ["away","moving","countdown","hidden","reduced"]:
		bike.position.x = 50. if blocked=="away" else 2.
		actor.pace = 3. if blocked=="moving" else 0.
		trail.phase = "count" if blocked=="countdown" else "idle"
		actor.visible = blocked!="hidden"
		FEEL.set_reduce_motion(blocked=="reduced")
		audio.bell_rung.emit(bike)
		actor.show()
		actor._process(.29)
		check(body.position.is_zero_approx(),"no jump while "+blocked)
		actor._process(3.)
	FEEL.set_reduce_motion(false)
	audio.bell_rung.emit(bike)
	actor._process(.27)
	check(body.position.y>.05, "waiting at the race start")
	actor.hide()
	actor.show()
	actor._process(.04)
	check(body.position.is_zero_approx(), "moving between scenes resets the greeting")
	FEEL.set_reduce_motion(reduced)
	print("TRAIL RABBIT ",count," checks, ",failures," failures")
	quit(1 if failures else 0)
