extends SceneTree
## Verification check for Greenlink citywide bus stops (kit, data integrity,
## restraint, hand-built exclusions, boarding clearance, and quality sync).
## Run: unset TMUX TMUX_PANE && tools/run_check.sh check_greenlink_stops

const STOPS = preload("res://content/greenlink_stops.gd")
const KIT = preload("res://content/greenlink_stop_kit.gd")

var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("GREENLINK FAIL: ", msg)

func run() -> void:
	var t0 := Time.get_ticks_usec()
	var k := KIT.kit()
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("GREENLINK kit built in %.2f ms" % build_ms)
	check(build_ms < 500.0, "kit procedural build stays fast (%.2f ms)" % build_ms)

	for mesh_name in ["post", "trolley_post", "shelter_opaque", "shelter_glass", "bench", "solstop", "bin_30", "bin_10", "pad"]:
		var m: ArrayMesh = k.get(mesh_name)
		check(m is ArrayMesh and m.get_surface_count() > 0, "kit mesh exists: " + mesh_name)
		if m:
			var aabb := m.get_aabb()
			check(aabb.size.length() > 0.1 and aabb.size.length() < 8.0, "mesh bounds sane: %s %s" % [mesh_name, aabb.size])

	# Verify data coverage against places.json & street_access.json
	var data := STOPS.data()
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	var access: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/street_access.json"))
	var stops_map: Dictionary = data.get("stops", {})
	var route_colors: Dictionary = data.get("route_colors", {})

	check(route_colors.size() >= 15, "route colors defined for all Greenlink routes (%d)" % route_colors.size())

	var unique_keys := {}
	for r in places.routes:
		check(route_colors.has(r.id), "route color present for " + str(r.id))
		for i in r.stops.size():
			var key := "%s_%d" % [r.id, i]
			var row: Array = access.stops.get(key, [])
			if row.size() == 1:
				continue
			unique_keys[key] = row

	check(unique_keys.size() == 410, "410 unique physical stops in street_access (%d)" % unique_keys.size())
	check(stops_map.size() == unique_keys.size(), "greenlink_stops.json covers all %d unique stops (%d)" % [unique_keys.size(), stops_map.size()])

	var counts := {"shelter": 0, "bench": 0, "solstop": 0, "basic": 0, "trolley": 0}
	var built_nodes: Array[Node3D] = []
	var container := Node3D.new()
	root.add_child(container)

	for key in unique_keys:
		var row: Array = unique_keys[key]
		var rec: Dictionary = stops_map.get(key, {})
		check(not rec.is_empty(), "metadata present for " + key)
		var tier := str(rec.get("tier", ""))
		check(counts.has(tier), "valid tier '%s' at %s" % [tier, key])
		counts[tier] += 1

		var routes: Array = row[3]
		var x := float(row[0])
		var z := float(row[1])
		# Hand-built downtown & Route 910 must never receive bulky shelters/benches/solstops
		var in_downtown := (-450.0 <= x and x <= 350.0 and -950.0 <= z and z <= 250.0)
		if "910" in routes or in_downtown:
			check(tier in ["basic", "trolley"], "no bulky furniture in hand-built downtown/trolley at %s (got %s)" % [key, tier])

		# Check stop_id present
		check(not str(rec.get("id", "")).is_empty(), "GTFS stop_id present at " + key)

		# Verify furniture offset keeps boarding strip unobstructed
		if tier in ["shelter", "bench", "solstop"]:
			var slot = rec.get("slot", null)
			check(slot is Array and slot.size() == 2, "audited slot present for %s (%s)" % [key, tier])
			if slot is Array and slot.size() == 2:
				check(absf(float(slot[0])) >= 1.0, "furniture laterally clear of sign at %s (dx=%.2f)" % [key, float(slot[0])])
				check(float(slot[1]) >= 0.60, "furniture set back behind curb at %s (dz=%.2f)" % [key, float(slot[1])])

		# Instantiate all stops to verify child contracts and zero script errors
		var parts := String(key).split("_")
		var sign := STOPS.build_stop(null, parts[0], int(parts[1]), Vector3(x, 0.0, z), Vector2(0.0, -1.0), routes)
		container.add_child(sign)
		built_nodes.append(sign)

		# Exact check_lunch_stops.gd contract
		check(sign.name == "BusStop_" + key, "exact BusStop node name " + key)
		check(sign.get_child_count() >= 3, "at least 3 children on " + key)
		check(sign.get_child(0) is MeshInstance3D, "child 0 is post mesh on " + key)
		check(sign.get_child(1) is Label3D and sign.get_child(2) is Label3D, "child 1 & 2 are route Label3Ds on " + key)
		var l1 := (sign.get_child(1) as Label3D).text.split("\n")
		var l2 := (sign.get_child(2) as Label3D).text.split("\n")
		for rid in routes:
			check(rid in l1 and rid in l2, "both route labels list %s at %s" % [rid, key])

		if tier != "trolley":
			check(sign.get_node_or_null("RouteColors") != null, "route color bar present at " + key)
			check(sign.get_node_or_null("StopId_F") != null, "ADA Stop ID plaque label present at " + key)
		if tier in ["shelter", "bench", "solstop"]:
			check(sign.get_node_or_null("Furniture_" + tier) != null, "furniture node built at %s (%s)" % [key, tier])

	# Restraint: verified shelters & benches only — never invent a shelter at every stop
	check(counts.shelter >= 15 and counts.shelter <= 40, "verified shelter restraint (%d shelters)" % counts.shelter)
	check(counts.bench >= 5 and counts.bench <= 30, "verified bench restraint (%d benches)" % counts.bench)
	check(counts.solstop >= 4 and counts.solstop <= 20, "verified SolStop restraint (%d solstops)" % counts.solstop)
	check(counts.basic > 300, "majority of stops remain clean Basic stops (%d)" % counts.basic)

	# Verify quality tier switching updates visibility ranges cleanly
	for qtier in ["Basic", "Low", "High"]:
		var r := STOPS.apply_quality(built_nodes, qtier)
		var expected_parts := 75.0 if qtier == "Basic" else 120.0 if qtier == "Low" else 0.0
		check(is_equal_approx(float(r.parts_range), expected_parts), "quality %s parts range %.0f" % [qtier, expected_parts])
		var sample_shelter := container.get_node_or_null("BusStop_501_41")
		check(sample_shelter != null, "Greenville Tech shelter stop exists")
		if sample_shelter:
			var post_m := sample_shelter.get_child(0) as MeshInstance3D
			var route_l := sample_shelter.get_child(1) as Label3D
			var id_l := sample_shelter.get_node("StopId_F") as Label3D
			check(is_equal_approx(post_m.visibility_range_end, expected_parts), "post respects quality " + qtier)
			check(id_l.visibility_range_end > 0.0 and id_l.visibility_range_end <= 40.0, "detail stop-ID label capped at " + qtier)
			check(is_equal_approx(route_l.visibility_range_end, float(r.text_range)), "route label respects quality " + qtier)

	print("GREENLINK summary counts=%s checks=%d failures=%d" % [counts, checks, failures])
	container.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
