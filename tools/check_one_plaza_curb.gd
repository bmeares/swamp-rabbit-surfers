extends SceneTree
func _initialize():
	var world=load("res://world/world_builder.gd").new()
	var a:=Vector2(196.1,-587)
	var b:=Vector2(269.6,-779.5)
	var d: Vector2=(b-a).normalized()
	var n:=Vector2(-d.y,d.x)
	var road:=PackedVector2Array([a+n*8.5,b+n*8.5,b-n*8.5,a-n*8.5])
	world._walk_register_road_poly(road)
	var old:=PackedVector2Array([Vector2(120,-700),Vector2(148,-758),Vector2(269,-713),Vector2(242,-654)])
	var clipped: Array=world._one_plaza_curb_polys(old)
	assert(not clipped.is_empty())
	var overlap:=0.0
	for p: PackedVector2Array in clipped:
		for intersection: PackedVector2Array in Geometry2D.intersect_polygons(p,road): overlap+=area(intersection)
	assert(overlap<.001)
	for p: Vector2 in world.ONE_PLAZA: assert((p-a).dot(n)<=-8.49)
	# Actual South Main segment beside Court Square; includes parking width.
	var ca:=Vector2(116.2,-373.4)
	var cb:=Vector2(103.2,-338.6)
	var cn: Vector2=(cb-ca).normalized().orthogonal()
	var court_road:=PackedVector2Array([ca+cn*8.5,cb+cn*8.5,cb-cn*8.5,ca-cn*8.5])
	world._walk_register_road_poly(court_road)
	var court:=PackedVector2Array([Vector2(90.5,-362.7),Vector2(102.7,-357.9),Vector2(97,-343.4),Vector2(84.8,-348.2)])
	var original_overlap:=0.0
	for intersection in Geometry2D.intersect_polygons(court,court_road): original_overlap+=area(intersection)
	assert(original_overlap>.01,"fixture must reproduce Court's roadway spill")
	var court_clipped: Array=world._one_plaza_curb_polys(court)
	assert(not court_clipped.is_empty(),"pedestrian Court paving must remain")
	var court_overlap:=0.0
	for p in court_clipped:
		for intersection in Geometry2D.intersect_polygons(p,court_road): court_overlap+=area(intersection)
	assert(court_overlap<.001,"Court brick must stop at Main parking/carriageway curb")
	print("PASS: Court brick roadway overlap %.6f m2 (original %.3f m2)" % [court_overlap,original_overlap])
	world.free()
	print("PASS: ONE paving excludes carriageway, overlap %.6f m2; boundary ends at Main curb" % overlap)
	quit()
func area(p: PackedVector2Array) -> float:
	var a:=0.0
	for i in p.size(): a+=(p[i]-p[0]).cross(p[(i+1)%p.size()]-p[0])
	return absf(a)*.5
