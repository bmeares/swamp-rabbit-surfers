extends SceneTree
# b36 W-UI stills (Mac): the jetpack with a ponytail under the helmet (male + female, side and back) and the Steve
# mission card with no "LB Map" hint while the map is blocked.
#   Godot --path game --rendering-driver metal -s res://../tools/render_b36_wui.gd -- --render --out=/abs/dir
var host: Node
var out := ""
var cam: Camera3D

class Blocker extends Node:
	func _ready(): add_to_group("map_blockers")
	func map_blocked() -> String: return "The show's about to start. Stay with Steve!"

func _initialize(): call_deferred("run")

func shot(name: String):
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("B36WUI STILL ", name)

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	var nt := 0
	while (host.menus == null or host.menus.title_ui == null) and not host.world_ready and nt < 1200:
		await process_frame
		nt += 1
	await host.begin(true)
	if host.me() == null: host._offline()
	for i in 10: await process_frame
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	host.SAVE = "user://b36_wui_shots.json"
	root.get_node("Weather").force("clear")
	host.env.load_state({"season": "fall", "hour": 14.0, "frozen": true})
	var p = host.me()
	for i in 120: await process_frame
	# Steve's mission card, map blocked
	var st: Dictionary = host.content.st()
	if not st.has("done"): st["done"] = []
	if "q_mike_pizza" not in st.done: st.done.append("q_mike_pizza")
	host.save.quests["q_steve_concert"] = {"step": 0, "n": 0}
	root.add_child(Blocker.new())
	for i in 200: await process_frame
	await shot("01_steve_card_no_lb_hint")
	# jetpack + helmet + ponytail
	for c in host.hud.get_children(): if c is CanvasLayer: c.visible = false
	host.hud.visible = false
	p.parked = true
	cam = Camera3D.new()
	cam.far = 2000.0
	cam.fov = 35
	root.add_child(cam)
	for b in ["female", "male"]:
		p.appearance = {"build": b, "outfit": "cycling", "hair": "ponytail", "face": "oval", "skin_tone": 3, "hair_colour": 3}
		p.mode = "jetpack"
		for i in 20: await process_frame
		p.rider_anim.stop()
		p.rider_skel.reset_bone_poses()
		var c0: Vector3 = p.global_position + Vector3(0, 1.45, 0)
		for v in [["side", Vector3(2.2, 0.1, 0)], ["back", Vector3(0, 0.1, 2.2)], ["back34", Vector3(1.5, 0.3, 1.6)]]:
			cam.global_position = p.global_transform * (Vector3(0, 1.45, 0) + v[1])
			cam.look_at(c0, Vector3.UP)
			cam.make_current()
			await shot("02_jetpack_%s_%s" % [b, v[0]])
	quit()
