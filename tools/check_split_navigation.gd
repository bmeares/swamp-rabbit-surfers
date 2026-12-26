extends SceneTree
# tools/run_check.sh check_split_navigation
# Production riders, cameras, StoryCoop, layout and maps on a small street grid.
class Host extends Node3D:
	var player: Node3D
	var coop: Node
	var world_ready := true
	var begin_pending := false
	var travel_pending := false
	var freecam := false
	var save := {}
	var msg := ""
	var menus: Node
	var cutscenes: Node
	var lifestyle: Node
	var content: Node
	var map: Control
	var travel: Control
	var menu: Control
	var env: Node
	var target = null
	var wj := {"roads":[{"pts":[[-400,0],[400,0]]},{"pts":[[0,-400],[0,400]]}],
		"trail":[[[-400,-200],[400,200]]], "river":[[[-400,70],[400,70]]]}
	func me(): return player
	func free_play(): return false
	func _apply_play(p): p.allowed = ["walk","bike"]
	func ground(p: Vector2, _under := false, _safe := false, _near := NAN): return Vector3(p.x, 0, p.y)

var main := Host.new()
var hud: Node
var crew: Node
var story: Node
var fails := 0
var out := ""

func check(ok: bool, label: String):
	if not ok: fails += 1
	print("SPLIT ", "PASS " if ok else "FAIL ", label)

func _initialize(): call_deferred("run")

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	for n in root.get_children(): n.process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("Net").ui.hide() # offline, its normal process is disabled above
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	main.name = "Main"
	root.add_child(main)
	main.player = load("res://player/player.gd").new()
	main.player.name = "1"
	main.add_child(main.player)
	main.player.set_physics_process(false)
	main.player.cam = Camera3D.new()
	main.player.add_child(main.player.cam)
	main.player.cam.position = Vector3(0, 1.5, 5)
	main.player.cam.make_current()
	if not out.is_empty():
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-40, 20, 0)
		main.add_child(sun)
	hud = load("res://ui/hud.gd").new(main)
	main.add_child(hud)
	hud.set_process(false)
	hud._tick_card(.4)
	hud._tick_glances(.4, main.player)
	crew = load("res://coop/coop.gd").new()
	crew.main = main
	main.coop = crew
	main.add_child(crew)
	crew.set_process(false)
	crew.set_physics_process(false)
	crew._claim_host(0)
	crew.shared = false
	story = load("res://coop/story_session.gd").new()
	story.main = main
	main.add_child(story)
	story.set_physics_process(false)
	story._snapshot = {"active":true, "target":[120, 0, -300], "objective":"Bring the pizza to Walt at the far end of the block. Find his front door.", "can_help":true}
	join_to(2)
	crew._set_split(true)
	await layout(Vector2i(1280,800), false, "Small")
	var guest: Control = crew.members[0].view.pill
	var first: Control = crew._p1.pill
	check(guest.minimap.partner == main.player and first.minimap.partner == crew.members[0].rider, "both maps identify the other rider")
	var guest_mask: int = crew.members[0].cam.cull_mask
	check(guest_mask & crew._p1_tag.layers and not guest_mask & crew.members[0].tag.layers and not crew._p1.cam.cull_mask & crew._p1_tag.layers, "each camera sees its partner's name without an extra name over its own rider")
	check(guest.partner_direction.is_equal_approx(Vector2.LEFT) and guest.goal_direction.is_equal_approx(Vector2.UP), "P2 sees P1 to the left and the goal straight ahead")
	check(guest.note.text.contains("Regroup"), "a separated guest can find regroup in Friends")
	crew.members[0].cam.rotation.y = PI / 2
	await process_frame
	await process_frame
	check(guest.partner_direction.is_equal_approx(Vector2.UP) and guest.goal_direction.is_equal_approx(Vector2.RIGHT), "turning P2's camera turns both bearings")
	crew.members[0].cam.rotation.y = 0
	var up := InputEventJoypadButton.new()
	up.device = 1
	up.button_index = JOY_BUTTON_DPAD_UP
	up.pressed = true
	crew._input(up)
	crew._tick_pills()
	check(guest.note.text.begins_with("Bring the pizza") and guest.who.text.contains("Bucks"), "guest D-pad up recalls the task and balance")
	story._snapshot.target = [-300, 0, 0]
	crew._tick_pills()
	check(guest.goal_direction.is_equal_approx(Vector2.LEFT) and guest.minimap.goal == Vector2(-300,0), "new step replaces the destination")
	story._snapshot.target = []
	crew._tick_pills()
	check(guest.goal_direction == Vector2.ZERO and not guest.minimap.goal.is_finite() and guest.task.visible, "a task without a position leaves no stale arrow")
	story._snapshot.target = [120, 0, -300]
	hud.minimap.enabled = false
	crew._tick_pills()
	check(not guest.minimap.visible and not first.minimap.visible and guest.goal_direction == Vector2.UP, "map off keeps directions")
	hud.minimap.enabled = true
	hud.minimap.rotate_map = true
	main.save.mission_guidance_hidden = true
	crew._tick_pills()
	check(not guest.task.visible and not guest.minimap.goal.is_finite() and guest.minimap.rotate_map, "guidance and rotation preferences apply to each pane")
	main.save.mission_guidance_hidden = false
	await layout(Vector2i(1067,667), true, "Normal")
	crew.members[0].peek_t = 0.0
	join_to(3)
	await layout(Vector2i(1067,667), false, "Small")
	join_to(4)
	await layout(Vector2i(800,600), false, "Normal")
	var panel := Control.new()
	panel.size = Vector2(650, 100)
	main.add_child(panel)
	var arbiter: Node = hud.get_node("UILayout")
	arbiter.add(panel, "tc", 3)
	arbiter.arrange()
	check(hud.area.encloses(panel.get_global_rect()) and not panel.get_global_rect().has_point(hud.area.get_center()), "oversize mission panel fits P1 without covering the rider")
	panel.hide()
	join_to(12)
	await layout(Vector2i(1067,667), false, "Small")
	var picker: Node = crew.members[0].rider.selector
	picker.open_selector([{"available":true,"id":"walk"},{"available":true,"id":"bike"}])
	for i in 3: await process_frame
	var room: Rect2 = crew.members[0].view.box.get_global_rect()
	var chooser: Rect2 = picker._card.get_global_rect()
	check(room.encloses(chooser) and not chooser.has_point(room.get_center()) and not guest.note.visible, "a guest can change rides without covering the playfield or the note underneath")
	picker.hide_selector()
	crew.leave(12)
	await process_frame
	crew._layout()
	crew._tick_pills()
	check(first.minimap.partner == crew.members.back().rider and guest.minimap.partner == main.player, "P1 tracks the farthest remaining player after a departure")
	crew.regroup_local_players()
	crew._tick_pills()
	check(guest.note.text == "Back with the group" and crew.members[0].rider.position.length() < 10, "regroup replaces help and moves P2 beside P1")
	crew.leave_all()
	await process_frame
	arbiter.arrange()
	check(panel.scale == Vector2.ONE, "solo play restores the size of hidden mission panels")
	check(not hud.area.has_area() and not hud.root.clip_contents and hud.minimap.is_visible_in_tree() and not first.is_visible_in_tree(), "leaving split restores one unscaled solo map")
	main.free()
	await process_frame
	print("SPLIT RESULT failures=", fails)
	quit(int(fails != 0))

func join_to(count: int):
	while crew.members.size() < count - 1:
		var id: int = crew.members.size() + 1
		var m: Dictionary = crew.join(id, 0)
		m.rider.set_physics_process(false)
		m.rider.position = Vector3(120,0,(id - 1) * 20)
		m.cam.position = m.rider.position + Vector3(0,1.5,5)
		m.cam.rotation = Vector3.ZERO

func layout(canvas: Vector2i, stacked: bool, preference: String):
	root.size = canvas
	crew.set_stacked_pref(stacked)
	crew.set_hud_size(preference)
	await process_frame
	crew._layout()
	crew._mirror_p1()
	crew._tick_pills()
	hud._put_prompt("Talk to Main St Mike")
	for i in 4: await process_frame
	var views: Array = [crew._p1] + crew.members.map(func(m): return m.view)
	var good := true
	for view in views:
		var before := good
		var box: Rect2 = view.box.get_global_rect()
		var pill: Control = view.pill
		var map: Control = pill.minimap
		map._process_body(.4)
		var rider: Node3D = main.me() if view == crew._p1 else crew.members[views.find(view)-1].rider
		var center := Rect2(box.position + box.size * 0.33, box.size * 0.34)
		for control: Control in [pill, map, pill.note]:
			var rect := control.get_global_rect()
			good = good and box.encloses(rect) and not center.intersects(rect) and control.mouse_filter == Control.MOUSE_FILTER_IGNORE
		good = good and map.is_visible_in_tree() and map.rider == rider and not map.grid.is_empty() and is_same(map.grid, hud.minimap.grid)
		good = good and map._at == Vector2(rider.position.x, rider.position.z) and not pill.get_global_rect().intersects(map.get_global_rect())
		good = good and pill.task.visible and pill.who.get_theme_font_size("font_size") >= 15
		if before and not good:
			print("Pane ", box, " card ", pill.get_global_rect(), " map ", map.get_global_rect(), " note ", pill.note.get_global_rect(), " center ", center, " rider ", rider.position, " map at ", map._at, " px ", pill.who.get_theme_font_size("font_size"))
	var arbiter: Node = hud.get_node("UILayout")
	arbiter.arrange()
	good = good and not hud.minimap.visible and not arbiter.held(hud.prompt)
	for item in arbiter.visible_rects():
		good = good and hud.area.encloses(item[1])
		for fixed in crew.navigation_rects(): good = good and not fixed.intersects(item[1])
	if not good:
		print("P1 ", hud.area, " prompt ", hud.prompt.get_global_rect(), " placed ", arbiter.visible_rects(), " navigation ", crew.navigation_rects())
	check(good, "%d panes %s %s %s keep maps, goals and prompts in bounds with clear centers" % [views.size(), canvas, "stacked" if stacked else "side", preference])
	if out != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("split-%d-%s.png" % [views.size(), canvas.x]))
