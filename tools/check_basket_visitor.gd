extends SceneTree
## Every rider can have a visitor. Only a real flower basket can attract one.
const FEEL = preload("res://player/feel_prefs.gd")

class Cyclist extends Node3D:
	var visual := Node3D.new()
	var mode := "bike"
	var speed := 0.0
	func _ready():
		add_child(visual)
		visual.set_meta("touring", true)

var failures := 0

func _initialize(): run.call_deferred()

func check(ok: bool, what: String):
	if not ok:
		print("BASKET VISITOR FAIL ", what)
		failures += 1

func run():
	var a = Cyclist.new()
	var b = Cyclist.new()
	root.add_child(a)
	root.add_child(b)
	var basket = load("res://explore/flower_basket.gd")
	if not basket.has_method("invite"):
		check(false, "baskets can invite a visitor")
		quit(1)
		return
	for rider in [a, b]: basket.dress(rider,["zinnia"],true)
	var rack: Node = basket.on(a)
	a.speed = 4.
	basket.invite(a,"summer",true)
	check(not rack.has_node("Visitor"),"no visitor while in motion")
	a.speed = 0.
	basket.invite(a,"winter",true)
	basket.invite(a,"spring",false)
	check(not rack.has_node("Visitor"),"no visitors in winter, at night or in bad weather")
	basket.invite(a,"spring",true)
	var first = rack.get_node_or_null("Visitor")
	if first == null:
		check(false,"a quiet stop with flowers welcomes a visitor")
		quit(1)
		return
	first._process(1.0)
	check(get_nodes_in_group("basket_visitors").is_empty(),"no wildlife entry before arrival")
	first._process(2.0)
	check(get_nodes_in_group("basket_visitors").any(func(e):return e==first and e.kind=="butterfly_swallowtail"),"real wildlife journal candidate")
	basket.invite(a,"spring",true)
	first._process(4.0)
	check(first.get_child_count()==1 and first.position.distance_to(Vector3(.08,.28,.12))<.09, "one butterfly lands on a flower")
	check(first.find_children("*","CollisionObject3D",true,false).is_empty(), "the wings cannot block a bike")
	basket.invite(b,"summer",true)
	var second = basket.on(b).get_node("Visitor")
	second._process(2.9)
	check(get_nodes_in_group("basket_visitors").size()==2 and second.kind=="butterfly_monarch","independent summer basket")
	a.speed = 2.5
	first._process(.05)
	var before: Vector3 = first.global_position
	a.position.z += 2.0
	check(first.global_position.is_equal_approx(before), "the butterfly takes off in the world as the rider leaves")
	first._process(3.)
	basket.dress(b,[],true)
	await process_frame
	check(get_nodes_in_group("basket_visitors").is_empty(),"no false subjects after the flight or after gifting")
	FEEL.set_reduce_motion(true)
	a.speed = 0.
	basket.invite(a,"summer",true)
	var still = rack.get_node("Visitor")
	still._process(3.)
	var at: Vector3 = still.position
	still._process(1.)
	check(still.position == at and still.position.length()<.4, "a gentle resting visit with reduced motion")
	basket.invite(a,"summer",false)
	await process_frame
	check(get_nodes_in_group("basket_visitors").is_empty(), "rain ends the visit")
	FEEL.set_reduce_motion(false)
	print("BASKET VISITOR ",failures," failure(s)")
	quit(1 if failures else 0)
