extends SceneTree
# Full-raster equivalence, invalid cache fallback, native slot independence
# and real Terrain3D collision. No source/assets or personal data are written.
var checks := 0
var failures := 0
var terrain_script: Script
var source: Node3D
var cached: Node3D

func original_slots_script() -> GDScript:
	var fixture := GDScript.new()
	fixture.source_code = """extends 'res://world/terrain.gd'
func _slots_init(rs: int):
 _slots = _slots_wanted()
 if not _slots: return
 var h := Image.create_empty(rs, rs, false, Image.FORMAT_RF)
 var bits := PackedByteArray()
 bits.resize(4)
 bits.encode_u32(0, (1 << 27) | 4)
 var c := Image.create_empty(rs, rs, false, Image.FORMAT_RF)
 c.fill(Color(bits.decode_float(0), 0.0, 0.0))
 var col := Image.create_empty(rs, rs, false, Image.FORMAT_RGBA8)
 col.fill(Color(1, 1, 1, 0.5))
 col.generate_mipmaps()
 _slot_blank = [h, c, col]
 for loc: Vector2i in _locs:
  var reg = ClassDB.instantiate('Terrain3DRegion')
  reg.set_region_size(rs)
  reg.set_vertex_spacing(px)
  reg.set_location(loc)
  reg.set_height_map(h)
  reg.set_control_map(c)
  reg.set_color_map(col)
  if t3d.data.add_region(reg, false) == OK: _slot_regs[loc] = reg
"""
	assert(fixture.reload() == OK)
	return fixture

func _initialize():
	call_deferred("run")

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
	print("TERRAIN84 ", "PASS " if ok else "FAIL ", label)

func write_json(path: String, value: Dictionary):
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value, "\t", true, true))

func reject(metadata: Dictionary, label: String, raster_path: String = ""):
	var path := "user://terrain-startup-test.json"
	write_json(path, metadata)
	var image: int = cached.img.get_instance_id()
	var levels: Dictionary = cached.lake_levels.duplicate(true)
	var slot: Dictionary = cached.srt_slot.duplicate(true)
	var ok: bool = cached._restore_startup(path, terrain_script.STARTUP_RASTER if raster_path.is_empty() else raster_path)
	check(not ok and cached.startup_cache.status == "rejected" and cached.img.get_instance_id() == image and cached.lake_levels == levels and cached.srt_slot == slot, label + " rejects without partial state")

func corrupt_state(metadata: Dictionary, mutate: Callable) -> Dictionary:
	var state: Dictionary = bytes_to_var(str(metadata.state).hex_decode())
	mutate.call(state)
	var packed := var_to_bytes(state)
	metadata.state = packed.hex_encode()
	metadata.state_sha256 = terrain_script._startup_sha(packed)
	return metadata


func run():
	for node in root.get_children():
		node.process_mode = Node.PROCESS_MODE_DISABLED
	root.disable_3d = true
	terrain_script = load("res://world/terrain.gd")
	var began := Time.get_ticks_usec()
	source = terrain_script.new(false)
	var original_ms := (Time.get_ticks_usec() - began) / 1000.0
	began = Time.get_ticks_usec()
	var construction: Script = original_slots_script() if "--original-slots" in OS.get_cmdline_user_args() else terrain_script
	cached = construction.new(true)
	var prepared_ms := (Time.get_ticks_usec() - began) / 1000.0
	check(source.startup_cache.status == "not_requested", "Story/default constructor keeps the original decoder and edit path")
	check(cached.startup_cache.status == "ready", "Party constructor restores the genuinely baked raster")
	check(source.img.get_data() == cached.img.get_data(), "every one of the 50,806,644 raster bytes matches the original constructor")
	check(source.img.get_format() == cached.img.get_format() and source.img.get_size() == cached.img.get_size() and source.meta == cached.meta and source.origin == cached.origin and source.px == cached.px, "raster format, dimensions, survey metadata and sampler origin are unchanged")
	check(source.lake_levels == cached.lake_levels and source.lake_levels.size() == 703, "all 703 original pre-carving lake surface levels restore exactly")
	check(source.srt_slot == cached.srt_slot, "S Main underpass points, widths and natural bed profile restore exactly")
	var sampled := true
	for row in 53:
		for col in 47:
			var p: Vector2 = source.origin + Vector2(col * 379.37, row * 413.11)
			if source.height(p.x, p.y) != cached.height(p.x, p.y):
				sampled = false
	check(sampled, "2,491 on-grid, fractional, clamped and north-vista height samples are identical")
	var repeated: Node3D = terrain_script.new(true)
	check(repeated.startup_cache.status == "ready" and repeated.img.get_data() == source.img.get_data(), "repeat prepared construction is deterministic")
	var old: Color = repeated.img.get_pixel(100, 100)
	cached.img.set_pixel(100, 100, Color(old.r + 1.0, 0, 0))
	check(repeated.img.get_pixel(100, 100) == old and source.img.get_pixel(100, 100) == old, "prepared constructors own independent mutable rasters")
	cached.img.set_pixel(100, 100, old)
	repeated.free()
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(terrain_script.STARTUP_META))
	var bad := metadata.duplicate(true)
	bad.source_files[terrain_script.STARTUP_SCRIPT] = "00000000000000000000000000000000"
	reject(bad, "stale constructor recipe")
	bad = metadata.duplicate(true)
	bad.source_files.erase("res://interact/lakes.json")
	reject(bad, "missing lake dependency")
	bad = metadata.duplicate(true)
	bad.schema += 1
	reject(bad, "unknown schema")
	bad = metadata.duplicate(true)
	bad.cols -= 1
	reject(bad, "wrong raster dimensions")
	bad = metadata.duplicate(true)
	bad.format = Image.FORMAT_RF
	reject(bad, "wrong raster format")
	bad = metadata.duplicate(true)
	bad.raw_bytes -= 2
	reject(bad, "wrong decoded byte count")
	bad = metadata.duplicate(true)
	bad.compression = "deflate"
	reject(bad, "wrong compression contract")
	bad = metadata.duplicate(true)
	bad.sha256 = "bad"
	reject(bad, "altered payload digest")
	bad = metadata.duplicate(true)
	bad.compressed_bytes += 1
	reject(bad, "wrong compressed byte count")
	bad = metadata.duplicate(true)
	bad.compressed_bytes = []
	reject(bad, "malformed compressed byte count")
	bad = metadata.duplicate(true)
	bad.state_sha256 = "bad"
	reject(bad, "corrupt bookkeeping digest")
	bad = metadata.duplicate(true)
	bad.state = "0"
	reject(bad, "truncated bookkeeping encoding")
	bad = metadata.duplicate(true)
	bad = corrupt_state(bad, func(state): state.lake_levels[state.lake_levels.keys()[0]] = null)
	reject(bad, "invalid lake level")
	bad = metadata.duplicate(true)
	bad = corrupt_state(bad, func(state): state.srt_slot.bed = [1.0])
	reject(bad, "incomplete underpass profile")
	bad = metadata.duplicate(true)
	bad = corrupt_state(bad, func(state): state.srt_slot.pts[0] = Vector2(NAN, 0))
	reject(bad, "invalid underpass point")
	bad = metadata.duplicate(true)
	bad = corrupt_state(bad, func(state): state.srt_slot.half_w = -1.0)
	reject(bad, "invalid underpass width")
	var damaged := FileAccess.get_file_as_bytes(terrain_script.STARTUP_RASTER)
	damaged[damaged.size() / 2] ^= 1
	var damaged_path := "user://terrain-startup-damaged.bin"
	var file := FileAccess.open(damaged_path, FileAccess.WRITE)
	file.store_buffer(damaged)
	file.close()
	reject(metadata, "one-bit payload corruption", damaged_path)
	var fallback := GDScript.new()
	fallback.source_code = "extends 'res://world/terrain.gd'\nfunc _restore_startup(_metadata_path: String, _raster_path: String) -> bool:\n startup_cache.status = 'rejected'\n return false\n"
	check(fallback.reload() == OK, "fallback constructor fixture compiles against the actual API")
	var restored: Node3D = fallback.new(true)
	check(restored.startup_cache.status == "rejected" and restored.img.get_data() == source.img.get_data() and restored.lake_levels == source.lake_levels and restored.srt_slot == source.srt_slot, "a rejected optional cache completes the exact original constructor")
	restored.free()
	# The native data path validates the slot optimization against the former
	# setter sequence, then exercises independent live map replacement.
	if ClassDB.class_exists("Terrain3D"):
		await native_checks()
	else:
		check(false, "native Terrain3D extension is required for slot/collision proof")
	print("TERRAIN84_TIMING original_constructor_ms=", original_ms, " prepared_constructor_ms=", prepared_ms)
	source.free()
	if is_instance_valid(cached):
		cached.queue_free()
	await process_frame
	await process_frame
	print("TERRAIN84_RESULT checks=", checks, " failures=", failures)
	quit(failures)

func native_checks():
	cached.radius = 4000.0
	cached.focus0 = Vector2(-1008.0, -800.0)
	var began := Time.get_ticks_usec()
	root.add_child(cached)
	print("TERRAIN84_TIMING native_ready_ms=", (Time.get_ticks_usec() - began) / 1000.0)
	check(cached._slot_regs.size() == 525 and cached._active_regions.size() == 62, "Ultra keeps all 525 resident slots and the original 62 first-focus active regions")
	var blanks: Array = []
	for loc: Vector2i in cached._slot_regs:
		if not cached._active_regions.has(loc):
			blanks.append(loc)
	var loc: Vector2i = blanks[0]
	var actual = cached._slot_regs[loc]
	var expected = ClassDB.instantiate("Terrain3DRegion")
	expected.set_region_size(256)
	expected.set_vertex_spacing(cached.px)
	expected.set_location(loc)
	expected.set_height_map(cached._slot_blank[0])
	expected.set_control_map(cached._slot_blank[1])
	expected.set_color_map(cached._slot_blank[2])
	check(expected.get_data() == actual.get_data(), "blank region's complete native state equals the original setters, including flags, bounds and image refs")
	var same := true
	for key: Vector2i in blanks:
		var state: Dictionary = cached._slot_regs[key].get_data()
		if state.location != key or state.region_size != 256 or state.vertex_spacing != cached.px or state.height_range != expected.get_data().height_range or state.height_map != cached._slot_blank[0] or state.control_map != cached._slot_blank[1] or state.color_map != cached._slot_blank[2]:
			same = false
	check(same, "every unused slot has its own correct location and the same immutable blank height/control/color state")
	var first: Dictionary = actual.get_data()
	first.instances["independence_probe"] = 1
	var second: Dictionary = cached._slot_regs[blanks[1]].get_data()
	check(not second.instances.has("independence_probe"), "slot instance dictionaries do not alias each other")
	first.instances.erase("independence_probe")
	var before := []
	for image: Image in cached._slot_blank:
		before.append(image.get_data())
	var start: Vector2 = cached.focus0
	var target := Vector2(-500.0, -9800.0)
	cached.cam.global_position = Vector3(target.x, cached.height(target.x, target.y), target.y)
	cached.stream(target)
	var target_loc := Vector2i((target / cached._reg_m).floor())
	var region = cached._slot_regs[target_loc]
	check(cached._active_regions.has(target_loc) and region.get_data().height_map != cached._slot_blank[0] and region.get_data().control_map != cached._slot_blank[1], "streaming replaces only the destination slot's real height and control maps")
	check(actual.get_data().height_map == cached._slot_blank[0] and before[0] == cached._slot_blank[0].get_data() and before[1] == cached._slot_blank[1].get_data() and before[2] == cached._slot_blank[2].get_data(), "a live swap leaves other blank slots and all shared blank pixels unchanged")
	for index in 4:
		await physics_frame
	var terrain_height: float = cached.height(target.x, target.y)
	var native_height: float = cached.t3d.data.get_height(Vector3(target.x, 0, target.y))
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(target.x, 1000, target.y), Vector3(target.x, -500, target.y)))
	check(absf(native_height - terrain_height) < 0.05 and not hit.is_empty() and absf(float(hit.position.y) - terrain_height) < 0.5, "streamed native terrain and real physics collision agree with the prepared sampler")
	cached.cam.global_position = Vector3(start.x, cached.height(start.x, start.y), start.y)
	cached.stream(start)
	check(not cached._active_regions.has(target_loc) and region.get_data().height_map == cached._slot_blank[0] and region.get_data().control_map == cached._slot_blank[1], "streaming out restores the original shared blank state")
	var transform := Transform3D(Basis.IDENTITY, Vector3(start.x, 0, start.y))
	cached.hole(transform, Vector2(8, 8))
	for index in 4:
		await physics_frame
	var hole_hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(start.x, 1000, start.y), Vector3(start.x, -500, start.y)))
	check(cached.opened(start.x, start.y) and (hole_hit.is_empty() or hole_hit.position.y < -60.0), "normal post-ready hole registration still cuts the physical terrain")
	check(before[1] == cached._slot_blank[1].get_data(), "cutting a live region cannot mutate the shared blank control raster")
