extends SceneTree
# Run with godot --headless --path game -s res://../tools/check_arterial_paint.gd
func _initialize():
	run.call_deferred()

func run():
	var w = load("res://world/world_builder.gd").new()
	w.terrain = load("res://world/terrain.gd").new(true)
	var kind := "roads_primary"
	var p := PackedVector2Array([Vector2(4100,4100),Vector2(4110,4100),Vector2(4120,4100),
		Vector2(4130,4100),Vector2(4140,4100)])
	var ways := []
	# _chain_ways reverses the second way. The third has no reliable survey.
	for i in 4:
		var pts := PackedVector2Array([p[i],p[i+1]])
		if i == 1: pts.reverse()
		ways.append([pts,5.,kind,1.,false,25.,"Fixture"])
		var key: String = "primary|" + w._pg_key(pts[0],pts[1])
		var tags := {key: [2.,3.,null,"shared"][i]}
		w._index_arterial_paint(tags,kind,pts,5.)
		assert(not w._arterial_paint.get(kind,{}).has(w._paint_key(pts[0],pts[1])))
		w._index_arterial_paint(tags,kind,pts,10.)
	var joined: Array = w._chain_ways(ways)
	assert(joined.size()==1 and joined[0][0]==p)
	assert("_arterial_paint" in w._bc_vars())
	var survey: Dictionary = w._bc_dec(bytes_to_var(var_to_bytes(w._bc_enc(w._arterial_paint))))
	w._ribbons(kind,[p],10.,w.Y.roads,w.COL.road)
	var old := emit(w,{})
	var current := emit(w,survey)
	for channel in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_COLOR]:
		assert(current[channel]==old[channel])
	var seen := {}
	for uv in current[Mesh.ARRAY_TEX_UV2]:
		seen[int(uv.x)]=true
	assert(seen.size()==5 and seen.has_all([0,1,6,10,12]),str(seen))
	var file := "user://check_arterial_paint.arr"
	var result := []
	w._cache_write(file,{"arrays":current},result)
	assert(result==[OK])
	var mesh: Mesh = w._cache_read(file)
	assert(mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]==current[Mesh.ARRAY_TEX_UV2])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	if not check_sections(w):
		quit(1)
		return
	w.terrain.free()
	w.free()
	print("Arterial paint chain, fallback, surface geometry and cache round trip passed.")
	quit()

func emit(w, paint: Dictionary) -> Array:
	w._arterial_paint=paint
	w.sts.clear()
	var next: Array = w._ribbon_emit(0,PackedInt32Array([0,0,0,1,0,2,0,3]))
	while not next.is_empty(): next=next[0].call()
	assert(w.sts.size()==1)
	return w.sts.values()[0][0].commit_to_arrays()

# Real cached ways. Check both orientations, each width consumer, and
# matching by whole way rather than widening every road with the name.
func check_sections(w) -> bool:
	const Section = preload("res://world/arterial_section.gd")
	var Traffic = load("res://crowd/traffic.gd")
	var rows: Dictionary = Section.survey().two_way
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var caps: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/path_grade.json")).road_hw
	var streets := []
	var seen := {}
	var codes := {}
	var wade: Dictionary
	for r in raw.roads:
		var pts: PackedVector2Array = w._clean(r.pts)
		var row := Section.find(rows, r, pts)
		if row.is_empty(): continue
		var key: String = w._pg_key(pts[0], pts[-1])
		assert(not caps.has(key) and not r.has("bridge") and not r.has("width_m"))
		assert(not seen.has(key))
		seen[key] = true
		codes[Section.marking(row, false)] = true
		streets.append(r)
		if key == "18671,-22667|19211,-23128":
			wade = r
			assert(row == [3., 4., 0., 23.])
			assert(Section.marking(row, false) == 37 and Section.marking(row, true) == 27)
		if key == "19211,-23128|29729,-31252": assert(row == [3., 3., 0., 19.8])
		if key == "37260,-2782|39775,-9063": assert(row == [3., 3., 1., 20.9])
		if key == "38650,4618|41244,8133": assert(row == [2., 2., 0., 12.6])
	assert(seen.size() == rows.size() and codes.has_all([14, 15, 16, 17, 25, 27, 35, 37]))
	assert(seen.has_all(["18671,-22667|19211,-23128", "19211,-23128|29729,-31252",
		"37260,-2782|39775,-9063", "38650,4618|41244,8133"]))
	var line: PackedVector2Array = w._clean(wade.pts)
	var key := "primary|18671,-22667|19211,-23128"
	for invalid in [[3., 4., 0., 10.], [2., 4., 0., 19.8], [3., 3., 2., 23.], ["3", 4., 0., 23.]]:
		assert(Section.find({key: invalid}, wade, line).is_empty())
	assert(Section.find(rows, wade, line.slice(1)).is_empty())
	var branch := {"class":"residential", "name":"Test", "pts":[wade.pts[0], [1867.1, -2310.]]}
	var approach := {"class":"residential", "name":"Test", "pts":[wade.pts[0], [1847.1, -2310.]]}
	var graph: Dictionary = Traffic.build_road_graph(streets + [branch, approach], Vector3.ZERO, func(_lines): return {})
	assert(graph.roads[-1].stops[0] >= 11.5 + Traffic.CAR_HALF.y)
	assert(graph.roads[-2].stops[0] >= 11.5 + Traffic.CAR_HALF.y)
	var traffic = Traffic.new()
	traffic.roads = graph.roads
	var tapers := {}
	for i in streets.size():
		var row := Section.find(rows, streets[i], graph.roads[i].line.pts)
		var distance: float = graph.roads[i].lane
		var lane_m: float = (row[3] - .6) / (row[0] + row[1] + row[2])
		assert(is_equal_approx(distance, lane_m * (.5 if row[0] == row[1] and row[2] == 0 else 1.)))
		assert(distance > Traffic.CAR_HALF.x and distance + Traffic.CAR_HALF.x < row[3] / 2.)
		var rd: Dictionary = graph.roads[i]
		if rd.has("taper"):
			var car := {"ri":i, "lane":distance}
			assert(is_equal_approx(traffic._lane_at(car,rd.taper), lane_m * .5))
			var point: Vector2 = rd.line.pts[0] if rd.taper == 0. else rd.line.pts[-1]
			var neighbors: Array = graph.adj[Traffic.vkey(point)]
			assert(neighbors.size() == 2)
			for other in neighbors:
				if other[0] == i: continue
				assert(is_equal_approx(graph.roads[other[0]].lane, lane_m * .5))
			tapers[point] = true
	assert(tapers.size() == Section.TAPER_ENDS.size() and tapers.has_all(Section.TAPER_ENDS))
	traffic.free()
	w._road_net({"roads":[wade], "trail":[], "river":[], "signals":[]})
	assert(w._arterial_paint.roads_primary[w._paint_key(line[-1],line[-2])] == 67)
	assert(w._arterial_paint.roads_primary[w._paint_key(line[0],line[1])] == 37)
	assert("_late_segs" in w._bc_vars())
	w._late_segs = w._bc_dec(bytes_to_var(var_to_bytes(w._bc_enc(w._late_segs))))
	var mid := line[0].lerp(line[1], .5)
	var side := (line[1] - line[0]).normalized().orthogonal()
	var inside := mid + 11.4 * side
	var outside := mid + 11.7 * side
	assert(w.in_carriageway(inside) and not w.in_carriageway(outside))
	assert(w._on_late_way(outside) and not w._on_late_way(mid + 14. * side))
	assert(not w.in_carriageway(w._lamp_fix(inside), .29))
	w._pack_grids()
	assert(w.in_carriageway(inside) and not w.in_carriageway(outside))
	print("Surveyed two-way geometry, clearance and traffic passed for ", seen.size(), " sections.")
	return true
