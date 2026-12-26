extends SceneTree
## tools/run_check.sh check_wildlife_encounters
## A straight stretch of trail with a river to the south. Exercise both local
## players without building the city or waiting for random animal placements.

class Rider extends CharacterBody3D:
	var mode := "bike"
	var parked := false
	var _trail_steering = load("res://player/trail_steering.gd").new()

class Host extends Node3D:
	var travel_pending := false
	var world_ready := true
	var lifestyle: Node
	var coop: Node
	func split_active(): return true
	var env: Node
	func sun_elevation(): return -4.0
	var wj := {"trail": []}
	var riders := []
	func local_riders() -> Array: return riders
	func me(): return riders[0]
	func free_play(): return false
	func ground(q: Vector2) -> Vector3: return Vector3(q.x, 0, q.y)

class Land extends Node3D:
	var _trail_segs := {Vector2i.ZERO: [[Vector2.ZERO, Vector2(300, 0)]]}
	var blocked := false
	var terrain: Node = self
	func trail_index(_data): pass
	func _cell(_q): return Vector2i.ZERO
	func _free_spot(_q, _roads): return not blocked
	func in_carriageway(_q, _margin): return false
	func trees_near(_q, _r): return []
	func _in_pond(q): return q.distance_to(Vector2(0, 90)) < 2.0
	func _in_river_water(q, _margin := 0.0): return absf(q.y - 60.0) < 4.0
	func _in_falls(_q): return false
	func river_level(_q, _d): return 0.0
	func height(_x, _z): return 0.0

class Book extends Node:
	var main: Node
	var world: Node
	var photo := {"active": false}
	var theme := Theme.new()
	var ui := CanvasLayer.new()
	var entries := {"spots": {}, "frames": []}
	var commits := 0
	func bind(): return true
	func rider(): return main.me()
	func journal(): return entries
	func st(): return entries
	func show_toast(_heading, _title, _words, _secs): pass
	func when(): return {"day": 1}
	func commit(): commits += 1

var failed := 0
func check(ok: bool, what: String):
	print("ENCOUNTERS ", "PASS " if ok else "FAIL ", what)
	if not ok: failed += 1

func _initialize(): call_deferred("run")

func run():
	var host := Host.new()
	root.add_child(host)
	var land := Land.new()
	land.name = "World"
	host.add_child(land)
	var p1 := Rider.new()
	var p2 := Rider.new()
	host.add_child(p1)
	host.add_child(p2)
	host.riders = [p1, p2]
	p1.position = Vector3(800, 0, 0)
	p2.velocity = Vector3(9, 0, 0)
	var wl: Node = load("res://../tools/wildlife_budget_fixture.gd").new()
	wl.main = host
	wl.world = land
	host.add_child(wl)
	wl.set_physics_process(false)
	for i in 4:
		var r: Dictionary = wl._spawn("swamp_rabbit", {"state": "off"})
		r.node.add_child(Node3D.new())
		wl.rabbits.append(r)
	wl._watch_riders(.1)
	land.blocked = true
	wl._crossing_wait = 0.0
	wl._trail_pair()
	check(wl.rabbits.all(func(e): return e.state == "off"), "no rabbit path through a wall")
	land.blocked = false
	wl._crossing_wait = 0.0
	wl._trail_pair()
	var pair: Array = wl.rabbits.slice(2)
	check(pair.all(func(e): return e.state == "sit") and pair[0].pos.y * pair[1].pos.y < 0,
		"a pair waits on opposite verges along the second rider's course")
	var crossed := [false, false]
	for frame in 65:
		p2.position += p2.velocity * .1
		wl._watch_riders(.1)
		for i in 2:
			var e: Dictionary = pair[i]
			wl._rabbit_tick(e, .1)
			if e.has("across") and e.across.y * e.node.position.z > .1: crossed[i] = true
	check(crossed == [true, true] and wl._crossing_wait > 30.0, "both rabbits actually cross the trail before the cooldown")

	wl.river_pts = [[Vector2(-12, 60), Vector2.RIGHT, Vector2(12, 60)]]
	wl._index_ducks()
	wl.ducks = [wl._spawn("mallard", {"state": "off"})]
	p2.position = Vector3(5, 0, 50)
	p2.velocity = Vector3(2, 0, 0)
	wl._watch_riders(.1)
	wl._retarget_ducks()
	var duck: Dictionary = wl.ducks[0]
	for i in 20:
		p2.position += p2.velocity * .1
		wl._watch_riders(.1)
		wl._duck_tick(duck, .1)
	check(duck.follow == p2 and duck.node.position.x > 2.5 and is_equal_approx(duck.node.position.z, 60.0),
		"mallard paddles alongside the second rider and stays on the river")
	for i in 90: wl._duck_tick(duck, .1)
	check(duck.follow == null and duck.rest > 0.0 and duck.offset.length() <= 3.0, "the duck resumes drifting even if the rider lingers")
	duck.dir = Vector2.ZERO
	duck.pos = Vector2(0, 90)
	duck.offset = Vector2.ZERO
	duck.rest = 0.0
	p2.position = Vector3(9, 0, 90)
	wl._watch_riders(.1)
	var dry := false
	for i in 30:
		wl._duck_tick(duck, .1)
		if not land._in_pond(duck.pos + duck.offset): dry = true
	check(not dry and duck.follow == p2, "a lake duck stops at the shore")
	host.riders = [p1]
	wl._watch_riders(.1)
	for i in 4: wl._duck_tick(duck, .1)
	check(duck.follow == null, "a departed guest releases the duck")

	var sit: Node = root.get_node("Interact/explore/sit")
	var sq: Dictionary = wl._spawn("grey_squirrel", {"state": "off"})
	wl.squirrels = [sq]
	p1.parked = true
	wl._seat_visitor()
	check(sq.state == "off", "parking alone does not attract a visitor")
	sit.watching = true
	sit.idle = 6.0
	wl._seat_visitor()
	var start: Vector2 = sq.pos
	for i in 35: wl._squirrel_tick(sq, .1)
	check(sq.state == "visit" and sq.pos == sq.stop and sq.node.position.distance_to(p1.position) > 3.0, "a squirrel approaches, then keeps its distance")
	p1.parked = false
	for i in 25: wl._squirrel_tick(sq, .1)
	check(sq.state == "sit" and sq.pos == start and wl._visit_wait > 30.0, "standing up sends the visitor back")
	host.env = host
	p1.parked = true
	wl._visit_wait = 0.0
	wl._seat_visitor()
	for i in 35:
		for rabbit in wl.rabbits.slice(0, 2): wl._rabbit_tick(rabbit, .1)
	check(wl.rabbits.any(func(e): return e.state == "visit" and e.pos == e.stop), "a rabbit comes to the bench after dark")
	sit.watching = false
	sit.idle = 0.0
	host.riders.append(p2)
	_discoveries(host, land, p2)
	host.free()
	quit(1 if failed else 0)

func _discoveries(host: Host, land: Land, p2: Rider):
	var book := Book.new()
	book.main = host
	book.world = land
	host.add_child(book)
	book.add_child(book.ui)
	var spots: Node = load("res://interact/spots.gd").new()
	spots.ex = book
	book.add_child(spots)
	spots.set_process(false)
	var spot: Dictionary = spots.list[0]
	p2.position = Vector3(spot.x, 0, spot.z)
	host.coop = host
	var feel = load("res://player/feel_prefs.gd")
	feel.set_reduce_motion(false)
	book.photo.active = true
	spots._process(.3)
	check(book.commits == 1 and spot.reward.id in book.entries.frames and spots.shown == 0 and land.get_child_count() == 0,
		"P2 earns the postcard once without putting effects in the photo")
	book.photo.active = false
	spots._process(.3)
	spots._process(.3)
	check(book.commits == 1 and spots.shown == 1 and land.get_child_count() == 1 and land.get_child(0).global_position.distance_to(p2.position) < 1.5,
		"the shared card and one burst appear at P2 after the photo")
	check(not spots.card.get_node("Box/Lore").visible and spots.card.get_node("Box/Reward").text.begins_with("NEW FRAME"),
		"split-screen discoveries use the compact ticket")
	var discovery = load("res://explore/discovery.gd")
	var audio: Node = root.get_node("Audio")
	feel.set_reduce_motion(true)
	audio._last = {"player": p2, "bucks": 75}
	audio.played.clear()
	discovery.pickup(land, p2.position, "daily", 150)
	discovery.spot(land, p2.position, spot.reward)
	check(land.get_child_count() == 1 and "park_discovered" in audio.played and "coin_pickup" in audio.played and audio._last.bucks == 150,
		"reduced motion keeps sounds without particles or a second wallet chime")
	host.coop = null
	spots.card.hide()
	spots.find(spots.list[1], p2.position)
	check(spots.card.get_node("Box/Lore").visible and spots.card.get_node("Box/Reward").text.begins_with("POSTCARD FRAME UNLOCKED"),
		"the next solo discovery restores the full story and reward")
	feel.set_reduce_motion(false)
	var tour: Node = load("res://interact/minigames.gd").new()
	tour.ex = book
	book.add_child(tour)
	tour.set_process(false)
	tour._mice_root = Node3D.new()
	land.add_child(tour._mice_root)
	var mouse := Node3D.new()
	tour._mice_root.add_child(mouse)
	mouse.position = Vector3(300, 0, -835)
	tour.mice.append(Vector2(300, -835))
	tour._settle_time = 2.0
	p2.position = mouse.position
	audio.played.clear()
	tour._process(.1)
	tour._process(.1)
	check(tour.state().progress.get("mice_on_main", {}).size() == 1 and "coin_pickup" in audio.played and land.get_child_count() == 3,
		"P2 discovers a bronze mouse with one accent and one shared journal entry")
