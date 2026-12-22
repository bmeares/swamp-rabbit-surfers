extends SceneTree
# Derive fresh CPU tile arrays from the actual native PCK. All generated data
# goes to isolated user://; this utility never writes res:// or starts a round.
# Example: SRS_TILE_CACHE=1 XDG_DATA_HOME=/tmp/fresh-profile godot --headless
# --audio-driver Dummy --main-pack /abs/provisional.pck --script /abs/this.gd --
# --steam-deck --quality=Ultra --build-cache --expect-version=2.52.0
# --pack=/abs/provisional.pck --source-manifest=/abs/game/data/bootstrap/manifest.json
# --out=/abs/report.json. Cwd must be isolated: provide only the external
# addons/terrain_3d/bin library there, never a loose source game/ directory.

class BakeLogger extends Logger:
	var errors: Array = []
	var mutex := Mutex.new()
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		mutex.lock()
		errors.append({"function":function,"file":file,"line":line,"code":code,"rationale":rationale,"type":error_type})
		mutex.unlock()
	func snapshot() -> Array:
		mutex.lock()
		var copy := errors.duplicate(true)
		mutex.unlock()
		return copy

var world: Node3D
var builder: Script
var logger: BakeLogger
var output := "user://party-tile-bake.json"
var expected_version := ""
var quality := "Ultra"
var source_manifest := ""
var deadline_seconds := 300
var deadline_ms := 0
var began_ms := 0
var failed := false
var finished := false
var report := {"complete":false,"venues":[],"checks":{}}

func _initialize():
	call_deferred("run")

static func identity_checks(context: Dictionary) -> Dictionary:
	var inputs: Array = context.get("tile_inputs", [])
	var sources: Dictionary = context.get("source_files", {})
	return {
		"pack_version":not str(context.get("expected_version", "")).is_empty() and context.get("version") == context.get("expected_version"),
		"density":context.get("density") == 1.0,
		"quality_tier":context.get("quality") in ["High", "Ultra"] and not context.get("expected_tier", {}).is_empty() and context.get("tier") == context.get("expected_tier"),
		"provenance":not sources.is_empty() and sources == context.get("expected_sources", {}) and not inputs.is_empty() and inputs.all(func(path): return sources.has(path)) and context.get("raw_sources_valid", false) and context.get("namespace_clean", false)
	}

static func packed_index(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_buffer(4).get_string_from_ascii() != "GDPC": return {}
	var version := file.get_32()
	file.get_buffer(12)
	var flags := file.get_32()
	if flags & 1: return {}
	var base := file.get_64()
	if version >= 3: file.seek(file.get_64())
	else: file.get_buffer(64)
	var count := file.get_32()
	if count <= 0 or count > 1000000: return {}
	var entries := {}
	for index in count:
		var length := file.get_32()
		if length <= 0 or length > 1048576: return {}
		var name := file.get_buffer(length)
		while not name.is_empty() and name[name.size()-1] == 0: name.resize(name.size()-1)
		var key := name.get_string_from_utf8().trim_prefix("res://")
		var offset := file.get_64()
		var size := file.get_64()
		var md5 := file.get_buffer(16).hex_encode()
		file.get_32()
		if offset + base + size > file.get_length(): return {}
		entries[key] = {"md5":md5,"bytes":size}
	return entries

static func cache_signature(inputs: Array, version: String, cache_format: String, quality_name := "Ultra") -> Dictionary:
	var tail := ""
	for path: String in inputs:
		tail += "|" + (FileAccess.get_md5(path) if FileAccess.file_exists(path) else "-")
	return {"key":("%s|%s|%s|1.00" % [cache_format, version, quality_name] + tail).md5_text(),
		"stamp":quality_name + "\n" + (cache_format + "|" + version + tail).md5_text()}

func _process(_delta: float) -> bool:
	if finished or failed:
		return false
	if deadline_ms > 0 and Time.get_ticks_msec() >= deadline_ms:
		abort("deadline exceeded")
	elif logger != null and not logger.snapshot().is_empty():
		abort("native/script error recorded")
	return false

func write_report():
	report.elapsed_ms = Time.get_ticks_msec() - began_ms
	if logger != null:
		report.errors = logger.snapshot()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output.get_base_dir()))
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t", true, true) + "\n")

func abort(reason: String):
	if failed or finished:
		return
	failed = true
	report.reason = reason
	write_report()
	print("PARTY_TILE_BAKE_FAILED ", JSON.stringify(report))
	quit(2)

func healthy() -> bool:
	_process(0.0)
	return not failed

func pack_path() -> String:
	# Godot removes --main-pack from OS.get_cmdline_args(), unlike --script.
	# Keep an explicit path for provenance; the runtime must also be packed.
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--pack="):
			return arg.trim_prefix("--pack=")
	var args := OS.get_cmdline_args()
	for index in args.size():
		if args[index] == "--main-pack" and index + 1 < args.size():
			return args[index + 1]
		if args[index].begins_with("--main-pack="):
			return args[index].trim_prefix("--main-pack=")
	return ""

func run():
	began_ms = Time.get_ticks_msec()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
		elif arg.begins_with("--quality="): quality = arg.trim_prefix("--quality=")
		elif arg.begins_with("--expect-version="): expected_version = arg.trim_prefix("--expect-version=")
		elif arg.begins_with("--source-manifest="): source_manifest = arg.trim_prefix("--source-manifest=")
		elif arg.begins_with("--deadline="): deadline_seconds = clampi(int(arg.trim_prefix("--deadline=")), 10, 1800)
	deadline_ms = began_ms + deadline_seconds * 1000
	logger = BakeLogger.new()
	OS.add_logger(logger)
	for node in root.get_children():
		node.process_mode = Node.PROCESS_MODE_DISABLED
	root.disable_3d = true
	var args := OS.get_cmdline_user_args()
	var isolated := OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user_dir := OS.get_user_data_dir().simplify_path()
	if isolated.is_empty() or not isolated.is_absolute_path() or not user_dir.begins_with(isolated.trim_suffix("/") + "/"):
		abort("an explicit isolated XDG_DATA_HOME is required")
		return
	if output.begins_with("res://") or not (output.begins_with("user://") or output.is_absolute_path()):
		output = "user://party-tile-bake.json"
		abort("report output must be an explicit absolute or user:// path")
		return
	var pack := pack_path()
	report.runtime = {"display":DisplayServer.get_name(),"terrain3d":ClassDB.class_exists("Terrain3D"),"pack":pack,"packed_project":FileAccess.file_exists("res://project.binary")}
	if DisplayServer.get_name() != "headless" or OS.has_feature("web") or OS.has_feature("mobile") or not ClassDB.class_exists("Terrain3D") or not FileAccess.file_exists("res://project.binary") or pack.is_empty() or not pack.is_absolute_path() or not FileAccess.file_exists(pack):
		abort("requires native headless --main-pack, matching explicit --pack= absolute path, and Terrain3D")
		return
	if OS.get_environment("SRS_TILE_CACHE") != "1" or "--steam-deck" not in args or quality not in ["High", "Ultra"] or ("--quality=" + quality) not in args or "--build-cache" not in args or "--no-tile-cache" in args:
		abort("requires SRS_TILE_CACHE=1 and --steam-deck --quality=High|Ultra --build-cache")
		return
	if DirAccess.dir_exists_absolute("user://cache/tiles"):
		abort("tile cache must be absent before the run; fresh geometry derivation cannot reuse old arrays")
		return
	if source_manifest.is_empty() or not source_manifest.is_absolute_path() or not FileAccess.file_exists(source_manifest):
		abort("requires the external current --source-manifest bootstrap provenance")
		return
	var packed_manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/bootstrap/manifest.json"))
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(source_manifest))
	if not packed_manifest is Dictionary or not expected is Dictionary or not packed_manifest.get("files") is Dictionary or not expected.get("files") is Dictionary:
		abort("invalid packed/source bootstrap manifest")
		return
	var sources: Dictionary = packed_manifest.files
	var raw_sources_valid := true
	var namespace_clean := true
	var namespace_mismatches := []
	var index := packed_index(pack)
	if index.is_empty():
		abort("cannot validate the declared physical PCK directory")
		return
	for path: String in sources:
		var present := FileAccess.file_exists(path)
		if present != index.has(path.trim_prefix("res://")):
			namespace_clean = false
			namespace_mismatches.append(path)
		if present and FileAccess.get_md5(path) != sources[path]:
			raw_sources_valid = false
	report.namespace_mismatches = namespace_mismatches
	builder = load("res://world/world_builder.gd")
	if not healthy() or builder == null:
		return
	var constants := builder.get_script_constant_map()
	var context := {"version":str(ProjectSettings.get_setting("application/config/version", "")),"expected_version":expected_version,
		"quality":quality,"density":1.0,"tier":constants.TIERS[quality],"expected_tier":constants.TIERS[quality],
		"source_files":sources,"expected_sources":expected.files,"tile_inputs":constants.CACHE_DATA,"raw_sources_valid":raw_sources_valid,"namespace_clean":namespace_clean}
	report.checks = identity_checks(context)
	if report.checks.values().has(false):
		abort("packed version/source identity failed before world construction")
		return
	report.version = context.version
	report.pack = ProjectSettings.globalize_path(pack)
	report.pack_sha256 = FileAccess.get_sha256(pack)
	report.user_data_dir = user_dir
	report.source_manifest_sha256 = FileAccess.get_sha256(source_manifest)
	report.source_files = sources.duplicate(true)
	report.tile_signature_files = constants.CACHE_DATA.duplicate()
	report.cache_format = constants.CACHE_VER
	report.renderer = RenderingServer.get_current_rendering_method()
	var signature := cache_signature(constants.CACHE_DATA, context.version, constants.CACHE_VER, quality)
	var venues := []
	var venue_script: Script = load("res://party/venues.gd")
	for kind: String in ["soccer", "baseball", "trail_sprint", "duck_derby"]:
		var venue: Dictionary = venue_script.select(kind, 1)
		venues.append({"kind":kind,"center":Vector2(float(venue.at[0]), float(venue.at[2]))})
	# Cover every new selectable first venue, using its real course focus. These
	# are genuinely generated arrays under this pack's exact geometry signature.
	for course: String in ["unity","downtown","falls"]:
		venues.append({"kind":"greenville_race_"+course,"center":load("res://party/greenville_racing.gd").start_xz(course)})
	for course: String in ["unity","downtown"]:
		venues.append({"kind":"bounce_"+course,"center":load("res://party/bounce_arena.gd").start_xz(1,course)})
	# Free Play and Story resume at the actual save, not a Party start.
	# Use intersections of the existing 256 m cells so each ring covers
	# both directions. In particular, resuming near North Main used to
	# require four dense downtown tiles to be built on the handheld.
	var city := {
		"north_main":Vector2(256,-768), "heritage_green":Vector2(-256,-768),
		"main_east":Vector2(256,-256), "westfield":Vector2(-512,-256),
		"hudson":Vector2(-768,-512), "willard":Vector2(-1280,-1024),
		"church":Vector2(256,256), "falls_south":Vector2(0,256),
	}
	for key: String in city:
		venues.append({"kind":"city_"+key,"center":city[key]})
	world = builder.new()
	world.name = "World"
	world.async_boot = true
	world.party_boot = true
	world.force_quality = quality
	world.stream_focus = venues[0].center
	world.pump_budget_ms = 24.0
	# Main supplies this shared parse before the builder's early grading calls.
	# Loading it only inside build() happens after Paperclip/SRT preparation.
	world.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(world.world_json)
	root.add_child(world)
	await world.build()
	# Build uses its normal asynchronous path. Once ready, this utility owns
	# pumping, so no default-camera plan can replace its bounded tile queue.
	world.set_process(false)
	world.set_physics_process(false)
	if not healthy(): return
	context.quality = world.fx_quality
	context.density = world.density
	context.tier = world.tier
	report.checks = identity_checks(context)
	if report.checks.values().has(false) or not world._boot_complete or world.server:
		abort("actual world quality/density/tier/provenance failed before array baking")
		return
	if not world.bc_stats.has("loaded") or not world._cache_man.is_empty() or int(world.cache_stats.get("loaded", 0)) != 0:
		abort("requires the new global build cache and zero reused user tile arrays")
		return
	var cache_dir: String = world._cache_dir
	if cache_dir != "user://cache/tiles".path_join(signature.key) or FileAccess.get_file_as_string(cache_dir.path_join("tier.cfg")) != signature.stamp:
		abort("actual packed FileAccess cache key/tier stamp does not match")
		return
	report.quality = world.fx_quality
	report.density = world.density
	report.tier = world.tier.duplicate(true)
	report.cache_key = signature.key
	report.cache_dir = ProjectSettings.globalize_path(cache_dir)
	report.build_cache = world.bc_stats.duplicate(true)
	report.static_detail = world.stats.get("static_detail", {}).duplicate(true)
	report.terrain_startup = world.terrain.startup_cache.duplicate(true)
	report.world_context = {"cleaned_shared_parse":true,"paperclip_ready":world.paperclip != null,"srt_level_samples":world.stats.get("srt_level", {}).get("samples", 0)}
	for group: String in ["paperclip", "falls_district", "bank_rails", "plazas"]:
		if not report.static_detail.get("loaded", []).has(group):
			abort("required actual authored cache/context was not loaded: " + group)
			return
	print("PARTY_TILE_BAKE_IDENTITY ", JSON.stringify({"checks":report.checks,"key":signature.key,"sources":sources.size(),"user_data_dir":user_dir}))
	for venue: Dictionary in venues:
		if not await bake_ring(str(venue.kind), venue.center, 160.0): return
	if not await drain_saves(): return
	if not world._cache_new.is_empty() or not world._save_q.is_empty() or not world._save_job.is_empty() or world.stream_pending() != 0 or not world._cm_jobs.is_empty():
		abort("unfinished geometry or cache writes remain")
		return
	var inventory := validate_inventory(cache_dir)
	if not healthy() or inventory.is_empty(): return
	report.inventory = inventory
	report.cache_stats = world.cache_stats.duplicate(true)
	report.pending = {"tiles":world.stream_pending(),"new_tiles":world._cache_new.size(),"save_queue":world._save_q.size(),"save_job":world._save_job.size(),"mesh_jobs":world._cm_jobs.size()}
	world.queue_free()
	await process_frame
	await process_frame
	if not healthy(): return
	finished = true
	report.complete = true
	write_report()
	print("PARTY_TILE_BAKE_COMPLETE ", JSON.stringify(report))
	OS.remove_logger(logger)
	quit(0)

func bake_ring(kind: String, at: Vector2, radius: float) -> bool:
	var began := Time.get_ticks_msec()
	world.stream_focus = at
	world.stream([at], 24.0)
	var wanted := {}
	var lo: Vector2i = world._tkey(at - Vector2.ONE * radius)
	var hi: Vector2i = world._tkey(at + Vector2.ONE * radius)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var key := Vector2i(x, z)
			if world._later.has(key) and world._tile_dist(key, [at]) < radius:
				wanted[key] = true
	# Selection only: tier/density and all tile builders remain the real selected quality
	# values. Distant queued tiles are outside this archive's requested coverage.
	world._queue = world._queue.filter(func(key): return wanted.has(key))
	while world.stream_pending() > 0:
		if not healthy(): return false
		world._pump(24.0)
		world._walk_step(3.0)
		world._cache_step()
		await process_frame
	for key: Vector2i in wanted:
		if not world._built.has(key) or world._cache_new.has(key):
			abort("ring tile did not finish geometry/cache queue: " + str(key))
			return false
	if not await drain_saves(): return false
	var keys := []
	for key: Vector2i in wanted:
		var path: String = str(world._cache_dir).path_join("%d_%d.txt" % [key.x, key.y])
		if not FileAccess.file_exists(path):
			abort("completed ring tile has no complete surface manifest: " + path)
			return false
		keys.append([key.x, key.y])
	var row := {"kind":kind,"center":[at.x,at.y],"radius":radius,"tile_keys":keys,"elapsed_ms":Time.get_ticks_msec()-began,"ring_progress":world.ring_progress(at,radius,false)}
	if row.ring_progress < 1.0:
		# The authored Falls ground mesh is a required ring component; request it
		# through the real loader before declaring the terminal trail ring ready.
		world._stream_glbs([at], -1, -1.0, true)
		row.ring_progress = world.ring_progress(at,radius,false)
	if row.ring_progress < 1.0:
		abort("ring collision coverage is incomplete")
		return false
	report.venues.append(row)
	print("PARTY_TILE_BAKE_RING ", JSON.stringify(row))
	return healthy()

func drain_saves() -> bool:
	while not world._save_q.is_empty() or not world._save_job.is_empty():
		if not healthy(): return false
		world._cache_step()
		await process_frame
	return healthy()

func validate_inventory(folder: String) -> Dictionary:
	var entries := {}
	var referenced := {}
	var manifests := 0
	var arrays := 0
	var vertices := 0
	for name: String in DirAccess.get_files_at(folder):
		if name == "tier.cfg": continue
		if not name.ends_with(".arr") and not name.ends_with(".txt"):
			abort("unexpected cache entry: " + name)
			return {}
		var path := folder.path_join(name)
		entries[name] = {"bytes":FileAccess.get_file_as_bytes(path).size(),"sha256":FileAccess.get_sha256(path)}
		if name.ends_with(".txt"):
			manifests += 1
			var lines := FileAccess.get_file_as_string(path).split("\n", false)
			if lines.is_empty():
				abort("empty surface manifest cannot be packaged: " + name)
				return {}
			for line: String in lines:
				var fields := line.split("|")
				if fields.size() != 3 or fields[0].is_empty() or fields[2] not in ["0", "1"]:
					abort("malformed tile manifest: " + name)
					return {}
				referenced[name.trim_suffix(".txt") + "_" + fields[0] + ".arr"] = true
		else:
			arrays += 1
			var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
			var data: Variant = file.get_var() if file != null else null
			if not data is Dictionary or data.get("v") != 2 or not data.get("arrays") is Array or data.arrays.size() != Mesh.ARRAY_MAX or not data.arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or data.arrays[Mesh.ARRAY_VERTEX].is_empty():
				abort("incomplete CPU surface arrays: " + name)
				return {}
			for vertex: Vector3 in data.arrays[Mesh.ARRAY_VERTEX]:
				if not vertex.is_finite():
					abort("non-finite cached vertex: " + name)
					return {}
			vertices += data.arrays[Mesh.ARRAY_VERTEX].size()
			var mesh: Mesh = builder._cache_read(path)
			if mesh == null or mesh.get_surface_count() != 1:
				abort("actual cache reader cannot reconstruct: " + name)
				return {}
	for name: String in referenced:
		if not entries.has(name):
			abort("manifest references a missing array: " + name)
			return {}
	for name: String in entries:
		if name.ends_with(".arr") and not referenced.has(name):
			abort("unpublished orphan array remains: " + name)
			return {}
	if manifests == 0 or arrays == 0:
		abort("no complete CPU tiles were generated")
		return {}
	return {"tiles":manifests,"arrays":arrays,"vertices":vertices,"entries":entries}
