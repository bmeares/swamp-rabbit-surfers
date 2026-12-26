extends Node
# b48 (Bennett: "Add a model for the pizza during first mission"): Main St Mike's pizza for q_mike_pizza, cheap PS1/PS2
# primitives (a cardboard box with a red lid print, and an open box with a pepperoni pie for the opening's beat).
#   - the opening: Mike's lines with "prop": "pizza_bike" stand his delivery bike beside him with the open box on its
#     rear rack (content/cutscenes.gd builds it with parked_bike());
#   - the deliver step before pickup: the closed box in Mike's hands;
#   - carried (qs.n = 1): on the rear rack of the rider's bike / e-bike, in the cargo bike's box, or held at the chest
#     on foot and on other rides; it rebuilds when the ride changes (player.gd rebuilds its visual);
#   - delivered (the step advances) or the quest gone: removed.
# A child of content (content.gd _ready). Ticks 5 times a second; one node at a time.
const QUEST := "q_mike_pizza"
const GEAR = preload("res://player/gear_visuals.gd")
const CARD := Color("c9a26b")
const CARD_DARK := Color("a8834f")
const PRINT := Color("c8362f")
const RACK := Color("2d2f33")
const BIKE := "res://assets/v2/vehicles/bike.glb"
const RACK_AT := Vector3(0.0, 0.8, 0.6)   # over the rear wheel (bike.glb: wheel_rear at z 0.68, r 0.34)

var content: Node
var box: Node3D
var _owner: Node3D
var where := ""   # "", "mike", "rack:<mode>", "chest:<mode>"
var _t := 0.0

# The pizza box, 0.4 m square: closed, or open with the lid up at the back and the pie showing.
static func pizza_box(open := false) -> Node3D:
	var n := Node3D.new()
	n.name = "PizzaBox"
	GEAR.box(n, Vector3(0.4, 0.05, 0.4), Vector3(0, 0.025, 0), CARD)
	if not open:
		GEAR.box(n, Vector3(0.402, 0.012, 0.402), Vector3(0, 0.054, 0), CARD_DARK)      # the lid's rim
		GEAR.cyl(n, 0.11, 0.11, 0.004, Vector3(0, 0.061, 0), PRINT, Vector3.ZERO, 0.0, 8)  # the shop's round print
		GEAR.box(n, Vector3(0.16, 0.004, 0.035), Vector3(0, 0.0635, 0), Color("f3ead8"))   # its white band
		return n
	var lid := Node3D.new()  # hinged at the back edge, 75 degrees open
	lid.position = Vector3(0, 0.05, 0.2)
	lid.rotation_degrees.x = 75.0
	n.add_child(lid)
	GEAR.box(lid, Vector3(0.4, 0.012, 0.4), Vector3(0, 0.006, -0.2), CARD_DARK)
	GEAR.cyl(lid, 0.11, 0.11, 0.004, Vector3(0, 0.014, -0.2), PRINT, Vector3.ZERO, 0.0, 8)
	GEAR.cyl(n, 0.18, 0.18, 0.02, Vector3(0, 0.055, 0), Color("d9a55b"), Vector3.ZERO, 0.0, 10)   # crust
	GEAR.cyl(n, 0.155, 0.155, 0.006, Vector3(0, 0.066, 0), Color("e8c060"), Vector3.ZERO, 0.0, 10)  # cheese
	for i in 7:  # pepperoni
		var a := TAU * float(i) / 6.0
		var at := Vector3.ZERO if i == 6 else Vector3(cos(a), 0, sin(a)) * 0.095
		GEAR.cyl(n, 0.028, 0.028, 0.006, at + Vector3(0, 0.071, 0), Color("a8322a"), Vector3.ZERO, 0.0, 6)
	return n

# A rear rack plate with the box on it (bike-local, the bike faces -Z).
static func rack_with_box(open := false) -> Node3D:
	var n := Node3D.new()
	n.name = "Gear_pizza"  # gear_visuals.tint_vehicle skips Gear_*; no srs_gear meta, so GEAR.clear leaves it
	n.position = RACK_AT
	GEAR.box(n, Vector3(0.16, 0.02, 0.36), Vector3.ZERO, RACK)
	for x in [-0.07, 0.07]:  # stays down to the rear axle
		GEAR.box(n, Vector3(0.015, 0.46, 0.015), Vector3(x, -0.22, 0.08), RACK, Vector3(-12, 0, 0))
	var b := pizza_box(open)
	b.position = Vector3(0, 0.01, 0)
	n.add_child(b)
	return n

# Mike's parked delivery bike with the pizza on its rack (the opening's beat). Origin on the ground, facing -Z.
static func parked_bike(open := true) -> Node3D:
	var n := Node3D.new()
	n.name = "MikesDeliveryBike"
	if ResourceLoader.exists(BIKE):
		var bike: Node3D = preload("res://player/touring.gd").parked("bike", Color.TRANSPARENT, false)
		bike.rotation_degrees.z = -4.0  # leaning a little on its kickstand
		n.add_child(bike)
		var stand := Node3D.new()
		bike.add_child(stand)
		GEAR.box(stand, Vector3(0.02, 0.36, 0.02), Vector3(-0.1, 0.17, 0.1), RACK, Vector3(0, 0, -18))
		bike.add_child(rack_with_box(open))
	else:
		n.add_child(rack_with_box(open))
	return n

func _process(dt: float):
	_t -= dt
	if _t > 0.0: return
	_t = 0.2
	var want := _wanted()
	var p: Node3D = content.main.me() if content and content.main else null
	if want == "carry" and content.get("first_hour"):
		var door: Node = content.first_hour.door
		p = door.carrier()
		if door.on_porch(): want = "porch"
	if want == "carry" and p and p.get("visual") != null:
		want = ("rack:" if p.mode in ["bike", "ebike", "cargo_bike"] else "chest:") + str(p.mode)
	if want == where and p == _owner and is_instance_valid(box) and box.is_inside_tree(): return
	_drop()
	_owner = p
	where = want
	match want.get_slice(":", 0):
		"mike": _at_mike()
		"rack": _on_rack(p)
		"chest": _at_chest(p)
		"porch":
			box = pizza_box()
			content.add_child(box)
			box.global_position = content.first_hour.door.foot() + Vector3.UP * .04

func _wanted() -> String:
	if content == null or content.main == null: return ""
	var qs = content.st().get("quests", {}).get(QUEST)
	if not qs is Dictionary or not content.data.quests.has(QUEST): return ""
	if content.step(QUEST).get("type", "") != "deliver": return ""
	return "carry" if float(qs.get("n", 0.0)) >= 1.0 or int(qs.get("cargo", 0)) > 0 else "mike"

func _drop():
	if is_instance_valid(box):
		if box.get_parent(): box.get_parent().remove_child(box)
		box.queue_free()
	box = null
	where = ""

func _at_mike():
	var mike: Node3D = content.npcs.get("main_st_mike")
	if not is_instance_valid(mike): return  # not spawned yet: the next tick tries again
	box = pizza_box(false)
	box.name = "Gear_pizza"
	box.position = Vector3(0, 1.0, -0.3)  # held in front (residents face -Z)
	mike.add_child(box)

func _on_rack(p: Node3D):
	box = rack_with_box(false)
	if p.mode == "cargo_bike":  # in the cargo box (player.gd _new_vehicle_detail)
		box.position = Vector3(0, 0.95, -0.75)
		for i in box.get_child_count() - 1: box.get_child(i).visible = false  # no rack: the box sits in the cargo box
	p.visual.add_child(box)

func _at_chest(p: Node3D):
	var sk: Skeleton3D = p.get("rider_skel")
	var b := sk.find_bone("spine") if sk else -1
	var holder := Node3D.new()
	var pb := pizza_box(false)
	holder.add_child(pb)
	if b >= 0:  # follows the torso, authored in the rider's rest space (rider faces -Z)
		var ba := BoneAttachment3D.new()
		ba.name = "Gear_pizza"
		ba.bone_name = "spine"
		sk.add_child(ba)
		holder.transform = sk.get_bone_global_rest(b).affine_inverse()
		ba.add_child(holder)
		pb.position = Vector3(0, 1.0, -0.32)
		box = ba
	else:
		holder.name = "Gear_pizza"
		pb.position = Vector3(0, 1.0, -0.32)
		p.visual.add_child(holder)
		box = holder
