extends "res://../tools/check_reedy.gd"
# The three places where people stand and look at the falls: what one sees there first from above is what one stands on. The City's
# map has a stone viewpoint of its own there (Paul B. Ellis, III Overlook), whose ribbon must not float over the park's ground, so
# this one builds the whole city. 60 s.
#   tools/run_check.sh probe_overlook_hole [-- --report=PATH.json]
const SPOTS := {
	"the City's stone viewpoint": [Vector2(-22.6,82.4),Vector2(-18.1,86.3),Vector2(-17.8,82.8),Vector2(-19.9,79.1),Vector2(-22.6,78.1),Vector2(-25.2,78.9),
		Vector2(-27.5,82.8),Vector2(-27.0,84.4),Vector2(-24.1,82.4),Vector2(-21.0,82.7),Vector2(-20.0,85.5),Vector2(-19.6,86.8)],
	"the brick overlook above the falls": [Vector2(-23.1,62.6),Vector2(-22.2,61.4),Vector2(-24.4,62.1),Vector2(-24.3,64.0),Vector2(-22.4,64.1),Vector2(-21.8,62.9)],
	"the round overlook at the bridge": [Vector2(43.4,73.4),Vector2(42.9,76.5),Vector2(43.4,79.6),Vector2(45.1,83.1),Vector2(45.7,69.4),Vector2(48.6,67.3)]}

func tag() -> String: return "OVERLOOK_HOLE"

func run():
	await city(Vector2(0, 74))
	# everything that is drawn over the spots, as a body of its own
	var around := AABB(Vector3(-30, -16, 58), Vector3(82, 26, 32)); var n := 0
	for m: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.is_visible_in_tree() or m.get_class() != "MeshInstance3D" or m.skin != null: continue
		if str(m.name) in ["water", "cascade_sheets", "RiverGarden"] or m.visibility_range_begin > 60.0 or not (m.global_transform * m.get_aabb()).intersects(around): continue
		as_drawn(m, DRAWN); n += 1
	for i in 8: await physics_frame
	var rows := []; var bad := {}
	for place: String in SPOTS:
		bad[place] = []
		for at: Vector2 in SPOTS[place]:
			var top: float = maxf(w.ground_y(at), F.top(w._falls_at(at)) + oy)
			var solid := down(at, top + 5.0, top - 6.0)
			var seen := down(at, top + 5.0, top - 6.0, DRAWN)
			var gap: float = absf(solid.position.y - seen.position.y) if solid and seen else 9.0
			var stone: bool = solid and str(solid.collider.name) == "solids" or seen and str(seen.collider.get_parent().name) == "granite_ledges"
			if gap > (FEET if stone else 0.05): bad[place].append([gap, "%s on %s" % [pt(at), solid.collider.name if solid else "nothing"]])
			rows.append({"place": place, "xz": [at.x, at.y], "ground_y": w.ground_y(at), "solid_y": solid.position.y if solid else null, "solid_owner": str(solid.collider.get_path()) if solid else "",
				"seen_y": seen.position.y if seen else null, "seen_owner": str(seen.collider.get_parent().get_path()) if seen else "", "gap_m": gap})
	for place: String in SPOTS: check(bad[place].is_empty(), "%s: one stands on what one sees at %d of %d points; %s" % [place, SPOTS[place].size() - bad[place].size(), SPOTS[place].size(), worst(bad[place])])
	check(int(w.road_stats.get("city_overlook_replaced", 0)) == 1, "the City's ribbon for the viewpoint is left out: it would float over the bank (%d meshes looked at)" % n)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE).store_string(JSON.stringify({"pass": fails == 0, "samples": rows.size(), "rows": rows}, "\t"))
	done()
