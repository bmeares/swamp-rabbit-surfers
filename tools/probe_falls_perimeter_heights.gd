extends "res://../tools/check_b28_corners.gd"
# What stands how high along the rim of the falls' model, every 4 m, just inside and just outside: the model's ground, the game's
# ground, what falls_y and ground_y say there and what a ray meets. A table to look at when check_b28_corners.gd complains.
#   tools/run_check.sh probe_falls_perimeter_heights -- --out=PATH.json

func tag() -> String: return "FALLS_PERIMETER_PROBE"

func run():
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): path = arg.trim_prefix("--out=")
	if path.is_empty():
		push_error("FALLS_PERIMETER_PROBE requires --out=PATH")
		quit(2)
		return
	await stage()
	var rows := []; var deep := 0.0; var where := ""
	for e in outline(4.0):
		for away: float in [-0.5, -0.05, 0.05, 0.5]:
			var l: Vector2 = e[0] + e[1] * away
			var at := at_world(l)
			var hit := down(at + Vector2(0.0013, 0.0017), 14.0, -22.0)
			var own: bool = F.inside(l)
			rows.append({"local_xz": [snappedf(l.x, 0.001), snappedf(l.y, 0.001)], "world_xz": [snappedf(at.x, 0.01), snappedf(at.y, 0.01)], "outside_m": away,
				"model_y": F.ground(l) + oy if own else null, "game_y": w.terrain.height(at.x, at.y), "falls_y": w.falls_y(at) if own else null, "ground_y": w.ground_y(at),
				"ray_y": hit.position.y if hit else null, "ray_owner": str(hit.collider.name) if hit else ""})
			if own and absf(away) < 0.1 and absf(F.ground(l) + oy - w.terrain.height(at.x, at.y)) > deep:
				deep = absf(F.ground(l) + oy - w.terrain.height(at.x, at.y)); where = pt(at)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema": 2, "rows": rows}, "\t") + "\n")
	file.close()
	print("FALLS_PERIMETER_PROBE rows=%d report=%s; the two grounds differ most at %s: %.2f m" % [rows.size(), path, where, deep])
	quit(0)
