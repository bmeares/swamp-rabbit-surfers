extends SceneTree
# b36 SOCIAL (docs/CHECKPOINT-b36-social.md): friendship hearts (daily chat, gigs, gifts, photos; five levels and their
# rewards; no decay), gift tastes, shop gifts, photo requests (forgiving framing: positive and negative cases), delivery,
# the album, HOME hooks (grant_item, grant_key), the story_state map card, collection providers and save / load.
# Headless:  XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b36_social.gd
# Stills:    Godot --path game -s res://../tools/check_b36_social.gd -- --render --out=/abs/dir   (needs a GPU: the Mac)
var failures := 0
var passes := 0
var render := false
var out := ""
var host: Node

class Home extends Node:
	var items: Array = []
	var keys := 0
	func _ready(): add_to_group("home")
	var inside := false
	func grant_item(id: String, _info := {}): items.append(id)
	func grant_key(): keys += 1
	func home_marker() -> Dictionary: return {}

class Ears extends Node:
	func _ready(): add_to_group("rabbit_ears")
	func grant(_id: String): pass
	func count() -> int: return 0
	func max_hops() -> int: return 1

func check(ok: bool, label: String):
	print("B36S ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")

func frames(n := 2):
	for i in n: await process_frame

func still(name: String):
	if not render: return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("B36S STILL ", name)

func settle(secs: float):
	var w = host.get_node_or_null("World")
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 20: await process_frame
	while w and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 20: await process_frame

func fresh_save():
	for k in ["done", "story_completed", "owned", "found", "flags", "cutscenes_seen"]: host.save[k] = []
	host.save.free_play = false
	host.save.quests = {}
	for k in ["friends", "gift_bag", "friend_items", "home_pending", "photo_req", "photo_album", "forage", "friendships"]: host.save.erase(k)
	host.save.bucks = 1000
	host.econ[1] = host.save
	host.content._repaired = {}

func finish_story():
	host.save.done = Array(host.content.STORY_CHAIN).duplicate()
	host.save.story_completed = host.save.done.duplicate()

func cam_at(at: Vector3, look: Vector3, fov := 50.0) -> Camera3D:
	var cam := Camera3D.new()
	host.add_child(cam)
	cam.fov = fov
	cam.global_transform = Transform3D(Basis(), at).looking_at(look, Vector3.UP)
	return cam

func trail_point(near: Vector3) -> Vector3:
	var w = host.get_node("World")
	var best := Vector3.INF
	var c := Vector2i(floori(near.x / 32.0), floori(near.z / 32.0))
	for dx in range(-6, 7):
		for dz in range(-6, 7):
			for sg in w._sg(c + Vector2i(dx, dz)):
				if not sg[3]: continue
				var q: Vector2 = (sg[0] + sg[1]) * 0.5
				var g: Vector3 = host.ground(q)
				if not best.is_finite() or g.distance_to(near) < best.distance_to(near): best = g
	return best

func run():
	var args := OS.get_cmdline_user_args()
	render = "--render" in args
	for a in args: if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out == "": out = ProjectSettings.globalize_path("res://../build/b36-social")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("Basic" if not render else "High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	if render:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 800))
		root.size = Vector2i(1280, 800)
	host.SAVE = "user://b36_social_fixture.json"
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	root.add_child(Ears.new())
	fresh_save()
	var c = host.content
	c.zones_enabled = false
	c.spawn_npcs()
	var f = c.friends
	var pr = c.photo_requests
	var p = host.me()
	host.env.frozen = true

	# ------------------------------------------------------------------ data
	var npcs: Array = c.data.npcs.npcs
	check(f != null and pr != null and f.is_in_group("friends") and pr.is_in_group("photo_album"), "friends and photo_requests nodes live under content")
	check(npcs.all(func(n): return f.has_friend(n.id)), "every named resident (%d) has a friendship" % npcs.size())
	check(npcs.all(func(n): var r: Dictionary = f.npc_row(n.id); return r.lines.size() == 5 and r.moment.size() >= 3 and not r.keepsake.is_empty() and not r.special.is_empty()), "each has five level lines, a moment and two keepsakes")
	check(pr.by_id.size() >= 20, "%d photo requests (20+)" % pr.by_id.size())
	var lm_ok: Array = pr.by_id.values().filter(func(r): return r.target.has("landmark") and not host.lm.has(r.target.landmark))
	check(lm_ok.is_empty(), "every photo request landmark exists: %s" % [lm_ok.map(func(r): return r.id)])
	check(FileAccess.get_file_as_string("res://data/content/friends.json") == FileAccess.get_file_as_string("res://../data/npc/friends.json")
		and FileAccess.get_file_as_string("res://data/content/photo_requests.json") == FileAccess.get_file_as_string("res://../data/activities/photo_requests.json"), "game copies match the data/ sources byte for byte")

	# ------------------------------------------------------------------ friendship: daily chat, levels, no decay
	var real_homes: Array = get_nodes_in_group("home")  # HOME's own node: out of the group while the stub counts calls
	for h in real_homes: h.remove_from_group("home")
	var home := Home.new()
	var id := "rosa_alvarado"
	check(f.level(id) == 0 and f.pts(id) == 0, "a new neighbor starts at 0 hearts")
	check(f.on_talk(id) and f.pts(id) == 20 and f.level(id) == 1, "the first meeting is a whole heart (+20)")
	check(not f.on_talk(id) and f.pts(id) == 20, "a second chat the same day adds nothing")
	host.env.day += 30
	check(f.pts(id) == 20, "no decay after a month away")
	var revealed0: int = 0
	var sec = get_first_node_in_group("secrets")
	if sec: revealed0 = sec.state().revealed.size()
	check(f.on_talk(id) and f.pts(id) == 76, "the next day a chat counts again (+56)")
	check(f.level(id) == 2 and f.rec(id).lvl == 2, "points to level 2 (%d pts, %s)" % [f.pts(id), f.level_name(id)])
	check(str(f.rec(id).get("hint", "")) != "", "level 2 shares a secret: " + str(f.rec(id).get("hint", "")))
	if sec: check(sec.state().revealed.size() == revealed0 + 1, "the secret is revealed on the map (secrets group)")
	f.add(id, 50)  # 126: level 3 keepsake, no home yet -> pending
	check(f.level(id) == 3 and f.keepsake_id(id) in host.save.home_pending, "level 3 keepsake waits for HOME when no home node exists")
	root.add_child(home)
	await frames(1)
	f._flush_home()
	check(f.keepsake_id(id) in home.items and host.save.home_pending.is_empty(), "the pending keepsake reaches home.grant_item once HOME is up")
	check(f.gift_info(f.keepsake_id(id)).get("name", "") == "Rosa's race bib", "gift_info describes a keepsake for HOME")
	var owned0: int = host.save.owned.size()
	f.add(id, 80)  # 206: level 4 outfit
	check(f.level(id) == 4 and host.save.owned.size() == owned0 + 1 and host.save.owned[-1] == "neck_bandana_peach", "level 4 gives Rosa's bandana from the wardrobe store: %s" % [host.save.owned.slice(owned0)])
	f.add(id, 100)  # 306: level 5
	check(f.level(id) == 5 and f.special_id(id) in home.items and f._moment == id, "level 5: special keepsake to home, a moment queued")
	# it waits for the place it speaks of, without getting lost
	f.npc_row(id).moment_if = {"at": "nowhere"}
	f.after_talk()
	check(not f.rec(id).get("moment_played", false) and not host.cutscenes.played.has("friend:" + id), "the moment waits for the right place")
	check(f.progress(id) == 0.0 and f.level_name(id) == "Best friend", "max level: Best friend, the meter stops")
	# what they say: ten days, ten first sentences, all different, and everything the hearts opened gets told
	var lines: Array = []
	for i in 10:
		host.env.day += 1
		f.on_talk(id)
		lines.append(str(f.small_talk.opener(id).t))
	check(lines.all(func(l): return l != "" and lines.count(l) == 1), "ten days, ten different first sentences")
	host.env.day += 1
	f.on_talk(id)
	var more: Dictionary = f.small_talk.one_more(id)
	for i in 40:
		if more.is_empty(): break
		f.small_talk.say(id, more)
		lines.append(str(more.t))
		more = f.small_talk.one_more(id)
	check(f.npc_row(id).lines.all(func(l): return l in lines), "the five heart lines all get told")
	# the max-level moment: a cutscene with the resident, then the best-friends card
	var cs = host.cutscenes
	f.after_talk()
	await frames(3)
	check(cs.played.has("friend:" + id) or cs.playing == "friend:" + id, "the best-friend moment plays (%s)" % cs.playing)
	cs.abort()
	await frames(10)
	var vc = c.victory()
	var card_ok: bool = vc.active() or vc.queue.size() > 0 or vc.last.get("id", "") == "friend_" + id
	check(card_ok, "the best-friends card follows")
	vc.queue.clear()
	if vc.active(): vc.dismiss()
	await frames(25)
	f.after_talk()
	check(f.rec(id).moment_played, "the moment plays once")

	# mission points
	var mike := "main_st_mike"
	var mp0: int = f.pts(mike)
	c.start_quest("q_mike_pizza")
	var guard := 0
	while host.save.quests.has("q_mike_pizza") and guard < 12:
		c.advance("q_mike_pizza"); guard += 1
	await frames(3)
	vc.queue.clear()
	if vc.active(): vc.dismiss()
	host.lifestyle.director.queue.clear()
	check(f.pts(mike) == mp0 + 40, "a finished chapter adds +40 friendship with its giver")
	check(home.keys >= 1, "q_mike_pizza completion grants HOME's key (%d)" % home.keys)

	# ------------------------------------------------------------------ gifts
	check(f.taste(id, "peaches") == "love" and f.taste(id, "pizza_box") == "dislike" and f.taste(id, "wrapped_gift") == "like" and f.taste(id, "greens") == "neutral" and f.taste(id, "pinecone") == "like", "Rosa's tastes: peaches loved, pizza disliked, a wrapped gift liked, greens neutral, a pinecone (nature) liked")
	check(f.taste("hollis_kemp", "wrapped_gift") == "dislike" and f.taste("june_okafor", "coffee_beans") == "dislike", "characters' own dislikes: Hollis no wrapping paper, June no coffee beans")
	var g := "dale_whitlock"
	f.add_gift("bread", 2)
	f.add_gift("bubble_tea", 1)
	var dp0: int = f.pts(g)
	var r1: Dictionary = f.give(g, "bread")
	check(r1.get("ok", false) and r1.get("tier", "") == "love" and f.pts(g) == dp0 + 30 and int(f.bag().bread) == 1 and str(r1.get("line", "")).contains("bread"), "a loved gift: +30, used up, named in the thanks: " + str(r1.get("line", "")))
	var r2: Dictionary = f.give(g, "bubble_tea")
	check(not r2.get("ok", false) and r2.get("tier", "") == "already" and int(f.bag().bubble_tea) == 1, "one gift a day per resident; the second is kept")
	host.env.day += 1
	var r3: Dictionary = f.give(g, "bubble_tea")
	check(r3.get("ok", false) and r3.get("tier", "") == "dislike" and f.pts(g) == dp0 + 32 and not f.bag().has("bubble_tea"), "a disliked gift still counts a little (+2), never negative")
	host.env.day += 1
	f.st().get_or_add("journal", {}).get_or_add("postcards", []).append({"place": "Test"})
	var r4: Dictionary = f.give(g, "postcard_print")
	check(r4.get("ok", false) and f.postcard_count() == 1, "a postcard print is free and never runs out (%s)" % r4.get("tier", ""))
	# shops
	var coffee := ""
	var bar := ""
	for rid in c.data.restaurants:
		var cu := str(c.data.restaurants[rid].get("cuisine", ""))
		if cu == "coffee_shop" and coffee == "": coffee = rid
		if cu == "bar" and bar == "": bar = rid
	var sg: Array = f.shop_gifts(coffee).map(func(x): return x.id)
	check(sg.has("coffee_beans") and sg.has("wrapped_gift") and f.shop_gifts(bar).is_empty(), "a coffee shop sells beans + a wrapped gift; a bar sells no gifts: %s" % [sg])
	var b0: int = host.save.bucks
	check(f.buy_gift("coffee_beans") and host.save.bucks == b0 - 14 and int(f.bag().coffee_beans) == 1, "buying a gift to go costs bucks and fills the bag")
	c.open_menu(coffee)
	await frames(1)
	var gift_btns: Array = c.menu.rows.filter(func(n): return n.is_visible_in_tree() and n.name.begins_with("Gift_"))
	check(gift_btns.size() >= 2, "the shop menu lists gifts to go (%d)" % gift_btns.size())
	c.menu.visible = false
	check(f.forage_pick("Falls Park on the Reedy", 3, "summer") in ["wildflowers", "pinecone", "river_stone"] and f.forage_pick("Cleveland Park", 1, "winter") in ["pinecone", "river_stone"], "park finds fit the park and season")

	# ------------------------------------------------------------------ conversation UI: hearts and buttons
	var talk_id := ""
	for nid in c.npcs:
		if f.has_friend(nid) and c.npcs[nid].visible and not c.npc(nid).get("story", false) and not nid.begins_with("cab_"): talk_id = nid; break
	if talk_id != "":
		var nb: Node3D = c.npcs[talk_id]
		p.global_position = nb.global_position + Vector3(1.5, 0, 0)
		f.add(talk_id, 125)  # level 3
		f.add_gift("flowers", 1)
		c.open_talk(talk_id)
		await frames(3)
		var labels: Array = []
		for ch in c.talk.get_children(): if ch is Button: labels.append(ch.text)
		var hearts = c.talk.friend_hearts
		check(hearts != null and hearts.visible and hearts.level == f.level(talk_id) and c.talk.friend_name.text == f.npc_name(talk_id), "the conversation header shows %s's hearts (%d)" % [f.npc_name(talk_id), hearts.level if hearts else -1])
		check(labels.any(func(t): return t.begins_with("Give a gift")) and labels.size() >= 2 and labels[0] != "Give a gift", "Give a gift is there, and never under the first press: %s" % [labels])
		if render:
			await settle(8)
			await still("01_conversation_hearts")
		# open the gift page and give
		for ch in c.talk.get_children():
			if ch is Button and ch.text.begins_with("Give a gift"): ch.pressed.emit(); break
		await frames(2)
		var gl: Array = c.talk.get_children().filter(func(n): return n is Button).map(func(n): return n.text)
		check(gl.any(func(t): return t.begins_with("Bunch of market flowers")), "the gift page lists the bag: %s" % [gl])
		if render: await still("02_conversation_gift_page")
		c.close_talk()
		await frames(2)

	# ------------------------------------------------------------------ photo requests: the open set
	fresh_save()
	finish_story()
	c.spawn_npcs()
	home.items.clear()
	pr.refresh()
	var g0: Dictionary = pr.state()
	check(g0.open.size() == 3, "three requests open at a time: %s" % [g0.open])
	var npc_of: Array = g0.open.map(func(x): return pr.req(x).npc)
	check(npc_of.size() == 3 and npc_of[0] != npc_of[1] and npc_of[1] != npc_of[2], "one ask per resident at a time")
	# rotation: untouched requests rest after rotate_days and others open
	var first: String = g0.open[0]
	host.env.day += 3
	pr.rotate()
	check(first not in pr.state().open and pr.state().open.size() == 3 and pr.state().rested.has(first), "an untouched request rests after %d days; new ones open: %s" % [int(pr.data.rotate_days), [pr.state().open]])
	# make sure the requests under test are open
	for want in ["pr_liberty_below", "pr_falls_sunset", "pr_bike_trail"]:
		if want not in pr.state().open: pr.state().open.append(want)
	# ------------------------------------------------------------------ framing: positive and negative
	var lib: Vector3 = host.lm.liberty_bridge
	var R: Dictionary = pr.req("pr_liberty_below")
	var cam := cam_at(lib + Vector3(0, -8, 30), lib)
	check(pr.check(R, pr.context(cam)) == "", "Liberty Bridge from below: framed from the river 30 m off")
	cam.global_transform = Transform3D(Basis(), lib + Vector3(0, 6, 30)).looking_at(lib, Vector3.UP)
	check(pr.check(R, pr.context(cam)) == "below", "...from above the deck: needs to be below")
	cam.global_transform = Transform3D(Basis(), lib + Vector3(0, -8, 30)).looking_at(lib + Vector3(0, 0, 80), Vector3.UP)
	check(pr.check(R, pr.context(cam)) in ["behind", "out"], "...looking away: not framed")
	cam.global_transform = Transform3D(Basis(), lib + Vector3(0, -8, 30)).looking_at(lib + Vector3(30, 0, 0), Vector3.UP)
	var edge: String = pr.check(R, pr.context(cam))
	cam.global_transform = Transform3D(Basis(), lib + Vector3(0, -8, 30)).looking_at(lib + Vector3(8, 0, 0), Vector3.UP)
	check(pr.check(R, pr.context(cam)) == "" and edge == "out", "forgiving: off-centre still counts, 45 degrees off does not (%s)" % edge)
	cam.global_transform = Transform3D(Basis(), lib + Vector3(0, -8, 200)).looking_at(lib, Vector3.UP)
	check(pr.check(R, pr.context(cam)) == "far", "...200 m away: too far")
	var falls: Vector3 = host.lm.reedy_river_falls
	var S: Dictionary = pr.req("pr_falls_sunset")
	cam.global_transform = Transform3D(Basis(), falls + Vector3(25, 8, 25)).looking_at(falls, Vector3.UP)
	host.env.set_hour(12.0)
	check(pr.check(S, pr.context(cam)) == "time", "the falls at noon: wrong time")
	var dusk := 18.0
	for h in range(150, 220): if host.env.band(h / 10.0) == "dusk": dusk = h / 10.0; break
	host.env.set_hour(dusk + 0.2)
	check(pr.check(S, pr.context(cam)) == "", "the falls at sunset (%.1f h): accepted" % (dusk + 0.2))
	check(pr.reason_text("time", S, pr.context(cam)).contains("sun is low"), "the reason says when to come back")
	var B: Dictionary = pr.req("pr_bike_trail")
	var tp := trail_point(host.lm.swamp_rabbit_cafe)
	check(tp.is_finite(), "found a trail point near the Swamp Rabbit Cafe")
	p.global_position = tp + Vector3.UP * 0.1
	p.mode = "bike"
	cam.global_transform = Transform3D(Basis(), tp + Vector3(5, 2, 5)).looking_at(tp + Vector3.UP, Vector3.UP)
	var ctx: Dictionary = pr.context(cam)
	check(ctx.on_trail and pr.check(B, ctx) == "", "you on a bike on the trail: accepted")
	p.mode = "walk"
	check(pr.check(B, pr.context(cam)) == "mode", "on foot: needs a bike")
	p.mode = "bike"
	check(pr.check(B, pr.context(cam, true)) == "hidden", "player hidden: not accepted")
	var off: Vector3 = host.lm.peace_center + Vector3(0, 0, 0)
	p.global_position = host.ground(Vector2(off.x, off.z))
	if not pr.on_trail(p.global_position):
		cam.global_transform = Transform3D(Basis(), p.global_position + Vector3(5, 2, 5)).looking_at(p.global_position + Vector3.UP, Vector3.UP)
		check(pr.check(B, pr.context(cam)) == "trail", "off the trail: not accepted")
	var mice_games = root.get_node("Interact").explore.minigames if root.has_node("Interact") else null
	if mice_games and mice_games.mice.size() > 0:
		var M: Dictionary = pr.req("pr_mice_main")
		var mq: Vector3 = host.ground(mice_games.mice[0]) + Vector3.UP * 0.3
		cam.global_transform = Transform3D(Basis(), mq + Vector3(3, 1.2, 2)).looking_at(mq, Vector3.UP)
		check(pr.check(M, pr.context(cam)) == "", "a bronze mouse 4 m away: accepted")
		cam.global_transform = Transform3D(Basis(), mq + Vector3(20, 3, 0)).looking_at(mq, Vector3.UP)
		check(pr.check(M, pr.context(cam)) == "far", "a mouse 20 m away: too far")
	cam.queue_free()

	# ------------------------------------------------------------------ the full path: photo mode -> album -> deliver
	host.env.set_hour(13.0)
	var ix = root.get_node("Interact")
	ix.enabled = true
	var ph = ix.explore.photo
	var below: Vector3 = lib + Vector3(0, 0, 26)
	var stand: Vector3 = host.ground(Vector2(below.x, below.z))
	p.mode = "walk"
	p.global_position = stand + Vector3.UP * 0.1
	if render: await settle(10)
	await frames(3)
	var entered: bool = ph.enter()
	await frames(2)
	# point the orbit camera at the bridge over the rider's shoulder (camera on the far side of the rider)
	var away: Vector3 = (p.global_position - lib)
	ph.yaw = atan2(away.x, away.z)
	ph.pitch = -0.1
	ph.dist = 4.0
	ph._pose(p)
	await frames(2)
	var obj: String = pr.objective(ph.cam)
	ph.set_process(false)  # hold a hand-aimed camera for the shot: down by the river, looking up at the deck
	if pr.check(R, pr.context(ph.cam)) != "":
		ph.cam.global_transform = Transform3D(Basis(), lib + Vector3(0, -7, 24)).looking_at(lib, Vector3.UP)
	check(entered, "photo mode opens")
	print("B36S objective: ", obj.replace("\n", " | "), " reason=", pr.check(R, pr.context(ph.cam)), " cam=", ph.cam.global_position, " deck=", lib)
	pr.state().tracked = "pr_liberty_below"
	if render:
		pr._obj_cache = ["", 0]
		ph._refresh_chrome()
		await frames(4)
		await still("03_photo_request_framing")
	var meta: Dictionary = {}
	if pr.check(R, pr.context(ph.cam)) == "":
		meta = await ph.save_postcard()
	ph.set_process(true)
	check(meta.get("photo_requests", []).has("pr_liberty_below") and pr.is_taken("pr_liberty_below"), "the postcard meets the request: %s" % [meta.get("photo_requests", [])])
	ph.exit(true)
	await frames(3)
	var al: Array = get_first_node_in_group("photo_album").photos()
	check(al.size() == 1 and al[0].req == "pr_liberty_below" and not al[0].delivered, "the photo is in the album (photo_album group photos())")
	var who := str(R.npc)  # b39 CAST: Knox White asks for it now (was Hollis)
	var ch_labels: Array = pr.choices(who).map(func(x): return x[0])
	check(ch_labels.size() == 1 and ch_labels[0].begins_with("Here's your photo"), "the asker's conversation offers the photo: %s" % [ch_labels])
	var bucks0: int = host.save.bucks
	var hp0: int = f.pts(who)
	var nh: Node3D = c.npcs.get(who)
	if nh:
		p.global_position = nh.global_position + Vector3(1.5, 0, 0)
		c.open_talk(who)
		await frames(2)
	else:
		f.on_talk(who)
	var hp1: int = f.pts(who)
	check(pr.deliver("pr_liberty_below"), "deliver")
	await frames(2)
	check(host.save.bucks == bucks0 + int(R.bucks) and f.pts(who) == hp1 + 35, "delivery pays %d bucks and +35 friendship (%d -> %d)" % [int(R.bucks), hp0, f.pts(who)])
	check(pr.photos()[0].delivered and pr.is_delivered("pr_liberty_below") and not pr.is_open("pr_liberty_below") and pr.state().open.size() >= 3 and pr.state().open.all(func(o): return not pr.is_delivered(o)), "delivered: kept in the album, a new request opens")
	check(vc.active() and vc.last.get("kicker", "") == "★  Photo delivered  ★", "the delivered-photo card shows")
	if render:
		await frames(8)
		await still("04_photo_delivered_card")
	vc.queue.clear()
	if vc.active(): vc.dismiss()
	c.close_talk()
	await frames(25)

	# ------------------------------------------------------------------ what she told a host: remembered on another day, not a minute later
	var asks := func() -> Array: return c.talk.get_children().filter(func(b): return b is Button).map(func(b): return b.text)
	c.open_talk("steve_eager", true)
	check(c.talk.visible and "Let's catch up." not in asks.call(), "nobody catches up with a stranger: %s" % [asks.call()])
	c.show_node("quiet")
	c.choose(0)
	check(not c.talk.visible, "her answer ends the talk")
	await frames(3)
	c.open_talk("steve_eager", true)
	check("Let's catch up." in asks.call(), "the second talk may catch up")
	c.show_node("catchup")
	check(not c.talk.get_child(0).text.contains("I remember"), "he does not remember what she said a minute ago")
	c.close_talk()
	await frames(3)
	host.env.day += 1
	c.open_talk("steve_eager", true)
	c.show_node("catchup")
	check(c.talk.get_child(0).text.contains("I remember you like to take things slowly."), "the next day he does")
	c.close_talk()
	host.save.erase("dialogue_day")
	check(c.dialogue_condition("memory:steve_eager=quiet"), "an older save has no day for it: long ago")
	await frames(3)

	# ------------------------------------------------------------------ story_state, map, collection
	host.lifestyle.director.queue.clear()  # Mike's post scene waits in the (paused) director: not part of this check
	if host.lifestyle.director.get("panel") and is_instance_valid(host.lifestyle.director.panel): host.lifestyle.director.panel.queue_free()
	await frames(2)
	pr.state().tracked = pr.state().open[0]
	var sm: Dictionary = c.active_mission_summary()
	check(sm.get("photo", false) and sm.title == pr.req(pr.state().open[0]).title, "a tracked photo request is on the map card after the story: %s" % sm.get("title", ""))
	check(c.is_free_exploration(), "a tracked photo request still counts as free exploration (%s)" % c.free_roam_block())
	var mk: Array = pr.map_markers()
	check(mk.size() == pr.state().open.size() and mk.all(func(m): return m.pos is Vector3 and m.pos.is_finite()), "map markers for every open request (%d)" % mk.size())
	var provs: Array = get_nodes_in_group("collection_provider")
	var secs: Array = []
	for pv in provs: if pv in [f, pr]: secs += pv.collection_sections()
	check(secs.size() >= 2 and secs.all(func(s): return s.has("title") and s.rows is Array and s.rows.all(func(r): return r.has("label") and r.has("value") and r.has("done"))), "collection_sections: %s" % [secs.map(func(s): return s.title)])

	# ------------------------------------------------------------------ journal
	host.menus.open_pause()
	await process_frame
	var ex = ix.explore
	var page: Control = ex.open_page("Journal")
	await frames(3)
	var fbox: Node = page.find_child("Friends", true, false) if page else null
	var pbox: Node = page.find_child("PhotoRequests", true, false) if page else null
	check(fbox != null and fbox.get_child_count() >= 1 and pbox != null and pbox.get_child_count() >= 1, "the journal lists friends (%d) and photo requests (%d)" % [fbox.get_child_count() if fbox else -1, pbox.get_child_count() if pbox else -1])
	if render and page:
		var sc: ScrollContainer = page.find_children("*", "ScrollContainer", true, false)[0]
		await frames(5)
		var anchor: Node = page.find_child("PhotoRequests", true, false)
		if anchor: sc.scroll_vertical = int(anchor.get_parent().get_child(anchor.get_index() - 1).position.y) - 10
		await frames(3)
		await still("05_journal_photo_requests")
		var fa: Node = page.find_child("Friends", true, false)
		if fa: sc.scroll_vertical = int(fa.position.y) - 90
		await frames(3)
		await still("06_journal_friends")
	if page: ex.open_page("Journal")
	if host.menus.has_method("close_pause"): host.menus.close_pause()
	await frames(2)

	# ------------------------------------------------------------------ save / load
	f.add("dale_whitlock", 70)
	f.add_gift("honey", 3)
	var before := {"pts": f.pts("dale_whitlock"), "lvl": f.level("dale_whitlock"), "rosa": f.pts(id), "bag": int(f.bag().get("honey", 0)),
		"album": pr.photos().size(), "open": pr.state().open.duplicate(), "delivered": pr.state().delivered.duplicate(), "tracked": pr.state().tracked}
	var keys0: int = home.keys
	var disk: Dictionary = JSON.parse_string(JSON.stringify(host.save))
	host.save = disk
	host.econ[1] = disk
	c._repaired = {}
	await frames(1)
	var after := {"pts": f.pts("dale_whitlock"), "lvl": f.level("dale_whitlock"), "rosa": f.pts(id), "bag": int(f.bag().get("honey", 0)),
		"album": pr.photos().size(), "open": pr.state().open.duplicate(), "delivered": pr.state().delivered.duplicate(), "tracked": pr.state().tracked}
	check(JSON.stringify(before) == JSON.stringify(after), "friendships, gift bag, album and requests survive a save / load: %s" % JSON.stringify(after))
	f._home_key()
	check(home.keys == keys0 + 1, "a loaded save with q_mike_pizza done grants HOME's key again (on load)")
	f._home_key()
	check(home.keys == keys0 + 1, "...once per loaded save")
	var lvl_before: int = int(f.rec("dale_whitlock").lvl)
	f.add("dale_whitlock", 1)
	check(int(f.rec("dale_whitlock").lvl) == maxi(lvl_before, f.level("dale_whitlock")) and home.items.count(f.keepsake_id("dale_whitlock")) <= 1, "levels are never granted twice after a reload")

	# SEASONS: Nan mends the Cleveland Park footbridge at two hearts
	var sh = get_first_node_in_group("shortcuts")
	if sh and sh.has_method("is_open"):
		var was: bool = sh.is_open("bridge_cleveland_park")
		f.add("nan_whitaker", 70)
		check(f.level("nan_whitaker") >= 2 and sh.is_open("bridge_cleveland_park"), "two hearts with Nan opens the Cleveland Park footbridge (was open: %s)" % was)
		check(str(f.rec("nan_whitaker").get("shortcut_line", "")).contains("footbridge") and f._small_buttons("nan_whitaker").any(func(b): return b[0] == "How have you been?"), "and she tells you about it when you ask how she has been")
	for h in real_homes: if is_instance_valid(h): h.add_to_group("home")
	print("B36S DONE %d passed, %d failed" % [passes, failures])
	quit(1 if failures > 0 else 0)
