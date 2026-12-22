extends "res://../tools/check_reedy.gd"
# falls_y, the height of the falls' own ground, has an answer on the whole closed footprint of the model: inside, on every edge
# and on the corners of each of its boxes. Needs none of the models, 6 s.
#   tools/run_check.sh check_falls_y_closed_rect [-- --out=PATH.json]

func tag() -> String: return "FALLS_Y_CLOSED_RECT"

func run():
	await stage([])
	var misses := []; var n := 0; var by := {}
	for b: Rect2 in F.boxes:
		var spots := {}
		for x in range(int(b.position.x), int(b.end.x) + 1):
			for z in range(int(b.position.y), int(b.end.y) + 1): spots[Vector2(x, z)] = "inside"
		for i in range(0, int(b.size.x * 2) + 1):   # the edges twice as fine
			for z: float in [b.position.y, b.end.y]: spots[Vector2(b.position.x + i * 0.5, z)] = "edge"
		for i in range(0, int(b.size.y * 2) + 1):
			for x: float in [b.position.x, b.end.x]: spots[Vector2(x, b.position.y + i * 0.5)] = "edge"
		for c: Vector2 in [b.position, b.end, Vector2(b.position.x, b.end.y), Vector2(b.end.x, b.position.y)]: spots[c] = "corner"
		for l: Vector2 in spots:
			n += 1
			if is_finite(w.falls_y(at_world(l))): continue
			misses.append({"local_xz": [l.x, l.y], "world_xz": [at_world(l).x, at_world(l).y], "area": spots[l]})
			by[spots[l]] = by.get(spots[l], 0) + 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): FileAccess.open(arg.trim_prefix("--out="), FileAccess.WRITE).store_string(JSON.stringify({"schema": 2, "samples": n, "nonfinite": misses.size(), "nonfinite_by_area": by, "misses": misses}) + "\n")
	check(n > 11000 and misses.is_empty(), "falls_y knows every place of the model's %d boxes, edges and corners too: %d of %d without an answer %s" % [F.boxes.size(), misses.size(), n, by])
	done()
