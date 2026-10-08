extends SceneTree
# b41 TRAIL3 probe (read-only, headless): the Paperclip deck (paperclip.gd) and the Hampton water tower.
#   godot --headless --path game -s res://../tools/probe_b41_trail3.gd [-- --every=4] [-- --ride]
# Prints the deck's stats, then along the deck every --every m: station, bed, ground_y(under), the collider straight down
# (should be the deck at the bed), the terrain at the centre and both edges (must be under the bed), fences / walls a
# rider-height box meets. --ride: drives the real player along the deck at 7 m/s (bike) and reports height jumps.
var host: Node
var w: Node
func _initialize(): call_deferred("run")

func arg(name: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name): return a.get_slice("=", 1)
	return fallback

func run():
	var every := float(arg("every", "4"))
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	w = host.get_node("World")
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	print("T3STATS paperclip=%s hampton=%s srt_level=%s" % [str(w.stats.get("paperclip")), str(w.stats.get("hampton_water_tower")), str(w.stats.get("srt_level"))])
	for a in OS.get_cmdline_user_args():  # --grid=x,z;x,z: terrain.height (incl. foundation patches) / the raster alone, 2 m grid
		if a.begins_with("--grid="):
			for t3 in a.trim_prefix("--grid=").split(";"):
				var v := t3.split(",")
				var g := Vector2(float(v[0]), float(v[1]))
				print("T3GRID at %s (rows z -6..6, cols x -6..6) terrain.height | _grid_height" % str(g))
				for dz in range(-6, 7, 2):
					var r1 := []
					var r2 := []
					for dx in range(-6, 7, 2):
						r1.append("%6.2f" % w.terrain.height(g.x + dx, g.y + dz))
						r2.append("%6.2f" % w.terrain._grid_height(g.x + dx, g.y + dz))
					print("T3GRID %s | %s" % [" ".join(r1), " ".join(r2)])
	if "--tower" in OS.get_cmdline_user_args():
		await _tower()
	var pc = w.paperclip
	if pc == null:
		print("T3 no paperclip")
		quit(1)
		return
	var me: Node3D = host.me()
	var c: Vector2 = pc.rect.get_center()
	await host.teleport(host.ground(c), false)
	me.set_physics_process(false)
	w.stream_focus = c
	var tw := Time.get_ticks_msec() + 20000
	for i in 5: await physics_frame
	while w.ring_progress(c, 180.0, true) < 1.0 and Time.get_ticks_msec() < tw: await process_frame
	for i in 5: await physics_frame
	var space := root.get_world_3d().direct_space_state
	var bad := 0
	var next := 0.0
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 1.4, 0.4)
	var bq := PhysicsShapeQueryParameters3D.new()
	bq.shape = box
	bq.exclude = [me.get_rid()]
	for k in pc.pts.size():
		if pc.ss[k] < next and k != pc.pts.size() - 1: continue
		next = pc.ss[k] + every
		var p: Vector2 = pc.pts[k]
		var off: Vector2 = pc.offs[k]
		var bed: float = pc.ys[k]
		var g: float = w.ground_y(p, true)
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, bed + 2.0, p.y), Vector3(p.x, bed - 3.0, p.y))
		q.exclude = [me.get_rid()]
		var hit := space.intersect_ray(q)
		var hy: float = hit.position.y if hit else NAN
		var hn: String = str(hit.collider.name) if hit else "-"
		var tc: float = w.terrain.height(p.x, p.y)
		var tl: float = w.terrain.height(p.x + off.x * 2.25, p.y + off.y * 2.25)
		var tr: float = w.terrain.height(p.x - off.x * 2.25, p.y - off.y * 2.25)
		var dir: Vector2 = (pc.pts[mini(k + 1, pc.pts.size() - 1)] - pc.pts[maxi(k - 1, 0)]).normalized()
		bq.transform = Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y), Vector3.UP), Vector3(p.x, bed + 0.2 + 1.15, p.y))
		var blk := []
		for h in space.intersect_shape(bq, 4):
			blk.append(str(h.collider.name))
		var flag := ""
		if is_nan(hy) or absf(hy - bed) > 0.05: flag += " COLLIDER"
		if absf(g - (bed + 0.2)) > 0.05: flag += " GROUND_Y"
		if maxf(tc, maxf(tl, tr)) > bed + 0.01 and pc._end_w(k) > 0.5: flag += " TERRAIN_UP"
		if not blk.is_empty(): flag += " BLOCK"
		if flag != "": bad += 1
		print("T3 s=%.1f p=(%.1f,%.1f) bed=%.2f ground_y=%.2f hit=%.2f %s terrain c/l/r=%.2f/%.2f/%.2f block=%s%s" % [pc.ss[k], p.x, p.y, bed, g, hy, hn, tc, tl, tr, str(blk), flag])
	if "--ride" in OS.get_cmdline_user_args():
		await _ride(pc, me)
	print("T3 DONE bad=%d" % bad)
	quit(0)

# The real player body on the deck: forward held (Input), steered each frame toward the centre line 3 m ahead, for bike,
# skates and walk; the body's height against the bed, its biggest one-frame height change and how far it got.
func _ride(pc, me: Node3D) -> void:
	me.set_physics_process(true)
	for mode in ["bike", "skates", "walk"]:
		me.mode = mode
		await host.teleport(Vector3(pc.pts[2].x, pc.ys[2] + 0.3, pc.pts[2].y), true)
		for i in 30: await physics_frame
		Input.action_press("move_forward")
		var k := 2
		var t_end := Time.get_ticks_msec() + 150000
		var worst := 0.0
		var worst_s := 0.0
		var jump := 0.0
		var jump_s := 0.0
		var off := 0.0
		var prev_y: float = me.global_position.y
		var prev_bed := NAN
		while k < pc.pts.size() - 3 and Time.get_ticks_msec() < t_end:
			var ahead := k
			while ahead < pc.pts.size() - 1 and pc.ss[ahead] - pc.ss[k] < 3.0: ahead += 1
			var pos := Vector2(me.global_position.x, me.global_position.z)
			var d: Vector2 = pc.pts[ahead] - pos
			me.rotation.y = atan2(-d.x, -d.y)
			await physics_frame
			pos = Vector2(me.global_position.x, me.global_position.z)
			while k < pc.pts.size() - 1 and pos.distance_to(pc.pts[k + 1]) < pos.distance_to(pc.pts[k]) + 0.01: k += 1
			var bed: float = pc.bed(pos)
			var y: float = me.global_position.y
			if not is_nan(bed):
				if absf(y - bed) > absf(worst): worst = y - bed; worst_s = pc.ss[k]
				if not is_nan(prev_bed) and absf((y - prev_y) - (bed - prev_bed)) > absf(jump): jump = (y - prev_y) - (bed - prev_bed); jump_s = pc.ss[k]
			prev_bed = bed
			prev_y = y
			off = maxf(off, pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, pc.pts[k], pc.pts[mini(k + 1, pc.pts.size() - 1)])))
		Input.action_release("move_forward")
		print("T3RIDE %s reached s=%.1f of %.1f; worst body-bed %+.2f m at s=%.1f; worst one-frame height jump vs the bed %+.3f m at s=%.1f; max off-centre %.2f m" % [
			mode, pc.ss[k], pc.ss[pc.ss.size() - 1], worst, worst_s, jump, jump_s, off])
	me.set_physics_process(false)

# Hampton Station's water tower: where its mesh and feet colliders stand, the ground under them, the trail nearby.
func _tower() -> void:
	var real: Vector2 = w.HAMPTON_TOWER_REAL
	await host.teleport(host.ground(real + Vector2(-20, 0)), false)
	host.me().set_physics_process(false)
	w.stream_focus = real
	var tw := Time.get_ticks_msec() + 30000
	while w.ring_progress(real, 150.0, true) < 1.0 and Time.get_ticks_msec() < tw: await process_frame
	for i in 10: await physics_frame
	print("T3TOWER stats=%s y=%s" % [str(w.stats.get("hampton_water_tower")), str(w.stats.get("hampton_water_tower_y"))])
	var lm: Node = w.landmarks.get("hampton_station")
	if lm == null:
		print("T3TOWER no landmark node")
		return
	var tower := lm.find_child("water_tower", true, false)
	if tower is Node3D:
		var aabb := AABB()
		for m: MeshInstance3D in tower.find_children("*", "MeshInstance3D", true, false) + ([tower] if tower is MeshInstance3D else []):
			var b: AABB = m.global_transform * m.get_aabb()
			aabb = b if aabb.size == Vector3.ZERO else aabb.merge(b)
		print("T3TOWER mesh aabb centre (%.1f, %.1f, %.1f) size %s; ground at centre %.2f" % [aabb.get_center().x, aabb.position.y, aabb.get_center().z, str(aabb.size), w.terrain.height(aabb.get_center().x, aabb.get_center().z)])
	else:
		print("T3TOWER tower node missing")
	for b: Node in lm.find_children("tower_foot*", "", true, false):
		if b is Node3D:
			var g: Vector3 = (b as Node3D).global_position
			var shapes := b.find_children("*", "CollisionShape3D", true, false)
			var cpos := Vector3.ZERO
			for c: CollisionShape3D in shapes:
				var sh = c.shape
				cpos = c.global_position if not sh is ConcavePolygonShape3D else c.global_transform * ((sh.get_faces()[0] + sh.get_faces()[1] + sh.get_faces()[2]) / 3.0)
			print("T3TOWER %s (%s) at (%.1f, %.1f, %.1f) shape ~(%.1f, %.1f, %.1f) ground %.2f" % [b.name, b.get_class(), g.x, g.y, g.z, cpos.x, cpos.y, cpos.z, w.terrain.height(cpos.x, cpos.z)])
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var gp := m.global_position
		if not m.is_visible_in_tree() or Vector2(gp.x, gp.z).distance_to(real) > 600.0: continue
		var bb: AABB = m.global_transform * m.get_aabb()
		if bb.size.y > 20.0 and bb.size.x < 20.0 and bb.size.z < 20.0:
			print("T3TALL %s at (%.1f, %.1f, %.1f) size %s" % [str(m.get_path()), bb.get_center().x, bb.position.y, bb.get_center().z, str(bb.size)])
	var space := root.get_world_3d().direct_space_state
	for off in [Vector2(4, 4), Vector2(4, -4), Vector2(-4, 4), Vector2(-4, -4)]:
		var q: Vector2 = real + off
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, 60, q.y), Vector3(q.x, -60, q.y)))
		print("T3TOWER ray at (%.1f, %.1f): %s y=%.2f" % [q.x, q.y, str(hit.collider.name) if hit else "-", hit.position.y if hit else NAN])
