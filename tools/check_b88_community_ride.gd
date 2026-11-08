extends SceneTree
# Actual CommunityRide and StoryCoop rules with physical rider nodes. Isolated
# save dictionaries exercise split work, carries, teleport/drop, and reconnect.
var RIDE: GDScript
var SESSION: GDScript
var CONTENT: GDScript
var checks := 0
var failures := 0
var host: Node3D
var content: Node3D
var ride: Node3D
var story: Node
var one: CharacterBody3D
var two: CharacterBody3D

class Rider extends CharacterBody3D:
	var mode := "bike"
	var parked := false
	var knock_t := 0.0
	var visual := Node3D.new()
	func _ready(): add_child(visual)

class Crew extends Node:
	var members: Array = []

class Main extends Node3D:
	var save: Dictionary = {}
	var econ: Dictionary = {}
	var players := Node3D.new()
	var coop := Crew.new()
	var content: Node
	var msg := ""
	var party_session := false
	func me(): return players.get_child(0) if players.get_child_count() else null
	func free_play(): return false

class Story extends Node3D:
	var main: Node
	var _world_entities_ready := true
	var data := {"quests":{}}
	var changes: Array = []
	var places: Dictionary = {}
	var jingles := 0
	func st(): return main.save
	func place(id: String):
		var row: Dictionary = places.get(id.trim_prefix("story:"), {})
		return Vector3(row.xz[0], 0, row.xz[1]) if row.has("xz") else Vector3.INF
	func _name(id: String): return str(places.get(id.trim_prefix("story:"), {}).get("name", id))
	func _objective_jingle(): jingles += 1
	func commit(text: String): changes.append(text)
	func advance(id: String):
		var qs: Dictionary = st().quests[id]
		qs.step += 1
		if qs.step == 4:
			st().quests.erase(id); st().done.append(id); st().bucks += 240
	func quest_completed(id: String): return id in st().done

func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1; failures += int(not ok)
	print("B88_RIDE ", "PASS " if ok else "FAIL ", label)

func ticks(n: int):
	for i in n: ride.tick(.1)

func arrive(rider: Node3D, at: Vector3, duration := 17):
	rider.position = at; ticks(duration)

func travel(rider: Node3D, target: Vector3):
	for i in 500:
		if rider.position.distance_to(target) < .1: break
		rider.position = rider.position.move_toward(target, 1.8)
		ride.tick(.1)
	ticks(10)

func reset():
	host.save = {"quests":{RIDE.QUEST:{"step":0,"n":0.0}}, "done":[], "bucks":100}
	ride._samples.clear(); ride._holds.clear(); ride._carriers.clear()
	one.position = Vector3(-1200, 0, -900); two.position = Vector3(-1200, 0, -900)
	content.changes.clear()

func run():
	RIDE = load("res://content/community_ride.gd")
	SESSION = load("res://coop/story_session.gd")
	CONTENT = load("res://content/content.gd")
	# In-memory negative controls exercise real failure assertions without
	# changing any shared source file or game asset.
	if "--break-teleport" in OS.get_cmdline_user_args():
		var faulty := GDScript.new()
		faulty.source_code = FileAccess.get_file_as_string("res://content/community_ride.gd").replace("\t\tif jump:\n", "\t\tif false:\n")
		check(faulty.reload() == OK, "teleport negative control compiles")
		RIDE = faulty
	if "--break-reward" in OS.get_cmdline_user_args():
		var faulty := GDScript.new()
		faulty.source_code = FileAccess.get_file_as_string("res://coop/story_session.gd").replace(" if id in completed: return 0\n", "")
		check(faulty.reload() == OK, "reward negative control compiles")
		SESSION = faulty
	host = Main.new(); root.add_child(host)
	host.add_child(host.players); host.add_child(host.coop)
	one = Rider.new(); one.name = "1"; host.players.add_child(one)
	two = Rider.new(); two.name = "CrewRider"; host.add_child(two)
	host.coop.members = [{"index":2, "rider":two, "save":{"bucks":51, "quests":{"personal":{"step":2}}, "done":[]}, "dirty":false, "note":"", "note_t":0.0}]
	content = Story.new(); content.main = host; host.content = content
	content.places = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json"))
	for q in source.quests: content.data.quests[q.id] = q
	host.add_child(content)
	story = SESSION.new(); story.main = host; host.add_child(story); story.set_physics_process(false)
	ride = RIDE.new(); ride.content = content; content.add_child(ride)
	ride.set_physics_process(false); ride.set_process(false); ride._neighbors.process_mode = Node.PROCESS_MODE_DISABLED
	reset()
	check(content.data.quests[RIDE.QUEST].untimed and content.data.quests[RIDE.QUEST].requires == "q_mike_pizza", "opening is explicitly accepted after the first bike shift, untimed at every difficulty")
	check(content.data.quests.q_first_wheels.steps.size() == 4 and content.data.quests.q_ebike_upgrade.steps.size() == 3, "shorter early rides retain legacy step layouts")
	check(content.data.quests.q_first_wheels.steps[1].meters == 180 and content.data.quests.q_ebike_upgrade.steps[0].meters == 360, "both multi-mile vehicle grinds become short practice objectives")
	check(content.data.quests.q_first_wheels.steps[1].mode == "walk", "legacy First Wheels saves do not require ownership of the bike they are earning")
	one.position = ride.point(RIDE.SCOUTS[0]); two.position = ride.point(RIDE.SCOUTS[1])
	ticks(4)
	check(RIDE.work(host.save).scouted == [false,false], "new arrivals cannot instantly claim a checkpoint")
	ticks(14)
	check(ride.phase() == 1 and RIDE.work(host.save).scouted == [true,true], "two local riders scout separate connections together")
	check(host.coop.members[0].save.coop_story_pending.has(RIDE.QUEST), "a guest's useful work creates a durable assist receipt")
	check(host.coop.members[0].save.quests.personal.step == 2 and host.coop.members[0].save.done.is_empty(), "contribution never advances a guest's personal story")
	content.advance(RIDE.QUEST)
	one.position = ride.supply_at(0); two.position = ride.supply_at(1); ticks(18)
	check(ride._carriers.size() == 2 and ride._carriers.values().has("1") and ride._carriers.values().has("local2"), "friends each lift one distinct visible banner roll")
	check(ride.snapshot().cargo.size() == 2, "authoritative snapshot describes both physical loads")
	var before: Vector3 = ride._carried_at(one,0)
	one.visual.rotation.y = PI / 2
	check(ride._carried_at(one,0).distance_to(before) > .5, "carried loads follow the actual animated facing during turns")
	one.position = ride.point("story:ride_meetup"); ticks(1)
	check(not ride._carriers.values().has("1") and not RIDE.work(host.save).delivered[0], "teleporting drops an undelivered roll instead of banking it")
	travel(two,ride.point("story:ride_meetup"))
	check(RIDE.work(host.save).delivered.count(true) == 1, "a friend can carry and deliver the first roll along real movement samples")
	travel(one,ride.supply_at(0)); ticks(8)
	check(ride._carriers.values().has("1"), "dropped roll is recoverable at its supply stand")
	travel(one,ride.point("story:ride_meetup"))
	check(ride.phase() == 3 and RIDE.work(host.save).delivered == [true,true], "both deliveries unfurl the banner and start the crew route")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(host.save))
	ride._carriers.clear(); ride._holds.clear(); ride._samples.clear(); host.save = saved
	check(ride.phase() == 3 and RIDE.work(host.save).delivered == [true,true], "reload preserves all checked connections and delivered supplies")
	for i in RIDE.ROUTE.size():
		travel(two if i % 2 == 0 else one,ride.point(RIDE.ROUTE[i]))
		check(RIDE.complete_in(host.save) if i == RIDE.ROUTE.size() - 1 else RIDE.work(host.save).route == i + 1, "crew members can alternate the lead at route stop %d" % (i + 1))
	check(host.save.bucks == 340 and host.save.done == [RIDE.QUEST], "the full cooperative adventure completes once with the intended reward")
	ticks(40)
	check(host.save.bucks == 340, "returning to the meet-up does not repeat the reward")
	story.settle_pending(content)
	var guest_save: Dictionary = host.coop.members[0].save
	check(guest_save.bucks == 291 and guest_save.coop_story_completed == [RIDE.QUEST], "a returning contributing friend receives the missed reward exactly once")
	story.settle_pending(content)
	check(guest_save.bucks == 291 and guest_save.quests.personal.step == 2 and guest_save.done.is_empty(), "receipt settlement is idempotent and preserves personal quest progress")
	var repeated: int = SESSION._log_completion(guest_save,RIDE.QUEST,"A Ride for Everyone",240)
	check(repeated == 0 and guest_save.bucks == 291 and guest_save.coop_story_log.size() == 1, "duplicate completion events cannot pay an assisted quest twice")
	check(RIDE.complete_in(guest_save), "assisting friends retain their own visible community-ride keepsake")
	# One player can finish all physical work; a second controller is never required.
	host.coop.members.clear(); reset()
	for spot in RIDE.SCOUTS: arrive(one,ride.point(spot))
	content.advance(RIDE.QUEST)
	for i in 2:
		travel(one,ride.supply_at(i)); ticks(12); travel(one,ride.point("story:ride_meetup"))
	check(ride.phase() == 3, "solo player carries the two rolls sequentially")
	for spot in RIDE.ROUTE: travel(one,ride.point(spot))
	check(RIDE.complete_in(host.save), "solo player completes the same adventure without a co-op deadlock")
	reset(); one.mode = "jetpack"; arrive(one,ride.point(RIDE.SCOUTS[0]),35)
	check(not RIDE.work(host.save).scouted[0], "flying above a route board cannot claim a ground route check")
	one.mode = "bike"; one.position += Vector3.UP * 15; ticks(30)
	check(not RIDE.work(host.save).scouted[0], "rooftop or bridge-above proximity does not count as visiting the path")
	reset(); host.save.quests[RIDE.QUEST].step = 2
	arrive(one,ride.supply_at(0))
	ride._observe_carriers(.1)
	check(ride._carriers.size() == 1, "opening a menu preserves a stationary carried load")
	one.position = ride.point("story:ride_meetup"); ride._observe_carriers(.1)
	check(ride._carriers.is_empty() and RIDE.work(host.save).delivered == [false,false], "fast travel during a menu returns undelivered cargo to the supply stand")
	check(ride.marks().all(func(mark):return mark.has("position") and mark.has("xz")), "objective marks satisfy both world and map guidance APIs")
	var original = CONTENT.new(); original.data.quests = content.data.quests
	for step_index in 4:
		var legacy := {"quests":{"q_first_wheels":{"step":step_index,"n":233.0,"v":66}}, "done":[], "bucks":790, "owned":["bike","ebike"]}
		original._repair_quests(legacy); original._repair_quests(legacy)
		check(legacy.quests.q_first_wheels.step == step_index and legacy.bucks == 790 and legacy.owned == ["bike","ebike"], "legacy First Wheels step %d and earned rewards survive repeated migration" % step_index)
	for step_index in 3:
		var legacy := {"quests":{"q_ebike_upgrade":{"step":step_index,"n":900.0,"v":66}}, "done":[], "bucks":790, "owned":["bike"]}
		original._repair_quests(legacy); original._repair_quests(legacy)
		check(legacy.quests.q_ebike_upgrade.step == step_index and legacy.quests.q_ebike_upgrade.n == 900.0 and legacy.bucks == 790, "legacy e-bike step %d and accumulated movement stay earned" % step_index)
	for prop in ["board","roll","cradle","welcome","bench"]:
		var node: MeshInstance3D = load("res://content/ride_props.gd").model(prop)
		check(node.mesh.get_surface_count() == 1 and node.mesh.get_aabb().size.length() > .1, prop + " is detailed merged geometry in one surface")
		node.free()
	for node in [original.talk,original.menu,original.log_panel,original.banner,original.ui]: node.free()
	original.free(); host.free()
	print("B88_COMMUNITY_RIDE %s: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)
