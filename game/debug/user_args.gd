extends RefCounted
# The user args (after `--`) plus, on Android, the space-separated system property debug.srs.args
# (`adb shell setprop debug.srs.args "--bench --quality=Low"`): a release APK cannot be handed args by
# the launcher activity, so on-device benches use a debug export. Usage: preload("res://debug/user_args.gd").get_args()
static var _cache: PackedStringArray
static var _done := false
static func get_args() -> PackedStringArray:
	if _done:
		return _cache
	_done = true
	_cache = OS.get_cmdline_user_args()
	# Debug builds only: debug.srs.args survives until reboot, so a release APK obeying it kept a tester's
	# phone auto-riding the bench route on every launch (b4 playtest).
	if OS.has_feature("android") and OS.is_debug_build():
		var out := []
		if OS.execute("getprop", ["debug.srs.args"], out) == 0 and out.size() > 0:
			for a in String(out[0]).strip_edges().split(" ", false):
				_cache.append(a)
	return _cache
