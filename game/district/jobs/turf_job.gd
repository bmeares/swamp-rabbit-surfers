extends "res://district/jobs/job.gd"
# ACT 4a · Roll out the lawns. Ride (or walk) over the Open Park's outlined lawns: the turf unrolls behind you in
# strips, cell by cell. Once most of a lawn is down the rest rolls out on its own and the finished lawn grows in.
# b95 (Bennett: "turf ... clips through ground"): each cell is draped on the ground as drawn (the terrain's 4 m quads
# and slopes, and the site's torn-up dirt and tyre tracks over them, district_view.park_ground) at the finished lawn's
# height, not a flat 4 m tile at its centre's terrain height + 0.16 m, which sank under the dirt on the park's slopes
# and cut through it elsewhere. A vertex every 1 m takes the highest of the ground sampled every 0.5 m round it, so a
# sharp fold between vertices (an old foundation's edge under the dirt) stays under the turf too.
const SUB := 4                 # quads along a cell's side (1 m)
var lawns: Array = []          # [{l, cells, covered: {i: true}, mi, verts, idx, dirty, poly}]
var _h := {}                   # Vector2i(local half-metres) -> turf_y there (shared by neighbouring cells)
var roller: Node3D
var _grass_t := 0.0
var _grass: Material

func begin():
	if not saved.get("cov") is Dictionary: saved.cov = {}
	_grass = district.view.grass_mat() if district.view else StandardMaterial3D.new()
	for l in district.data.park.lawns:
		if state.done.has(l.id): continue
		var poly: PackedVector2Array = district.lawn_poly(l)
		var cells := RULES.lawn_cells(poly)
		var covered := {}
		for i in saved.cov.get(l.id, []): covered[int(i)] = true
		var mi := MeshInstance3D.new(); mi.name = "turf_" + str(l.id); root.add_child(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.visibility_range_end = 600.0
		var pts: Array = []
		for q in poly: pts.append(uv(q))
		var border := PROPS.ribbon(pts, .9, PROPS.GOLD, district.view.park_drape(.30), 0.0, true)
		root.add_child(border)
		var entry := {"l": l, "border": border, "cells": cells, "covered": {}, "mi": mi, "verts": PackedVector3Array(), "idx": PackedInt32Array(), "dirty": false, "poly": poly}
		lawns.append(entry)
		for i in covered: _show_cell(entry, int(i))
		flush(entry)
	roller = PROPS.roller(); root.add_child(roller)
	finale.crew_watch(uv(Vector2(86, 98)), uv(Vector2(86, 118)))
	say("Tina", "Ride over the outlines: the turf rolls out behind you.", 4.0)

# One cell of turf: a (SUB+1)^2 grid over the cell (neighbours share their edge vertices exactly), each vertex on the
# ground as drawn round it (_vertex_y). Appended to the lawn's arrays; flush() rebuilds its mesh once per tick.
func _show_cell(entry: Dictionary, i: int):
	if entry.covered.has(i): return
	entry.covered[i] = true
	var c: Vector2 = entry.cells[i]
	var h := RULES.CELL * .5
	var verts: PackedVector3Array = entry.verts
	var base := verts.size()
	for a in SUB + 1:
		for b in SUB + 1:
			var local := c + Vector2(-h + 2.0 * h * a / SUB, -h + 2.0 * h * b / SUB)
			var w: Vector2 = uv(local)
			verts.append(Vector3(w.x, _vertex_y(local), w.y))
	var idx: PackedInt32Array = entry.idx
	for a in SUB:
		for b in SUB:
			var k := base + a * (SUB + 1) + b
			idx.append_array([k, k + SUB + 1, k + 1, k + 1, k + SUB + 1, k + SUB + 2])  # front faces up (lit from above)
	entry.verts = verts; entry.idx = idx
	entry.dirty = true

func turf_y(w: Vector2) -> float:
	return district.view.park_ground(w, district.view.LAWN_LIFT) if district.view else gy(w) + .11

func _vertex_y(local: Vector2) -> float:
	var k := Vector2i(roundi(local.x * 2.0), roundi(local.y * 2.0))
	var y := -INF
	for du in range(-1, 2):
		for dv in range(-1, 2):
			var q := k + Vector2i(du, dv)
			if not _h.has(q): _h[q] = turf_y(uv(Vector2(q) * .5))
			y = maxf(y, _h[q])
	return y

func flush(entry: Dictionary):
	if not entry.dirty or not is_instance_valid(entry.mi): return
	entry.dirty = false
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = entry.verts
	var normals := PackedVector3Array(); normals.resize(entry.verts.size()); normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = entry.idx
	var mesh := ArrayMesh.new()
	if not entry.idx.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _grass)
	entry.mi.mesh = mesh

func tick(dt: float):
	clock(dt)
	var here := rider_xz()
	var local: Vector2 = district.to_local_uv(here)
	var v: Vector3 = rider().velocity
	var dir := Vector2(v.x, v.z)
	roller.visible = on_ground_ride()
	if dir.length() > .5:
		var at := here + dir.normalized() * 2.5       # pushed along ahead of the rider: behind, it filled the lens
		roller.global_position = Vector3(at.x, turf_y(at), at.y)
		roller.rotation.y = atan2(dir.x, dir.y)
	if not on_ground_ride(): return
	for entry in lawns.duplicate():
		var near := Geometry2D.is_point_in_polygon(local, entry.poly)
		if not near:
			near = Array(entry.poly).any(func(q): return (q as Vector2).distance_to(local) < RULES.ROLL_R * 2.0)
		if not near: continue
		var fresh := RULES.roll(entry.cells, entry.covered.duplicate(), local)
		for i in fresh: _show_cell(entry, int(i))
		if not fresh.is_empty():
			saved.cov[entry.l.id] = entry.covered.keys()
			_grass_t -= dt
			if _grass_t <= 0.0:
				_grass_t = .25
				sound("step_grass_%d" % (1 + randi() % 4), rider().global_position, -8.0)
		flush(entry)
		if RULES.coverage(entry.cells, entry.covered) >= RULES.COVER_NEED: _lawn_done(entry)
	if lawns.is_empty():
		done({"stars": 3 if float(saved.seconds) < 70.0 else (2 if float(saved.seconds) < 120.0 else 1)})

func _lawn_done(entry: Dictionary):
	lawns.erase(entry)
	var l: Dictionary = entry.l
	state.done[l.id] = true
	saved.cov.erase(l.id)
	entry.mi.queue_free()
	entry.border.queue_free()
	var n: Node3D = district.view.lawn_node(l)
	district.view.add_child(n); district.view.items[str(l.id)] = n
	n.position.y = -.12                             # it settles up out of the earth (its mesh lies in world meters, so never scale it)
	n.create_tween().tween_property(n, "position:y", 0.0, .8).set_trans(Tween.TRANS_SINE)
	if not district.view.items.has("plaza"): district.view._plaza()
	var c: Vector3 = n.get_meta("centre")
	pop(c + Vector3.UP * 4.0, "LAWN DOWN!", PROPS.GREEN, 1.1)
	sound("park_discovered", c, -4.0)
	finale.hud.pulse(PROPS.GREEN)
	finale.cheer()
	commit()

func marks() -> Array:
	if lawns.is_empty(): return []
	var best: Dictionary = lawns[0]
	for entry in lawns:
		if uv(district.lawn_centre(entry.l)).distance_to(rider_xz()) < uv(district.lawn_centre(best.l)).distance_to(rider_xz()): best = entry
	return [mark(uv(district.lawn_centre(best.l)), str(best.l.name).capitalize(), "Ride over it to roll out the turf")]

func instruction() -> String:
	return "Ride the lawns to roll out turf"

func readout() -> String:
	var total: int = district.data.park.lawns.size()
	if lawns.is_empty(): return "Lawns %d of %d" % [total, total]
	var here: Vector2 = district.to_local_uv(rider_xz())
	var best: Dictionary = lawns[0]
	for entry in lawns:
		if district.lawn_centre(entry.l).distance_to(here) < district.lawn_centre(best.l).distance_to(here): best = entry
	var share := RULES.coverage(best.cells, best.covered) / RULES.COVER_NEED
	return "Lawn %d of %d · %d%%" % [total - lawns.size() + 1, total, mini(99, roundi(share * 100.0))]
