extends SceneTree
var checks := 0
var failures := 0
func _initialize():call_deferred("run")
func check(ok: bool, label: String):
 checks += 1
 if not ok:failures += 1
 print("B88_PARTY_GROUND ", "PASS " if ok else "FAIL ", label)
func stable_stats(data: Dictionary) -> Dictionary:
 var result: Dictionary = data.duplicate(true)
 for key in result.keys():
  if key == "tile_cache" or str(key).ends_with("ms") or str(key).ends_with("us"):result.erase(key)
  elif result[key] is Dictionary:result[key] = stable_stats(result[key])
 return result
func run():
 var profile := ProjectSettings.globalize_path("user://")
 if not (profile.begins_with("/tmp/") or "/build/" in profile):quit(2);return
 for node in root.get_children():node.process_mode = Node.PROCESS_MODE_DISABLED
 var original: Script = load("res://world/world_builder.gd")
 var prepared: Script = original
 var terrain: Script = load("res://world/terrain.gd")
 var expected_suffix := ""
 for path in original.CACHE_DATA:
  expected_suffix += "|" + (FileAccess.get_md5(path) if FileAccess.file_exists(path) else "-")
 var version: String = ProjectSettings.get_setting("application/config/version", "")
 var had_cache_env := OS.has_environment("SRS_TILE_CACHE")
 var cache_env := OS.get_environment("SRS_TILE_CACHE")
 var source: Node = original.new()
 source.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
 load("res://world/deck_clean.gd").clean(source.world_json)
 source.terrain = terrain.new(true)
 for action in ["_path_grade_apply", "_xing_grade", "_falls_srt_south_grade", "_lm_pad_grade", "_paperclip_prepare", "_srt_level_across"]:source.call(action)
 source.terrain.grade_deck_pads()  # b93: prepare_ground_raster's last step (deck abutment pads)
 var count := get_node_count()
 var task: RefCounted = prepared.start_party_ground_preparation(prepared, terrain)
 var frames := 0
 while not task.ready():await process_frame;frames += 1
 check(frames > 0 and get_node_count() == count, "worker leaves SceneTree unchanged and lets UI frames continue")
 # The input list grows with the world (70 in b88, 71 since 2.60.0): count it, never hardcode it.
 var worker_suffix: String = task._result.get("tile_cache_signature_suffix", "")
 check(worker_suffix == expected_suffix and worker_suffix.split("|").size() == original.CACHE_DATA.size() + 1 and original.CACHE_DATA.size() >= 70, "worker hashes all %d original inputs in the exact existing order" % original.CACHE_DATA.size())
 var target: Node = prepared.new();target.party_boot = true
 check(target.adopt_party_ground(task), "matching World adopts the explicit prepared ground handle")
 OS.set_environment("SRS_TILE_CACHE", "1")
 var parity := true
 for quality in ["Basic", "Low", "High", "Ultra"]:
  target.density = 0.22 if quality == "Basic" else (0.5 if quality == "Low" else 1.0)
  target._cache_open(quality)
  var signature := "%s|%s|%s|%.2f" % [original.CACHE_VER, version, quality, target.density] + expected_suffix
  var data_signature := "%s|%s" % [original.CACHE_VER, version] + expected_suffix
  parity = parity and target._cache_dir == "user://cache/tiles/" + signature.md5_text()
  parity = parity and FileAccess.get_file_as_string(target._cache_dir.path_join(original.TIER_FILE)) == quality + "\n" + data_signature.md5_text()
  parity = parity and target.cache_stats.signature.prepared
 check(parity, "prepared hashes produce identical tile directories and data stamps for all four launch tiers")
 ProjectSettings.set_setting("application/config/version", version + ".fixture")
 target._cache_open("Ultra")
 var changed_version_signature := "%s|%s.fixture|Ultra|1.00" % [original.CACHE_VER, version] + expected_suffix
 check(target._cache_dir.ends_with(changed_version_signature.md5_text()), "version is read at launch rather than captured in the lobby")
 ProjectSettings.set_setting("application/config/version", version)
 check(target.consume_party_ground(), "matching World consumes the prepared ground")
 check(not target.consume_party_ground() and not target.adopt_party_ground(task), "ground ownership transfers exactly once")
 target._cache_open("Ultra")
 var ordinary_signature := "%s|%s|Ultra|1.00" % [original.CACHE_VER, version] + expected_suffix
 check(not target.cache_stats.signature.prepared and target._cache_dir.ends_with(ordinary_signature.md5_text()), "a later build hashes normally after the one-use handoff is consumed")
 source.density = 1.0; source._cache_open("Ultra")
 check(not source.cache_stats.signature.prepared and source._cache_dir == target._cache_dir, "Story's ordinary path retains the exact same verified signature")
 if had_cache_env: OS.set_environment("SRS_TILE_CACHE", cache_env)
 else: OS.unset_environment("SRS_TILE_CACHE")
 check(source.terrain.img.get_data() == target.terrain.img.get_data(), "all 50,806,644 graded raster bytes match the original sequential functions")
 check(source.terrain.meta == target.terrain.meta and source.terrain.origin == target.terrain.origin and source.terrain.px == target.terrain.px, "terrain metadata and sampler origin are identical")
 check(source.terrain.lake_levels == target.terrain.lake_levels and source.terrain.srt_slot == target.terrain.srt_slot, "lake surfaces and S Main tunnel bookkeeping are identical")
 check(source._pg == target._pg and source.xing_grade_stats == target.xing_grade_stats and stable_stats(source.stats) == stable_stats(target.stats), "path bridges, crossing grade data and non-timing statistics are identical")
 var same := true
 for key in ["ok","line","pts","ss","ys","offs","grid","rect","s_road","y_road","grade"]:
  if source.paperclip.get(key) != target.paperclip.get(key):same = false;print("PAPERCLIP_DIFFERENCE ", key)
 check(same, "Paperclip's complete profile, spatial grid and grade are identical")
 var old: Color = source.terrain.img.get_pixel(100, 100)
 target.terrain.img.set_pixel(100, 100, Color(old.r + 1, 0, 0))
 check(source.terrain.img.get_pixel(100, 100) == old, "prepared and ordinary worlds own independent mutable rasters")
 check(not source.is_inside_tree() and not target.terrain.is_inside_tree() and target.terrain.t3d == null, "CPU preparation creates no rendered terrain or active world")
 source.terrain.free();source.free();target.terrain.free();target.free();task.discard()
 task = prepared.start_party_ground_preparation(prepared, terrain)
 while not task.ready():await process_frame
 task.discard()
 check(task.ready() and task.take(prepared).is_empty() and task._result.is_empty(), "canceled result releases its unattached terrain and hashes without later adoption")
 print("B88_PARTY_GROUND_RESULT checks=", checks, " failures=", failures)
 quit(int(failures > 0))
