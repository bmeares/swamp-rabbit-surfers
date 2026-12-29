extends SceneTree

const RECTANGLE_QUERY := """
func _walk_edge_cells(pa: Vector3,pb: Vector3) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var lo := Vector2i(floori((minf(pa.x,pb.x)-0.001)*0.5),floori((minf(pa.z,pb.z)-0.001)*0.5))
	var hi := Vector2i(floori((maxf(pa.x,pb.x)+0.001)*0.5),floori((maxf(pa.z,pb.z)+0.001)*0.5))
	for cx in range(lo.x,hi.x+1):
		for cz in range(lo.y,hi.y+1): out.append(Vector2i(cx,cz))
	return out
"""
func _initialize(): call_deferred("run")
func run():
	var w = load("res://world/world_builder.gd").new()
	# Check every candidate point accepted by the original full rectangle is
	# present in the bounded query, including steep edges and cell boundaries.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5241
	var full := 0
	var thin := 0
	for i in 400:
		var a := Vector3(rng.randf_range(-90,90),0,rng.randf_range(-90,90))
		var b := Vector3(rng.randf_range(-90,90),0,rng.randf_range(-90,90))
		if i%4 == 0: b.x = a.x
		var cells: Array = w._walk_edge_cells(a,b)
		var found := {}
		for c in cells: found[c] = true
		full += (floori((maxf(a.x,b.x)+.001)*.5)-floori((minf(a.x,b.x)-.001)*.5)+1)*(floori((maxf(a.z,b.z)+.001)*.5)-floori((minf(a.z,b.z)-.001)*.5)+1)
		thin += cells.size()
		var ab := Vector2(b.x-a.x,b.z-a.z)
		for j in 101:
			var t := j/100.0
			var p := Vector2(a.x,a.z).lerp(Vector2(b.x,b.z),t)
			for d in [-.001,0.0,.001]:
				var q: Vector2 = p+Vector2(-ab.y,ab.x).normalized()*d
				assert(found.has(Vector2i(floori(q.x*.5),floori(q.y*.5))),str([a,b,q]))
	print("EDGE_CELLS full=",full," thin=",thin," ratio=",float(full)/thin)
	# Build the unchanged conform with the original rectangular cell query
	# at runtime, after autoloads exist. Skip the unchanged final terrain-based
	# diagonal flip in both instances so no full world boot is required.
	var finish_override := "\nfunc _walk_flip_skinny_faces(vs: PackedVector3Array, ns: PackedVector3Array, cs: PackedColorArray, us: PackedVector2Array, u2s: PackedVector2Array) -> int:\n\treturn 0\n"
	var reference := GDScript.new()
	reference.source_code = 'extends "res://world/world_builder.gd"\n' + finish_override + RECTANGLE_QUERY
	assert(reference.reload() == OK)
	var optimized := GDScript.new()
	optimized.source_code = 'extends "res://world/world_builder.gd"\n' + finish_override
	assert(optimized.reload() == OK)
	w.free()
	w = optimized.new()
	var src := []
	src.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	for i in 64:
		var p := Vector3(i*2.0,0,i*2.0)
		v.append_array(PackedVector3Array([p,p+Vector3(2,0,2),p+Vector3(-2,0,2)]))
	v.append_array(PackedVector3Array([Vector3.ZERO,Vector3(128,0,128),Vector3(0,0,128)]))
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var us := PackedVector2Array()
	var synthetic_hc := {&"miss":[]}
	for p in v:
		ns.append(Vector3.UP)
		cs.append(Color(1,1,1,w.STREET_KINDS.find("sidewalk")/255.0))
		us.append(Vector2(p.x,p.z))
		synthetic_hc[Vector2(p.x,p.z)] = .1
	src[Mesh.ARRAY_VERTEX] = v
	src[Mesh.ARRAY_NORMAL] = ns
	src[Mesh.ARRAY_COLOR] = cs
	src[Mesh.ARRAY_TEX_UV] = us
	src[Mesh.ARRAY_TEX_UV2] = us
	var synthetic_baseline = reference.new()
	var synthetic_t0 := Time.get_ticks_usec()
	var synthetic_expected = synthetic_baseline._walk_conform_arrays(src,"test",{},synthetic_hc.duplicate(true))
	var synthetic_old_us := Time.get_ticks_usec()-synthetic_t0
	synthetic_t0 = Time.get_ticks_usec()
	var synthetic_actual = w._walk_conform_arrays(src,"test",{},synthetic_hc.duplicate(true))
	var synthetic_new_us := Time.get_ticks_usec()-synthetic_t0
	assert(synthetic_actual == synthetic_expected,"T junction conform changed")
	print("T_JUNCTION exact baseline_ms=",synthetic_old_us/1000.0," optimized_ms=",synthetic_new_us/1000.0)
	synthetic_baseline.free()
	# The two points are >1 mm apart but round to the same seam key.
	# p appears first, yet its first triangle has no partner on edge a-b.
	# Only shared indices make its later partner visible at the first visit.
	var a := Vector3(-1,0,1)
	var b := Vector3(3,0,1)
	var p := Vector3(1.00045,0,1.00045)
	var q := Vector3(0.99955,0,0.99955)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(w._street_col("sidewalk"))
	var flat := {&"miss":[]}
	for point: Vector3 in [a,b,Vector3(0,0,4),p,Vector3(1,0,0),Vector3(2,0,0),q,a,Vector3.ZERO,p,b,Vector3(3,0,0)]:
		flat[Vector2(point.x,point.z)] = 0.0
		st.set_uv(Vector2(point.x,point.z))
		st.set_uv2(Vector2(2,0))
		st.add_vertex(point)
	st.generate_normals()
	for indexed in [false,true]:
		if indexed: st.index()
		var result: Array = w._walk_conform_arrays(st.commit_to_arrays(),"test",{},flat)
		var first: PackedVector3Array = result[Mesh.ARRAY_VERTEX].slice(0,6)
		var winner := p if indexed else q
		var other := q if indexed else p
		winner.y = w.Y.sidewalk
		other.y = w.Y.sidewalk
		assert(first.has(winner) and not first.has(other) and flat[&"miss"].is_empty(),"edge partner order changed")
	print("PASS corner and shared-index seam order")
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--fixture="): continue
		var fixture = FileAccess.open(arg.trim_prefix("--fixture="),FileAccess.READ).get_var()
		var baseline = reference.new()
		for host in [w,baseline]:
			host._walk_ends = fixture.walk_ends
			host.falls = fixture.falls
		var hc: Dictionary=fixture.hc.duplicate(true)
		hc[&"miss"] = []
		var t0 := Time.get_ticks_usec()
		var expected = baseline._walk_conform_arrays(fixture.arrays,fixture.key,{},hc)
		var old_us := Time.get_ticks_usec()-t0
		var hc2: Dictionary=fixture.hc.duplicate(true)
		hc2[&"miss"] = []
		t0 = Time.get_ticks_usec()
		var actual = w._walk_conform_arrays(fixture.arrays,fixture.key,{},hc2)
		var new_us := Time.get_ticks_usec()-t0
		assert(actual == expected,"conform arrays changed")
		assert(hc2[&"miss"] == hc[&"miss"],"height requests changed")
		print("CONFORM preflip exact arrays baseline_ms=",old_us/1000.0," optimized_ms=",new_us/1000.0," speedup=",float(old_us)/new_us," missing=",hc[&"miss"].size())
		baseline.free()
	w.free()
	print("PASS street conform edge cells")
	quit()
