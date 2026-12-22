extends RefCounted
# Rubber duck: sculpted parts merged into ONE vertex-coloured mesh (one draw
# call per duck), cached per look. Front is -Z, waterline at y=0, ~1.45 m long.
# Identity beyond hue (colour-blind safe): a per-lane accessory, a big side number
# and a team pennant on the tail.
const ACCESSORIES:=["top_hat","sunglasses","scarf","party_hat","captain","bow"]
const BODY_COLORS:=[Color("ffd23f"),Color("3fb8ff"),Color("ff6b5a"),Color("b07cff"),Color("5ee08a"),Color("ff9ad2")]
const TEAM_COLORS:=[Color("3d7fe0"),Color("f0b429")]
const BEAK:=Color("ff8a1f")
const INK:=Color("1d1a22")
# No static resource caches (they outlive the scene tree): callers keep what they build.
static func material() -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true
	m.vertex_color_is_srgb=true
	m.roughness=.32
	m.metallic_specular=.6
	return m

static func body_color(lane: int) -> Color: return BODY_COLORS[posmod(lane,BODY_COLORS.size())]

static func mesh(lane: int,team: int,scale:=1.0) -> ArrayMesh:
	var parts: Array=[]
	var c:=body_color(lane)
	# A single rounded shell, with a raised stern and a taper below the
	# waterline. Keep the silhouette intact when a wave lifts a racer.
	_blob(parts,Vector3(0,.276,.036),Vector3(.57,.431,.71),c,0.,.18)
	for side: float in [-1.,1.]:
		_blob(parts,Vector3(.134*side,.501,.617),Vector3(.153,.157,.291),c,-.557,.33)
		_blob(parts,Vector3(.465*side,.31,.086),Vector3(.155,.204,.38),c.darkened(.067),-.21,.22)
		for i in 2:
			_blob(parts,Vector3(.571*side,.333-.065*i,.147+.043*i),Vector3(.042,.042,.171-.042*i),c.lightened(.12),-.24,.2)
	var face:=Vector3(0,.854,-.341)
	_blob(parts,face,Vector3(.417,.386,.4),c)
	# A curved bill with a fine dark line and two nostrils. The cheeks
	# and catchlights use the same proportions as the riders.
	_blob(parts,Vector3(0,.726,-.744),Vector3(.181,.048,.146),Color("f08024"),-.033)
	_blob(parts,Vector3(0,.752,-.762),Vector3(.203,.023,.162),Color("a33b25"),.074)
	_blob(parts,Vector3(0,.786,-.753),Vector3(.211,.054,.182),BEAK,.11)
	for side: float in [-1.,1.]:
		_blob(parts,Vector3(.073*side,.832,-.798),Vector3(.014,.008,.018),Color("b65621"))
		_blob(parts,Vector3(.281*side,.804,-.634),Vector3(.052,.026,.034),c.lerp(Color("ff7754"),.62))
		if ACCESSORIES[posmod(lane,ACCESSORIES.size())] != "sunglasses":
			var eye:=Vector3(.206*side,.927,-.681)
			_blob(parts,eye,Vector3(.049,.064,.046),INK)
			_blob(parts,eye+Vector3(.007,.021,-.039),Vector3.ONE*.015,Color("fff7df"))
	_accessory(parts,ACCESSORIES[posmod(lane,ACCESSORIES.size())],c)
	if team in [0,1]:
		_box(parts,Vector3(0,.95,.86),Vector3(.026,.56,.026),INK)                   # pennant pole
		_box(parts,Vector3(0,1.1,1.0),Vector3(.012,.181,.287),TEAM_COLORS[team])
		_sphere(parts,Vector3(0,1.242,.86),Vector3.ONE*.027,Color("fff2ce"))   # pennant
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	var verts:=PackedVector3Array();var normals:=PackedVector3Array();var colors:=PackedColorArray();var indices:=PackedInt32Array()
	for part: Array in parts:
		var source: Array=part[0];var xf: Transform3D=part[1];var color: Color=part[2]
		var base:=verts.size()
		var sv: PackedVector3Array=source[Mesh.ARRAY_VERTEX];var sn: PackedVector3Array=source[Mesh.ARRAY_NORMAL]
		var normal_basis:=xf.basis.inverse().transposed()
		for i in sv.size():
			verts.append(xf*sv[i]*scale);normals.append((normal_basis*sn[i]).normalized());colors.append(color)
		for index: int in source[Mesh.ARRAY_INDEX]:indices.append(base+index)
	arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=indices
	var out:=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	out.surface_set_material(0,material())
	return out

## A wild mallard (scenery): brown body, green head, no props.
static func mallard() -> ArrayMesh:
	var parts: Array=[]
	_sphere(parts,Vector3(0,.18,0),Vector3(.2,.14,.32),Color("7a6048"))
	_sphere(parts,Vector3(0,.34,-.24),Vector3(.11,.11,.12),Color("1f6b3a"))
	_sphere(parts,Vector3(0,.32,-.37),Vector3(.05,.025,.07),Color("e3b23c"))
	_cone(parts,Vector3(0,.22,.3),Vector3(-1.2,0,0),.08,.14,Color("4d3a2c"))
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	var verts:=PackedVector3Array();var normals:=PackedVector3Array();var colors:=PackedColorArray();var indices:=PackedInt32Array()
	for part: Array in parts:
		var source: Array=part[0];var xf: Transform3D=part[1];var base:=verts.size()
		var sv: PackedVector3Array=source[Mesh.ARRAY_VERTEX];var sn: PackedVector3Array=source[Mesh.ARRAY_NORMAL]
		for i in sv.size():verts.append(xf*sv[i]);normals.append((xf.basis.inverse().transposed()*sn[i]).normalized());colors.append(part[2])
		for index: int in source[Mesh.ARRAY_INDEX]:indices.append(base+index)
	arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=indices
	var out:=ArrayMesh.new();out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays);out.surface_set_material(0,material())
	return out

static func _blob(parts: Array, at: Vector3, size: Vector3, color: Color, tilt:=.0, taper:=.0):
	var m:=SphereMesh.new()
	m.radius=1.
	m.height=2.
	m.radial_segments=20 if size.x>.32 else 12
	m.rings=13 if size.x>.32 else 6
	var arrays:=m.get_mesh_arrays()
	if taper!=.0:
		var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		for j in v.size():
			var p:=v[j]
			var scale:=1.-p.z*taper
			# Apply the inverse transpose of the taper to keep smooth highlights.
			var n:=normals[j]
			n.x/=scale
			n.y/=scale
			n.z+=taper*(p.x*n.x+p.y*n.y)
			normals[j]=n.normalized()
			v[j]=Vector3(p.x*scale,p.y*scale,p.z)
		arrays[Mesh.ARRAY_VERTEX]=v
		arrays[Mesh.ARRAY_NORMAL]=normals
	parts.append([arrays,Transform3D(Basis(Vector3.RIGHT,tilt)*Basis.from_scale(size),at),color])

static func _sphere(parts: Array,at: Vector3,size: Vector3,color: Color):
	var m:=SphereMesh.new();m.radius=1.0;m.height=2.0;m.radial_segments=12;m.rings=6
	parts.append([m.get_mesh_arrays(),Transform3D(Basis.from_scale(size),at),color])
static func _cone(parts: Array,at: Vector3,euler: Vector3,radius: float,height: float,color: Color):
	var m:=CylinderMesh.new();m.top_radius=0.0;m.bottom_radius=radius;m.height=height;m.radial_segments=8;m.rings=1
	parts.append([m.get_mesh_arrays(),Transform3D(Basis.from_euler(euler),at),color])
static func _cyl(parts: Array,at: Vector3,radius: float,height: float,color: Color,top:=-1.0,euler:=Vector3.ZERO):
	var m:=CylinderMesh.new();m.top_radius=radius if top<0 else top;m.bottom_radius=radius;m.height=height;m.radial_segments=20;m.rings=1
	parts.append([m.get_mesh_arrays(),Transform3D(Basis.from_euler(euler),at),color])
static func _box(parts: Array,at: Vector3,size: Vector3,color: Color,euler:=Vector3.ZERO):
	var m:=BoxMesh.new();m.size=size
	parts.append([m.get_mesh_arrays(),Transform3D(Basis.from_euler(euler),at),color])

static func _accessory(parts: Array,kind: String,c: Color):
	match kind:
		"top_hat":
			_cyl(parts,Vector3(0,1.199,-.36),.309,.051,INK)
			_cyl(parts,Vector3(0,1.365,-.36),.203,.339,INK,.223)
			_cyl(parts,Vector3(0,1.276,-.36),.218,.092,Color("e24d3e"))
			_cyl(parts,Vector3(0,1.321,-.36),.219,.016,Color("ffce5a"))
		"sunglasses":
			for side: float in [-1.,1.]:
				_blob(parts,Vector3(.177*side,.96,-.719),Vector3(.155,.126,.043),Color("ffd05d"))
				_blob(parts,Vector3(.177*side,.96,-.729),Vector3(.138,.11,.046),INK)
				_blob(parts,Vector3(.177*side+.033,1.009,-.768),Vector3(.041,.012,.009),Color("79abcd"))
				_box(parts,Vector3(.322*side,.991,-.547),Vector3(.027,.043,.34),INK,Vector3(0,.46*side,0))
			_box(parts,Vector3(0,.98,-.742),Vector3(.131,.033,.032),INK)
		"scarf":
			_cyl(parts,Vector3(0,.62,-.3),.33,.12,Color("f7f2e8"))
			_cyl(parts,Vector3(0,.62,-.3),.335,.04,Color("2d2a6e"))
			_box(parts,Vector3(.2,.48,-.08),Vector3(.1,.26,.04),Color("2d2a6e"),Vector3(.3,0,.4))
		"party_hat":
			_cyl(parts,Vector3(0,1.36,-.36),.2,.46,Color("f7f2e8"),0.0)
			_cyl(parts,Vector3(0,1.27,-.36),.15,.07,Color("ff4f8b"))
			_sphere(parts,Vector3(0,1.6,-.36),Vector3(.07,.07,.07),Color("ff4f8b"))
		"captain":
			_cyl(parts,Vector3(0,1.228,-.36),.268,.163,Color("f7f2e8"))
			_cyl(parts,Vector3(0,1.164,-.36),.278,.056,INK)
			_blob(parts,Vector3(0,1.156,-.574),Vector3(.205,.023,.172),INK)
			_blob(parts,Vector3(0,1.214,-.63),Vector3(.046,.046,.013),Color("f5cc53"))
		"bow":
			for side in [-1.0,1.0]:_cone(parts,Vector3(.14*side,1.2,-.28),Vector3(0,0,-PI*.5*side),.13,.24,Color("e8344e"))
			_sphere(parts,Vector3(0,1.2,-.28),Vector3(.06,.06,.06),Color("e8344e"))
