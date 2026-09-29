# Rasterize the pre-fix Geometry2D predicate and the corrected focus predicate.
# This script only loads focus data; it does not construct the game world.
extends SceneTree

const FOCUS = preload("res://world/focus.gd")
const CELL_M := 8.0

func _old_contains(p: Vector2, old_shapes: Array) -> bool:
	for s in old_shapes:
		if not s.bounds.has_point(p):
			continue
		if not Geometry2D.is_point_in_polygon(p, s.outer):
			continue
		var in_hole := false
		for hole in s.holes:
			if Geometry2D.is_point_in_polygon(p, hole):
				in_hole = true
				break
		if not in_hole:
			return true
	return false

func _initialize() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	if output.is_empty():
		print("FOCUS_FLIP FAIL missing --out=PREFIX")
		quit(1)
		return
	FOCUS._load()
	var old_shapes := []
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for s in FOCUS._polygons:
		var outer: PackedVector2Array = FOCUS._rings[s.outer].points
		var bounds := Rect2(outer[0], Vector2.ZERO)
		for p in outer:
			bounds = bounds.expand(p)
			lo = lo.min(p)
			hi = hi.max(p)
		var holes := []
		for hole_id in s.holes:
			holes.append(FOCUS._rings[hole_id].points)
		old_shapes.append({"outer": outer, "holes": holes, "bounds": bounds.grow(0.01)})
	var origin := Vector2(floorf(lo.x / CELL_M) * CELL_M, floorf(lo.y / CELL_M) * CELL_M)
	var width := ceili((hi.x - origin.x) / CELL_M)
	var height := ceili((hi.y - origin.y) / CELL_M)
	var classes := PackedByteArray()
	classes.resize(width * height)
	var old_only := 0
	var new_only := 0
	var both := 0
	var start := Time.get_ticks_msec()
	for y in height:
		var z: float = origin.y + (float(y) + 0.5) * CELL_M
		for x in width:
			var p := Vector2(origin.x + (float(x) + 0.5) * CELL_M, z)
			var old := _old_contains(p, old_shapes)
			var fixed := FOCUS.contains(p)
			var bits := int(old) + 2 * int(fixed)
			classes[y * width + x] = bits
			if bits == 1: old_only += 1
			elif bits == 2: new_only += 1
			elif bits == 3: both += 1
		if y % 256 == 0:
			print("FOCUS_FLIP_PROGRESS row=%d/%d elapsed_s=%.1f" % [y, height, (Time.get_ticks_msec() - start) / 1000.0])
	var file := FileAccess.open(output + ".bin", FileAccess.WRITE)
	file.store_buffer(classes)
	var meta := {"schema": 1, "cell_m": CELL_M, "origin": [origin.x, origin.y],
		"width": width, "height": height, "old_only_cells": old_only,
		"new_only_cells": new_only, "both_cells": both,
		"old_only_m2": old_only * CELL_M * CELL_M,
		"new_only_m2": new_only * CELL_M * CELL_M,
		"elapsed_ms": Time.get_ticks_msec() - start}
	FileAccess.open(output + ".json", FileAccess.WRITE).store_string(JSON.stringify(meta, "\t") + "\n")
	print("FOCUS_FLIP ", JSON.stringify(meta))
	quit()
