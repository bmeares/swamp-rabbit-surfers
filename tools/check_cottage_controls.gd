extends SceneTree
# Focused controls/preview tests on isolated floor and mock home; use isolated XDG_DATA_HOME.
var failures := 0
var rendering := "--render" in OS.get_cmdline_user_args()
class FakeMain extends Node:
	var PLAYER: GDScript
	var save := {}
	var menus: Node
	var lifestyle: Node
	var map: Control
	var content: Node
	var travel: Control
	var menu: Control
	var shop: Control
	var _pause_escape_frame := -1
	func me(): return null
class FakeLife extends Node:
	var main: Node
	var catalog: Dictionary
	func close_panel(): pass
	func open_collection(): pass
class FakeHome extends Node:
	var main: Node
	var placing: Node
	var held := {"id": "test"}
	var last_reason := ""
	var cursor := {}
	var calls := []
	var decor: Dictionary
	func store_items() -> Array: return decor.items.filter(func(row): return not row.has("trophy") and not row.has("gift"))
	func owned_n(_id): return 0
	func lock_reason(): return ""
	func preview(_id): return {"model": Node3D.new(), "camera": Vector3(2, 2, 3), "target": Vector3(0, 1, 0), "fov": 38.0}
	func status(): return {"held": "A long cottage furniture name", "hover": "", "storage": 12, "reason": "", "ok": true}
	func rating(): return {"tier_name": "Comfortable cottage", "score": 75}
	func move_cursor(d): calls.append(["move", d])
	func cycle_held(d): calls.append(["cycle", d])
	func rotate_held(d): calls.append(["rotate", d])
	func primary(): calls.append(["place", 1]); return true
	func store(): calls.append(["store", 1])
	func turn_view(d): calls.append(["turn", d])
	func cycle_view(): calls.append(["turn", 1])
	func cycle_wall(_d): return "green"
	func cycle_floor(_d): return "wood"
	func end_placement(): calls.append(["end", 1]); placing = null
	func open_catalog(): calls.append(["catalog", 1])
	func cancel(): calls.append(["cancel", 1]); return true
func check(ok: bool, label: String):
	print("COTTAGE ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func frames(n: int):
	for i in n: await physics_frame
func press(action: String):
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)
	await frames(2)
func _initialize(): call_deferred("run")
func run():
	if rendering: root.size = Vector2i(1280, 800)
	var explore = root.get_node("Interact").explore
	explore.minigames._dwell["test"] = 1.0
	explore.minigames._trolley_aboard = true
	explore.minigames.cancel()
	check(explore.main == null and explore.minigames._dwell.is_empty() and not explore.minigames._trolley_aboard, "minigame cancellation without a bound world safely clears transient state")
	var PLAYER: GDScript = load("res://player/player.gd")
	var FEEL: GDScript = load("res://player/feel_prefs.gd")
	var floor := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor.add_child(shape)
	root.add_child(floor)
	var p: CharacterBody3D = PLAYER.new()
	p.name = "1"
	root.add_child(p)
	await frames(12)
	p.air_hops_max = 3
	p.indoors = true
	p._jump_buf = 1.0
	await press("jump")
	check(p.is_on_floor() and p.air_hops_used == 0 and p._jump_buf == 0.0, "indoor jump and buffered jump blocked")
	p.global_position = Vector3(0, 3, 0)
	p.velocity = Vector3.ZERO
	p._coyote = 0.0
	await frames(2)
	await press("jump")
	check(p.air_hops_used == 0 and p.velocity.y <= 0, "indoor airborne ear hop blocked")
	FEEL.set_first_person(false)
	p.speed = 0
	p._follow_cam(1.0 / 60)
	check(is_equal_approx(p.cam_xf.origin.y - p.global_position.y, 1.62) and not p.visual.visible and absf(p.cam_pitch) < 0.001, "indoor default camera at eye height and level pitch")
	p.indoors = false
	p._follow_cam(1.0 / 60)
	check(p.visual.visible and is_equal_approx(p.cam_pitch, deg_to_rad(p.CAM_PITCH0)), "outdoor default camera returns to third person with restored pitch")
	FEEL.set_first_person(true)
	FEEL.reload()
	p._follow_cam(1.0 / 60)
	check(FEEL.first_person() and not p.visual.visible and is_equal_approx(p.cam_xf.origin.y - p.global_position.y, 1.62), "outdoor first-person preference persists and applies")
	FEEL.set_first_person(false)
	FEEL.reload()
	check(not FEEL.first_person(), "third-person setting persists")
	p.global_position = Vector3(0, 3, 0)
	p.velocity = Vector3.ZERO
	p.speed = 0
	p._coyote = 0
	p._jumped = true
	p.air_hops_used = 0
	await frames(2)
	await press("jump")
	check(p.air_hops_used == 1 and absf(p.speed) < 0.001, "standing airborne hop stays neutral until movement input")
	Input.action_press("move_forward")
	await frames(8)
	Input.action_release("move_forward")
	check(not p.is_on_floor() and p.speed > 0.4 and Vector2(p.velocity.x, p.velocity.z).length() > 0.4, "forward input accelerates after hop from standstill")
	p.set_physics_process(false)
	var main := FakeMain.new()
	main.name = "Main"
	main.PLAYER = PLAYER
	root.add_child(main)
	# Exercise the real seated/hammock camera owner rather than a fabricated handoff.
	if p.cam == null:
		p.cam = Camera3D.new()
		p.add_child(p.cam)
	if p._passive == null:
		p._passive = load("res://camera/passive_cam.gd").new()
		p.add_child(p._passive)
	p._passive.set_process(false)
	var sit = explore.sit
	var seat_camera := Camera3D.new()
	root.add_child(seat_camera)
	seat_camera.global_position = p.global_position + Vector3(3, 3, 4)
	seat_camera.look_at(p.global_position + Vector3.UP)
	seat_camera.make_current()
	sit.cam = seat_camera
	sit.seated = true
	p.parked = true
	p.speed = 0.0
	FEEL.set_first_person(true)
	p._follow_cam(1.0 / 60)
	p._mouse_look = Vector2(30, 0)
	p._passive._process(1.0 / 60)
	check(p._passive.kind == "seat" and p.visual.visible and p._passive.handoff, "first-person seat/hammock orbit shows the rider and offers a handoff")
	sit.seated = false
	sit.cam = null
	p.parked = false
	p.cam.make_current()
	p._follow_cam(1.0 / 60)
	check(not p._passive.handoff and not p.visual.visible and absf(p.cam_pitch) < 0.001 and absf(p.cam_yaw) < 0.001 and is_equal_approx(p.cam_xf.origin.y - p.global_position.y, 1.62), "leaving a passive orbit restores level first-person eye view")
	FEEL.set_first_person(false)
	p._follow_cam(1.0 / 60)
	p._passive.last_xf = seat_camera.global_transform
	p._passive.handoff = true
	p._follow_cam(1.0 / 60)
	check(not p._passive.handoff and p.visual.visible and p.cam_pitch > 0.2 and p._cam_home > 2.0, "third-person passive handoff preserves orbital pitch and return easing")
	seat_camera.free()
	main.name = "TestMain"  # autoload world systems must not bind to this deliberately incomplete mock
	var life := FakeLife.new()
	life.main = main
	main.add_child(life)
	var PREVIEW: GDScript = load("res://ui/gear_preview.gd")
	var view: Dictionary = PREVIEW.build(life, {"kind": "vehicle", "value": "skates"})
	root.add_child(view.model)
	var preview_camera: Camera3D
	var sun: DirectionalLight3D
	var environment: WorldEnvironment
	if rendering:
		p.visual.hide()
		preview_camera = Camera3D.new()
		root.add_child(preview_camera)
		preview_camera.position = view.camera
		preview_camera.look_at(view.target)
		preview_camera.fov = view.fov
		preview_camera.make_current()
		sun = DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-45, -35, 0)
		root.add_child(sun)
		environment = WorldEnvironment.new()
		environment.environment = Environment.new()
		environment.environment.background_mode = Environment.BG_COLOR
		environment.environment.background_color = Color("203529")
		environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.environment.ambient_light_color = Color("d9e8d9")
		environment.environment.ambient_light_energy = 0.8
		root.add_child(environment)
	PREVIEW.play(view)
	var rider: Skeleton3D
	var skates: Skeleton3D
	for skeleton in view.model.find_children("*", "Skeleton3D", true, false):
		if rider == null and skeleton.find_bone("hips") >= 0: rider = skeleton
		if skates == null and skeleton.find_bone("foot.L") >= 0 and skeleton.find_bone("hips") < 0: skates = skeleton
	# The vehicle contract uses skate_left / skate_right; identify by two bones if named differently.
	if skates == null:
		for skeleton in view.model.find_children("*", "Skeleton3D", true, false):
			if skeleton != rider and skeleton.get_bone_count() <= 8: skates = skeleton
	check(rider != null and skates != null, "skate preview retains rider and skate skeletons after mannequin is freed")
	if rider and skates:
		await frames(4)
		var before := skates.get_bone_global_pose(skates.find_bone("foot.L"))
		await frames(12)
		var after := skates.get_bone_global_pose(skates.find_bone("foot.L"))
		check(not before.is_equal_approx(after), "preview skates follow animated rider feet")
		check(rider.skeleton_updated.get_connections().size() > 0, "preview skeleton update callback survives mannequin lifetime")
	if rendering:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/cottage-controls-skate-preview.png")
		preview_camera.free()
		sun.free()
		environment.free()
	view.model.free()
	# Attach script after entering tree to exercise travel rules without booting the world.
	var travel := Node3D.new()
	root.add_child(travel)
	travel.set_script(load("res://main.gd"))
	travel.set_process(false)
	travel.set_physics_process(false)
	travel.save = {"free_play": true, "quests": {}}
	travel.trial = {1: {"next": 2}}
	travel.fly = {1: {"done": false}}
	travel.dlv = {1: {"target": "test"}}
	check(travel._travel_allowed(1), "fast travel allows ongoing minigames")
	travel.save.quests = {"q_mike_pizza": {"step": 0}}
	check(not travel._travel_allowed(1), "active story blocks fast travel even in free play")
	travel.save.quests = {"q_dale_mill": {"step": 0}}
	check(travel._travel_allowed(1), "active side mission permits fast travel")
	travel.pending_dlv = {1: {"pending": true}}
	travel._cancel_travel_game(1)
	check(travel.trial.is_empty() and travel.fly.is_empty() and travel.dlv.is_empty() and travel.pending_dlv.is_empty() and travel.save.quests.has("q_dale_mill"), "fast travel cancels minigames and retains side mission")
	travel.free()
	var menus := CanvasLayer.new()
	main.add_child(menus)
	menus.set_script(load("res://ui/menus.gd"))
	main.menus = menus
	var home := FakeHome.new()
	home.main = main
	main.add_child(home)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var placement: Control = load("res://home/placement.gd").new()
	placement.home = home
	home.placing = placement
	viewport.add_child(placement)
	placement.set_process(false)
	for resolution in [Vector2i(1280, 800), Vector2i(1152, 720)]:
		viewport.size = resolution
		placement._layout()
		for frame in 8: await process_frame
		if rendering:
			await RenderingServer.frame_post_draw
			viewport.get_texture().get_image().save_png("/tmp/cottage-controls-decorating-%dx%d.png" % [resolution.x, resolution.y])
		var rect := placement.get_global_rect()
		check(rect.position.x >= 0 and rect.position.y >= 0 and rect.end.x <= resolution.x and rect.end.y <= resolution.y, "decorating card fits %dx%d (%s)" % [resolution.x, resolution.y, rect])
		var buttons_fit := true
		for child in placement.bar.get_children():
			if child is Button and not rect.encloses(child.get_global_rect()): buttons_fit = false
		check(buttons_fit, "decorating buttons stay inside card at %dx%d" % [resolution.x, resolution.y])
	for button in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_A, JOY_BUTTON_Y, JOY_BUTTON_X, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = true
		placement._input(e)
	check(home.calls.size() == 6 and home.calls[0][0] == "move" and home.calls[1][0] == "place" and home.calls[2][0] == "rotate" and home.calls[3][0] == "store" and home.calls[4] == ["cycle", -1] and home.calls[5] == ["cycle", 1], "controller D-pad/A/Y/X/LB/RB routes to decorating actions")
	check(placement.is_capturing_shoulder_input(), "decorating captures shoulder buttons")
	var cancel_event := InputEventJoypadButton.new()
	cancel_event.button_index = JOY_BUTTON_B
	cancel_event.pressed = true
	placement._input(cancel_event)
	check(home.calls[-1][0] == "cancel" and main._pause_escape_frame >= 0, "controller B cancels held piece and consumes pause input")
	var catalog_event := InputEventJoypadButton.new()
	catalog_event.button_index = JOY_BUTTON_START
	catalog_event.pressed = true
	placement._input(catalog_event)
	check(home.calls[-2][0] == "end" and home.calls[-1][0] == "catalog", "controller Start opens interior catalog")
	home.placing = null
	viewport.free()
	home.decor = JSON.parse_string(FileAccess.get_file_as_string("res://home/decor.json"))
	home.add_to_group("home")
	life.catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	main.save = {"bucks": 10000, "owned": []}
	var shop_viewport := SubViewport.new()
	shop_viewport.size = Vector2i(1280, 800)
	shop_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(shop_viewport)
	var shop: Control = load("res://ui/ride_store.gd").new()
	shop.life = life
	shop.category = "Interior Design"
	shop_viewport.add_child(shop)
	for resolution in [Vector2i(1280, 800), Vector2i(1152, 720)]:
		shop_viewport.size = resolution
		shop.layout()
		for frame in 8: await process_frame
		var screen := Rect2(Vector2.ZERO, Vector2(resolution))
		var tabs_fit := true
		var labels_fit := true
		for button in shop.tab_buttons.values():
			tabs_fit = tabs_fit and screen.encloses(button.get_global_rect())
			var font: Font = button.get_theme_font("font")
			var needed := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
			labels_fit = labels_fit and button.size.x >= needed
		check(shop.tab_buttons.has("Interior Design") and tabs_fit and labels_fit, "all shop tabs including Interior Design fit %dx%d" % [resolution.x, resolution.y])
		check(screen.encloses(shop.purchase.get_global_rect()) and shop.size.x <= resolution.x and shop.size.y <= resolution.y, "shop panel and purchase control fit %dx%d" % [resolution.x, resolution.y])
		if rendering:
			await RenderingServer.frame_post_draw
			shop_viewport.get_texture().get_image().save_png("/tmp/cottage-controls-shop-%dx%d.png" % [resolution.x, resolution.y])
	shop_viewport.free()
	main.free()
	p.free()
	floor.free()
	print("COTTAGE failures: ", failures)
	quit(1 if failures else 0)
