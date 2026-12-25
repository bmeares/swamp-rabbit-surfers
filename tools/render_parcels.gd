extends "res://../tools/render_outfit.gd"
## The neighbors' parcels in her arms, on the bike's rack and on the ground, and the hammock on its posts. Needs a display.
## godot --path game --resolution 480x480 -s res://../tools/render_parcels.gd -- --out=DIR
const PARCELS = preload("res://content/gigs/parcels.gd")

func run():
	stage()
	var out := arg("out", "/tmp/parcels")
	DirAccess.make_dir_recursive_absolute(out)
	var floor_ := MeshInstance3D.new()
	floor_.mesh = PlaneMesh.new(); floor_.mesh.size = Vector2(12, 12)
	floor_.material_override = StandardMaterial3D.new(); floor_.material_override.albedo_color = Color("a9b878")
	root.add_child(floor_)
	var p: CharacterBody3D = load(PLAYER).new()
	p.name = "1"
	root.add_child(p)
	await process_frame
	p.set_physics_process(false)
	p.set_process(false)
	p.appearance = {"build": "female", "outfit": "casual", "hair": "bob", "face": "oval", "skin_tone": 1, "hair_colour": 1}
	var parcels: Node = PARCELS.new()
	var shots := []
	for row in [["library_book", "walk", "idle"], ["library_book", "walk", "motion/run"], ["produce_crate", "bike", ""], ["library_book", "ebike", ""], ["produce_crate", "ebike", ""], ["produce_crate", "cargo_bike", ""], ["library_book", "skates", "motion/skate"]]:
		p.mode = row[1]
		for i in 4: await process_frame
		if row[2] != "" and p.rider_anim.has_animation(row[2]):
			p.rider_anim.play(row[2]); p.rider_anim.seek(p.rider_anim.get_animation(row[2]).length * .3, true); p.rider_anim.pause()
		parcels._hold(p, "%s|%s" % [row[0], row[1]])
		for i in 3: await process_frame
		shots.append(await views(p.global_position + Vector3.UP * .85, 2.0, ["quarter", "side", "rear"]))
		parcels._hold(p, "")
	var hammock: Node3D = load("res://assets/v2/props/hammock.glb").instantiate()
	hammock.scale.x = 1.1
	hammock.position = Vector3(0, .65, 0)
	root.add_child(hammock)
	for sx in [-2.0, 2.0]:
		var post: Node3D = PARCELS.model("post")
		post.position.x = sx
		if sx < 0.0: post.rotation.y = PI
		hammock.add_child(post)
	p.mode = "walk"
	for i in 4: await process_frame
	p.position = Vector3(0, .36, 0)
	p.rotation.y = PI / 2
	p.rider_anim.play("lie"); p.rider_anim.advance(.1)
	shots.append(await views(Vector3(0, .9, 0), 4.6, ["front", "quarter", "above"]))
	var w := root.size.x; var h := root.size.y
	var sheet := Image.create(w * 3, h * shots.size(), false, Image.FORMAT_RGB8)
	for r in shots.size(): for c in 3: sheet.blit_rect(shots[r][c], Rect2i(0, 0, w, h), Vector2i(c * w, r * h))
	sheet.save_jpg(out.path_join("parcels.jpg"), .9)
	parcels.free()
	quit()

func views(at: Vector3, size: float, names: Array) -> Array:
	var ims := []
	cam.fov = rad_to_deg(2.0 * atan(size * .5 / 6.0))
	for v in names:
		cam.look_at_from_position(at + (VIEWS[v] as Vector3).normalized() * 6.0, at)
		cam.make_current()
		for k in 3: await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		ims.append(im)
	return ims
