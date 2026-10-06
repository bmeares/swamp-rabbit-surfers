extends SceneTree
var failures := []
func check(ok: bool, message: String):
	if not ok: failures.append(message); push_error(message)
func area(poly: PackedVector2Array) -> float:
	var value:=0.0
	for i in poly.size(): value+=poly[i].cross(poly[(i+1)%poly.size()])
	return absf(value)*.5
func _initialize(): call_deferred("run")
func run():
	var world: Node3D=load("res://world/world_builder.gd").new()
	# A cutter wholly inside a triangle must leave a hole, not refill it.
	var subject:=PackedVector2Array([Vector2(0,0),Vector2(10,0),Vector2(0,10)])
	var cut:=PackedVector2Array([Vector2(1,1),Vector2(2,1),Vector2(2,2),Vector2(1,2)])
	for reverse in [false,true]:
		if reverse: cut.reverse()
		var sum:=0.0
		for piece in world._subtract_walk_quad(subject,cut): sum+=area(piece)
		check(absf(sum-49.0)<.0001,"Trail subtraction must preserve 49 square metres and both windings")
	world.force_quality="Low"
	root.add_child(world)
	var district: FallsDistrict
	for child in world.get_children():
		if child is FallsDistrict: district=child
	check(district!=null,"Falls district required")
	if district==null: quit(1); return
	var reserved_slugs := ["dt_m0053_m0095","dt_m0060_m0139","dt_m0113_p0098","dt_m0006_p0106","dt_p0109_p0117"]
	var catalog: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(world.DT_CAT))
	for entry in catalog.buildings:
		if entry.slug not in reserved_slugs: continue
		var key:=Vector2i(entry.tile[0],entry.tile[1])
		check(world.dt_tiles[key].get("authored",false),"Replaced survey geometry must stay excluded from merged far tile: "+entry.slug)
		check(not world.dt_tiles[key].b.any(func(b): return b.slug==entry.slug),"Duplicate survey mass must be absent: "+entry.slug)
	var pavilion: Dictionary=district.plan.riverplace.pavilion
	check(Vector2(pavilion.xz[0],pavilion.xz[1]).distance_to(Vector2(-60.7899,-139.6431))<.01,"Wyche must use footprint centre, not northwest corner")
	check(not district.bench_profiles.any(func(p): return p.id=="gis_18_0"),"River crossing must not be a terrain-draped concrete bench")
	var report: Dictionary=district.eugenia_report
	check(float(report.length_m)>45.0 and float(report.length_m)<49.0,"Bridge must span both GIS banks")
	check(float(report.grade)<.12,"Bridge must use one navigable longitudinal grade")
	var a:=Vector3(report.a[0],report.a[1],report.a[2])
	var b:=Vector3(report.b[0],report.b[1],report.b[2])
	var direction: Vector3=(b-a).normalized()
	var side:=direction.cross(Vector3.UP).normalized()
	var water:=SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	water.set_meta("water_ribbon",true)
	world._bridge_ribbon_active=false
	var midpoint:=Vector2((a.x+b.x)*.5,(a.z+b.z)*.5)
	for offset: Vector2 in [Vector2.ZERO,Vector2(.3,0),Vector2(0,.3)]:
		world._rv(water,midpoint+offset,0,.5,0,14,world.Y.river,false)
	var water_mesh:=water.commit()
	for vertex: Vector3 in water_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		check(vertex.y<(a.y+b.y)*.5-.5,"River must stay below the bridge deck")
	for frame in 3: await physics_frame
	var samples:=0
	for i in range(1,95):
		for offset in [-1.25,0.0,1.25]:
			var p: Vector3=a.lerp(b,float(i)/95.0)+side*offset
			var hit:=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*.15,p-Vector3.UP*.35,1))
			check(not hit.is_empty() and absf(hit.position.y-p.y)<.015,"Bridge support mismatch at %s" % p)
			check(absf(world.surface_y(Vector2(p.x,p.z))-p.y)<.03,"Bridge ground query must match deck at %s" % p)
			samples+=1
	for i in world.trail_bridges.size():
		if world._authored_eugenia(world.trail_bridges[i]):
			check(not world.landmarks.has("srt_bridge_%d" % i),"Generic truss must not overlap Eugenia")
	# Move a real capsule across each approach and the full span in both directions.
	var body:=CharacterBody3D.new()
	var shape:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.3; capsule.height=1.7
	shape.shape=capsule;shape.position.y=.85;body.add_child(shape)
	root.add_child(body)
	var travel:=Vector3(b.x-a.x,0,b.z-a.z).normalized()
	for reverse in [false,true]:
		var start: Vector3=b if reverse else a
		var forward: Vector3=-travel if reverse else travel
		body.position=start-forward*.8+Vector3.UP*.12
		for frame in 700:
			await physics_frame
			body.velocity=forward*4.5+Vector3.DOWN*3
			body.move_and_slide()
			if (body.position-start).dot(forward)>float(report.length_m)+.5: break
		check((body.position-start).dot(forward)>float(report.length_m),"Capsule blocked crossing bridge, reverse=%s at %s" % [reverse,body.position])
	print("DOWNTOWN_GEOMETRY ","PASS" if failures.is_empty() else "FAIL"," support_samples=",samples," bridge=",report," failures=",failures)
	quit(int(not failures.is_empty()))
