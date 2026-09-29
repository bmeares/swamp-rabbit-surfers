# Authored Falls Park district around the separately streamed Falls core GLB.
# Coordinates are game world x/z metres; the city.Trails paths are exported in
# data/falls_district.json. All placed walking mesh vertices have matching
# trimesh collision. The old core mesh/bridge are deliberately not duplicated.
extends Node3D
class_name FallsDistrict

const PLAN := "res://data/falls_district.json"
var terrain: Node
var falls: Transform3D
var quality := "Low"
var plan := {}
var walk_meshes := {}
var mats := {}
var collision_count := 0

func configure(t: Node, falls_transform: Transform3D, q: String = "Low") -> void:
	terrain = t
	falls = falls_transform
	quality = q

func _ready() -> void:
	if terrain == null:
		push_error("FallsDistrict.configure must supply the terrain")
		return
	plan = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	if plan == null:
		push_error("Falls district plan missing")
		return
	_make_materials()
	_build_perimeter()
	_build_upstream_join()
	_build_walks()
	_build_bridge_landings()
	for feature in plan.features:
		_build_feature(feature)
	_build_planting()

func _make_materials() -> void:
	mats.walk = _mat(Color("b8ad96"), 0.96)
	mats.stone = _mat(Color("918e80"), 0.98)
	mats.grass = _mat(Color("667c49"), 1.0)
	mats.brick = _mat(Color("9a6351"), 0.97)
	mats.wood = _mat(Color("756650"), 0.95)
	mats.roof = _mat(Color("484b4d"), 0.99)
	mats.glass = _mat(Color("638596"), 0.48)
	mats.rail = _mat(Color("202c2c"), 0.78)
	mats.white = _mat(Color("e2e1d9"), 0.9)
	mats.flower = _mat(Color("d75d86"), 1.0)
	mats.shrub = _mat(Color("506842"), 1.0)
	mats.water = _mat(Color("70a8aa"), 0.35)
	mats.bank = ShaderMaterial.new()
	mats.bank.shader = load("res://world/falls_bank.gdshader")
	mats.snow = ShaderMaterial.new()
	mats.snow.shader = load("res://world/falls_snow.gdshader")

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m

func _ground(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, _height(p) + up, p.y)

func _height(p: Vector2) -> float:
	if terrain.has_method("surface_y"):
		return terrain.surface_y(p)
	return terrain.height(p.x, p.y)

func _build_perimeter() -> void:
	if not terrain.has_method("falls_y"):
		return
	# Terrain3D cuts its control map in coarse pixel increments. A fitted 10 m
	# annulus covers those serrated hole cells and joins the exact GLB surface
	# at its inner edge to the real terrain height beyond the outer edge.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		var along_x := side >= 2
		var sign := -1.0 if side % 2 == 0 else 1.0
		var half: float = 62.0 if along_x else 40.0
		var edge: float = 40.0 if along_x else 62.0
		for i in int(half*2):
			var a: float = -half+float(i)
			var b: float = a+1.0
			if along_x and sign > 0.0 and a >= -23.0 and b <= -3.0:
				continue  # the upstream Reedy channel occupies this north-edge band
			# The core GLB already has an exact visual/collider across its north
			# interior. Do not lay a second steep green face over those rocks.
			for j in range(4 if along_x and sign > 0.0 else 0,10):
				var v0 := _perimeter_point(along_x,sign,edge,a,float(j)/10.0)
				var v1 := _perimeter_point(along_x,sign,edge,b,float(j)/10.0)
				var v2 := _perimeter_point(along_x,sign,edge,a,float(j+1)/10.0)
				var v3 := _perimeter_point(along_x,sign,edge,b,float(j+1)/10.0)
				var normal := (v1-v0).cross(v2-v0)
				var verts := [v0,v1,v2,v1,v3,v2] if normal.y>0 else [v0,v2,v1,v1,v2,v3]
				for p in verts:
					st.set_uv(Vector2(p.x*.06,p.z*.06))
					st.add_vertex(p)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "planted_bank_perimeter"
	mi.mesh = mesh
	mi.material_override = mats.bank
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "planted_bank_collision"
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	cs.shape.backface_collision = true
	body.add_child(cs)
	add_child(body)
	collision_count += 1

func _perimeter_point(along_x: bool, sign: float, edge: float, along: float, t: float) -> Vector3:
	var inner: float = edge-4.0
	# The Reedy approach cuts across the north edge near the west shore. Here
	# the DEM climbs several metres just outside the core; a 6 m transition
	# makes a near-vertical, straight-sided bank in the lawn view. Spread only
	# this shore's outer grade over the existing hillside while preserving the
	# exact inner/core seam at t = .4.
	var shore: float = 0.0
	if along_x and sign > 0.0:
		shore = smoothstep(-40.0,-27.0,along) * (1.0-smoothstep(-2.0,11.0,along))
	var outer: float = edge+6.0+12.0*shore
	var l0 := Vector3(along,0,sign*inner) if along_x else Vector3(sign*inner,0,along)
	var l1 := Vector3(along,0,sign*outer) if along_x else Vector3(sign*outer,0,along)
	var w0: Vector3 = falls*l0
	var w1: Vector3 = falls*l1
	var le := Vector3(along,0,sign*edge) if along_x else Vector3(sign*edge,0,along)
	var we: Vector3 = falls*le
	var p: Vector3 = w0.lerp(we,t/.4) if t <= .4 else we.lerp(w1,(t-.4)/.6)
	var he: float = terrain.falls_y(Vector2(we.x,we.z))
	if is_nan(he):he = terrain.terrain.height(we.x,we.z)
	if t <= 0.4:  # 4 m inside: match the core, including its riverbank slope
		var hi: float = terrain.falls_y(Vector2(p.x,p.z))
		p.y = (he if is_nan(hi) else hi) + .025
	else:  # outside: ease from the exact shared edge to the DEM
		var u := (t-.4)/.6
		if along_x and sign > 0.0:
			# The 4 m DEM cells form jagged one-metre teeth along this bank. A
			# small five-point filter follows their measured grade but removes
			# the sawtooth; return to the raw DEM at the outer seam.
			var dem_here: float = terrain.terrain.height(p.x,p.z)
			var filtered: float = (dem_here*4.0
				+terrain.terrain.height(p.x-2.0,p.z)
				+terrain.terrain.height(p.x+2.0,p.z)
				+terrain.terrain.height(p.x,p.z-2.0)
				+terrain.terrain.height(p.x,p.z+2.0))/8.0
			var distance := u*(outer-edge)
			var grade := lerpf(filtered,dem_here,smoothstep(outer-edge-3.0,outer-edge,distance))
			p.y = lerpf(he,grade,smoothstep(0.0,2.5,distance))+.025
		else:
			var h1: float = terrain.terrain.height(w1.x,w1.z)
			p.y = lerpf(he,h1,u*u*(3.0-2.0*u))+.025
	return p

func _upstream_join_point(t: float, u: float, start_a: Vector2, start_b: Vector2,
		end_a: Vector3, end_b: Vector3) -> Vector3:
	var a := start_a.lerp(Vector2(end_a.x,end_a.z),t)
	var b := start_b.lerp(Vector2(end_b.x,end_b.z),t)
	var xz := a.lerp(b,u)
	var mid := a.lerp(b,.5)
	var outside_y: float = terrain.terrain.height(mid.x,mid.y)+.04
	var f := clampf((t-.75)/.25,0.0,1.0)
	f = f*f*(3.0-2.0*f)
	return Vector3(xz.x,lerpf(outside_y,end_a.y,f),xz.y)

func _upstream_bed_point(t: float, u: float, start_a: Vector2, start_b: Vector2,
		end_a: Vector3, end_b: Vector3) -> Vector3:
	var water := _upstream_join_point(t,u,start_a,start_b,end_a,end_b)
	return Vector3(water.x,minf(water.y-.25,terrain.terrain.height(water.x,water.z)),water.z)

func _upstream_shore_point(t: float, u: float, side: float, start_a: Vector2,
		start_b: Vector2, end_a: Vector3, end_b: Vector3) -> Vector3:
	var edge := _upstream_join_point(t,0.0 if side < 0.0 else 1.0,start_a,start_b,end_a,end_b)
	var mid := _upstream_join_point(t,.5,start_a,start_b,end_a,end_b)
	var outward := Vector2(edge.x-mid.x,edge.z-mid.z).normalized()
	var xz := Vector2(edge.x,edge.z)+outward*(2.7*u)
	var dem_y: float = terrain.terrain.height(xz.x,xz.y)
	var bank_y := minf(maxf(dem_y+.04,edge.y-.035+.12*u),edge.y+.12)
	return Vector3(xz.x,lerpf(edge.y-.035,bank_y,u),xz.y)

func _build_upstream_join() -> void:
	# The GIS river segment ends 6 m before the sculpted Reedy sheet and its
	# 14 m draped ribbon rises into steep DEM banks. A narrower, level-across
	# connector follows the surveyed centreline and meets the core water edge.
	var source := terrain.find_child("water",true,false) as MeshInstance3D
	if source == null:
		return
	var end_a: Vector3 = falls*Vector3(-20.2307,-4.90,40.0)
	var end_b: Vector3 = falls*Vector3(-5.7693,-4.90,40.0)
	var start := Vector2(22.1,39.6)
	var side := Vector2(.94,.34).normalized()*5.0
	var start_a := start+side
	var start_b := start-side
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for j in 32:
		var t0 := float(j)/32.0
		var t1 := float(j+1)/32.0
		for i in 16:
			var u0 := float(i)/16.0
			var u1 := float(i+1)/16.0
			var a := _upstream_join_point(t0,u0,start_a,start_b,end_a,end_b)
			var b := _upstream_join_point(t0,u1,start_a,start_b,end_a,end_b)
			var c := _upstream_join_point(t1,u0,start_a,start_b,end_a,end_b)
			var d := _upstream_join_point(t1,u1,start_a,start_b,end_a,end_b)
			for v in [a,b,d,a,d,c]:
				st.set_uv(Vector2(.5,.5))
				st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.name = "Reedy_upstream_join"
	mi.mesh = st.commit()
	mi.material_override = source.material_override if source.material_override else mats.water
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Terrain3D has an intentionally cut-out core footprint. The river
	# connector crosses that hole, so give its shallow bed an exact visible
	# collider below the non-solid water; otherwise the removed perimeter
	# leaves a fall-through gap at the north edge.
	var bed := SurfaceTool.new()
	bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 32:
		var t0 := float(j)/32.0
		var t1 := float(j+1)/32.0
		for i in 16:
			var u0 := float(i)/16.0
			var u1 := float(i+1)/16.0
			var a := _upstream_bed_point(t0,u0,start_a,start_b,end_a,end_b)
			var b := _upstream_bed_point(t0,u1,start_a,start_b,end_a,end_b)
			var c := _upstream_bed_point(t1,u0,start_a,start_b,end_a,end_b)
			var d := _upstream_bed_point(t1,u1,start_a,start_b,end_a,end_b)
			var vertices := [a,b,d,a,d,c] if (b-a).cross(c-a).y > 0.0 else [a,d,b,a,c,d]
			for v in vertices:
				bed.set_uv(Vector2(v.x*.06,v.z*.06))
				bed.add_vertex(v)
	bed.generate_normals()
	var bed_mesh := bed.commit()
	var bed_inst := MeshInstance3D.new()
	bed_inst.name = "Reedy_upstream_bed"
	bed_inst.mesh = bed_mesh
	bed_inst.material_override = mats.stone
	add_child(bed_inst)
	var bed_body := StaticBody3D.new()
	bed_body.name = "Reedy_upstream_bed_collision"
	var bed_shape := CollisionShape3D.new()
	bed_shape.shape = bed_mesh.create_trimesh_shape()
	bed_shape.shape.backface_collision = true
	bed_body.add_child(bed_shape)
	add_child(bed_body)
	collision_count += 1
	# Thin earth shoulders replace the square exposed water-strip edges. They
	# follow the same centreline, descend to the water at their inner vertices,
	# and meet the surveyed hill at the outer vertices.
	var shore := SurfaceTool.new()
	shore.begin(Mesh.PRIMITIVE_TRIANGLES)
	for shore_side in [-1.0,1.0]:
		for j in 32:
			var t0 := float(j)/32.0
			var t1 := float(j+1)/32.0
			for i in 4:
				var u0 := float(i)/4.0
				var u1 := float(i+1)/4.0
				var a := _upstream_shore_point(t0,u0,shore_side,start_a,start_b,end_a,end_b)
				var b := _upstream_shore_point(t0,u1,shore_side,start_a,start_b,end_a,end_b)
				var c := _upstream_shore_point(t1,u0,shore_side,start_a,start_b,end_a,end_b)
				var d := _upstream_shore_point(t1,u1,shore_side,start_a,start_b,end_a,end_b)
				var vertices := [a,b,d,a,d,c] if (b-a).cross(c-a).y > 0.0 else [a,d,b,a,c,d]
				for v in vertices:
					shore.set_uv(Vector2(v.x*.06,v.z*.06))
					shore.add_vertex(v)
	shore.generate_normals()
	var shore_mesh := shore.commit()
	var shore_inst := MeshInstance3D.new()
	shore_inst.name = "Reedy_upstream_shores"
	shore_inst.mesh = shore_mesh
	shore_inst.material_override = mats.bank
	add_child(shore_inst)
	var shore_body := StaticBody3D.new()
	shore_body.name = "Reedy_upstream_shore_collision"
	var shore_shape := CollisionShape3D.new()
	shore_shape.shape = shore_mesh.create_trimesh_shape()
	shore_shape.shape.backface_collision = true
	shore_body.add_child(shore_shape)
	add_child(shore_body)
	collision_count += 1

func _build_walks() -> void:
	var by_kind := {"walk": SurfaceTool.new(), "stone": SurfaceTool.new()}
	for kind in by_kind:
		by_kind[kind].begin(Mesh.PRIMITIVE_TRIANGLES)
	for line in plan.paths:
		var pts: Array = line.pts
		if pts.size() < 2:
			continue
		var st: SurfaceTool = by_kind[line.kind]
		var half_width: float = float(line.width_m) * 0.5
		if line.id == "sidewalk_4090_falls_link":
			_build_sidewalk_link(st,pts,half_width)
			continue
		for i in range(pts.size()-1):
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i+1][0]), float(pts[i+1][1]))
			var delta := b-a
			if delta.length() < 0.05:
				continue
			var side := Vector2(-delta.y, delta.x).normalized()*half_width
			_add_walk_triangle(st,[_ground(a-side,0.055),_ground(a+side,0.055),_ground(b-side,0.055)])
			_add_walk_triangle(st,[_ground(a+side,0.055),_ground(b+side,0.055),_ground(b-side,0.055)])
	for kind in by_kind:
		var st: SurfaceTool = by_kind[kind]
		st.generate_normals()
		var mesh := st.commit()
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "gis_%s_walks" % kind
		mi.mesh = mesh
		mi.material_override = mats.stone if kind == "stone" else mats.walk
		add_child(mi)
		walk_meshes[kind] = mi
		var body := StaticBody3D.new()
		body.name = "%s_walk_collision" % kind
		var cs := CollisionShape3D.new()
		cs.shape = mesh.create_trimesh_shape()
		cs.shape.backface_collision = false
		body.add_child(cs)
		add_child(body)
		collision_count += 1

func _build_bridge_landings() -> void:
	# The suspension deck ends roughly 13–19 m short of the mapped park walks.
	# Start from the actual Liberty Bridge deck endpoints in its registered frame;
	# the opposite ends tie into the west park path and the lodge forecourt.
	var deck_west: Vector3 = falls * Vector3(51.0169, 0.0, 13.6214)
	var deck_east: Vector3 = falls * Vector3(-51.0169, 0.0, 13.6214)
	var walk := SurfaceTool.new()
	walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bridge_landing_strip(walk, deck_west, Vector2(-61.3, 71.1), _height(Vector2(-61.3, 71.1)) + 0.055)
	_bridge_landing_strip(walk, deck_east, Vector2(62.3, 101.3), 4.5)
	walk.generate_normals()
	var mesh := walk.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Liberty_Bridge_landing_connections"
	mi.mesh = mesh
	mi.material_override = mats.stone
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "Liberty_Bridge_landing_collision"
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	cs.shape.backface_collision = false
	body.add_child(cs)
	add_child(body)
	collision_count += 1

func _bridge_landing_strip(st: SurfaceTool, deck: Vector3, end: Vector2, end_y: float) -> void:
	var start := Vector2(deck.x, deck.z)
	var toward := end - start
	var side := toward.normalized().orthogonal() * 1.7
	for i in 24:
		var t0 := float(i) / 24.0
		var t1 := float(i + 1) / 24.0
		var p0 := start.lerp(end, t0)
		var p1 := start.lerp(end, t1)
		var y0 := lerpf(deck.y + 0.06, end_y, smoothstep(0.0, 1.0, t0))
		var y1 := lerpf(deck.y + 0.06, end_y, smoothstep(0.0, 1.0, t1))
		var a := Vector3(p0.x - side.x, y0, p0.y - side.y)
		var b := Vector3(p0.x + side.x, y0, p0.y + side.y)
		var c := Vector3(p1.x - side.x, y1, p1.y - side.y)
		var d := Vector3(p1.x + side.x, y1, p1.y + side.y)
		_add_walk_triangle(st, [a, b, c])
		_add_walk_triangle(st, [b, d, c])

func _build_sidewalk_link(st: SurfaceTool, pts: Array, full_half_width: float) -> void:
	var crossing := Vector2(65.563984,73.976398)
	var parkward := (crossing-Vector2(83.8,75.8)).normalized()
	var sections := []
	for i in pts.size():
		var p := Vector2(float(pts[i][0]),float(pts[i][1]))
		var before := Vector2(float(pts[maxi(i-1,0)][0]),float(pts[maxi(i-1,0)][1]))
		var after := Vector2(float(pts[mini(i+1,pts.size()-1)][0]),float(pts[mini(i+1,pts.size()-1)][1]))
		var incoming := (p-before).normalized() if i > 0 else (after-p).normalized()
		var outgoing := (after-p).normalized() if i+1 < pts.size() else incoming
		var left_in := Vector2(-incoming.y,incoming.x)
		var left_out := Vector2(-outgoing.y,outgoing.x)
		var miter := (left_in+left_out).normalized()
		var scale := minf(1.6,1.0/maxf(0.625,miter.dot(left_out)))
		var half_width := lerpf(0.75,full_half_width,
			clampf(((p-crossing).dot(parkward)-0.75)/2.5,0.0,1.0))
		var offset := miter*half_width*scale
		sections.append([_ground(p-offset,0.055),_ground(p+offset,0.055)])
	for i in range(sections.size()-1):
		var a: Array = sections[i]
		var b: Array = sections[i+1]
		# Shared mitered cross-sections make one continuous strip. Clipping only
		# the west edge leaves the City ramp's transverse end free of overlap.
		_emit_west_clipped_walk_triangle(st,[a[0],a[1],b[0]])
		_emit_west_clipped_walk_triangle(st,[a[1],b[1],b[0]])

func _add_walk_triangle(st: SurfaceTool, triangle: Array) -> void:
	var a: Vector3 = triangle[0]
	var b: Vector3 = triangle[1]
	var c: Vector3 = triangle[2]
	var normal_y := (b-a).cross(c-a).y
	if absf(normal_y) < 0.00000001:
		return
	# Godot's clockwise front face has negative cross.y in world X/Z.
	# SurfaceTool.generate_normals() then gives the upward shading normal.
	if normal_y > 0.0:
		triangle = [a,c,b]
	for v: Vector3 in triangle:
		st.set_uv(Vector2(v.x*.08,v.z*.08))
		st.add_vertex(v)

func _emit_west_clipped_walk_triangle(st: SurfaceTool, vertices: Array) -> void:
	var inverse := falls.affine_inverse()
	var polygon: Array[Vector2] = []
	for v: Vector3 in vertices:
		var local: Vector3 = inverse * v
		polygon.append(Vector2(local.x,local.z))
	# The centreline starts at local x=-62. The west half-width would project
	# over the City approach; retain x>=-62 with an inclusive edge.
	var clipped: Array[Vector2] = []
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i+1)%polygon.size()]
		var da := a.x+62.0
		var db := b.x+62.0
		if da >= 0.0:
			clipped.append(a)
		if (da >= 0.0) != (db >= 0.0):
			clipped.append(a.lerp(b,da/(da-db)))
	polygon = clipped
	if polygon.size() < 3:
		return
	for i in range(1,polygon.size()-1):
		var triangle := []
		for local in [polygon[0],polygon[i],polygon[i+1]]:
			var w: Vector3 = falls*Vector3(local.x,0.0,local.y)
			# The planted bank perimeter crosses the new walk near the north
			# core edge, 1-4 mm above its surface. A local grade swell keeps
			# the authored walk visible and physically topmost at that crossing.
			# It returns to the original grade before the old GIS trail join.
			var north_edge_lift := 0.008*smoothstep(38.0,39.6,local.y)*(1.0-smoothstep(40.7,41.7,local.y))
			triangle.append(_ground(Vector2(w.x,w.z),0.055+north_edge_lift))
		_add_walk_triangle(st,triangle)
func _box(label: String, p: Vector3, size: Vector3, material: Material, solid := true) -> Node3D:
	var root := Node3D.new()
	root.name = label
	root.position = p
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = material
	root.add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		root.add_child(body)
		collision_count += 1
	add_child(root)
	return root

func _feature_point(f: Dictionary) -> Vector2:
	return Vector2(float(f.xz[0]), float(f.xz[1]))

func _build_feature(f: Dictionary) -> void:
	var p := _feature_point(f)
	match f.kind:
		"cottage": _cottage(p)
		"bridge_arches": _main_arches(p)
		"pavilion": _pavilion(p)
		"mill": _mill(p)
		"fountain": _fountain(p)
		"steps": _steps(p)
		"plaza": _plaza(p, 16.0 if f.id == "riverplace_plaza" else 12.0)
		"garden": _garden(p, f.id == "west_terrace_garden")
		"lawn": _lawn(p)
		"overlook": _overlook(p)
		"boardwalk": _boardwalk(p)
		"grand_bohemian": _grand_bohemian(p, f.get("footprint_xz", []))

func _disc(name: String, p: Vector2, rx: float, rz: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A centre-to-rim fan buries most of a terrace in this sloping bank. Sample
	# the actual ground in short radial cells so paving, lawn and collision all
	# follow the same surface across their entire footprint.
	for ring in 6:
		var r0 := float(ring) / 6.0
		var r1 := float(ring + 1) / 6.0
		for i in 48:
			var a0 := TAU * i / 48.0
			var a1 := TAU * (i+1) / 48.0
			var a := _ground(p+Vector2(cos(a0)*rx*r0,sin(a0)*rz*r0), .09)
			var b := _ground(p+Vector2(cos(a0)*rx*r1,sin(a0)*rz*r1), .09)
			var c := _ground(p+Vector2(cos(a1)*rx*r0,sin(a1)*rz*r0), .09)
			var d := _ground(p+Vector2(cos(a1)*rx*r1,sin(a1)*rz*r1), .09)
			for v in [a,b,d,a,d,c]:
				st.set_uv(Vector2(v.x*.04,v.z*.04))
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = material
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)
	collision_count += 1

func _cottage(p: Vector2) -> void:
	# Three gables, stone lower level, deep slate roof and narrow tall windows
	# match the Falls Cottage silhouette seen beside the bridge in V01/V05/V06.
	var base: float = _height(p)
	_box("Falls_Cottage_stone",Vector3(p.x,base+2.2,p.y),Vector3(25,4.4,15),mats.stone)
	_box("Falls_Cottage_clapboard",Vector3(p.x,base+8.0,p.y),Vector3(25,7.2,15),mats.wood)
	for wing in [-1,0,1]:
		var x: float = p.x+float(wing)*8.0
		var roof := _box("cottage_slate_gable",Vector3(x,base+12.4,p.y),Vector3(8.7,1.0,17),mats.roof)
		roof.rotation.z = .38 if wing != 0 else -.38
		for front in [-1,1]:
			for floor_i in [0,1]:
				_box("cottage_window",Vector3(x,base+5.8+floor_i*3.8,p.y+front*7.57),Vector3(2.2,2.7,.13),mats.glass,false)
	for xoff in [-9,8]:
		_box("cottage_chimney",Vector3(p.x+xoff,base+14.9,p.y-3.5),Vector3(1.5,5.6,1.6),mats.stone)

func _grand_bohemian(p: Vector2, footprint: Array) -> void:
	# The OSM way 41373265 footprint sits above the east bridge landing. Its
	# reference silhouette is a broad lodge: dark gabled wings over a pale stone
	# arcade that steps down the steep Reedy bank. The top floor and roofs stay
	# level while each pier follows the local 4 m DEM.
	var floor_y := 4.5
	var wings := [
		[64.0, 120.0, 38.0, 27.0, 17.0, 28.0],
		[103.0, 121.0, 48.0, 31.0, 18.0, 32.0],
		[140.0, 120.0, 35.0, 24.0, 16.5, 27.5],
	]
	# The stone undercroft and columns remain visible above the sharp terrain
	# slope, matching the reference's arched foundation above the water.
	for row_z in [108.0, 135.0]:
		for x in range(50, 157, 9):
			var ground := _height(Vector2(float(x), row_z))
			var h := floor_y - ground
			if h < 0.7:
				continue
			_box("bohemian_stone_pier", Vector3(float(x), (floor_y + ground) * 0.5, row_z),
				Vector3(2.8, h, 2.6), mats.stone)
	# A continuous raised lodge floor makes the three joined wings walkable as
	# one building. The south edge is carried by the piers above the river bank.
	_box("Grand_Bohemian_lodge_underfloor", Vector3(102.5, floor_y - 0.25, 121.5),
		Vector3(105.0, 0.5, 34.0), mats.stone)
	var windows := SurfaceTool.new()
	windows.begin(Mesh.PRIMITIVE_TRIANGLES)
	for wing in wings:
		var cx: float = wing[0]
		var cz: float = wing[1]
		var width: float = wing[2]
		var depth: float = wing[3]
		var wall_top: float = wing[4]
		var roof_top: float = wing[5]
		# Stone base, dark horizontal timber floors, and tall gabled roof.
		_box("bohemian_stone_base", Vector3(cx, floor_y + 1.5, cz), Vector3(width, 3.0, depth), mats.stone)
		_box("bohemian_lodge_wing", Vector3(cx, floor_y + (wall_top - floor_y) * 0.5, cz),
			Vector3(width, wall_top - floor_y, depth), mats.wood)
		_gable_roof(cx, cz, width + 1.2, depth + 1.2, wall_top, roof_top)
		# The authored gable mesh is visual-only. Give riders a single coarse
		# roof envelope so they cannot fly through the roof above the wall box.
		_roof_collision("bohemian_roof_collision", Vector3(cx, (wall_top + roof_top) * 0.5, cz),
			Vector3(width + 1.2, roof_top - wall_top, depth + 1.2))
		# Repeated inset windows retain the real lodge's strong vertical bays.
		var count := maxi(3, floori(width / 4.5))
		for side in [-1.0, 1.0]:
			var z: float = cz + side * (depth * 0.5 + 0.045)
			for floor_i in 3:
				var wy := floor_y + 4.8 + floor_i * 3.35
				for wi in count:
					var wx := cx - width * 0.5 + (float(wi) + 0.5) * width / count
					_add_window_quad(windows, wx, wy, z, 1.55, 2.25, side)
	var glazing := windows.commit()
	var glass := MeshInstance3D.new()
	glass.name = "bohemian_lodge_windows"
	glass.mesh = glazing
	glass.material_override = mats.glass
	add_child(glass)
	# Hotel entrance faces the bridge landing. The canopy and pale parapet make
	# the approach legible from the east arm of Liberty Bridge.
	_box("bohemian_entry_canopy", Vector3(63.0, floor_y + 7.4, 104.4),
		Vector3(16.0, 0.55, 7.0), mats.stone, false)
	_box("bohemian_entry_portal", Vector3(63.0, floor_y + 2.8, 108.0),
		Vector3(7.0, 5.6, 0.35), mats.glass, false)

func _roof_collision(label: String, p: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = p
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	collision_count += 1

func _add_window_quad(st: SurfaceTool, x: float, y: float, z: float, w: float, h: float, side: float) -> void:
	var n := Vector3(0, 0, side)
	var a := Vector3(x - w * 0.5, y - h * 0.5, z)
	var b := Vector3(x + w * 0.5, y - h * 0.5, z)
	var c := Vector3(x - w * 0.5, y + h * 0.5, z)
	var d := Vector3(x + w * 0.5, y + h * 0.5, z)
	var tri := [a, c, b, b, c, d] if side > 0 else [a, b, c, b, d, c]
	for v in tri:
		st.set_normal(n)
		st.add_vertex(v)

func _gable_roof(cx: float, cz: float, width: float, depth: float, eave_y: float, peak_y: float) -> void:
	var x0 := cx - width * 0.5
	var x1 := cx + width * 0.5
	var z0 := cz - depth * 0.5
	var zm := cz
	var z1 := cz + depth * 0.5
	var a := Vector3(x0, eave_y, z0)
	var b := Vector3(x1, eave_y, z0)
	var c := Vector3(x0, peak_y, zm)
	var d := Vector3(x1, peak_y, zm)
	var e := Vector3(x0, eave_y, z1)
	var f := Vector3(x1, eave_y, z1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [a,c,b,b,c,d,c,e,d,d,e,f,a,b,e,b,f,e,a,c,e,c,f,e]:
		st.add_vertex(v)
	st.generate_normals()
	var roof := MeshInstance3D.new()
	roof.name = "bohemian_steep_roof"
	roof.mesh = st.commit()
	roof.material_override = mats.roof
	add_child(roof)

func _main_arches(p: Vector2) -> void:
	# Two open white concrete arches at the source OSM street/river crossing.
	# Local X follows South Main Street; local Z spans the roadway. The old
	# downtown bridge massing is skipped while its surveyed deck height remains.
	var deck_y := _height(p)
	var tangent := Vector2(-4.8,6.8).normalized()
	var root3 := Node3D.new()
	root3.name = "South_Main_white_two_arch_bridge"
	root3.position = Vector3(p.x,deck_y,p.y)
	root3.rotation.y = -atan2(tangent.y,tangent.x)
	add_child(root3)
	_bridge_piece(root3,"road_deck",Vector3(0,-.43,0),Vector3(28,.9,17.5),mats.stone)
	for side in [-1,1]:
		_bridge_piece(root3,"white_balustrade",Vector3(0,.66,side*8.55),Vector3(28,1.05,.5),mats.white)
		for x in range(-13,14,2):
			_bridge_piece(root3,"balustrade_post",Vector3(x,1.35,side*8.55),Vector3(.28,.55,.68),mats.white,false)
	for face in [-1,1]:
		for x in [-12.0,0.0,12.0]:
			_bridge_piece(root3,"arch_pier",Vector3(x,-3.2,face*8.75),Vector3(1.6,5.6,1.4),mats.white)
		for center in [-6.0,6.0]:
			_arch_spandrel(root3, center, float(face)*8.75)

func _arch_spandrel(parent: Node3D, center: float, z: float) -> void:
	# A smooth masonry spandrel follows the open semicircular soffit. Individual
	# box voussoirs made both openings read as a row of white teeth from W01.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var a0 := PI*float(i)/32.0
		var a1 := PI*float(i+1)/32.0
		var x0 := center-5.25*cos(a0)
		var x1 := center-5.25*cos(a1)
		var y0 := -6.0+4.75*sin(a0)
		var y1 := -6.0+4.75*sin(a1)
		for side in [-.7,.7]:
			var v0 := Vector3(x0,y0,z+side)
			var v1 := Vector3(x1,y1,z+side)
			var v2 := Vector3(x0,-.88,z+side)
			var v3 := Vector3(x1,-.88,z+side)
			var tri := [v0,v1,v2,v1,v3,v2] if side < 0 else [v0,v2,v1,v1,v2,v3]
			for v in tri:
				st.add_vertex(v)
		for v in [Vector3(x0,y0,z-.7),Vector3(x1,y1,z-.7),Vector3(x0,y0,z+.7),
			Vector3(x1,y1,z-.7),Vector3(x1,y1,z+.7),Vector3(x0,y0,z+.7)]:
			st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "white_arch_spandrel"
	mi.mesh = mesh
	mi.material_override = mats.white
	parent.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	parent.add_child(body)
	collision_count += 1

func _bridge_piece(parent: Node3D, label: String, p: Vector3, size: Vector3, material: Material, solid := true) -> void:
	var node := Node3D.new()
	node.name = label
	node.position = p
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	node.add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		node.add_child(body)
		collision_count += 1
	parent.add_child(node)

func _pavilion(p: Vector2) -> void:
	var y: float = _height(p)
	_disc("Wyche_Pavilion_floor",p,10,7,mats.stone)
	for dx in [-8,8]:
		for dz in [-5,5]:
			_box("Wyche_Pavilion_column",Vector3(p.x+dx,y+3,p.y+dz),Vector3(.65,6,.65),mats.brick)
	_box("Wyche_Pavilion_roof",Vector3(p.x,y+6.2,p.y),Vector3(20,.7,13),mats.roof)

func _mill(p: Vector2) -> void:
	var y: float = _height(p)
	_box("Huguenot_Mill_brick",Vector3(p.x,y+5.5,p.y),Vector3(26,11,14),mats.brick)
	_box("Huguenot_Mill_roof",Vector3(p.x,y+11.4,p.y),Vector3(28,1.1,16),mats.roof)
	for i in 6:
		_box("mill_riverside_window",Vector3(p.x-10+i*4,y+6.7,p.y+7.1),Vector3(2.1,3.3,.13),mats.glass,false)

func _plaza(p: Vector2, radius: float) -> void:
	_disc("riverfront_plaza",p,radius,radius*.72,mats.walk)
	for i in 12:
		var angle := TAU*i/12.0
		var q := p+Vector2(cos(angle)*radius,sin(angle)*radius*.72)
		_box("plaza_stone_coping",_ground(q,.18),Vector3(1.5,.3,.65),mats.stone)

func _fountain(p: Vector2) -> void:
	_disc("RiverPlace_fountain_basin",p,3.6,3.6,mats.stone)
	_disc("RiverPlace_fountain_water",p,3.1,3.1,mats.water)
	for i in 8:
		var q := p+Vector2(cos(i*TAU/8)*2.1,sin(i*TAU/8)*2.1)
		_box("fountain_jet",_ground(q,.45),Vector3(.08,.9,.08),mats.water,false)

func _steps(p: Vector2) -> void:
	var top: float = _height(p+Vector2(0,-6))
	var bottom: float = _height(p+Vector2(0,6))
	for i in 18:
		var z: float = p.y-6+i*12.0/18.0
		var y := lerpf(top,bottom,(i+.5)/18.0)
		_box("RiverPlace_river_steps",Vector3(p.x,y-.12,z),Vector3(12,.24,.68),mats.stone)

func _garden(p: Vector2, terrace_rail := false) -> void:
	_disc("west_stone_garden_terrace" if terrace_rail else "stone_garden_terrace",p,9.0,6.3,mats.stone)
	for i in 20:
		var angle := TAU*i/20.0
		var q := p+Vector2(cos(angle)*8.5,sin(angle)*5.9)
		_box("garden_stone_edge",_ground(q,.19),Vector3(1.15,.35,.52),mats.stone)
	if terrace_rail:
		for i in 11:
			var q := p+Vector2(-7.5+i*1.5,5.1)
			_box("west_terrace_black_post",_ground(q,.72),Vector3(.08,1.44,.08),mats.rail)
			if i < 10:
				var mid := q+Vector2(.75,0)
				_box("west_terrace_black_rail",_ground(mid,1.27),Vector3(1.55,.12,.1),mats.rail)
				_box("west_terrace_black_midrail",_ground(mid,.74),Vector3(1.55,.09,.09),mats.rail)

func _lawn(p: Vector2) -> void:
	_disc("amphitheatre_lawn",p,24,16,mats.grass)
	for ring in [13.0,18.0,23.0]:
		for i in 20:
			var angle := PI*.15+PI*1.7*i/20.0
			var q := p+Vector2(cos(angle)*ring,sin(angle)*ring*.67)
			_box("low_lawn_riser",_ground(q,.08),Vector3(1.5,.16,.35),mats.stone)

func _overlook(p: Vector2) -> void:
	_disc("falls_overlook",p,5.2,4.0,mats.stone)
	for i in 10:
		var q := p+Vector2(-5+i*1.1,3.2)
		_box("overlook_black_rail",_ground(q,.75),Vector3(.08,1.5,.08),mats.rail,false)

func _boardwalk(p: Vector2) -> void:
	# A raised but low boardwalk through the Cancer Survivors planting.
	for i in 20:
		var q := p+Vector2(i*1.4-14,2.5*sin(i*.17))
		_box("Cancer_Survivors_boardwalk",_ground(q,.27),Vector3(1.52,.34,3.1),mats.wood)

func _build_planting() -> void:
	# Low garden beds keep a clear stone centre and place small coloured blooms
	# among shrubs, as in the west terrace reference rather than bare pink dots.
	var flower := SphereMesh.new()
	flower.radius = .045
	flower.height = .09
	flower.radial_segments = 6
	flower.rings = 3
	var shrub := SphereMesh.new()
	shrub.radius = .34
	shrub.height = .4
	shrub.radial_segments = 5
	shrub.rings = 2
	var anchors: Array = plan.seasonal_flower_anchors
	var blooms := MultiMesh.new()
	blooms.transform_format = MultiMesh.TRANSFORM_3D
	blooms.mesh = flower
	blooms.instance_count = anchors.size()*128
	var bushes := MultiMesh.new()
	bushes.transform_format = MultiMesh.TRANSFORM_3D
	bushes.mesh = shrub
	bushes.instance_count = anchors.size()*64
	var rng := RandomNumberGenerator.new()
	rng.seed = 512006
	var flower_index := 0
	var shrub_index := 0
	for raw in anchors:
		var c := Vector2(float(raw[0]),float(raw[1]))
		for j in 64:
			var r := 4.0+rng.randf()*3.1
			var a := rng.randf()*TAU
			var p := c+Vector2(cos(a)*r,sin(a)*r*.68)
			var scale := .8+rng.randf()*.55
			bushes.set_instance_transform(shrub_index,Transform3D(Basis.IDENTITY.scaled(Vector3(scale,scale,scale)),_ground(p,.20)))
			shrub_index += 1
			for k in 2:
				var q := p+Vector2(rng.randf_range(-.2,.2),rng.randf_range(-.2,.2))
				blooms.set_instance_transform(flower_index,Transform3D(Basis(),_ground(q,.42+rng.randf()*.08)))
				flower_index += 1
	var shrub_inst := MultiMeshInstance3D.new()
	shrub_inst.name = "garden_shrub_beds"
	shrub_inst.multimesh = bushes
	shrub_inst.material_override = mats.shrub
	add_child(shrub_inst)
	var bloom_inst := MultiMeshInstance3D.new()
	bloom_inst.name = "seasonal_flower_beds"
	bloom_inst.multimesh = blooms
	bloom_inst.material_override = mats.flower
	add_child(bloom_inst)
