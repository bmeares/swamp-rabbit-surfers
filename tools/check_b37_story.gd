extends SceneTree
# b37 STORY: the jetpack waits for the final chapter (store lock note, old saves keep it), and accepting / finishing a
# mission skips the dialogue tree (a short greeting with explicit buttons where no scene carries it).
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b37_story.gd
var host: Node
var failures := 0
var passes := 0

func check(ok: bool, label: String):
	print("B37S ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")
func frames(n := 2):
	for i in n: await process_frame

func talk_text(c) -> String:
	return (c.talk.get_child(0) as Label).text if c.talk.get_child_count() > 0 else ""

func buttons(c) -> Array:
	return c.talk.get_children().filter(func(n): return n is Button and not n.is_queued_for_deletion()).map(func(b): return b.text)

func press(c, prefix: String) -> bool:
	for n in c.talk.get_children():
		if n is Button and not n.is_queued_for_deletion() and n.text.begins_with(prefix):
			n.pressed.emit()
			return true
	return false

func finish_quest(id: String):
	var c = host.content
	if not host.save.quests.has(id): c.start_quest(id)
	var guard := 0
	while host.save.quests.has(id) and guard < 12:
		c.advance(id)
		guard += 1

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	host.SAVE = "user://b37_story_fixture.json"
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	for k in ["done", "story_completed", "owned", "found", "flags", "cutscenes_seen"]: host.save[k] = []
	host.save.free_play = false
	host.save.quests = {}
	host.econ[1] = host.save
	var c = host.content
	c.zones_enabled = false
	c.spawn_npcs()
	var pg = host.lifestyle.progression
	# jetpack
	var jp: Dictionary = pg.item("jetpack")
	check(not jp.is_empty() and jp.get("requires", "") == "story_complete", "the jetpack store row requires the final chapter")
	check(pg.lock_reason(jp) == "Available after the final chapter", "locked note: " + pg.lock_reason(jp))
	host.save.story_completed.append("q_knox_district")
	check(pg.lock_reason(jp) == "", "after the final chapter the jetpack is buyable")
	host.save.story_completed.erase("q_knox_district")
	host.save.owned.append("jetpack")
	check(pg.lock_reason(jp) == "", "a save that already owns the jetpack keeps it")
	host.save.owned.erase("jetpack")
	check(not c.quest_available(c.data.quests.q_jetpack_licence), "the jetpack licence quest is a gig that waits for the story")
	# accept without the dialogue tree
	var cs = host._ensure_cutscenes()
	finish_quest("q_mike_pizza")
	finish_quest("q_community_ride")  # b93: Ty's and Calin's chapters come before Steve's
	# complete without the tree (b93: Shannon's chapter now ends in its own played finale, so a chapter that still
	# ends in a visit carries this half: Calin's)
	c.start_quest("q_ty_trail_connections")
	var tq: Dictionary = c.data.quests.q_ty_trail_connections
	host.save.quests.q_ty_trail_connections.step = tq.steps.size() - 1
	var friends0: int = int(host.save.get("friendships", {}).get(tq.giver, 0))
	cs.mark("post:q_ty_trail_connections")  # no scene to play: the short greeting carries it
	c.open_talk(tq.giver)
	await frames(2)
	check(c.talk.visible and buttons(c).any(func(t): return str(t).begins_with("Finish")), "a finishing visit offers one button: %s" % [buttons(c)])
	check(press(c, "Finish") and c.quest_completed("q_ty_trail_connections"), "the button completes the mission")
	check(int(host.save.get("friendships", {}).get(tq.giver, 0)) == friends0 + 1, "friendship is still granted")
	c.close_talk()
	await frames(2)
	finish_quest("q_steve_concert")
	cs.mark("pre:q_shannon_tour")
	c.open_talk("shannon_lavrine")
	await frames(2)
	check(c.talk.visible and not buttons(c).is_empty() and str(buttons(c)[0]).begins_with("Accept"), "Shannon greets with a mission button, no dialogue tree: %s" % [buttons(c)])
	check(press(c, "Accept") and host.save.quests.has("q_shannon_tour"), "the button starts the mission")
	await frames(2)
	check(not c.talk.visible, "the conversation closes after accepting")
	# no mission: the ordinary chat stays
	c.close_talk()
	c.open_talk("june_okafor")
	await frames(2)
	check(c.talk.visible, "an NPC with nothing to accept or finish still talks")
	c.close_talk()
	print("B37S DONE passes=%d failures=%d" % [passes, failures])
	quit(1 if failures > 0 else 0)
