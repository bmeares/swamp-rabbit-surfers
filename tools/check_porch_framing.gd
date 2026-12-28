extends SceneTree
## Run the real doorbell scene. Rotate the screen twice during the exchange.
## tools/run_check.sh --fps --timeout=850 check_porch_framing -- --no-opening --touch
const FRAME := preload("res://content/framing.gd")
const QUEST := "q_mike_pizza"
const PHONE := Vector2i(390, 844)
const WIDE := Vector2i(1280, 800)
var host: Node
var cs: Node
var door: Node
var rider: Node3D
var out := ""
var checks := 0
var failed := 0
var _palms := {}
var _support := []
var _gap := []

func sample_pair(rig: Skeleton3D, who: String):
	for side in ["L","R"]:
		var hand := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("hand." + side))
		_palms[who + side] = hand.origin + hand.basis.y.normalized() * preload("res://player/ride_contact.gd").PALM_LENGTH

func measure(n: int, position: Vector3):
	if n == 4 and _palms.has("hisL") and _palms.has("hersR"):
		_support.append(minf(position.distance_to(_palms.hisL), position.distance_to(_palms.hersR)))
	if n == 5 and _palms.has("hersL") and _palms.has("hersR"):
		for hand in [_palms.hersL, _palms.hersR]:
			_gap.append(position.y - hand.y)
			_support.append(position.distance_to(hand))

func _initialize(): run.call_deferred()

func require(ok: bool, label: String):
	checks += 1
	if not ok:
		failed += 1
		print("PORCH FAIL ", label)

func frames(n := 4):
	for i in n: await process_frame

func visible(at: Vector3, what: String, margin := .045):
	var u := FRAME.screen_of(cs.cam.global_transform, cs.cam.fov, root.get_visible_rect().size.aspect(), at)
	require(Rect2(margin,margin,1. - 2.*margin,1. - 2.*margin).has_point(u), "%s at %s on %s" % [what,u,root.size])

func still(label: String):
	if out.is_empty() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label + ".png"))

func look_for_tomato() -> Node3D:
	for bit in door._bits:
		if is_instance_valid(bit) and bit.name == "Tomato": return bit
	return null

func visit():
	var foot: Vector3 = door.foot()
	rider.global_position = foot
	rider.rotation.y = atan2(door.OUT.x,door.OUT.y)
	rider.velocity = Vector3.ZERO
	rider.reset_physics_interpolation()
	await frames(10)
	var ride_camera := root.get_camera_3d()
	var normal := Vector3(door.OUT.x,0,door.OUT.y).normalized()
	var walt: Vector3 = door.SILL + normal*.30 + Vector3.UP*1.42 + Vector3.UP.cross(normal)*.06
	var positions := []
	var typed := 0
	var held := 0
	var close := 0
	var show_time := 0.
	require(door.use(rider), "ring the bell")
	for i in 1800:
		await process_frame
		if not cs.active(): break
		var cam: Camera3D = door._lens
		if not is_instance_valid(cam) or door._bits.is_empty(): continue
		var cut := not cam.global_position in positions
		if cut: positions.append(cam.global_position)
		var n := positions.size()
		if cut:
			if n in [1,3]:
				var hands = door._hands[0 if n == 1 else 1]
				var rig: Skeleton3D = hands.rig()
				rig.skeleton_updated.connect(sample_pair.bind(rig, "hers" if n == 1 else "his"))
			if n in [1,2,4,5]: visible(rider.global_position + Vector3.UP*1.42,"rider at cut %d" % n)
			if n in [3,4]: visible(walt,"neighbor at cut %d" % n)
			await still("shot%d" % n)
		var fruit := look_for_tomato()
		if fruit and n in [4,5]:
			# Include the calyx and edges. A visible center alone hid a crop.
			for v in [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN]:
				visible(fruit.global_position + (cam.global_basis * v) * .061, "tomato at cut %d" % n)
			if n == 4:
				held += 1
				var t0 := show_time
				show_time += cam.get_process_delta_time()
				if show_time > .32: measure(n, fruit.global_position)
				for t in [1.50,1.85,2.10,2.42,2.80,3.15]:
					if t0 < t and show_time >= t: await still("pass%d" % roundi(t * 100))
				if held == 4: root.size = WIDE
				if held == 12:
					require(is_equal_approx(cam.fov, door._fov), "rotation restores landscape framing")
					await still("wide")
					root.size = PHONE
				if held == 20:
					require(cam.fov > door._fov, "portrait refits during the same shot")
					await still("portrait")
			else:
				close += 1
				if close > 6: measure(n, fruit.global_position)
				if close == 8: await still("gift")
		if cs.view.box.visible:
			typed += 1
			if typed == 3: cs.view.finish_typing()
			if typed > 9 and (n != 4 or show_time > 3.25):
				if n == 4: require(not door._giving, "the handoff completes before the close-up")
				cs.view.advanced.emit()
				typed = 0
	if cs.active(): cs.abort()
	await frames(15)
	require(positions.size() == 5 and held >= 20 and close >= 8, "all five shots, handoff and reaction")
	require(not _gap.is_empty() and _gap.min() > .07 and _gap.max() < .135, "both hands cradle the tomato below its center %s to %s" % [_gap.min(),_gap.max()])
	require(not _support.is_empty() and _support.max() < .165, "a palm supports it throughout the pass, furthest %s" % str(_support.max()))
	require(not cs.active() and door._bits.is_empty() and not door._giving, "props put away")
	require(not root.size_changed.is_connected(door._fit_lens), "released the porch resize callback")
	require(door.FLAG in host.save.flags and rider.mode == "bike", "delivery complete and back on the bicycle")
	root.size = WIDE
	await frames()
	require(root.get_camera_3d() == ride_camera, "resize after the scene keeps the ride camera")
	if out != "" or "--cam" in OS.get_cmdline_user_args():
		require(is_instance_valid(rider.cam) and rider.cam.current, "back to the rider view")

func run():
	if FileAccess.file_exists("user://slots.json") or FileAccess.file_exists("user://save.json"):
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--render="): out = arg.trim_prefix("--render=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	root.mode = Window.MODE_WINDOWED
	root.size = PHONE
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://porch-framing.json"
	root.add_child(host)
	current_scene = host
	await frames()
	host.save.free_play = false
	host.save.new_slot = true
	load("res://content/first_hour.gd").new_story(host.save)
	host.save.position = [-320.,18.5,899.4]
	if out != "" or "--stream" in OS.get_cmdline_user_args():
		await host.begin(false)
	else:
		host._offline()
		host.menus.hide_title()
		await frames()
	rider = host.me()
	if not rider:
		print("PORCH FAIL missing rider")
		quit(1)
		return
	cs = host._ensure_cutscenes()
	var content: Node = host.content
	content.set_physics_process(false)
	host.lifestyle.director.set_process(false)
	host.env.set_hour(17.5)
	host.env.frozen = true
	host.save.quests = {QUEST:{"step":0,"n":1.0,"cargo":1,"v":93,"on_bike":true}}
	host.save.first_steps = "done"
	host.save.flags = []
	host.econ[1] = host.save
	host._apply_play(rider)
	rider.mode = "bike"
	door = content.first_hour.door
	await visit()
	print("PORCH ", checks, " checks, ", failed, " failures")
	quit(1 if failed else 0)
