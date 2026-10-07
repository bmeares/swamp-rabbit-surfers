extends SceneTree
var failures := 0
func check(ok: bool, message: String):
	print("B19_CONCERT ", "PASS " if ok else "FAIL ",message)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	root.size = Vector2i(1280,800)
	load("res://world/env.gd").save_quality("Basic")
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host.save.new_slot = true
	host._offline()
	await process_frame
	host.menus.hide_title()
	var p: Node = host.me()
	p.set_physics_process(false)
	host.content.set_physics_process(false)
	var mike: Node3D = host.content.npcs.main_st_mike
	check(p.position.distance_to(mike.position) >= 7, "new player starts away from Mike")
	host.save.quests = {}
	host.save.done = ["q_mike_pizza"]
	host.save.story_completed = ["q_mike_pizza"]
	host.econ[1] = host.save
	host.content.spawn_npcs()
	var steve: Node3D = host.content.npcs.steve_eager
	p.position = steve.position + Vector3(0,0,2)
	var outside: Transform3D = p.global_transform
	var steve_at: Vector3 = steve.position
	var life: Node = host.lifestyle
	host.content.start_quest("q_steve_concert")
	await process_frame
	check(life.concert_time >= 0 and life.outdoor_stage != null, "accepting quest enters performance")
	check(life.outdoor_stage.audience.size() == 18, "performance has crowd")
	check(not host.get_node("World").visible and not host.content.visible, "outdoor scenery suspended")
	check(steve.position.is_equal_approx(steve_at), "outdoor Steve never moved")
	host.save_time()
	var saved = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	check(Vector3(saved.position[0],saved.position[1],saved.position[2]).is_equal_approx(outside.origin), "autosave stores outdoor location during concert")
	root.get_node("ControllerUI").back()
	await process_frame
	check(life.outdoor_stage == null and life.concert_return.is_empty() and not life.backing.playing, "controller cancel cleans stage and audio")
	check(p.global_transform.is_equal_approx(outside) and host.get_node("World").visible, "cancel restores exact location and world")
	check(host.save.quests.q_steve_concert.step == 0, "cancel preserves retry")
	life.start_story_concert("q_steve_concert")
	life.hits = []
	life.backing.seek(life.concert_duration - .08)
	for i in 100:
		await create_timer(.01).timeout
		if life.concert_time < 0: break
	check(life.concert_time < 0 and life.outdoor_stage == null, "natural song end exits failed performance")
	check(host.save.quests.q_steve_concert.step == 0, "failed score retains mission")
	life.close_panel()
	life.start_story_concert("q_steve_concert")
	life.hits = range(30)
	life.backing.seek(life.concert_duration - .08)
	for i in 100:
		await create_timer(.01).timeout
		if life.concert_time < 0: break
	check(life.concert_time < 0 and life.outdoor_stage == null, "natural song end exits passed performance")
	check(host.save.quests.q_steve_concert.step == 1, "success returns player to Steve for finale")
	check(p.global_transform.is_equal_approx(outside) and steve.position.is_equal_approx(steve_at), "success restores location and leaves reachable Steve")
	life.close_panel()
	for child in life.get_children():
		if child.get_script() == load("res://ui/mission_guide.gd"):
			child.timer = 0
			child._process(1)
			check(child.panel.visible and child.navigation.text.contains("Meet here"), "mission resumes with nearby guidance")
			p.position.z += 10
			child.timer = 0
			child._process(1)
			check(child.beacon.visible and child.waypoint.visible, "beacon and arrow guide from a distance")
	print("B19_CONCERT COMPLETE failures=",failures)
	quit(1 if failures else 0)
