extends RefCounted
# b47 GEOMETRY (Bennett: "clipping on brick texture on side of Main St ... a building on Main St is missing a face/wall
# and has another building inside it"): the downtown core along Main St (tools/geometry_audit.gd CORE_*), on the booted
# world. Building volumes (OSM boxes, storefront modules, City model buildings, house / mill kits) must not overlap or
# stand one inside another, share a facade facing the same way, or leave a wedge slot; the hero facade skins must cover
# their City massing (no culled / inverted wall showing it, no skin face on a massing face, no massing proud of the
# skin); on three Main St tiles no two ground layers may lie within 1.2 cm beyond the known road-ribbon baseline (road
# and parking surfaces belong to another owner; the deep audit lists where each one is). The deep, city-wide run is
# tools/audit_geometry.gd.

# Known, accepted findings: [kind, id substring a, id substring b, why]. Keep this short; fix rather than list.
const KNOWN := []
# Road / parking ribbon z-fights on the three Main St tiles: layer pair -> m2 cap. A new pair over 25 m2, or a known pair
# growing past its cap, fails. b47 road-surface pass (world_builder _chain_ways / _butt_ends_find, the ground layer
# order MAIN_ST_LIFT / JUNCTION_LIFT / PLAZA_LIFT) took main_st|main_st 2742 -> 17, main_st|roads_tertiary 1593 -> 0,
# main_walk|main_walk 767 -> 17, main_walk|plaza 481 -> 0, main_st|roads_residential 227 -> 0, main_st|roads_cycleway
# 105 -> 0 and roads_tertiary|roads_tertiary 720 -> 6, so those pairs now fall under the 25 m2 default. What is left
# (measured 2026-10-09, +~20 %): coplanar plain-asphalt junction patches, duplicate City sidewalks, OSM footway pairs.
const GROUND_CAP := {"junction|junction": 25.0, "sidewalk|sidewalk": 600.0, "roads_pedestrian|roads_pedestrian": 125.0,
	"roads_cycleway|roads_tertiary": 80.0, "bulbout|main_walk": 40.0}
const GROUND_TILES := [Vector2i(0, -2), Vector2i(0, -3), Vector2i(0, -1)]

func _known(f: Dictionary) -> bool:
	var ids := " ".join(f.ids.map(func(x): return str(x)))
	for k in KNOWN:
		if f.kind == k[0] and k[1] in ids and k[2] in ids: return true
	return false

func _ground_clearance(s) -> void:
	var fixture = load(s.dir.get_base_dir().path_join("check_ground_clearance.gd"))
	var ridge = fixture.RidgeTerrain.new()
	var probe = load("res://world/world_builder.gd").new()
	probe.terrain=ridge
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	probe._tri_terrain_grid(st,[Vector2.ZERO,0.0,0.0,2.0,16.0],
		[Vector2(16,0),16.0,0.0,2.0,16.0],[Vector2(0,16),0.0,1.0,2.0,16.0],probe.Y.roads,false)
	var vertices: PackedVector3Array=st.commit_to_arrays()[Mesh.ARRAY_VERTEX]
	var minimum := INF
	for i in range(0,vertices.size(),3):
		for j in 7:
			for k in range(7-j):
				var p: Vector3=vertices[i]+(vertices[i+1]-vertices[i])*float(j)/6.0+(vertices[i+2]-vertices[i])*float(k)/6.0
				minimum=minf(minimum,p.y-ridge.height(p.x,p.z))
	s.check(vertices.size()>3 and minimum>=probe.Y.roads-0.00001,
		"road pavement clears terrain ridges missed by midpoint probes (minimum %.4f m)" % minimum)
	s.check(is_equal_approx(probe._lm_ground_lift("hampton_station"),0.04)
		and is_equal_approx(probe._lm_ground_lift("peace_center"),0.04),
		"authored Hampton and plaza floors keep matching render/collision clearance above grass")
	probe.free()
	ridge.free()

func run(s) -> void:
	var w: Node = s.w
	_ground_clearance(s)
	var west_end: Node=w.get_node_or_null("WestEnd")
	s.check(west_end!=null and west_end.get_meta("paved_length_m",0.0)>160.0 and west_end.get_meta("bulb_count",0)==140,
		"District 356 has its graded brick street and batched overhead string lights")
	if west_end:
		s.check(west_end.find_children("*","CollisionObject3D",true,false).is_empty() and west_end.get_meta("clear_lane_width_m",0.0)>=8.0,
			"District 356 decorations leave an unobstructed road and pedestrian route")
	for slug in ["dt_m0571_p0485","dt_m0510_p0151","dt_m0488_p0145"]:
		# dt_whole: a December building, complete near and far model, instead of a skin in front of the City's block
		s.check(w.dt_whole.has(slug) or w.dt_hero_skins.has(slug) and w.dt_hero_skins[slug].any(func(h): return ResourceLoader.exists(h.model) and h.style in w.DT_PERSISTENT_STYLES),
			"West End authored facade stays visible across downtown LODs: "+slug)
	var campus: Node=w.get_node_or_null("CamperdownPlaza")
	s.check(campus!=null and campus.get_meta("textile_totems",0)==3 and campus.get_meta("shade_sails",0)==8 and campus.get_meta("stairs",0)==28,
		"Camperdown has its three textile totems, eight shade sails and Main St stairs")
	var plaza=load("res://world/camperdown_plaza.gd")
	var old_walk:=SurfaceTool.new()
	old_walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	w._tri_terrain_grid(old_walk,[Vector2(97,-157),0.0,0.0,0.0,0.0],
		[Vector2(99,-157),1.0,0.0,0.0,0.0],[Vector2(98,-154),.5,1.0,0.0,0.0],w.Y.sidewalk,false)
	var old_arrays:=old_walk.commit_to_arrays()
	s.check(old_arrays.is_empty() or old_arrays[Mesh.ARRAY_VERTEX]==null or old_arrays[Mesh.ARRAY_VERTEX].is_empty(),
		"legacy mapped walks cannot cover Camperdown's concrete or timber deck")
	for point in [Vector2(98,-156),Vector2(40,-126),Vector2(100,-138),Vector2(108,-190)]:
		var expected: float=plaza.floor_y(point)
		var ray:=PhysicsRayQueryParameters3D.create(Vector3(point.x,24,point.y),Vector3(point.x,0,point.y),1)
		var hit: Dictionary=w.get_world_3d().direct_space_state.intersect_ray(ray)
		s.check(not is_nan(expected) and not hit.is_empty() and absf(hit.position.y-expected)<.025,
			"Camperdown registered height and collision agree at "+str(point))
	# The Falls travel hub is farther than LANDING_RADIUS from the gorge origin.
	# The replacement terrain must participate in the mandatory collision wait.
	var landing = load("res://world/world_builder.gd").new()
	var gorge := Node3D.new()
	gorge.transform = w.falls
	landing.add_child(gorge)
	landing.falls = w.falls
	landing.landmarks.falls_park = gorge
	landing._glbs = [[gorge, [], Callable(), 1500.0, ""]]
	var destination := Vector2(-25,66)
	var waits: bool = landing.ring_progress(destination,24.0,false)<1.0
	landing._glbs[0][1] = [gorge]
	s.check(waits and landing.ring_progress(destination,24.0,false)==1.0, "Falls travel requires replacement ground even outside the landmark-origin ring")
	landing.free()
	var events = load("res://events/events.gd").new()
	s.root.add_child(events)
	events.set_process(false)
	events.active = ["fall_for_greenville"]
	var was_ready: bool = s.host.world_ready
	s.host.world_ready = false
	events._populate_active()
	var deferred: bool = events.props.is_empty()
	s.host.world_ready = was_ready
	events._populate_active()
	var on_bridge := 0
	var wrong_height := 0
	for prop in events.props.get("fall_for_greenville",[]):
		if prop is MultiMeshInstance3D: continue
		var xz := Vector2(prop.position.x,prop.position.z)
		var grade: Vector2 = w.terrain.s_main_bridge_grade(xz)
		if w.terrain.s_main_in_arch(xz) and grade.y>0.999:
			on_bridge += 1
			wrong_height += int(absf(prop.position.y-grade.x)>0.4)
	s.check(deferred and on_bridge>0 and wrong_height==0, "festival waits for finished terrain; %d bridge props stay on deck (%d misplaced)" % [on_bridge,wrong_height])
	events.free()
	s.check(w.physics_interpolation_mode==Node.PHYSICS_INTERPOLATION_MODE_OFF,
		"static world stays outside rider/camera interpolation")
	var bridge_report := {}
	for district in w.find_children("*", "Node3D", true, false):
		if district.get("s_main_arch_report") is Dictionary and not district.s_main_arch_report.is_empty():
			bridge_report = district.s_main_arch_report
			break
	s.check(bridge_report.get("arch_count",0)==3 and bridge_report.get("pier_count",0)==2 and bridge_report.get("min_path_headroom_m",0.0)>=3.5,
		"Main St bridge: three arches, two piers, clear bank trails")
	# A junction touching part of a road quad must remove only its covered area.
	# An interior island must survive subtraction instead of being refilled as a hole.
	var square := PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(10,10),Vector2(0,10)])
	var island := PackedVector2Array([Vector2(4,4),Vector2(6,4),Vector2(6,6),Vector2(4,6)])
	var remain: Array = w._subtract_walk_quad(square,island)
	var area := 0.0
	for piece in remain: area += w._area(piece)
	s.check(absf(area-96.0)<0.001 and remain.size()==4, "surface subtraction preserves 4 m2 interior island (remaining %.3f m2)" % area)
	var partial := PackedVector2Array([Vector2(5,-1),Vector2(12,-1),Vector2(12,11),Vector2(5,11)])
	area = 0.0
	for piece in w._subtract_walk_quad(square,partial): area += w._area(piece)
	s.check(absf(area-50.0)<0.001, "junction clips partial road quad exactly (remaining %.3f m2)" % area)
	var lot_passes: Array = w._passes.filter(func(p): return p[0]=="parking")
	var holes := 0
	for ring_holes in w._parking_holes.values(): holes += ring_holes.size()
	s.check(w.road_stats.get("parking_surfaces",0)>800 and lot_passes.size()==1 and holes>100, "county asphalt surfaces independent of parked-car cap: %d lots, %d landscape islands" % [w.road_stats.get("parking_surfaces",0),holes])
	var plant_hits := 0
	var plant_hitspots := []
	for id in w.GROUND + w.FLOWERS + w.BANK:
		for xf in w.nature.get(id, []):
			if w._on_parking(Vector2(xf.origin.x,xf.origin.z)):
				plant_hits += 1
				plant_hitspots.append("%s at %s" % [id,xf.origin])
	s.check(plant_hits==0, "no synthetic grass/ferns/flowers on county asphalt (%d violations)%s" % [plant_hits,s.list(plant_hitspots)])
	var A = load(s.dir.get_base_dir().path_join("geometry_audit.gd")).new()
	A.setup(w)
	s.check(A.main_segs.size() > 20, "Main St core: %d centreline segments" % A.main_segs.size())
	var core: Rect2 = A.core_rect()
	A.collect(func(r: Rect2, poly: PackedVector2Array) -> bool: return r.intersects(core) and A.in_core(A.centroid(poly)))
	if s.broke("geometry"):  # fault injection: a box inside a City building on S Main
		A.vols.append({"id": "box@smoke", "src": "osm_box", "poly": PackedVector2Array([Vector2(120, -520), Vector2(135, -520), Vector2(135, -505), Vector2(120, -505)]),
			"rect": Rect2(120, -520, 15, 15), "y0": 0.0, "y1": 40.0, "area": 225.0})
	A.pairs()
	var t_pairs := Time.get_ticks_msec()
	A.hero_skins(true)
	var t_skins := Time.get_ticks_msec()
	var built := 0
	for k in GROUND_TILES:
		if not w._built.has(k):
			w._build_tile(k)
			built += 1
	A.ground(GROUND_TILES, func(p: Vector2) -> bool: return A.in_core(p))
	var peace_cycleway_overlap: Array = A.findings.filter(func(f):
		return f.kind in ["ground_zfight","ground_duplicate"] and "roads_cycleway" in f.ids and w.PEACE_ROAD_SCOPE.has_point(Vector2(f.at[0],f.at[1])))
	s.check(peace_cycleway_overlap.is_empty(), "Peace Center cycleways have one visible surface beside Broad Street (%d overlaps)" % peace_cycleway_overlap.size())
	var t_ground := Time.get_ticks_msec()
	var by := {}
	for f in A.findings:
		if not f.core or _known(f): continue
		by.get_or_add(f.kind, []).append(f)
	var fmt := func(f: Dictionary) -> String: return "%s (%.1f, %.1f) %s: %s" % [f.kind, f.at[0], f.at[1], f.ids, f.detail]
	var bad_vol := []
	for k in ["inside", "overlap", "zfight_wall", "slot"]:
		for f in by.get(k, []):
			if k == "overlap" and f.sev < 3.0 * 2.0: continue  # under 2 m2 shared (sev is m2 x 3 in the core)
			if k == "overlap" and f.ids[0].begins_with("box@") and f.ids[1].begins_with("box@") and f.sev < 3.0 * 3.0: continue  # two OSM lots' outlines a few cm over each other
			bad_vol.append(fmt.call(f))
	# 62 since the December buildings: the storefront modules that stood in front of those 55 blocks are gone
	s.check(bad_vol.is_empty() and A.vols.size() > 50, "%d core building volumes, %d pairs: no overlap / one inside another / same-way shared facade / wedge slot%s" % [A.vols.size(), A.stats.get("pairs", 0), s.list(bad_vol)])
	var bad_skin := []
	for k in ["skin_gap", "skin_zfight", "skin_inverted", "skin_poke"]:
		for f in by.get(k, []):
			bad_skin.append(fmt.call(f))
	s.check(bad_skin.is_empty() and int(A.stats.get("hero_skins", 0)) >= 4, "%d hero skins over their City massing: no culled wall, coplanar face or massing proud of the skin%s" % [A.stats.get("hero_skins", 0), s.list(bad_skin)])
	var bad_ground := []
	var seen_ground := []
	for k in ["ground_zfight", "ground_duplicate", "ground_under"]:
		for f in by.get(k, []):
			var key: String = "|".join(f.ids) if k != "ground_under" else "under|" + str(f.ids[0])
			var m2: float = f.sev / 3.0 if k != "ground_under" else f.sev / 1.5
			seen_ground.append("%s %.0f" % [key, m2])
			if m2 > float(GROUND_CAP.get(key, 25.0)): bad_ground.append("%s %.0f m2 > cap %.0f at (%.0f, %.0f)" % [key, m2, float(GROUND_CAP.get(key, 25.0)), f.at[0], f.at[1]])
	s.check(w._parking_fit_worst<=w.PARKING_PLANAR_ERROR+0.000001, "parking terrain fit never exceeds 1.8 cm (worst %.4f m; %d triangles avoided)" % [w._parking_fit_worst,w._parking_fit_saved])
	s.check(bad_ground.is_empty() and int(A.stats.get("ground_tris", 0)) > 1000, "ground layers on %d Main St tiles (%d built here, %d triangles): no z-fight past the known road baseline%s" % [GROUND_TILES.size(), built, A.stats.get("ground_tris", 0), s.list(bad_ground)])
	s.note("vols %d, skins %d, ground %s; ms pairs %d skins %d ground %d" % [A.vols.size(), A.stats.get("hero_skins", 0), s.list(seen_ground, 60), t_pairs - s.m_t0, t_skins - t_pairs, t_ground - t_skins])
