# Authored low-detail event furniture. One shared vertex-coloured mesh per kind/size keeps dense tent rows cheap.
# Shapes and palette are drawn from the Greenville festival references; no photo pixels are shipped.
extends RefCounted

static var meshes := {}
static var paint: StandardMaterial3D
static var light_paint: StandardMaterial3D

static func _material(glowing := false) -> StandardMaterial3D:
	if glowing:
		if light_paint == null:
			light_paint = _material(false).duplicate()
			light_paint.emission_enabled = true
			light_paint.emission = Color("#F5D6A0")
			light_paint.emission_energy_multiplier = 0.75
		return light_paint
	if paint == null:
		paint = StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.roughness = 0.78
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color):
	for p in [a, b, c]:
		st.set_color(color)
		st.add_vertex(p)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color):
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)

static func _box(st: SurfaceTool, at: Vector3, size: Vector3, color: Color):
	var x := size.x * 0.5
	var y := size.y * 0.5
	var z := size.z * 0.5
	var p := [at + Vector3(-x,-y,-z), at + Vector3(x,-y,-z), at + Vector3(x,-y,z), at + Vector3(-x,-y,z),
		at + Vector3(-x,y,-z), at + Vector3(x,y,-z), at + Vector3(x,y,z), at + Vector3(-x,y,z)]
	for f in [[0,1,5,4], [1,2,6,5], [2,3,7,6], [3,0,4,7], [4,5,6,7], [3,2,1,0]]:
		_quad(st, p[f[0]], p[f[1]], p[f[2]], p[f[3]], color)

static func _cylinder(st: SurfaceTool, at: Vector3, radius: float, length: float, axis: Vector3, color: Color, facets := 10):
	var along := axis.normalized()
	var u := Vector3.RIGHT if absf(along.y) > 0.9 else along.cross(Vector3.UP).normalized()
	var v := along.cross(u).normalized()
	for i in facets:
		var a := TAU * float(i) / facets
		var b := TAU * float(i+1) / facets
		var a0 := at - along * length * 0.5 + (u*cos(a)+v*sin(a))*radius
		var a1 := at + along * length * 0.5 + (u*cos(a)+v*sin(a))*radius
		var b0 := at - along * length * 0.5 + (u*cos(b)+v*sin(b))*radius
		var b1 := at + along * length * 0.5 + (u*cos(b)+v*sin(b))*radius
		_quad(st,a0,b0,b1,a1,color)
		_tri(st,at+along*length*0.5,a1,b1,color.lightened(0.1))
		_tri(st,at-along*length*0.5,b0,a0,color.darkened(0.12))

static func _round(st: SurfaceTool, at: Vector3, size: Vector3, color: Color):
	# Two pointed cones made the seated crowd read as diamond heads close up.
	# Four latitude bands keep the pooled mesh rounded without extra draw calls.
	for band in 4:
		var lo := -PI*0.5 + PI*float(band)/4.0
		var hi := -PI*0.5 + PI*float(band+1)/4.0
		for i in 10:
			var a := TAU*float(i)/10.0
			var b := TAU*float(i+1)/10.0
			var p := at + Vector3(cos(lo)*cos(a)*size.x*0.5,sin(lo)*size.y*0.5,cos(lo)*sin(a)*size.z*0.5)
			var q := at + Vector3(cos(lo)*cos(b)*size.x*0.5,sin(lo)*size.y*0.5,cos(lo)*sin(b)*size.z*0.5)
			var r := at + Vector3(cos(hi)*cos(b)*size.x*0.5,sin(hi)*size.y*0.5,cos(hi)*sin(b)*size.z*0.5)
			var s := at + Vector3(cos(hi)*cos(a)*size.x*0.5,sin(hi)*size.y*0.5,cos(hi)*sin(a)*size.z*0.5)
			_quad(st,p,q,r,s,color.lightened(0.025*float(band)))

static func _roof(st: SurfaceTool, width: float, depth: float, eave: float, peak: float, color: Color):
	var a := Vector3(-width/2,eave,-depth/2)
	var b := Vector3(width/2,eave,-depth/2)
	var c := Vector3(width/2,eave,depth/2)
	var d := Vector3(-width/2,eave,depth/2)
	var top := Vector3(0,peak,0)
	for edge in [[a,b],[b,c],[c,d],[d,a]]:
		_tri(st, edge[0], edge[1], top, color)
	_box(st, Vector3(0,eave-0.12,0), Vector3(width,0.2,depth), color.darkened(0.09))

static func _tent(st: SurfaceTool, kind: String):
	var cloth := Color("#F0EBDD") if kind == "food_tent" else Color("#F7F2E8")
	var trim := Color("#9C483B") if kind == "food_tent" else (Color("#4E7A43") if kind == "produce_stall" else Color("#607D7B"))
	var metal := Color("#B9B8B0")
	for x in [-1.42,1.42]:
		for z in [-1.42,1.42]:
			_box(st, Vector3(x,1.35,z), Vector3(0.07,2.7,0.07), metal)
	_roof(st, 3.25, 3.25, 2.63, 3.5, cloth)
	# Front valance and an open display counter keep the stall legible at street level.
	_box(st, Vector3(0,2.48,-1.61), Vector3(3.18,0.18,0.06), trim)
	_box(st, Vector3(0,0.94,-0.95), Vector3(2.62,0.13,0.7), Color("#B88A61"))
	for x in [-1.1,1.1]:
		_box(st, Vector3(x,0.45,-0.95), Vector3(0.09,0.9,0.09), Color("#6E6256"))
	if kind == "food_tent":
		for i in 4:
			_box(st, Vector3(-0.85+i*0.56,1.04,-0.95), Vector3(0.32,0.09,0.26), Color("#D39A55") if i%2==0 else Color("#A74B37"))
		for i in 5:
			_round(st, Vector3(-0.95+i*0.46,1.20,-0.96), Vector3(0.26,0.24,0.23),
				Color("#E6AF59") if i%3==0 else (Color("#BA6040") if i%3==1 else Color("#8B9D56")))
	elif kind == "produce_stall":
		# b40 Saturday Market: crates of peaches, tomatoes, greens and flowers on the counter, more crates stacked below
		var crops := [Color("#E9A04E"), Color("#C8402F"), Color("#5E8F3A"), Color("#D86A8E"), Color("#E7C65A")]
		for i in 4:
			var cx := -0.96 + i * 0.64
			_box(st, Vector3(cx,1.07,-0.95), Vector3(0.56,0.17,0.5), Color("#A87B4F"))
			for k in 6:
				_round(st, Vector3(cx-0.17+(k%3)*0.17,1.2,-1.07+(k/3)*0.22), Vector3(0.16,0.14,0.16), crops[(i+k/5)%crops.size()].lightened(0.06*(k%2)))
		for x in [-0.7,0.0,0.7]:
			_box(st, Vector3(x,0.2,-0.3), Vector3(0.55,0.4,0.42), Color("#9C7148"))
			_box(st, Vector3(x,0.42,-0.3), Vector3(0.5,0.05,0.38), crops[int(x*10+10)%crops.size()])
		_box(st, Vector3(1.25,0.55,-1.2), Vector3(0.05,1.1,0.05), Color("#3B3B3B"))  # a chalkboard price sign
		_box(st, Vector3(1.25,1.15,-1.2), Vector3(0.5,0.4,0.04), Color("#2C3430"))
	else:
		for i in 3:
			_box(st, Vector3(-0.8+i*0.8,1.46,0.64), Vector3(0.56,0.74,0.045), [Color("#628B8D"),Color("#D8A04E"),Color("#B76C5A")][i])

static func _stage(st: SurfaceTool):
	var deck := Color("#403D40")
	var steel := Color("#7E8589")
	_box(st, Vector3(0,0.55,0), Vector3(12,1.1,8), deck)
	_box(st, Vector3(0,1.1,-3.9), Vector3(12.2,0.14,0.3), Color("#C7994E"))
	for x in [-5.6,5.6]:
		_box(st, Vector3(x,3.5,2.9), Vector3(0.13,4.8,0.13), steel)
		_box(st, Vector3(x,3.5,-2.9), Vector3(0.13,4.8,0.13), steel)
	_box(st, Vector3(0,5.8,0), Vector3(12.1,0.15,6.3), Color("#EEE5D0"))
	_box(st, Vector3(0,3.55,3.05), Vector3(11.4,4.6,0.06), Color("#28434C"))
	# A readable drum kit, keyboard and two microphone stands.
	_cylinder(st, Vector3(0,1.7,0.8), 0.65, 0.7, Vector3.FORWARD, Color("#A34E3E"), 12)
	_cylinder(st, Vector3(0,2.32,0.6), 0.85, 0.05, Vector3.UP, Color("#D7B16F"), 12)
	for x in [-1.0,1.0]:
		_cylinder(st, Vector3(x,2.8,0.5), 0.35, 0.04, Vector3.UP, Color("#D0AD65"), 10)
		_cylinder(st, Vector3(x,2.15,0.5), 0.025, 1.3, Vector3.UP, steel, 6)
	_box(st, Vector3(-2.5,2.1,0.3), Vector3(2.0,0.18,0.45), Color("#302F34"))
	for x in [-3.3,3.2]:
		_box(st, Vector3(x,2.5,-1.4), Vector3(0.05,2.6,0.05), steel)
		_box(st, Vector3(x,3.8,-1.4), Vector3(0.2,0.08,0.1), Color("#24262B"))
	# Dressed performer cast is added by Events at runtime, sharing the city's
	# wardrobe rather than baking block figures into the stage mesh.
	_cylinder(st,Vector3(3.0,1.88,-1.30),0.13,0.74,Vector3.FORWARD,Color("#D7B16F"),8)

static func _marcher(st: SurfaceTool):
	var jacket := Color("#B33E39")
	var trousers := Color("#263948")
	_box(st, Vector3(0,1.2,0), Vector3(0.46,0.73,0.3), jacket)
	_round(st, Vector3(0,1.7,0), Vector3(0.28,0.31,0.27), Color("#C68D6D"))
	_cylinder(st, Vector3(0,1.92,0), 0.18, 0.18, Vector3.UP, trousers, 10)
	_box(st, Vector3(0,1.14,-0.16), Vector3(0.06,0.62,0.03), Color("#E9D2A0"))
	for x in [-0.14,0.14]:
		_cylinder(st, Vector3(x,0.44,0), 0.075, 0.85, Vector3.UP, trousers, 7)
		_box(st, Vector3(x,0.06,-0.045), Vector3(0.18,0.12,0.29), Color("#222B33"))
	for x in [-0.31,0.31]:
		_cylinder(st, Vector3(x,1.21,0), 0.065, 0.62, Vector3.UP, jacket, 7)
	_cylinder(st, Vector3(0,1.09,-0.29), 0.3, 0.25, Vector3.FORWARD, Color("#D7BE82"), 12)
	_cylinder(st, Vector3(0,1.09,-0.43), 0.27, 0.025, Vector3.FORWARD, Color("#EEE6D4"), 12)

static func crowd_mesh() -> ArrayMesh:
	if meshes.has("festival_crowd"): return meshes.festival_crowd
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st,Vector3(0,1.08,0),Vector3(0.43,0.78,0.27),Color.WHITE)
	_round(st,Vector3(0,1.64,0),Vector3(0.29,0.33,0.26),Color("#D8AE88"))
	for side in [-1.0,1.0]:
		_box(st,Vector3(side*0.12,0.4,0),Vector3(0.12,0.78,0.16),Color("#3D4650"))
		_box(st,Vector3(side*0.28,1.08,0),Vector3(0.1,0.7,0.12),Color("#D8AE88"))
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0,_material())
	meshes.festival_crowd = mesh
	return mesh

static func _float(st: SurfaceTool):
	var berry := Color("#9C3941")
	var gold := Color("#D4AA55")
	_box(st, Vector3(0,0.75,0), Vector3(2.7,0.5,6.5), berry)
	_box(st, Vector3(0,1.42,0), Vector3(2.45,0.85,5.7), Color("#2F625A"))
	for z in [-2.25,2.25]:
		for x in [-1.25,1.25]:
			_cylinder(st, Vector3(x,0.37,z), 0.37, 0.22, Vector3.RIGHT, Color("#272B30"), 12)
			_cylinder(st, Vector3(x+signf(x)*0.12,0.37,z), 0.17, 0.03, Vector3.RIGHT, gold, 10)
	for z in [-2.35,-1.15,0.05,1.25,2.4]:
		_box(st, Vector3(0,1.9,z), Vector3(2.48,0.1,0.09), gold)
	for i in 3:
		var r := 0.98-i*0.22
		_box(st, Vector3(0,2.3+i*0.45,0.2), Vector3(r*2,0.43,r*2), Color("#33634C"))
	_box(st, Vector3(0,3.7,0.2), Vector3(0.25,0.25,0.25), gold)

static func _string(st: SurfaceTool, size: Vector3):
	if size.y > 1.0:  # tree wrap: vertical ribbons with warm bulbs
		for i in 6:
			var a := TAU*i/6.0
			var x := cos(a)*0.65
			var z := sin(a)*0.65
			_box(st, Vector3(x,1.5,z), Vector3(0.045,2.8,0.045), Color("#D3A36D"))
			for y in [0.4,1.0,1.6,2.2,2.8]:
				_box(st, Vector3(x,y,z), Vector3(0.12,0.12,0.12), Color("#FFE4A3"))
	else:
		var length := maxf(1.0,maxf(size.x,size.z))
		var along_z := size.z > size.x
		_box(st, Vector3.ZERO, Vector3(0.035,0.035,length) if along_z else Vector3(length,0.035,0.035), Color("#53483C"))
		for i in clampi(int(length/0.55),2,40):
			var t := (i+0.5)/clampi(int(length/0.55),2,40)-0.5
			_box(st, Vector3(0,-0.09,t*length) if along_z else Vector3(t*length,-0.09,0), Vector3(0.1,0.15,0.1), Color("#FFE3A3"))

static func build(kind: String, size: Vector3) -> Node3D:
	if kind == "fireworks":
		return Node3D.new()
	var key := kind + ":" + str(size)
	if not meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"food_tent", "booth_tent", "produce_stall": _tent(st,kind)
			"stage": _stage(st)
			"food_truck":
				_box(st,Vector3(0,1.25,0),Vector3(5.7,2.1,2.5),Color("#D16A4B"))
				_box(st,Vector3(-1.9,1.5,-1.3),Vector3(1.2,1.0,0.05),Color("#9DC4C6"))
				_box(st,Vector3(1.05,1.55,-1.3),Vector3(2.3,0.85,0.06),Color("#32545A"))
				_box(st,Vector3(1.05,2.07,-1.5),Vector3(2.8,0.12,0.85),Color("#F2DCA7"))
				_box(st,Vector3(0,2.8,0),Vector3(6.0,0.16,2.7),Color("#F6E9D2"))
				for x in [-2.0,2.0]:
					for z in [-1.16,1.16]: _cylinder(st,Vector3(x,0.43,z),0.42,0.18,Vector3.FORWARD,Color("#29343B"),10)
			"art_pedestal":
				_box(st,Vector3(0,0.62,0),Vector3(1.7,1.2,1.7),Color("#E8E1D5"))
				_box(st,Vector3(0,1.24,0),Vector3(1.92,0.14,1.92),Color("#B8C8C4"))
				_cylinder(st,Vector3(0,1.98,0),0.52,1.2,Vector3.UP,Color("#4E8790"),10)
				_box(st,Vector3(0.42,2.57,0),Vector3(0.22,0.95,0.22),Color("#D8A85B"))
			"festival_banner":
				for x in [-2.15,2.15]: _box(st,Vector3(x,1.9,0),Vector3(0.12,3.8,0.12),Color("#416274"))
				_box(st,Vector3(0,2.65,0),Vector3(4.35,0.95,0.08),Color("#C35A4E"))
				_box(st,Vector3(0,2.12,0),Vector3(4.3,0.12,0.12),Color("#EDC775"))
			"trash_can":
				_cylinder(st,Vector3(0,0.47,0),0.38,0.9,Vector3.UP,Color("#4F6667"),10)
				_cylinder(st,Vector3(0,0.93,0),0.43,0.1,Vector3.UP,Color("#D6C89E"),10)
			"barrier":
				_box(st,Vector3(0,0.73,0),Vector3(2.5,0.67,0.12),Color("#E9E4D5"))
				for x in [-0.9,0.0,0.9]: _box(st,Vector3(x,0.74,-0.07),Vector3(0.34,0.64,0.04),Color("#D9784E"))
				for x in [-1.05,1.05]: _box(st,Vector3(x,0.28,0),Vector3(0.13,0.55,0.4),Color("#7D8586"))
			"ice_rink":
				_box(st,Vector3(0,0.02,0),Vector3(30,0.04,15),Color("#C8DFE3"))
				for x in [-15.0,15.0]: _box(st,Vector3(x,0.48,0),Vector3(0.12,0.92,15),Color("#E9E7DD"))
				for z in [-7.5,7.5]: _box(st,Vector3(0,0.48,z),Vector3(30,0.92,0.12),Color("#E9E7DD"))
				for x in [-15.0,15.0]: _box(st,Vector3(x,0.76,0),Vector3(0.13,0.13,15),Color("#547985"))
			"parade_float": _float(st)
			"marcher": _marcher(st)
			"string_lights": _string(st,size)
			"wreath":
				for i in 12:
					var a := TAU*i/12.0
					_box(st,Vector3(cos(a)*0.34,sin(a)*0.34,0),Vector3(0.18,0.18,0.12),Color("#2E6848"))
				_box(st,Vector3(0,-0.31,-0.12),Vector3(0.28,0.27,0.1),Color("#B7473A"))
			"stadium_lights":
				_box(st,Vector3(0,14,0),Vector3(0.6,28,0.6),Color("#8D9699"))
				_box(st,Vector3(0,28.5,0),Vector3(5.0,0.5,0.5),Color("#C9CBC6"))
				for x in [-1.8,-0.6,0.6,1.8]: _box(st,Vector3(x,28.5,-0.35),Vector3(0.65,0.65,0.15),Color("#FFF5CF"))
			_: return null
		st.generate_normals()
		var mesh := st.commit()
		mesh.surface_set_material(0,_material(kind in ["string_lights", "wreath", "stadium_lights"]))
		meshes[key] = mesh
	var root := Node3D.new()
	root.name = "FestivalArt"
	var mi := MeshInstance3D.new()
	mi.name = "FestivalMesh"
	mi.mesh = meshes[key]
	mi.visibility_range_end = 900.0
	root.add_child(mi)
	return root
