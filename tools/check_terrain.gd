# Terrain from res://data/heightmap_4m.*: absolute height (y + ground_m) at the Liberty Bridge, Main St
# and the Paris Mountain summit within 10 m of the tools/bwg values; Terrain3D's own height and a
# physics ray agree with the sampler; the chunked fallback terrain collides at the same heights.
# Terrain3D regions stream around its proxy camera (terrain.gd radius), so each probe moves it there first.
# Run: godot --headless --path game -s ../tools/check_terrain.gd
extends SceneTree

# Godot XZ from data/geo/frame.json's TM (pyproj) for the lat/lon tools/bwg reported.
const PROBES = {"liberty_bridge": [Vector2(0, 0), 275.5], "main_st": [Vector2(213.1, -593.5), 295.7],
	"paris_mountain_summit": [Vector2(-929.1, -10677.9), 623.0]}

func _initialize():
	var bad := 0
	for t3d in [true, false]:
		var t0 := Time.get_ticks_msec()
		var tr: Node3D = load("res://world/terrain.gd").new()
		tr.use_terrain3d = t3d and ClassDB.class_exists("Terrain3D")
		root.add_child(tr)
		await process_frame
		var ms := Time.get_ticks_msec() - t0
		var ground: float = tr.meta.ground_m
		print("%s: %dx%d px %.0f m, load+build %d ms, synthetic=%s ground_m=%.1f" % ["Terrain3D" if tr.t3d else "fallback chunks",
			tr.meta.cols, tr.meta.rows, tr.px, ms, tr.meta.get("synthetic", false), ground])
		bad += int(t3d and ClassDB.class_exists("Terrain3D") and tr.t3d == null)
		for k in PROBES:
			var xz: Vector2 = PROBES[k][0]
			var h: float = tr.height(xz.x, xz.y)
			if k == "paris_mountain_summit":  # the pixel is approximate: highest sample within 20 m
				for dx in range(-20, 21, 4):
					for dz in range(-20, 21, 4):
						h = maxf(h, tr.height(xz.x + dx, xz.y + dz))
			if tr.cam:
				tr.cam.global_position = Vector3(xz.x, h, xz.y)
			for i in 3: await physics_frame
			var hit = root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xz.x, 2000, xz.y), Vector3(xz.x, -2000, xz.y)))
			var ray: float = hit.position.y if hit else INF
			var h0: float = tr.height(xz.x, xz.y)
			var t3h: float = tr.t3d.data.get_height(Vector3(xz.x, 0, xz.y)) if tr.t3d else h0
			print("  %-22s y=%7.2f abs=%6.1f m (want %.1f) terrain3d=%s ray=%.2f" % [k, h, h + ground, PROBES[k][1], "%.2f" % t3h if tr.t3d else "-", ray])
			bad += int(absf(h + ground - PROBES[k][1]) > 10.0 or absf(ray - h0) > 0.5 or absf(t3h - h0) > 0.05)
		if tr.t3d:  # splat (tools/osm control_map): lawn on Main St, forest floor on Paris Mountain, gravel on a Reedy bank
			var ids := []
			for v in SPLAT:  # regions stream around the proxy camera
				tr.cam.global_position = Vector3(v.x, 0, v.y)
				await physics_frame
				ids.append(tr.t3d.data.get_control_base_id(Vector3(v.x, 0, v.y)))
			var names: Array = range(tr.t3d.assets.get_texture_count()).map(func(i): return tr.t3d.assets.get_texture(i).name)
			var mips: bool = tr.t3d.assets.get_texture(1).albedo_texture.get_image().has_mipmaps()
			print("  textures=%d %s painted mips=%s splat base ids main st/paris mtn/reedy bank=%s (want %s)" % [names.size(), names, mips, ids, SPLAT_WANT])
			bad += int(names.size() != 6 or ids != SPLAT_WANT or not mips)
			# A hole registered while its region is unloaded must cut the collider when the region returns.
			# This also exercises the former _cut() attempt to write a removed Terrain3D region.
			tr.cam.global_position = Vector3(PROBES.paris_mountain_summit[0].x, 0, PROBES.paris_mountain_summit[0].y)
			tr.stream(PROBES.paris_mountain_summit[0])
			tr.hole(Transform3D.IDENTITY, Vector2(8, 8))
			tr.cam.global_position = Vector3.ZERO
			tr.stream(Vector2.ZERO)
			for frame in 4: await physics_frame
			var hole_hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(0, 20, 0), Vector3(0, -20, 0)))
			var cut: bool = tr.t3d.data.get_control_hole(Vector3.ZERO)
			print("  streamed hole at origin: loaded=%s control_hole=%s ray=%s" % [tr.t3d.data.has_regionp(Vector3.ZERO), cut, hole_hit.get("position", null)])
			bad += int(not tr.t3d.data.has_regionp(Vector3.ZERO) or not cut or not hole_hit.is_empty())
		tr.queue_free()  # b36: free() hit "locked object" (this coroutine resumes from a signal the terrain is in)
		await process_frame
		await process_frame
	bad += _channel_and_canopy()
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)

const SPLAT = [Vector2(213, -593), Vector2(-500, -9800), Vector2(-1324, -696)]
const SPLAT_WANT = [0, 1, 5]

# The Reedy sits in a carved channel (tools/osm river_carve): at river vertices 100..400 m from the falls the ground
# on the line is >= 1.2 m under the ground 25 m to either side; the canopy raster (NLCD TCC + OSM woods) says Paris
# Mountain is forest (mean >= 60 % within 1.5 km of the summit) and the Furman trail corridor is tree-lined (>= 30 %).
func _channel_and_canopy() -> int:
	var bad := 0
	var tr: Node3D = load("res://world/terrain.gd").new()
	tr.server = true
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var depths := []
	for line in wj.river:
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			if a.length() < 100 or a.length() > 400 or a.distance_to(b) < 1:
				continue
			var n := (b - a).normalized().orthogonal()
			var side := minf(tr.height(a.x + n.x * 25, a.y + n.y * 25), tr.height(a.x - n.x * 25, a.y - n.y * 25))
			depths.append(side - tr.height(a.x, a.y))
	depths.sort()
	var med: float = depths[depths.size() / 2] if depths else 0.0
	print("reedy channel 100..400 m from the falls: %d vertices, bank-over-water median %.2f m, min %.2f m (want median >= 1.2)" % [depths.size(), med, depths[0] if depths else 0.0])
	bad += int(depths.size() < 5 or med < 1.2)
	var c: Dictionary = wj.get("canopy", {})
	if c.is_empty() or not FileAccess.file_exists(c.file):
		print("canopy raster missing")
		tr.free()
		return bad + 1
	var raw := FileAccess.get_file_as_bytes(c.file).decompress(int(c.bytes), FileAccess.COMPRESSION_DEFLATE)
	var im := Image.create_from_data(int(c.cols), int(c.rows), false, Image.FORMAT_RG8, raw)
	var mean := func(p: Vector2, r: float) -> float:
		var s := 0.0
		var k := 0
		for dx in range(-r, r + 1, 50):
			for dz in range(-r, r + 1, 50):
				if Vector2(dx, dz).length() > r:
					continue
				var q := Vector2i(((p + Vector2(dx, dz) - Vector2(c.top_left_x_m, c.top_left_z_m)) / c.px_m).floor())
				s += im.get_pixelv(q).r * 255.0
				k += 1
		return s / k
	var pm: float = mean.call(Vector2(-929, -10678), 1500.0)
	var fu := 0.0
	var nf := 0
	for line in wj.trail:  # SRT within 1 km of Furman's bell tower, 30 m either side
		for q in line:
			var v := Vector2(q[0], q[1])
			if v.distance_to(Vector2(-3549.7, -9138.7)) < 1000:
				fu += mean.call(v, 30.0)
				nf += 1
	fu /= maxf(nf, 1)
	print("canopy %dx%d @ %.0f m: Paris Mountain mean %.0f %% (want >= 60), Furman trail corridor %.0f %% over %d vertices (want >= 30)" % [c.cols, c.rows, c.px_m, pm, fu, nf])
	bad += int(pm < 60 or fu < 30 or nf == 0)
	tr.free()
	return bad
