extends "res://../tools/render_outfit.gd"
## One sheet of heads: a row for each look, a column for each view. Needs a display.
## godot --path game --resolution 300x300 -s res://../tools/render_glasses.gd -- --out=DIR [--build=male] [--views=front,quarter,side]
##   --each=glasses [--of=halfrim,heart]   one row for every pair (or hair, glasses_colour, gear.head, gear.costume, face, outfit)
##   [--look='{"face":"freckles"}'] [--mode=bike] [--span=.95] [--clip=idle] [--columns=2] rows beside each other
func run():
	stage()
	var out := arg("out", "/tmp/glasses")
	DirAccess.make_dir_recursive_absolute(out)
	var P: Script = load(PLAYER)
	var look := {"build": arg("build", "female"), "outfit": "casual", "hair": "bob", "face": "freckles", "skin_tone": 1, "hair_colour": 1, "glasses": "halfrim"}
	look.merge(JSON.parse_string(arg("look", "{}")), true)
	var each := arg("each", "glasses")
	var slot := each.trim_prefix("gear.") if each.begins_with("gear.") else ""
	var all: Array = P.ids("glasses") if each == "glasses" else P.ids("hair") if each == "hair" else P.ids("outfits") if each == "outfit" \
		else P.ids("faces", look.build) if each == "face" else range(P.wardrobe().glasses_colours.size())
	if arg("of") != "": all = Array(arg("of").split(","))
	var views := Array(arg("views", "front,quarter,side").split(","))
	var columns := int(arg("columns", "2"))
	var w := root.size.x
	var h := root.size.y
	var p: CharacterBody3D = P.new()
	p.name = "1"
	root.add_child(p)
	await process_frame
	p.set_physics_process(false)
	p.set_process(false)
	var deep := ceili(all.size() / float(columns))
	var sheet := Image.create(w * views.size() * columns, h * deep, false, Image.FORMAT_RGB8)
	for i in all.size():
		var now := look.duplicate(true)
		if slot != "": now.gear = {slot: all[i]}
		else: now[each] = int(all[i]) if each == "glasses_colour" else all[i]
		p.appearance = now
		p.mode = arg("mode", "walk")
		for k in 3: await process_frame
		p.rider_anim.play(arg("clip", "idle"))
		p.rider_anim.seek(0, true)
		p.rider_anim.pause()
		await process_frame
		var sk: Skeleton3D = p.rider_skel
		var at: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head"))).origin + Vector3.UP * .16
		cam.fov = rad_to_deg(2.0 * atan(float(arg("span", ".72")) * .5 / 2.4))
		for v in views.size():
			cam.look_at_from_position(at + p.global_basis * VIEWS[views[v]].normalized() * 2.4, at)
			cam.make_current()
			for k in 3: await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(im, Rect2i(0, 0, w, h), Vector2i(((i / deep) * views.size() + v) * w, i % deep * h))
	sheet.save_jpg(out.path_join("sheet.jpg"), .9)
	print("SHEET ", ",".join(all.map(func(x): return str(x))), " views ", ",".join(views))
	quit()
