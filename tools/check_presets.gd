# Static export sanity (no export templates on this box, so no --export-debug dry run): game/export_presets.cfg has the
# five desktop + mobile presets (Linux, Windows, macOS, Android, iOS) with the right platform names, all_resources plus
# the *.json,*.bin include filter, ../build/<os>/ export paths, bundle ids; every non-imported runtime file under
# res://data, res://assets/v2 and the scripts' dirs matches that filter; the Terrain3D GDExtension has an existing
# debug and release library for each preset's platform (Android arm64 only, so no other ABI is enabled); mobile uses
# the Mobile renderer with ETC2/ASTC textures.
# Run: godot --headless --path game -s ../tools/check_presets.gd
extends SceneTree

const WANT := {"Linux": ["Linux", "linux.%s.x86_64"], "Windows": ["Windows Desktop", "windows.%s.x86_64"], "macOS": ["macOS", "macos.%s"],
	"Android": ["Android", "android.%s.arm64"], "iOS": ["iOS", "ios.%s"]}
const FILTER := "*.pem,*.json,*.bin,*.bsc,*.lm,*.nvc,*.vrg,*.vrd,OFL.txt"  # b35 integration: the shipped native filter (certs, baked caches, nav data)

func _files(dir: String, out: Array):
	for f in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_files(dir.path_join(d), out)

func _initialize():
	var bad := 0
	var c := ConfigFile.new()
	var err := c.load("res://export_presets.cfg")
	var ext := ConfigFile.new()
	var err2 := ext.load("res://addons/terrain_3d/terrain.gdextension")
	var seen := {}
	for sct in c.get_sections():
		if sct.ends_with("options"):
			continue
		var nm: String = c.get_value(sct, "name", "")
		var opt := sct + ".options"
		if not WANT.has(nm):  # b35 integration: the slimmed Web preset (its own filter and build dir) is not a native target
			print("%-8s skip  platform=%s path=%s" % [nm, c.get_value(sct, "platform", ""), c.get_value(sct, "export_path", "")])
			continue
		var w: Array = WANT.get(nm, ["?", ""])
		var libs := []
		for mode in ["debug", "release"]:
			var lib: String = ext.get_value("libraries", w[1] % mode, "")
			libs.append(lib != "" and (FileAccess.file_exists(lib) or DirAccess.dir_exists_absolute(lib)))
		var path: String = c.get_value(sct, "export_path", "")
		var ok: bool = c.get_value(sct, "platform", "") == w[0] and c.get_value(sct, "export_filter", "") == "all_resources" \
			and c.get_value(sct, "include_filter", "") == FILTER and path.begins_with("../build/%s/" % nm.to_lower()) and libs == [true, true]
		match nm:
			"Android":
				ok = ok and c.get_value(opt, "architectures/arm64-v8a", false) and not c.get_value(opt, "architectures/armeabi-v7a", true) \
					and not c.get_value(opt, "architectures/x86", true) and not c.get_value(opt, "architectures/x86_64", true) \
					and c.get_value(opt, "package/unique_name", "") == "com.swamprabbitanalytics.surfers"
			"iOS":
				ok = ok and c.get_value(opt, "application/bundle_identifier", "") == "com.swamprabbitanalytics.surfers" and c.get_value(opt, "architectures/arm64", false)
			"macOS":
				ok = ok and c.get_value(opt, "application/bundle_identifier", "") == "com.swamprabbitanalytics.surfers"
			"Linux", "Windows":
				ok = ok and c.get_value(opt, "binary_format/architecture", "") == "x86_64"
		print("%-8s %s  platform=%s path=%s terrain3d libs debug/release=%s" % [nm, "ok  " if ok else "FAIL", c.get_value(sct, "platform", ""), path, libs])
		seen[nm] = true
		bad += int(not ok)
	# runtime files the exporter only packs through include_filter (not imported resources)
	var loose := []
	var all := []
	for d in ["res://data", "res://assets/v2", "res://interact", "res://events", "res://crowd", "res://audio", "res://net", "res://ui", "res://world", "res://player", "res://content", "res://weather", "res://explore"]:
		if DirAccess.dir_exists_absolute(d):
			_files(d, all)
	for f: String in all:
		if f.get_extension() in ["import", "uid", "gd", "tscn", "tres", "gdshader", "gdshaderinc", "res"] or FileAccess.file_exists(f + ".import"):
			continue
		if not Array(FILTER.split(",")).any(func(pat): return f.get_file().match(pat)):
			loose.append(f)
	var mob: bool = ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile") == "mobile" and ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")
	print("presets %s; non-imported runtime files outside %s: %s; Mobile renderer + ETC2/ASTC: %s; cfg err %d, gdextension err %d" % [seen.keys(), FILTER, loose, mob, err, err2])
	bad += int(err != OK or err2 != OK or seen.size() != WANT.size() or not WANT.keys().all(func(k): return seen.has(k)) or not loose.is_empty() or not mob)
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
