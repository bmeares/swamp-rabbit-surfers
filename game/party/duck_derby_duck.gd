extends RefCounted
# Low-poly rubber duck: primitives merged into ONE vertex-coloured mesh (one draw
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
	m.roughness=.32
	m.metallic_specular=.6
	return m

static func body_color(lane: int) -> Color: return BODY_COLORS[posmod(lane,BODY_COLORS.size())]

static func mesh(lane: int,team: int,scale:=1.0) -> ArrayMesh:
	var parts: Array=[]
	var c:=body_color(lane)
	var wing:=c.darkened(.12)
	_sphere(parts,Vector3(0,.3,.05),Vector3(.62,.42,.78),c)             # body
	_sphere(parts,Vector3(0,.2,.12),Vector3(.58,.3,.7),c.darkened(.04))  # belly
	_cone(parts,Vector3(0,.48,.72),Vector3(-1.0,0,0),.24,.32,c)          # tail
	_sphere(parts,Vector3(.5,.38,.12),Vector3(.12,.2,.42),wing)          # wings
	_sphere(parts,Vector3(-.5,.38,.12),Vector3(.12,.2,.42),wing)
	_sphere(parts,Vector3(0,.86,-.36),Vector3(.36,.34,.36),c)             # head
	_sphere(parts,Vector3(0,.78,-.74),Vector3(.2,.07,.2),BEAK)            # beak
	_sphere(parts,Vector3(0,.72,-.7),Vector3(.15,.05,.14),BEAK.darkened(.15))
	for side in [-1.0,1.0]:
		_sphere(parts,Vector3(.19*side,.95,-.62),Vector3(.085,.1,.06),Color.WHITE)
		_sphere(parts,Vector3(.2*side,.96,-.67),Vector3(.045,.06,.03),INK)
	_accessory(parts,ACCESSORIES[posmod(lane,ACCESSORIES.size())],c)
	if team in [0,1]:
		_box(parts,Vector3(0,.95,.86),Vector3(.03,.5,.03),INK)                   # pennant pole
		_box(parts,Vector3(0,1.1,1.0),Vector3(.02,.22,.28),TEAM_COLORS[team])   # pennant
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

static func _sphere(parts: Array,at: Vector3,size: Vector3,color: Color):
	var m:=SphereMesh.new();m.radius=1.0;m.height=2.0;m.radial_segments=12;m.rings=6
	parts.append([m.get_mesh_arrays(),Transform3D(Basis.from_scale(size),at),color])
static func _cone(parts: Array,at: Vector3,euler: Vector3,radius: float,height: float,color: Color):
	var m:=CylinderMesh.new();m.top_radius=0.0;m.bottom_radius=radius;m.height=height;m.radial_segments=8;m.rings=1
	parts.append([m.get_mesh_arrays(),Transform3D(Basis.from_euler(euler),at),color])
static func _cyl(parts: Array,at: Vector3,radius: float,height: float,color: Color,top:=-1.0,euler:=Vector3.ZERO):
	var m:=CylinderMesh.new();m.top_radius=radius if top<0 else top;m.bottom_radius=radius;m.height=height;m.radial_segments=10;m.rings=1
	parts.append([m.get_mesh_arrays(),Transform3D(Basis.from_euler(euler),at),color])
static func _box(parts: Array,at: Vector3,size: Vector3,color: Color,euler:=Vector3.ZERO):
	var m:=BoxMesh.new();m.size=size
	parts.append([m.get_mesh_arrays(),Transform3D(Basis.from_euler(euler),at),color])

static func _accessory(parts: Array,kind: String,c: Color):
	match kind:
		"top_hat":
			_cyl(parts,Vector3(0,1.18,-.36),.28,.04,INK)
			_cyl(parts,Vector3(0,1.36,-.36),.17,.34,INK)
			_cyl(parts,Vector3(0,1.24,-.36),.175,.07,Color("d83a3a"))
		"sunglasses":
			for side in [-1.0,1.0]:_box(parts,Vector3(.15*side,.96,-.66),Vector3(.2,.12,.05),INK,Vector3(0,.25*side,0))
			_box(parts,Vector3(0,.98,-.69),Vector3(.12,.03,.03),INK)
		"scarf":
			_cyl(parts,Vector3(0,.62,-.3),.33,.12,Color("f7f2e8"))
			_cyl(parts,Vector3(0,.62,-.3),.335,.04,Color("2d2a6e"))
			_box(parts,Vector3(.2,.48,-.08),Vector3(.1,.26,.04),Color("2d2a6e"),Vector3(.3,0,.4))
		"party_hat":
			_cyl(parts,Vector3(0,1.36,-.36),.2,.46,Color("f7f2e8"),0.0)
			_cyl(parts,Vector3(0,1.27,-.36),.15,.07,Color("ff4f8b"))
			_sphere(parts,Vector3(0,1.6,-.36),Vector3(.07,.07,.07),Color("ff4f8b"))
		"captain":
			_cyl(parts,Vector3(0,1.19,-.36),.27,.16,Color("f7f2e8"))
			_cyl(parts,Vector3(0,1.12,-.36),.275,.05,INK)
			_box(parts,Vector3(0,1.12,-.62),Vector3(.3,.03,.16),INK)
		"bow":
			for side in [-1.0,1.0]:_cone(parts,Vector3(.14*side,1.2,-.28),Vector3(0,0,-PI*.5*side),.13,.24,Color("e8344e"))
			_sphere(parts,Vector3(0,1.2,-.28),Vector3(.06,.06,.06),Color("e8344e"))
