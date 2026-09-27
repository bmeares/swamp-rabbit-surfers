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
	_build_walks()
	_build_main_st_support()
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
	mats.water = _mat(Color("70a8aa"), 0.35)
	mats.bank = _mat(Color("56604d"), 0.98)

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
		var half: float = 40.0 if along_x else 62.0
		var edge: float = 40.0 if along_x else 62.0
		for i in int(half*2):
			var a: float = -half+float(i)
			var b: float = a+1.0
			for j in 10:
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
	body.add_child(cs)
	add_child(body)
	collision_count += 1

func _perimeter_point(along_x: bool, sign: float, edge: float, along: float, t: float) -> Vector3:
	var inner: float = edge-4.0
	var outer: float = edge+6.0
	var l0 := Vector3(along,0,sign*inner) if along_x else Vector3(sign*inner,0,along)
	var l1 := Vector3(along,0,sign*outer) if along_x else Vector3(sign*outer,0,along)
	var w0: Vector3 = falls*l0
	var w1: Vector3 = falls*l1
	var p: Vector3 = w0.lerp(w1,t)
	var h0: float = terrain.falls_y(Vector2(w0.x,w0.z))
	var h1: float = terrain.terrain.height(w1.x,w1.z)
	if is_nan(h0):h0 = terrain.terrain.height(w0.x,w0.z)
	p.y = lerpf(h0,h1,t*t*(3.0-2.0*t))+.025
	return p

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
		for i in range(pts.size()-1):
			var a := Vector2(float(pts[i][0]), float(pts[i][1]))
			var b := Vector2(float(pts[i+1][0]), float(pts[i+1][1]))
			var delta := b-a
			if delta.length() < 0.05:
				continue
			var side := Vector2(-delta.y, delta.x).normalized() * half_width
			var v0 := _ground(a-side, 0.055)
			var v1 := _ground(a+side, 0.055)
			var v2 := _ground(b-side, 0.055)
			var v3 := _ground(b+side, 0.055)
			for v in [v0,v1,v2,v1,v3,v2]:
				st.set_uv(Vector2(v.x * .08, v.z * .08))
				st.add_vertex(v)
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
		body.add_child(cs)
		add_child(body)
		collision_count += 1

func _build_main_st_support() -> void:
	# The source road skirts the upstream edge of the core. Its ribbon is drawn
	# against the intact terrain height, several metres above the core bank;
	# the rectangular terrain hole otherwise leaves it without any collision.
	var line: Array = plan.south_main_support.pts
	var half: float = float(plan.south_main_support.width_m) * .5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(line.size()-1):
		var a := Vector2(float(line[i][0]),float(line[i][1]))
		var b := Vector2(float(line[i+1][0]),float(line[i+1][1]))
		var side := (b-a).orthogonal().normalized()*half
		var steps := ceili(a.distance_to(b)/1.5)
		for j in steps:
			var p := a.lerp(b,float(j)/steps)
			var q := a.lerp(b,float(j+1)/steps)
			for k in 9:
				var s0 := lerpf(-1,1,float(k)/9)
				var s1 := lerpf(-1,1,float(k+1)/9)
				var v0 := _ground(p+side*s0,.15)
				var v1 := _ground(p+side*s1,.15)
				var v2 := _ground(q+side*s0,.15)
				var v3 := _ground(q+side*s1,.15)
				for v in [v0,v1,v2,v1,v3,v2]:
					st.add_vertex(v)
	var mesh := st.commit()
	var body := StaticBody3D.new()
	body.name = "South_Main_Falls_edge_road_deck"
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)
	collision_count += 1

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
		"garden": _garden(p)
		"lawn": _lawn(p)
		"overlook": _overlook(p)
		"boardwalk": _boardwalk(p)

func _disc(name: String, p: Vector2, rx: float, rz: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := _ground(p, .07)
	for i in 48:
		var a0 := TAU * i / 48.0
		var a1 := TAU * (i+1) / 48.0
		var b := _ground(p+Vector2(cos(a0)*rx,sin(a0)*rz), .07)
		var d := _ground(p+Vector2(cos(a1)*rx,sin(a1)*rz), .07)
		for v in [c,d,b]:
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
			for k in 13:
				var a := PI*float(k)/12.0
				_bridge_piece(root3,"arch_voussoir",Vector3(center+5.2*cos(a),-6.0+5.2*sin(a),face*8.75),
					Vector3(1.2,1.0,1.4),mats.white,false)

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

func _garden(p: Vector2) -> void:
	_disc("stone_garden_terrace",p,9.0,6.3,mats.stone)
	for i in 20:
		var angle := TAU*i/20.0
		var q := p+Vector2(cos(angle)*8.5,sin(angle)*5.9)
		_box("garden_stone_edge",_ground(q,.19),Vector3(1.15,.35,.52),mats.stone)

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
	# Cheap district accents: a single shared flower mesh and multimesh, with
	# deterministic locations for the seasonal palette controller to recolour.
	var flower := SphereMesh.new()
	flower.radius = .13
	flower.height = .25
	flower.radial_segments = 6
	flower.rings = 3
	var anchors: Array = plan.seasonal_flower_anchors
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = anchors.size()*42
	var rng := RandomNumberGenerator.new()
	rng.seed = 512006
	var index := 0
	for raw in anchors:
		var c := Vector2(float(raw[0]),float(raw[1]))
		for j in 42:
			var r := sqrt(rng.randf())*6.8
			var a := rng.randf()*TAU
			var p := c+Vector2(cos(a)*r,sin(a)*r*.68)
			mm.set_instance_transform(index,Transform3D(Basis(),_ground(p,.28)))
			index += 1
	mm.mesh = flower
	var mi := MultiMeshInstance3D.new()
	mi.name = "seasonal_flower_beds"
	mi.multimesh = mm
	mi.material_override = mats.flower
	add_child(mi)
