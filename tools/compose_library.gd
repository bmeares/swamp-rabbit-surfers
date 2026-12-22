extends SceneTree
## Build the desktop library art from three full-resolution Godot captures.
## godot --headless --path game -s ../tools/compose_library.gd -- --write
## Omit --write to verify without changing the source archive.
var destination := ProjectSettings.globalize_path("res://../assets-src/steam/sunday/")
var hashes := {}
var failures := 0
var write := "--write" in OS.get_cmdline_user_args()

func _initialize():
	call_deferred("run")

func verify(passed: bool, hint: String):
	if passed: return
	printerr("LIBRARY failed ", hint)
	failures += 1

func record(file: String, bytes: PackedByteArray):
	var path := destination + file
	if write:
		var f := FileAccess.open(path,FileAccess.WRITE)
		if f == null:
			verify(false, file)
			return
		f.store_buffer(bytes)
		f.close()
	verify(not bytes.is_empty() and FileAccess.get_file_as_bytes(path) == bytes,file)
	if file != "manifest.json":
		hashes[file] = FileAccess.get_sha256(path)

func source(file: String, dims: Vector2i) -> Image:
	var path := destination + "raw/" + file
	var image := Image.load_from_file(path)
	if image == null:
		verify(false, file)
		return Image.create_empty(dims.x,dims.y,false,Image.FORMAT_RGB8)
	verify(image.get_size() == dims,file + " dimensions")
	hashes["raw/" + file] = FileAccess.get_sha256(path)
	return image

func cover(canvas: Image, name: String, width: int, center: Vector2i):
	# Lay out at double size. The wordmark is the original recovered Deck
	# lettering and has enough dark edging for a bright sky at small sizes.
	var logo := Image.load_from_file(destination+"logo.png")
	if logo == null:
		verify(false,"logo")
		return
	logo.fix_alpha_edges()
	logo.resize(width,roundi(float(logo.get_height()) * width / logo.get_width()),Image.INTERPOLATE_LANCZOS)
	var pos := center - logo.get_size()/2
	verify(Rect2i(Vector2i.ZERO,canvas.get_size()).encloses(Rect2i(pos,logo.get_size())),name + " bounds")
	canvas.convert(Image.FORMAT_RGBA8)
	var sample := Rect2i(pos,logo.get_size())
	var before := canvas.get_region(sample).get_data()
	canvas.blend_rect(logo,Rect2i(Vector2i.ZERO,logo.get_size()),pos)
	verify(before != canvas.get_region(sample).get_data(),name + " branding")
	canvas.convert(Image.FORMAT_RGB8)
	canvas.resize(canvas.get_width()/2,canvas.get_height()/2,Image.INTERPOLATE_LANCZOS)
	record(name + ".png",canvas.save_png_to_buffer())

func run():
	for name in ["logo.png","logo-position.json"]:
		record(name,FileAccess.get_file_as_bytes(destination+"../ingame/"+name))
	record("icon.png",FileAccess.get_file_as_bytes("res://icon.png"))
	cover(source("cover.png", Vector2i(1200,1800)), "portrait",1090,Vector2i(600,427))
	cover(source("capsule.png",Vector2i(1840,860)), "wide",897,Vector2i(528,425))
	# The banner uses Steam's separate, moveable logo. Keep the scene unlettered.
	source("banner.png",Vector2i(3840,1240))
	record("hero.png", FileAccess.get_file_as_bytes(destination + "raw/banner.png"))
	var manifest := {
		"source": "Swamp Rabbit Surfers, Falls Park on the Reedy, Godot 4.8",
		"capture": "tools/render_postcards.gd --library",
		"composition": "tools/compose_library.gd",
		"wordmark": "Original Steam Deck logo and placement from ingame",
		"icon_source": "game/icon.png",
		"sha256": hashes
	}
	record("manifest.json",(JSON.stringify(manifest,"  ")+"\n").to_utf8_buffer())
	print("LIBRARY ",hashes.size()," assets checked, ",failures," failures")
	quit(1 if failures else 0)
