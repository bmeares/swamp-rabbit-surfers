# Independent Shapely fixture comes from tools/build_focus_parity_fixture.py.
extends SceneTree

const FOCUS = preload("res://world/focus.gd")

func _initialize() -> void:
	var fixture_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="):
			fixture_path = arg.trim_prefix("--fixture=")
	if fixture_path.is_empty():
		print("FOCUS_CACHE FAIL missing --fixture=PATH")
		quit(1)
		return
	var fixture = JSON.parse_string(FileAccess.get_file_as_string(fixture_path))
	if not fixture is Dictionary or fixture.get("schema") != 1:
		print("FOCUS_CACHE FAIL invalid fixture ", fixture_path)
		quit(1)
		return
	var load_start := Time.get_ticks_usec()
	FOCUS._load()
	var load_ms := (Time.get_ticks_usec() - load_start) / 1000.0
	var rows: Array = fixture.rows
	var points: Array[Vector2] = []
	for row in rows:
		points.append(Vector2(float(row[0]), float(row[1])))
	var full_scan := "--full-scan" in OS.get_cmdline_user_args()
	var slow := PackedByteArray()
	var slow_ms := 0.0
	if full_scan:
		var slow_start := Time.get_ticks_usec()
		for p in points:
			slow.append(1 if FOCUS._exact_contains(p) else 0)
		slow_ms = (Time.get_ticks_usec() - slow_start) / 1000.0
	var fast_start := Time.get_ticks_usec()
	var fast := PackedByteArray()
	for p in points:
		fast.append(1 if FOCUS.contains(p) else 0)
	var fast_ms := (Time.get_ticks_usec() - fast_start) / 1000.0
	var fast_vs_slow := 0
	var fast_vs_payload := 0
	var fast_vs_source := 0
	var raw_payload_mismatch := 0
	var raw_vertex_mismatch := 0
	var strict_payload := 0
	var strict_source := 0
	var edge_sides := 0
	var hole_interiors := 0
	for i in rows.size():
		var row: Array = rows[i]
		if row[6] == "edge_plus_50cm" or row[6] == "edge_minus_50cm":
			edge_sides += 1
		if row[6] == "hole_interior":
			hole_interiors += 1
		if fast[i] != int(row[2]):
			raw_payload_mismatch += 1
			if row[6] == "vertex":
				raw_vertex_mismatch += 1
		if full_scan and fast[i] != slow[i]:
			fast_vs_slow += 1
			if fast_vs_slow <= 8:
				print("FOCUS_INDEX_MISMATCH point=%s fast=%d slow=%d tag=%s" % [points[i], fast[i], slow[i], row[6]])
		# Rounding the exported vertices to 0.1 m and storing them as float32
		# makes exact on-edge classification numerically ambiguous. Both 0.5 m
		# edge sides are strict whenever independent distance is at least 1 cm.
		if float(row[3]) >= 0.01:
			strict_payload += 1
			if fast[i] != int(row[2]):
				fast_vs_payload += 1
				if fast_vs_payload <= 8:
					print("FOCUS_PAYLOAD_MISMATCH point=%s fast=%d shapely=%d distance=%.4f tag=%s" % [
						points[i], fast[i], row[2], row[3], row[6]])
		if float(row[5]) >= 0.2:
			strict_source += 1
			if fast[i] != int(row[4]):
				fast_vs_source += 1
				if fast_vs_source <= 8:
					print("FOCUS_SOURCE_MISMATCH point=%s fast=%d shapely=%d distance=%.4f tag=%s" % [
						points[i], fast[i], row[4], row[5], row[6]])
	print("FOCUS_CACHE points=%d random=%d boundary_edges=%d edge_sides=%d hole_interiors=%d strict_payload=%d strict_source=%d full_scan=%s " % [
		points.size(), fixture.random_points, fixture.boundary_edges, edge_sides, hole_interiors, strict_payload, strict_source, full_scan],
		"index_vs_slow=%d payload_mismatch=%d source_mismatch=%d raw_payload_mismatch=%d raw_vertex_mismatch=%d load_ms=%.3f slow_ms=%.3f fast_ms=%.3f rings=%d" % [
		fast_vs_slow, fast_vs_payload, fast_vs_source, raw_payload_mismatch, raw_vertex_mismatch,
		load_ms, slow_ms, fast_ms, FOCUS._rings.size()])
	var cue_edge := FOCUS.nearest(Vector2(-5602.7, -11125.4), 12.0)
	var cue_outside := Vector2.INF
	for radius in [16.0, 24.0, 32.0]:
		for k in 16:
			var candidate: Vector2 = cue_edge + Vector2.from_angle(TAU * float(k) / 16.0) * radius
			if not FOCUS.contains(candidate):
				cue_outside = candidate
				break
		if cue_outside.is_finite(): break
	var cue_camera := Vector2.INF
	if cue_outside.is_finite():
		var outward := (cue_outside - cue_edge).normalized()
		cue_camera = cue_outside + outward * 6.5 + outward.orthogonal() * 14.0
	print("FOCUS_CUE_VIEW edge=", cue_edge, " outside=", cue_outside, " camera_xz=", cue_camera)
	var passed := fast_vs_slow == 0 and fast_vs_payload == 0 and fast_vs_source == 0 \
		and raw_payload_mismatch == 0 and edge_sides == int(fixture.boundary_edges) * 2 and hole_interiors >= 88 \
		and (not full_scan or fast_ms < slow_ms)
	print("FOCUS_CACHE PASS" if passed else "FOCUS_CACHE FAIL")
	quit(int(not passed))
