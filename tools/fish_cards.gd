extends SceneTree
# The small pictures of everything that lives in the water or has fallen into it: for the Fish page of the scrapbook and the
# prints on her wall. Drawn from the models of game/interact/fishing/art/fish.glb into one sheet, in the order of
# game/data/content/fish.json (species, the two great ones, finds), and once more as white shapes for whoever she has not
# met. Needs a display. Run it again when a model has changed:
#   godot --path game -s ../tools/fish_cards.gd        then import (build/.../play/import.sh or --headless --import)
const CELL := Vector2i(320, 224)
const COLUMNS := 6
const FINE := 3                # drawn this much larger, then made small
const OUT := "res://interact/fishing/art/"
# id -> [turn, tilt towards us, roll, size]; everybody else is a fish and swims to the left
const POSE := {
	"crayfish": [3.75, .92, 0.0, .98], "yellow_bellied_slider": [3.85, .30, 0.0, .92], "american_bullfrog": [3.95, .26, 0.0, .84],
	"rubber_duck": [3.70, .16, 0.0, .86], "bike_bell": [3.55, .42, 0.0, .80], "message_bottle": [3.40, .20, .42, 1.0],
	"library_book": [1.90, 1.02, .06, 1.0], "one_skate": [3.50, .20, 0.0, .90], "reading_glasses": [3.95, .34, 0.0, .92],
	"straw_hat": [3.60, .42, 0.0, .98], "tennis_ball": [3.60, .2, 0.0, .62]}
const FISH := [3.44, .10, .05, .97]

func _initialize(): _go.call_deferred()

func _go():
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/fish.json"))
	var ids := []
	for kind in ["species", "great", "finds"]: for f in data[kind]: ids.append(str(f.id))
	var view := SubViewport.new()
	view.size = CELL * FINE
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	load("res://interact/fishing/showcase.gd").light(view)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.position.z = 5.0
	view.add_child(cam)
	var thing := MeshInstance3D.new()
	view.add_child(thing)
	var kit := {}
	var scene: Node = load(OUT + "fish.glb").instantiate()
	for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false): kit[String(m.name)] = m.mesh
	scene.free()
	var coat := ShaderMaterial.new()
	coat.shader = load("res://interact/fishing/fish.gdshader")
	coat.set_shader_parameter("sheet", load(OUT + "fish_paint.png"))
	thing.material_override = coat
	var rows := ceili(ids.size() / float(COLUMNS))
	var sheet := Image.create(CELL.x * COLUMNS, CELL.y * rows, false, Image.FORMAT_RGBA8)
	var shapes := Image.create(CELL.x * COLUMNS / 2, CELL.y * rows / 2, false, Image.FORMAT_LA8)
	for i in ids.size():
		var pose: Array = POSE.get(ids[i], FISH)
		thing.mesh = kit[ids[i]]
		thing.basis = Basis(Vector3.RIGHT, pose[1]) * Basis(Vector3.BACK, pose[2]) * Basis(Vector3.UP, pose[0])
		var box := _extent(thing)
		var wide: float = maxf(box.size.x / CELL.x, box.size.y / CELL.y) * 1.08 / float(pose[3])
		cam.size = wide * CELL.y
		cam.position = Vector3(box.get_center().x, box.get_center().y, 5.0)
		for k in 3: await process_frame
		await RenderingServer.frame_post_draw
		var img := view.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		_whole(img)
		img.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		var at := Vector2i(i % COLUMNS, i / COLUMNS)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), at * CELL)
		img.resize(CELL.x / 2, CELL.y / 2, Image.INTERPOLATE_LANCZOS)
		for y in img.get_height():
			for x in img.get_width():
				var a := img.get_pixel(x, y).a
				if a > 0.0: shapes.set_pixel(at.x * CELL.x / 2 + x, at.y * CELL.y / 2 + y, Color(1, 1, 1, a))
	var where := ProjectSettings.globalize_path(OUT)
	print("FISH CARDS ", ids.size(), " ", sheet.get_size(), " ", error_string(sheet.save_png(where + "cards.png")), " ", error_string(shapes.save_png(where + "shapes.png")))
	quit()

# What is drawn over nothing is mixed with black at its edge: give the edge its color back.
static func _whole(img: Image):
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > .004 and c.a < .996: img.set_pixel(x, y, Color(minf(1.0, c.r / c.a), minf(1.0, c.g / c.a), minf(1.0, c.b / c.a), c.a))

func _extent(m: MeshInstance3D) -> Rect2:
	var at: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var first: Vector3 = m.basis * at[0]
	var box := Rect2(first.x, first.y, 0, 0)
	for v in at:
		var q: Vector3 = m.basis * v
		box = box.expand(Vector2(q.x, q.y))
	return box
