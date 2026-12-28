extends SceneTree
## A real ride out of Unity Park. Keep unfinished rows on the way back,
## pick a bouquet, and use it on a postcard without consuming the gift.
## tools/run_check.sh --fps --timeout=700 check_trail_flowers
var checks := 0
var failures := 0
var host
var finds
var rider
var out := ""
const FRAME := "pressed_flowers"

func _initialize(): run.call_deferred()

func check(ok: bool, what: String):
	checks += 1
	if ok: return
	failures += 1
	print("TRAIL FLOWERS FAIL ", what)

func frames(n := 5):
	for i in n: await process_frame

func shot(id: String):
	if out.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(id + ".png"))

func approach(spot: Dictionary) -> Dictionary:
	# Stop just shy of the pickup. The real terrain and crossing checks
	# decide whether this verge can support a flower patch.
	var pos: Vector2 = spot.at - spot.way * 15.
	rider.global_position = host.ground(pos)
	for i in 7:
		finds._process(.26)
		if finds._live.has(spot.id): return finds._live[spot.id]
	return {}

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--render="): out = a.trim_prefix("--render=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://trail-flowers-test.json"
	root.add_child(host)
	current_scene = host
	await frames()
	host.save.free_play = true
	host.save.new_slot = true
	host.save.calendar_month = 4
	host.save.calendar_year = 2026
	host.save.time = {"hour":10.5,"season":"spring","day":0}
	await host.begin(false)
	await frames(12)
	var sec := get_first_node_in_group("secrets")
	var ex = sec.explore()
	var friends := get_first_node_in_group("friends")
	var home := get_first_node_in_group("home")
	finds = sec.finds
	rider = host.me()
	var here: Vector3 = rider.global_position
	var bunny: Node3D = sec.first.rabbit
	bunny.show()
	check(host.wildlife.sightable().any(func(e): return e[0]=="swamp_rabbit" and e[1]==bunny), "the rabbit showing the way counts for wildlife photos")
	bunny.hide()
	check(not host.wildlife.sightable().any(func(e): return e[1]==bunny), "the hidden rabbit is off the wildlife list")
	finds.set_process(false)
	check(sec.can_collect(rider), "rider can pick up finds")
	check(not FRAME in ex.journal().frames,"a new ride starts without the frame")
	var f: Dictionary = finds.state()
	f.stems = ["pansy","cosmos","tulip","holly"]
	var before: int = sec.st().bucks
	var start: Dictionary = finds.spots[0]
	# When both verges are blocked the fallback coins curve to the
	# second side tested. They must stay there when the area reloads.
	var blocked := start.duplicate(true)
	blocked.id = "test_fallback"
	blocked.first[1] = "flowers"
	blocked.first[2] = -1
	f.rows[blocked.id] = 2
	var fallback: Dictionary = finds._put(blocked)
	check(fallback.kind == "coins" and fallback.side == 1 and not fallback.done and fallback.coins[1] == null,
		"a flower patch that became coins stays on the same side")
	if fallback.node: fallback.node.free()
	f.rows.erase(blocked.id)
	var row := approach(start)
	check(row.get("kind") == "coins" and not row.get("done",true),"first row of coins on the surveyed trail")
	if row.get("kind") == "coins" and not row.done:
		var at: Vector3 = row.coins[1].global_position - Vector3.UP * .8
		rider.global_position = at
		finds._process(.05)
		check(sec.st().bucks == before + finds.COIN, "collected one coin")
		rider.global_position = here + Vector3(700,0,0)
		finds._process(.26)
		row = approach(start)
		check(row.has("coins") and row.coins[1] == null and row.coins[0] != null, "only the spent coin stays gone on return")
		if row.has("coins"):
			for coin in row.coins.duplicate():
				if not coin: continue
				rider.global_position = coin.global_position - Vector3.UP * .8
				finds._process(.01)
			check(finds.taken(start.id) and sec.st().bucks == before + finds.COIN * finds.ROW.size(), "finish the row exactly once")
	var patches := []
	for spot in finds.spots:
		if finds.today(spot)[0] != "flowers": continue
		var patch := approach(spot)
		if patch.get("kind") == "flowers" and not patch.get("done",true): patches.append(spot)
		if patches.size() == 2: break
	check(patches.size() == 2, "two real patches are within the trail network")
	if patches.size() < 2:
		quit(1)
		return
	var bunches: int = friends.bag().get("wildflowers",0)
	var fifth := approach(patches[0])
	rider.global_position = fifth.node.global_position
	finds._process(.01)
	var chosen: Array = f.stems.duplicate()
	check(chosen.size()==5 and chosen.back()==fifth.flower, "first bunch completes the previous four")
	check(friends.bag().get("wildflowers",0)==bunches+1, "the gift exists before the animation ends")
	var disk = load("res://save_file.gd").read(host.SAVE)
	check(disk != null and disk.get("gift_bag",{}).get("wildflowers",0) == bunches+1, "the fifth bunch and reward save together")
	check(home.state().get("bunch","") == "trail " + " ".join(chosen), "vase remembers those same five flowers")
	var sixth := approach(patches[1])
	rider.global_position = sixth.node.global_position
	finds._process(.01)
	for i in 10: finds._process(.1)
	check(friends.bag().get("wildflowers",0)==bunches+1 and f.stems.size()==6, "another pickup in flight does not swallow or duplicate the bouquet")
	check(ex.journal().frames.count(FRAME)==1,"one frame, even with a fresh bunch in the basket")
	ex.journal().frames.erase(FRAME)
	check(ex.journal().frames.count(FRAME)==1,"an earlier release's bouquet also unlocks the frame")
	friends.bag().wildflowers = 0
	rider.global_position = here
	await frames(6)
	root.get_node("Weather").force("clear")
	rider.speed = 0.
	finds._dress(rider)
	var visitor = rider.visual.get_node_or_null("FlowerBasket/Visitor")
	if visitor: visitor._process(6.)
	check(visitor != null and host.wildlife.sightable().any(func(e): return e[0]=="butterfly_swallowtail" and e[1]==visitor), "a sunny spring stop attracts a visitor for the wildlife journal")
	host.menus.open_pause()
	await frames()
	var book = host.menus.open_scrapbook("Journal")
	await frames()
	var open = book.find_child("PressedCamera",true,false)
	check(open != null and open.is_visible_in_tree(), "activities leads straight to the pressed frame")
	await shot("journal")
	if open:
		open.grab_focus()
		open.pressed.emit()
		await frames(15)
		var camera = ex.photo
		check(camera.active and camera.frame().id == FRAME, "camera opens with the frame after gifting")
		if camera.active:
			await shot("camera")
			var offset: float = absf(angle_difference(rider.rotation.y,camera.yaw))
			check(offset > .57 and offset < 1.42 and camera.dist < 5., "opening the frame turns toward the flowers on the rack")
			check("butterfly_swallowtail" in camera.framed_subjects(true), "the camera can recognize a butterfly on the basket")
			var card: Dictionary = await camera.save_postcard()
			check(card.get("frame","") == FRAME and card.get("flowers",[]) == chosen, "postcard keeps exactly the last finished bouquet")
			if DisplayServer.get_name() != "headless":
				check(FileAccess.file_exists(card.file) and FileAccess.file_exists(card.thumb), "photo and thumbnail written")
				if out != "": DirAccess.copy_absolute(card.file,out.path_join("pressed.png"))
			camera.exit(true)
			await frames()
			check(friends.bag().wildflowers == 0, "pressing never spends or replenishes gifts")
	print("TRAIL FLOWERS ", checks, " checks, ", failures, " failure(s)")
	quit(1 if failures else 0)
