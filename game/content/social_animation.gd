extends RefCounted

static func fix_wave(ap: AnimationPlayer):
	if not ap or not ap.has_animation("wave"): return
	var wave := ap.get_animation("wave")
	if wave.has_meta("stable_wrists"): return
	for track in wave.get_track_count():
		if wave.track_get_type(track) != Animation.TYPE_ROTATION_3D: continue
		var path := str(wave.track_get_path(track))
		if not (path.ends_with(":hand.R") or path.ends_with(":hand.L")): continue
		for key in wave.track_get_key_count(track):
			wave.track_set_key_value(track, key, Quaternion.IDENTITY)
	wave.set_meta("stable_wrists", true)
