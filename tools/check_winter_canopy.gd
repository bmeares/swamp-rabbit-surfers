# Run after importing the assets with Godot 4.8. The dummy renderer also
# exposes the compressed mip chain, so this can run in tools/run_check.sh.
extends SceneTree

const Canopy = preload("res://world/canopy.gd")
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		print("FAIL ", label)
		failures += 1

func coverage(image: Image, level: int) -> float:
	var bytes := image.get_data()
	var start := image.get_mipmap_offset(level)
	var pixels := (image.get_width() >> level) * (image.get_height() >> level)
	var count := 0
	for i in range(start + 3, start + 4 * pixels, 4):
		if bytes[i] >= 128:
			count += 1
	return float(count) / pixels

func check_wood(id: String, image: Image, normals: Image):
	if image == null or normals == null or image.get_mipmap_count() < 4 or not normals.has_mipmaps():
		check(false, id + " missing texture or mip chain")
		return
	# The dummy renderer hands us the same images it will batch later.
	image = image.duplicate()
	normals = normals.duplicate()
	if image.is_compressed():
		image.decompress()
	if normals.is_compressed():
		normals.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var full := coverage(image, 0)
	var distant := coverage(image, 4)
	# 8 pixels per view. A fixed cutout on ordinary mips used to remove
	# over half the oak. A solid blob in its place is also a regression.
	check(full > .04 and full < .16 and distant > full * .8 and distant < full * 1.4,
			"%s alpha coverage %.3f -> %.3f" % [id, full, distant])
	# The front row's normals face (sin(az), 0, -cos(az)). Sample the wood
	# only. A two-channel tangent-space import loses the sign of Z.
	var facing := 0.0
	var count := 0
	for x in normals.get_width():
		var az := floorf(8.0 * x / normals.get_width()) * TAU / 8.0
		for y in range(0, normals.get_height() / 2, 2):
			if image.get_pixel(x * 2, y * 2).a < .6:
				continue
			var n := normals.get_pixel(x, y)
			facing += (2.0 * n.r - 1.0) * sin(az) - (2.0 * n.b - 1.0) * cos(az)
			count += 1
	facing /= maxi(count, 1)
	check(facing > .35, "%s mean facing %.3f" % [id, facing])
	print("%s coverage %.3f -> %.3f, mean normal facing %.3f" % [id, full, distant, facing])

func run():
	var world = load("res://world/world_builder.gd").new()
	world._tree_tables()
	check(world._tt_h.size() >= 21, "missing tree variants")
	for id: String in world._tt_h:
		var sp := Canopy._sp(id)
		var card: Array = world._tt_card.get(sp, [])
		if card.is_empty():
			check(false, id + " missing card")
			continue
		var scale := float(world._tt_imp[id]) / float(card[1])
		var height := float(world._tt_h[card[0]]) * scale
		check(absf(height - world._tt_h[id]) < .01, "%s height %.2f -> %.2f" % [id, world._tt_h[id], height])
	var far = load("res://world/far_field.gd").new(world, 900.)
	var bare := 0
	var previous_arrays := {}
	for season in ["summer", "winter", "spring"]:
		for card in world._tt_famcard.values():
			var id: String = card[0]
			var mat: ShaderMaterial = world._impostor_once(id)[1]
			world._season_key("impostor:" + id, season)
			var color: Texture2D = mat.get_shader_parameter("albedo_tex")
			var normal: Texture2D = mat.get_shader_parameter("normal_tex")
			var wood: bool = season == "winter" and Canopy._base(Canopy._sp(id)) in Canopy.DECIDUOUS_SP
			check(str(mat.get_meta("atlas")).ends_with("_winter_impostor.png") == wood, id + " " + season)
			check(color.get_size() == Vector2(1024, 512), id + " silhouette resolution")
			check(normal.get_size() == Vector2(512, 256), id + " normal resolution")
			if wood and color.get_size() == normal.get_size() * 2.0:
				check_wood(id, color.get_image(), normal.get_image())
				bare += 1
		far._sync_arrays()
		check(far.stats.array, season + " could not batch cards")
		if far._combined:
			# A failed seasonal swap can leave the old arrays bound.
			for channel in ["albedo_arr", "normal_arr"]:
				var atlas: Texture2DArray = far._combined.get_shader_parameter(channel)
				check(atlas != null and atlas != previous_arrays.get(channel), season + " stale " + channel)
				previous_arrays[channel] = atlas
	check(bare >= 4, "missing winter silhouettes")
	print("WINTER CANOPY variants=%d families=%d bare=%d failures=%d" % [world._tt_h.size(), world._tt_famcard.size(), bare, failures])
	far.free()
	world.free()
	quit(1 if failures else 0)
