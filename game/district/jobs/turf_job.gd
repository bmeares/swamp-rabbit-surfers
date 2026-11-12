extends "res://district/jobs/job.gd"
# ACT 4a · Roll out the lawns. Ride (or walk) over the Open Park's outlined lawns: the turf unrolls behind you in
# strips, cell by cell. Once most of a lawn is down the rest rolls out on its own and the finished lawn grows in.
var lawns: Array = []          # [{l, cells, covered: {i: true}, mm, poly}]
var roller: Node3D
var _grass_t := 0.0

func begin():
	if not saved.get("cov") is Dictionary: saved.cov = {}
	for l in district.data.park.lawns:
		if state.done.has(l.id): continue
		var poly: PackedVector2Array = district.lawn_poly(l)
		var cells := RULES.lawn_cells(poly)
		var covered := {}
		for i in saved.cov.get(l.id, []): covered[int(i)] = true
		var mm: MultiMeshInstance3D = PROPS.turf(cells.size()); root.add_child(mm)
		var pts: Array = []
		for q in poly: pts.append(uv(q))
		root.add_child(PROPS.ribbon(pts, .9, PROPS.GOLD, Callable(district, "gy"), .3, true))
		var entry := {"l": l, "cells": cells, "covered": {}, "mm": mm, "poly": poly}
		lawns.append(entry)
		for i in covered: _show_cell(entry, int(i))
	roller = PROPS.roller(); root.add_child(roller)
	finale.crew_watch(uv(Vector2(86, 98)), uv(Vector2(86, 118)))
	say("Tina", "Ride over the outlines: the turf rolls out behind you.", 4.0)

func _show_cell(entry: Dictionary, i: int):
	if entry.covered.has(i): return
	entry.covered[i] = true
	var mm: MultiMesh = entry.mm.multimesh
	var n: int = mm.visible_instance_count
	var at: Vector2 = uv(entry.cells[i])
	var xf := Transform3D(district.frame.basis, ground(at) + Vector3.UP * .16)
	mm.set_instance_transform(n, xf)
	mm.visible_instance_count = n + 1

func tick(dt: float):
	clock(dt)
	var here := rider_xz()
	var local: Vector2 = district.to_local_uv(here)
	var v: Vector3 = rider().velocity
	var dir := Vector2(v.x, v.z)
	roller.visible = on_ground_ride()
	if dir.length() > .5:
		roller.global_position = ground(here - dir.normalized() * 1.6)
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
		if RULES.coverage(entry.cells, entry.covered) >= RULES.COVER_NEED: _lawn_done(entry)
	if lawns.is_empty():
		done({"stars": 3 if float(saved.seconds) < 70.0 else (2 if float(saved.seconds) < 120.0 else 1)})

func _lawn_done(entry: Dictionary):
	lawns.erase(entry)
	var l: Dictionary = entry.l
	state.done[l.id] = true
	saved.cov.erase(l.id)
	entry.mm.queue_free()
	var n: Node3D = district.view.lawn_node(l)
	district.view.add_child(n); district.view.items[str(l.id)] = n
	n.scale = Vector3(1, 1, .02)
	n.create_tween().tween_property(n, "scale", Vector3.ONE, .8).set_trans(Tween.TRANS_SINE)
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
	if lawns.is_empty(): return "Lawns %d/%d" % [total, total]
	var here: Vector2 = district.to_local_uv(rider_xz())
	var best: Dictionary = lawns[0]
	for entry in lawns:
		if district.lawn_centre(entry.l).distance_to(here) < district.lawn_centre(best.l).distance_to(here): best = entry
	var share := RULES.coverage(best.cells, best.covered) / RULES.COVER_NEED
	return "Lawn %d/%d · %d%%" % [total - lawns.size() + 1, total, mini(99, roundi(share * 100.0))]
