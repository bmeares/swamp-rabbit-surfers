extends RefCounted
## Bon Secours Wellness Arena, 650 N Academy St. Dress the City's own close
## mesh in place. Distances below are metres in the downtown survey frame.
## The district's 2025 master plan, existing views pp. 63 & 66, and the county
## ortho place the round entry east of the box office, opposite Beattie Place.

const SLUG := "dt_p0875_m0804"
const CIVIC = preload("res://world/civic_mesh.gd")
const TERRAIN := "res://world/terrain.gd"
const BUFF := Color("bba99a")
const SAND := Color("d5c1aa")
const BONE := Color("e8e5d9")
const CAP := Color("f7f6ef")
const TRIM := Color("bcc6c5")
const REVEAL := Color("52463e")
const FRAME := Color("243744")
const BLUE := Color("2263a0")
const INK := Color("10283d")
const NAME := "BON SECOURS WELLNESS ARENA"
# court_square.gdshader finish codes.
const BRICK := 2
const STONE := 3
const LETTER := 7
const METAL := 8
const GLASS := 13
# The east bank drops off sharply beyond x912. Keep both concrete pads
# on the flat portions shared by the 4 m terrain and the software 8 m mesh.
const PLAZAS := [Rect2i(840,-736,24,16), Rect2i(896,-748,16,12)]
const PAVING_LIFT := .058
const UVS := [Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]

# One survey facet, +X across the wall as seen from the street, +Z out.
class Bay:
	var st: SurfaceTool
	var xf: Transform3D
	var length: float

	func _init(surface: SurfaceTool, origin: Vector3, a: Vector2, b: Vector2):
		st = surface
		var right := Vector3(b.x-a.x,0,b.y-a.y).normalized()
		xf = Transform3D(Basis(right,Vector3.UP,right.cross(Vector3.UP)),Vector3(a.x,0,a.y)-origin)
		length = a.distance_to(b)

	func face(x: float, end: float, low: float, high: float, depth: float, color: Color, finish := 0, seed := .0):
		st.set_uv2(Vector2(finish/16.,seed))
		CIVIC.quad(st,xf*Vector3(x,low,depth),xf*Vector3(end,low,depth),
			xf*Vector3(end,high,depth),xf*Vector3(x,high,depth),color,UVS)

	# The back is embedded in the surveyed wall. Return the two sides and
	# soffit so the canopy casts a real shadow over the ticket windows.
	func ledge(x: float, end: float, low: float, high: float, depth: float, color: Color):
		face(x,end,low,high,depth,color)
		var a := xf * Vector3(x,low,-.09)
		var b := xf * Vector3(end,low,-.09)
		var f := xf.basis.z * (depth+.09)
		var u := Vector3.UP * (high-low)
		CIVIC.quad(st,a,a+f,a+f+u,a+u,color)
		CIVIC.quad(st,b+f,b,b+u,b+f+u,color)
		CIVIC.quad(st,a+u+f,b+u+f,b+u,a+u,color)
		CIVIC.quad(st,a,b,b+f,a+f,color.darkened(.21))

	func curtain(l: float, r: float, bottom: float, top: float, panes: int):
		var width := (r-l)/panes
		for i in panes:
			var x := l+i*width
			face(x,x+width,bottom,top,.105,FRAME,GLASS,.48+.19*(i%2))
			face(x,x+.059,bottom,top,.139,TRIM,METAL)
		for i in range(1,5):
			var y := lerpf(bottom,top,i/5.)
			face(l,r,y-.036,y+.036,.15,TRIM,METAL)
		face(r-.059,r,bottom,top,.139,TRIM,METAL)

	func doors(mid: float, y: float):
		face(mid-1.18,mid+1.18,y-.2,y+2.5,.17,FRAME)
		face(mid-1.11,mid+1.11,y-.2,y+2.42,.19,CAP,METAL)
		for x: float in [mid-.52,mid+.52]:
			face(x-.466,x+.466,y+.19,y+2.31,.21,FRAME,GLASS,.68)
			face(x-.466,x+.466,y+.93,y+1.01,.23,TRIM,METAL)
			var pull := x+signf(mid-x)*.36
			face(pull-.035,pull+.035,y+.81,y+1.36,.26,CAP,METAL)

	func lettering(words: String, x: float, y: float, z: float, width: float, height: float, tint: Color, radius := .0):
		# Bend the channel letters onto the drum, keeping the whole sign in
		# the same opaque draw as the stone. UV2 lights them after sunset.
		var letters := TextMesh.new()
		letters.font = ThemeDB.fallback_font
		letters.font_size = 64
		letters.depth = 0.
		letters.curve_step = 6.
		letters.text = words
		var bounds := letters.get_aabb()
		var center := bounds.get_center()
		st.set_color(tint)
		st.set_uv(Vector2.ZERO)
		st.set_uv2(Vector2(LETTER/16.,0))
		st.set_normal(xf.basis.z)
		for pt: Vector3 in letters.get_faces():
			var along := (pt.x-center.x)*width/bounds.size.x
			var up := (pt.y-center.y)*height/bounds.size.y
			var bend := Vector3(along,0,0)
			if radius > 0.:
				bend = Vector3(sin(along/radius),0,cos(along/radius)-1.)*radius
			st.add_vertex(xf*(Vector3(x,y+up,z)+bend))

	func marquee(signed_bay: bool):
		var m := length*.5
		ledge(.05,length-.05,24.62,25.14,1.5,BLUE)
		face(.05,length-.05,24.62,24.68,1.52,TRIM)
		if signed_bay: lettering("BOX OFFICE",m,24.91,1.54,2.28,.29,CAP)

	func tickets(y: float, signed_bay: bool):
		var n := maxi(1,roundi(length/3.6))
		var width := length/n
		for i in n:
			var x := i*width
			curtain(x+.31,x+width-.31,y+.96,28.82,2)
			ledge(x+.28,x+width-.28,y+.9,y+.99,.36,SAND)
			face(x,x+.27,y-.3,29.3,.21,BUFF,BRICK)
		marquee(signed_bay)

	func entrance(y: float):
		var m := 1.963 # projected distance from the west end of the facet
		curtain(.11,length-.11,y-.24,28.77,4)
		doors(m,y)
		ledge(0.,length,24.54,25.23,1.57,BLUE)
		face(0.,length,24.54,24.61,1.59,CAP)
		lettering("CONCERTS",length*.5,24.91,1.61,2.85,.38,CAP)
		for x: float in [m-.69,m+.69]:
			face(x-.22,x+.22,24.27,24.36,.216,Color("ffe7aa"),6)
		for x in [.16,length-.16]:
			face(x-.15,x+.15,y-.3,28.9,.18,SAND,STONE)
			CIVIC.beam(st,xf*Vector3(x,25.20,1.42),xf*Vector3(x,26.09,.1),.059,TRIM)

	# Backlit show cards in the blank bays beside the playable double door.
	func showbill(mid: float, paper: Color, ink: Color):
		var y := 22.37
		ledge(mid-.91,mid+.91,y-.08,y+2.9,.16,FRAME)
		face(mid-.83,mid+.83,y,y+2.82,.18,paper)
		lettering("LIVE",mid,y+2.34,.23,1.26,.46,CAP)
		st.set_uv2(Vector2.ZERO)
		# A single geometric quaver on a diagonal bar of light.
		CIVIC.quad(st,xf*Vector3(mid-.83,y+.3,.195),xf*Vector3(mid+.83,y+.7,.195),
			xf*Vector3(mid+.83,y+1.45,.195),xf*Vector3(mid-.83,y+1.05,.195),ink)
		face(mid+.067,mid+.18,y+.65,y+1.83,.21,CAP)
		CIVIC.quad(st,xf*Vector3(mid+.18,y+1.57,.21),xf*Vector3(mid+.53,y+1.35,.21),
			xf*Vector3(mid+.53,y+1.59,.21),xf*Vector3(mid+.18,y+1.83,.21),CAP)
		for j in 8:
			var t := TAU*j/8
			var c := Vector3(mid-.12,y+.66,.218)
			st.set_normal(xf.basis.z)
			st.set_color(CAP)
			st.set_uv(Vector2.ZERO)
			for pt in [c,c+Vector3(.31*cos(t+PI/4),.22*sin(t+PI/4),0),c+Vector3(.31*cos(t),.22*sin(t),0)]:
				st.add_vertex(xf*pt)
		face(mid-.45,mid+.45,y+.17,y+.22,.22,CAP)

	func rotunda(index: int):
		# Alternating square clerestory lights, block piers and shadowed
		# glazed portals. Stay on the cylinder's existing solid hit boundary.
		var m := length*.5
		face(-.03,length+.03,32.37,32.58,.15,CAP)
		face(-.03,length+.03,30.15,30.23,.13,TRIM)
		ledge(-.03,length+.03,28.14,28.36,.45,CAP)
		if index%2 == 0:
			face(m-.78,m+.78,30.56,32.10,.17,FRAME)
			face(m-.68,m+.68,30.66,31.99,.19,INK,GLASS,.38)
		if index%3 == 1:
			ledge(.34,length-.34,20.,28.13,.41,BONE)
			for k in 7:
				var y := 21.66+k*.943
				face(.34,length-.34,y,y+.044,.43,Color("a9a59e"))
		else:
			curtain(-.02,length+.02,20.,28.1,2)
			doors(m,20.82)

	# Three blue blades beside the channel letters on both elevations.
	func emblem(mid: float, depth: float):
		face(mid-.31,mid+.31,34.01,37.64,depth,BLUE)
		for side: float in [-1.,1.]:
			CIVIC.quad(st,xf*Vector3(mid+side*.29,34.63,depth),
				xf*Vector3(mid+side*1.72,35.56,depth),
				xf*Vector3(mid+side*1.72,36.47,depth),
				xf*Vector3(mid+side*.29,35.55,depth),BLUE)

# These indices are facets of the outer survey ring, starting just north of
# Furman. The bake tracks the catalog as well as the two source GLBs.
static func _fronts(st: SurfaceTool, origin: Vector3, ring: PackedVector2Array):
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i+1)%ring.size()]
		if a.distance_to(b)<1.2: continue
		var bay := Bay.new(st,origin,a,b)
		var span := bay.length
		if i>=24 and i<=36:
			bay.rotunda(i)
			continue
		# A limestone belt and two recessed courses follow both long elevations.
		bay.face(-.02,span+.02,29.17,29.36,.12,SAND)
		bay.face(-.02,span+.02,29.08,29.17,.12,REVEAL)
		for y in [26.9,28.0]: bay.face(-.02,span+.02,y,y+.075,.073,REVEAL)
		if i==12:
			bay.showbill(span-4.13,Color("284866"),Color("219497"))
			bay.showbill(span-1.78,Color("863b4e"),Color("ec904e"))
		elif i==13:
			# lifestyle.entry() snaps to x853.21, z-733.71 on this very facet.
			bay.entrance(21.69)
		elif i>=14 and i<=19:
			bay.tickets(21.5-(i-14)*.13,i in [14,17])
		elif i in [21,39,48,51,61]:
			bay.curtain(.18,span-.18,20.,29.16,5)
			bay.doors(span*.5,20.84)
		elif i in [3,4]:
			bay.curtain(.16,span-.16,21.,29.,6)
			bay.doors(span*.5,21.35)
			bay.ledge(.0,span,27.,29.7,.44,BONE)
			if i==3: bay.lettering("FURMAN",span*.5,28.4,.47,5.2,.95,INK)
		elif i==75 or i==41:
			var m := span*.5
			bay.curtain(m-4.7,m+4.7,24.,25.65,7)
			for y in [22.25,23.25,26.25]: bay.face(0.,span,y,y+.092,.115,REVEAL)

static func _crown(st: SurfaceTool, origin: Vector3):
	# Fitted to the upper south arc, radius 41.95 m. The second set of
	# letters follows the straight western tangent towards Church Street.
	var south := Bay.new(st,origin,Vector2(869.9,-743.22),Vector2(870.9,-743.22))
	south.lettering(NAME,0.,35.94,.0,32.,1.78,INK,42.25)
	var mark := Bay.new(st,origin,Vector2(852.14,-746.97),Vector2(856.10,-745.34))
	mark.emblem(.08,.05)
	var west := Bay.new(st,origin,Vector2(841.39,-843.62),Vector2(824.,-801.38))
	west.lettering(NAME,west.length*.5,35.94,.17,32.,1.78,INK)
	west.emblem(west.length*.5-18.5,.17)
	var east := Bay.new(st,origin,Vector2(906.78,-765.53),Vector2(924.18,-807.43))
	east.lettering(NAME,east.length*.5,35.94,.19,32.,1.78,INK)
	east.emblem(east.length*.5-18.5,.19)
	for i in range(-5,13):
		var a := i*.094
		var b := a+.094
		var center := Vector2(869.9,-785.47)
		var bay := Bay.new(st,origin,center+Vector2(sin(a),cos(a))*42.16,center+Vector2(sin(b),cos(b))*42.16)
		bay.face(.0,bay.length,37.23,37.39,.0,TRIM)
		bay.face(.0,bay.length,30.17,32.28,.0,FRAME,GLASS,.54)
		bay.face(.0,.082,30.17,37.23,.024,TRIM)
	for wall in [west,east]:
		wall.face(0.,wall.length,37.23,37.39,.11,TRIM)
		wall.face(0.,wall.length,30.17,32.28,.11,FRAME,GLASS,.54)

# Two flush concrete forecourts. Use the terrain sampler and its NW-SE
# diagonal so these are paint over the playable grade, below the raised
# sidewalks. Stop before the drive and the steep east bank.
static func _forecourts(st: SurfaceTool, origin: Vector3):
	var ground = load(TERRAIN).new()
	st.set_uv2(Vector2.ZERO)
	for pad: Rect2i in PLAZAS:
		for x in range(pad.position.x,pad.end.x,4):
			for z in range(pad.position.y,pad.end.y,4):
				var a := Vector3(x,ground.height(x,z)+PAVING_LIFT,z)-origin
				var b := Vector3(x,ground.height(x,z+4)+PAVING_LIFT,z+4)-origin
				var c := Vector3(x+4,ground.height(x+4,z+4)+PAVING_LIFT,z+4)-origin
				var d := Vector3(x+4,ground.height(x+4,z)+PAVING_LIFT,z)-origin
				var border := x==pad.position.x or x+4==pad.end.x or z+4==pad.end.y
				var tint := Color("b1a397") if border else Color("c9bfb2")
				CIVIC.quad(st,a,b,c,d,tint.darkened(.017*posmod(x+z,3)))
	ground.free()

static func build(source: Mesh, origin: Vector3, ring: PackedVector2Array) -> ArrayMesh:
	# The downtown importer stores the wall top in UV2.y. Reuse the 2,379
	# City triangles, including all the rooftop machinery and the skirt.
	var arrays := source.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var finishes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in colors.size():
		var top := finishes[i].y
		var code := 0
		if absf(normals[i].y)>.5:
			colors[i] = Color("d3d2c8")
		elif top>36.:
			colors[i] = BONE
		elif top>32.8:
			colors[i] = CAP
			code = STONE
		else:
			colors[i] = BUFF
			code = BRICK
		finishes[i] = Vector2(code/16.,.0)
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV2] = finishes
	arrays[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fronts(st,origin,ring)
	_crown(st,origin)
	_forecourts(st,origin)
	st.index()
	var detail := st.commit_to_arrays()
	var indices: PackedInt32Array = detail[Mesh.ARRAY_INDEX]
	for i in indices.size(): indices[i]+=colors.size()
	arrays[Mesh.ARRAY_INDEX].append_array(indices)
	for field in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2]:
		arrays[field].append_array(detail[field])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


# Invoked only by the prepared-city bake and its independent geometry check.
# The imported LODs differ by 59 mm at their centres. Use the actual far
# centre on both sides of the 150 m switch and include the projecting awnings.
static func prepare(record: Dictionary, host: Node3D):
	var p: Array = record.position
	var origin := Vector3(p[0],p[1],p[2])
	var wall: MeshInstance3D = host.get_node(SLUG)
	var far: Node3D = load(record.lod1).instantiate()
	var center: Vector3 = far.get_node(SLUG+"_lod1").mesh.get_aabb().get_center()
	far.free()
	wall.mesh = build(wall.mesh,origin,record.footprint[0])
	var bounds := wall.mesh.get_aabb()
	var half := (bounds.end-center).max(center-bounds.position)
	wall.custom_aabb = AABB(center-half,2.*half).grow(.04)
	host.set_meta("wellness_arena",true)
