extends SceneTree
## tools/run_check.sh --fps check_mikes_oven -- --no-opening
## With --render=/absolute/dir, load the actual downtown and save stills there.
const FRAME := preload("res://content/framing.gd")
const QUEST := "q_mike_pizza"
const MIKE := "main_st_mike"
const PIZZA := preload("res://content/pizza_prop.gd")
var host: Node
var cs: Node
var p: Node3D
var out := ""
var checks := 0
var bad := 0

func _initialize(): run.call_deferred()

func require(ok: bool, what: String):
	checks += 1
	if not ok:
		bad += 1
		print("OVEN FAIL ",what)

func frames(n := 2):
	for i in n: await process_frame

func run():
	if FileAccess.file_exists("user://slots.json") or FileAccess.file_exists("user://save.json"):
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--render="): out = arg.trim_prefix("--render=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,800)
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://oven-test.json"
	root.add_child(host)
	current_scene = host
	await frames(3)
	host.save.free_play = false
	host.save.new_slot = true
	load("res://content/first_hour.gd").new_story(host.save)
	host.save.position = [140.,0.,-601.]
	if out != "" or "--stream" in OS.get_cmdline_user_args():
		await host.begin(false)
	else:
		host._offline()
		host.menus.hide_title()
		await frames(3)
	p = host.me()
	if not p:
		print("OVEN FAIL no rider")
		quit(1)
		return
	cs = host._ensure_cutscenes()
	host.content.set_physics_process(false)
	host.lifestyle.director.set_process(false)
	host.env.frozen = true
	host.env.set_hour(17.5)
	host.save.flags = ["first_door"]
	host.save.quests = {QUEST:{"step":0, "n":0}}
	host.econ[1] = host.save
	var at: Vector3 = host.content.place("story:mikes_pizza")
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.reset_physics_interpolation()
	await frames(10)
	var face := Vector3(3,0,-7).normalized()
	var side := face.cross(Vector3.UP)
	var cases := [[Vector2i(1280,800),Vector3.ZERO], [Vector2i(1280,720),-side*4.5],
		[Vector2i(960,720),side*4.4], [Vector2i(460,884),face*3.6]]
	for i in cases.size():
		root.size = cases[i][0]
		await frames()
		var near: Vector3 = at + cases[i][1]
		await visit(i, near, face, false)
		if i == 0 or i == cases.size()-1: await visit(i, near, face, true)
	print("OVEN complete ",checks," checks, ",bad," failures")
	host.queue_free()
	await frames(4)
	quit(1 if bad else 0)

func visit(which: int, near: Vector3, face: Vector3, post: bool):
	var id := ("post:" if post else "meet:") + QUEST
	var label := "%d %s " % [which,id]
	host.save.quests[QUEST] = {"step":1 if post else 0, "n":0}
	p.mode = "bike" if post else ("skates" if which == 1 else "walk")
	var prev := str(p.mode)
	p.global_position = host.ground(Vector2(near.x,near.z))
	p.rotation.y = which * 1.57
	p.reset_physics_interpolation()
	for child in host.content.get_children():
		if child.get_script() == PIZZA: child._process(.25)
	cs.framing_log.clear()
	cs.play(id,Callable(),true)
	for line in (4 if post else 2):
		await frames(4 if post else 2)
		require(cs.active() and cs.line_i == line, label + "line %d" % line)
		if not cs.active() or not cs.actors.has(MIKE): break
		var speaker: Node3D = cs.actors[MIKE]
		var camera: Camera3D = cs.cam
		var origin := speaker.global_position
		var xf := camera.global_transform
		var aspect := root.get_visible_rect().size.aspect()
		var head := FRAME.screen_of(xf,camera.fov,aspect,origin+Vector3.UP*1.65)
		var rider := FRAME.screen_of(xf,camera.fov,aspect,p.global_position+Vector3.UP*1.6)
		require((xf.origin - origin).normalized().dot(face) > .54, label+"look back at the awning from the street")
		require(p.global_position.distance_to(origin) >= 1.24 and p.mode == "walk", label+"rider stands beside Mike")
		require(head.y > .10 and head.y < .56 and cs.framing_log.back().ok, label+"Mike's face is clear of the caption and scenery "+str(cs.framing_log.back().why))
		require(-speaker.global_basis.z.dot(origin.direction_to(xf.origin)) > .30, label+"see Mike's face")
		if post and line < 2:
			var hands = cs._oven._hands if cs.get("_oven") else null
			require(hands != null and hands.attached() and hands._hands.has("L"),label+"the gift rests on Mike's palm")
			if hands and hands.attached():
				var rig: Skeleton3D = hands.rig()
				# Skeleton modifiers restore the source animation before the
				# next process frame. Sample the final pose used for drawing.
				var samples := []
				var sample := func():
					var hand := rig.global_transform * rig.get_bone_global_pose(rig.find_bone("hand.L"))
					var palm := hand.origin + hand.basis.y.normalized() * preload("res://player/ride_contact.gd").PALM_LENGTH
					samples.append(palm.distance_to(hands._hands.L[0]))
				rig.skeleton_updated.connect(sample)
				await frames(12)
				rig.skeleton_updated.disconnect(sample)
				require(not samples.is_empty() and samples[-1] < .07,label+"the hand reaches the gift "+str(samples.slice(-2)))
		if not post:
			var pizza: Node3D = cs._bike.find_child("PizzaBox",true,false)
			require(is_instance_valid(pizza), label+"a pizza on the bike")
			if pizza:
				var pie := FRAME.screen_of(xf,camera.fov,aspect,pizza.global_position)
				require(pie.x > .055 and pie.x < .945 and pie.y > .14 and pie.y < .72, label+"show the open box above the text "+str(pie))
				require((head.x - rider.x)*(head.x - pie.x)<0.0 and absf(pie.x-head.x) > .078, label+"the bike and rider are on opposite sides")
				require(rider.x > .055 and rider.x < .945 and rider.y > .08 and rider.y < .6, label+"see the rider too "+str(rider))
				for child in host.content.get_children():
					if child.get_script() == PIZZA:
						require(not is_instance_valid(child.box) or not child.box.is_visible_in_tree(), label+"no second pizza in Mike's hands")
		if out != "" and (which == 0 or which == 3):
			cs.view.finish_typing()
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%d_%s_%d.png" % [which, "post" if post else "meet", line]))
		if which == 1 and line == 0:
			cs.abort()
			break
		cs.view.advanced.emit()
	for i in 250:
		if not cs.active(): break
		await process_frame
	await frames(2)
	require(not cs.active() and not is_instance_valid(cs._bike), label+"clear the camera and bike after closing")
	require(p.mode == prev and not p.parked, label+"restore the rider even on abort")
