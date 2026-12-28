extends "res://../tools/check_decor_room.gd"
## A keepsake in an existing cottage, as seen from the mantel, through two
## mornings, a reload and a redecorating visit. No city build required.
const ID := "walt_tomato"
const SF := preload("res://save_file.gd")
var BASKET: Script

class Clock extends Node:
	var hour := 8.
	var day := 4

class Garden extends Node3D:
	func morning(): pass

class Rider extends Node3D:
	var visual := Node3D.new()
	var mode := "bike"

func run():
	if FileAccess.file_exists(Host.SAVE) or FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	create_timer(45.).timeout.connect(func(): quit(2))
	await setup()
	home.set_process(false)  # light and clock changes are explicit in this scene
	BASKET = load("res://explore/flower_basket.gd")
	var state: Dictionary = home.state()
	check(home.owned_n(ID) == 0, "no early story spoiler")
	if not home.has_method("offer_tomato"):
		check(false, "a keepsake can grow from the first delivery")
		quit(1)
		return
	host.env = Clock.new()
	host.add_child(host.env)
	home.garden = Garden.new()
	home.add_child(home.garden)
	var before: Array = state.placed.duplicate(true)
	host.save.flags = ["first_door"]
	home.offer_tomato(false)
	home.offer_tomato(false)
	check(home.stored_n(ID) == 1 and state.placed == before, "the old layout is untouched and one plant is waiting in Stored")
	check(home.store_items().all(func(it): return it.id != ID), "Walt’s gift is never for sale")
	check(home._auto_place(ID), "put the keepsake on the mantel")
	home.rebuild_decor()
	var place: Dictionary = home.living.has("tomato")
	check(not place.is_empty() and place.node.has_node("Ripe"),"fruit and a reachable home interaction")
	if place.is_empty(): quit(1); return
	var plant: Node3D = place.node
	var box: AABB = plant.get_node("Mesh").mesh.get_aabb()
	check(box.size.x < .49 and box.size.z < .49 and box.size.y < .57, "one-cell footprint " + str(box))
	var lens := Camera3D.new()
	if out != "":
		home.room.add_child(lens)
		lens.environment = home.VIEW.light(0.)
		lens.fov = 34
		lens.make_current()
		var center := plant.global_position + Vector3.UP * .255
		lens.look_at_from_position(center + plant.global_basis * Vector3(.31,.22,1.19),center)
		await shot("first_tomato")
	var price := int(host.save.bucks)
	check(home.pick_tomato(place) and not home.pick_tomato(place), "one tomato this morning")
	check(not plant.get_node("Ripe").visible and host.save.bucks == price, "the tomato leaves the branch, for free")
	if out != "": await shot("after_picking")
	var saved = SF.read(host.SAVE)
	check(saved.get("gift_bag",{}).get("tomato") == 1, "the real garden gift is in the bag on disk")
	host.save = saved
	home.rebuild_decor()
	place = home.living.has("tomato")
	check(not place.node.get_node("Ripe").visible and not home.pick_tomato(place), "reopening the room doesn't grow fruit")
	host.env.day += 1
	home.new_morning()
	check(place.node.get_node("Ripe").visible and home.pick_tomato(place), "tomorrow’s tomato grows back without watering")
	check(host.save.gift_bag.tomato == 2, "one more for a neighbor")
	var p := Rider.new()
	host.add_child(p)
	p.add_child(p.visual)
	p.visual.set_meta("touring",true)
	BASKET.dress(p, [], true, true)
	var basket: Node3D = BASKET.on(p)
	check(is_instance_valid(basket) and basket.has_node("Tomato"), "ride with a tomato in the basket")
	var tomato := basket.get_node("Tomato") as MeshInstance3D
	var base := tomato.position.y + tomato.mesh.get_aabb().position.y
	check(base >= .122 and base <= .135, "the fruit rests on the basket moss")
	BASKET.dress(p, ["cosmos"],true,true)
	check(basket.has_node("Tomato") and basket.has_node("Bunch0"), "the first bloom fits beside it")
	var full := ["cosmos","tulip","pansy","holly","camellia"]
	BASKET.fill(p, full, true)
	for i in full.size():
		var gap: Vector3 = basket.get_node("Bunch%d" % i).position - tomato.position
		check(Vector2(gap.x, gap.z).length() >= .08, "bunch %d leaves room for the tomato" % i)
	BASKET.dress(p, [], true, true)
	check(basket.has_node("Tomato") and not basket.has_node("Bunch0"), "giving a full bouquet leaves the tomato")
	BASKET.dress(p, ["cosmos"],true,true)
	BASKET.dress(p, ["cosmos"],true,false)
	BASKET.dress(p, ["cosmos"],true,true)
	await frames()
	check(basket.has_node("Tomato"), "repacking during a frame keeps the newest gifts")
	BASKET.dress(p, ["cosmos"],true,false)
	await frames()
	check(not basket.has_node("Tomato") and basket.get_node("Bunch0").position == BASKET.SPOTS[0], "the flower stays after thanking a neighbor")
	BASKET.dress(p, [],false,true)
	await frames()
	check(BASKET.on(p)==null,"the story’s delivery box always has priority")
	host.save = {"free_play":true,"bucks":500,"owned":[]}
	home.grant_key("free_play")
	check(home.owned_n(ID)==1 and home.placed_n(ID)==1, "a new Free Play cottage starts with a plant")
	home.grant_key("free_play")
	check(home.owned_n(ID)==1 and home.placed_n(ID)==1, "returning never duplicates it")
	if not lens.is_inside_tree(): lens.free()
	host.queue_free()
	await frames()
	print("TOMATO ",count," checks, ",fails," failure(s)")
	quit(1 if fails else 0)
