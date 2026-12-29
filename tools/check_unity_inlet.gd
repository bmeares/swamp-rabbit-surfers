extends "res://../tools/check_unity_crossings.gd"
# tools/run_check.sh check_unity_inlet
# A bank graded for the SRT used to lift whole sections of the Reedy to
# trail height. Test the drawn ribbon and both splits of the height grid.

func floor_at(p: Vector2, top: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,top,p.y),Vector3(p.x,-5.,p.y))
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else INF

func reach(label: String, start: Vector2, dir: Vector2, length: float, ceiling: float):
	var low := INF
	var high := -INF
	var depth := INF
	var clearance := INF
	var error := 0.
	var gaps := 0
	# At Hudson the worst contact occupies a fraction of a metre on
	# the southwest side. Start the ray below the overhead decks.
	for i in range(roundi(length*20.)+1):
		var centre := start + dir*(i*.05)
		var y: float = city.river_level(centre,dir)+city.Y.river
		low = minf(low,y)
		high = maxf(high,y)
		for lane: float in [-2.,0.,2.]:
			var p := centre + dir.orthogonal()*lane
			clearance = minf(clearance,y-floor_at(p,ceiling))
			if i % 5 != 0: continue
			var drawn := mesh_y(water,p)
			if not is_finite(drawn):
				gaps += 1
				continue
			error = maxf(error,absf(drawn-y))
			depth = minf(depth,drawn-city.terrain.height(p.x,p.y))
	check(gaps == 0 and high-low < .3 and error < .10,
		"%s water range %.3f m, mesh discrepancy %.3f m, %d gaps" % [label,high-low,error,gaps])
	check(depth > .10 and clearance > .05, "%s native depth %.3f m, height-map clearance %.3f m" % [label,depth,clearance])

func run():
	city = load("res://world/world_builder.gd").new()
	city.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	city.terrain = load("res://world/terrain.gd").new(false)
	city.prepare_ground_raster(false)
	var w: Dictionary = city.world_json
	var roads: Array = w.roads.filter(func(r): return r.get("name") in ["Willard Street","South Hudson Street"])
	city._road_net({"roads":roads,"river":w.river,"srt":w.srt,"trail":w.trail,"sidewalks":[]})
	city._find_bridges(w)
	city._ribbons("river",w.river,14.,city.Y.river,city.COL.river,true)
	water = ribbon_faces("river",PackedInt32Array([0,5,0,6,25,4]))
	var stream = load("res://web/web_terrain.gd").new()
	stream.T = city.terrain
	root.add_child(stream)
	for key: Vector2i in [Vector2i(-6,-5),Vector2i(-4,-2)]:
		var chunk := {}
		stream._job(0,key,true,[],chunk)
		stream._apply(0,key,true,chunk)
	var body := StaticBody3D.new()
	stream.add_child(body)
	for cols: Dictionary in city._cols.values():
		for i in cols.shapes.size():
			var shape := CollisionShape3D.new()
			shape.shape = city._cols_shapes[cols.shapes[i]]
			shape.transform = city._col_transform(cols.columns, i)
			body.add_child(shape)
	await physics_frame
	await physics_frame
	var bend: Vector2 = city._v2(w.river[0][6])
	var upstream := bend.direction_to(city._v2(w.river[0][5]))
	reach("Willard upstream",bend,upstream,72.,10.)
	# The low southwest bank must rise through the 14 m ribbon before
	# its outer edge. Test the streamed render mesh as well as the DEM.
	var key := Vector2i(-6,-5)
	var faces: PackedVector3Array = stream._chunks[key].mesh.get_faces()
	var cover := INF
	var corner: Vector2 = city._join(city._passes[-1][1][0],6,7.)[0]
	var first := (corner-bend).dot(upstream)
	for i in 265:
		var centre := bend + upstream*lerpf(first,66.,float(i)/264.)
		var p := centre + upstream.orthogonal()*7.
		var shown := mesh_y(faces,p-Vector2(key)*stream.CH_M)
		var y: float = city.river_level(centre,upstream)+city.Y.river
		cover = minf(cover,minf(shown,city.terrain.height(p.x,p.y))-y)
	check(cover > 0.,"Willard southwest bank covers water edge by %.3f m" % cover)
	var flow := Bridges.EAST_FLOW.normalized()
	reach("Hudson",Bridges.CROSSINGS[1][0]-flow*8.,flow,30.5,3.6)
	bank_trail("Willard inlet",w.trail[75],-4,392)
	var end: Vector2 = city._v2(w.trail[75][-3])
	var heading: Vector2 = city._v2(w.trail[75][-4]).direction_to(end)
	var gap := 0.
	for i in range(-280,21):
		for side: float in [-2.,0.,2.]:
			var p := end + heading*(i*.2) + heading.orthogonal()*side
			gap = maxf(gap,absf(floor_at(p,10.)-city.terrain.height(p.x,p.y)))
	check(gap < .2,"Willard bank trail support within %.3f m of grade" % gap)
	stream.free()
	city.terrain.free()
	city.free()
	quit(failures)
