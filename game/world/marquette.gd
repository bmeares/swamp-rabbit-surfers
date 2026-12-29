extends RefCounted
## Former Marquette Grocery, 720 Augusta. Greenville historic resources
## survey (March 2018), p. 103, and the City's 2026 roof outline.
const M = preload("res://world/civic_mesh.gd")
const CENTER := Vector2(-437.98,1124.19)
# The source extends through the game's Sullivan Street walk. Hold the
# south wall parallel to that walk, retaining the chamfer and rear jog.
const CORNER := Vector2(-425.94,1127.45)
const FRONT := Vector2(-423.94,1125.62)
const JOINT := Vector2(-424.22,1119.66)
const NORTH := Vector2(-425.5,1114.2)
const RING := [CORNER,FRONT,JOINT,NORTH,Vector2(-447.,1113.9),
	Vector2(-447.2,1122.5),Vector2(-445.1,1122.4),Vector2(-444.96,1127.04)]
const ROOF := 3.75
const BRICK := Color("bf4935a0")
const PAINT := Color("ed5838")
const TRIM := Color("d8462c")
const IRON := Color("1e2229")
const STEEL := Color("c8b591")

static func matches(fp: PackedVector2Array) -> bool:
	# Identify the retail lot by both ends of its chamfer, rear notch
	# and north edge, independent of winding or footprint file order.
	if fp.size()!=10: return false
	for p: Vector2 in [Vector2(-425.8,1132.),Vector2(-423.7,1130.1),Vector2(-445.,1126.7),NORTH,RING[4]]:
		if not fp.has(p): return false
	return true

static func reserve(w):
	var outline := PackedVector2Array(RING)
	w._index_poly(outline)
	var origin: Vector3 = w._at(CORNER,w.Y.main_walk)
	for part: PackedVector2Array in Geometry2D.decompose_polygon_in_convex(outline):
		var shape := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for p in part:
			for y in [-.6,ROOF]:
				points.append(Vector3(p.x-CORNER.x,y,p.y-CORNER.y))
		shape.points = points
		w._collide(shape,Transform3D(Basis.IDENTITY,origin))
	# A single draped concrete apron joins both entrances to the existing
	# 1.5 m sidewalk. Keep posts and parked cars out of the approaches.
	var walk := PackedVector2Array([NORTH,JOINT,FRONT,CORNER,RING[-1],
		Vector2(-445.,1128.1),Vector2(-423.4,1128.55),Vector2(-419.95,1125.7),
		Vector2(-419.76,1120.9),Vector2(-421.05,1114.2)])
	w._polys("plaza",[walk],w.Y.main_walk,w.COL.road)
	w._cw_add(Vector2(-423.3,1114.2),Vector2(-421.8,1126.5),2.35,"zone")

var st := SurfaceTool.new()
var face := Transform3D.IDENTITY

# Facing the building, local X runs right along each successive wall.
func _frame(a: Vector2, b: Vector2):
	var d := a.direction_to(b)
	var x := Vector3(d.x,0,d.y)
	face = Transform3D(Basis(x,Vector3.UP,x.cross(Vector3.UP)),Vector3(a.x-CORNER.x,0,a.y-CORNER.y))

func _panel(l: float,r: float,b: float,t: float,z: float,tint: Color,slant := 0.):
	M.quad(st,face*Vector3(l,b,z),face*Vector3(r,b,z),face*Vector3(r+slant,t,z),face*Vector3(l+slant,t,z),
		tint.srgb_to_linear(),[Vector2(l,b),Vector2(r,b),Vector2(r,t),Vector2(l,t)])

func _ledge(l: float,r: float,b: float,t: float,z: float,depth: float,tint: Color):
	tint = tint.srgb_to_linear()
	var a := face*Vector3(l,b,z)
	var u := face.basis.x*(r-l)
	var v := Vector3.UP*(t-b)
	var d := face.basis.z*depth
	M.quad(st,a,a+u,a+u+v,a+v,tint)
	M.quad(st,a+v,a+u+v,a+u+v-d,a+v-d,tint)
	M.quad(st,a-d,a+u-d,a+u,a,tint)
	M.quad(st,a-d,a,a+v,a+v-d,tint)
	M.quad(st,a+u,a+u-d,a+u+v-d,a+u+v,tint)

func _shoulder(l: float,r: float,top: float):
	_ledge(l,r,ROOF,top,.0,.24,TRIM)
	_panel(r,l,ROOF,top,-.24,BRICK)
	_ledge(l-.015,r+.015,top,top+.075,.045,.33,Color("643834"))

func _shell():
	for i in RING.size():
		var a: Vector2 = RING[i]
		var b: Vector2 = RING[(i+1)%RING.size()]
		_frame(a,b)
		var length := a.distance_to(b)
		_panel(0,length,-.6,ROOF,0,PAINT if i<3 else BRICK)
		if i==3 or i==7:
			# Both long walls step down towards the back.
			var tiers := [4.48,4.19,3.9] if i==3 else [3.9,4.25,4.88]
			for j in 3:
				_shoulder(length*j/3.,length*(j+1)/3.,tiers[j])
			var x := 3.3 if i==3 else length-4.1
			var cap: float = tiers[0 if i==3 else 2]+.25
			_ledge(x,x+.22,-.2,cap,.08,.26,TRIM)
			_ledge(x-.05,x+.27,cap,cap+.1,.12,.34,Color("783e35"))
			if i==7: _glass(length-1.72,length-.21,.47,1)
		else:
			_shoulder(0,length,4.88 if i<2 else (4.48 if i==2 else 3.9))
	var indices := Geometry2D.triangulate_polygon(PackedVector2Array(RING))
	st.set_normal(Vector3.UP)
	st.set_color(Color("ded7c6"))
	for index in indices:
		var p: Vector2 = RING[index]-CORNER
		st.add_vertex(Vector3(p.x,ROOF,p.y))

func _glass(l: float,r: float,sill: float,panes: int,door := false):
	var top := 2.92
	var step := (r-l)/panes
	_panel(l,r,sill,top,.024,IRON)
	for i in panes:
		var a := l+step*i
		var b := a+step
		var base := sill+.1
		var head := 2.27
		_panel(a+.045,b-.045,base,head,.043,Color("273849") if door else Color("314352"))
		_panel(a+.045,b-.045,head+.065,top-.075,.043,Color("26313e"))
		_panel(a+.045,b-.045,base,base+.28,.049,Color("456064"))
		# Partly drawn linen blinds on the older bank of display windows.
		if panes==4 and i in [0,3]:
			_panel(a+.055,b-.055,1.12,top-.075,.056,Color("ded4b8"))
			_panel(a+.055,b-.055,1.1,1.16,.06,Color("a99b85"))
		elif i%2==0 or door:
			_panel(a+.1,a+step*.22,base+.03,head-.03,.054,Color("53616b"),step*.47)
			_panel(a+step*.27,a+step*.32,base+.03,head-.03,.054,Color("637580"),step*.47)
		if door:
			var x := a+.16 if i else b-.16
			_ledge(x-.022,x+.022,.89,1.28,.122,.1,STEEL)
			_panel(a+.03,b-.03,sill+.03,sill+.14,.069,STEEL)
		else:
			_ledge(a-.025,a+.025,sill,top,.086,.075,IRON)
	if not door: _ledge(l-.035,r+.035,sill-.07,sill+.04,.126,.15,IRON)
	_ledge(l-.035,r+.035,top-.055,top+.04,.14,.15,IRON)

func _corner():
	_frame(CORNER,FRONT)
	var width := CORNER.distance_to(FRONT)
	_glass(.52,width-.52,-.035,2,true)
	# The black fabric hood over the chamfer is the only awning.
	var a := face*Vector3(.04,3.7,0)
	var u := face.basis.x*(width-.08)
	var d := face.basis.z*.86-Vector3.UP*.97
	M.quad(st,a+d,a+d+u,a+u,a,Color("272530").srgb_to_linear())
	for p: Vector3 in [a,a+u]:
		st.set_normal((d.cross(Vector3.DOWN)).normalized())
		st.set_color(IRON.srgb_to_linear())
		for v in [p,p-Vector3.UP*.97,p+d]: st.add_vertex(v)
	_ledge(.04,width-.04,2.51,2.74,.87,.065,IRON)
	# Small plain address numerals on the valance.
	for i in 3:
		var x := width*.5-.21+i*.15
		for j in 5:
			var row: int = [[7,1,2,2,2],[7,1,7,4,7],[7,5,5,5,7]][i][j]
			for k in 3:
				if row & (4>>k):
					_panel(x+k*.036,x+(k+1)*.036,2.695-(j+1)*.03,2.695-j*.03,.88,Color("fff7df"))
	_ledge(0,width,3.72,3.86,.15,.17,TRIM)

func build(w):
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shell()
	_corner()
	_frame(FRONT,JOINT)
	var span := FRONT.distance_to(JOINT)
	_glass(.5,span-.46,.47,4)
	_ledge(0,span,3.72,3.86,.15,.17,TRIM)
	_ledge(.42,span-.36,3.23,3.34,.23,.25,Color("ad392a"))
	for x in [.56,span-.53]:
		_ledge(x-.035,x+.035,3.05,3.72,.085,.11,Color("98352b"))
		_ledge(x-.095,x+.095,3.26,3.38,.24,.28,TRIM)
	_frame(JOINT,NORTH)
	var end := JOINT.distance_to(NORTH)
	_glass(.3,1.98,.12,2,true)
	_glass(2.08,end-.32,.61,3)
	_ledge(.23,end-.25,2.91,3.04,.22,.24,TRIM)
	st.index()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/pickwick.gdshader")
	var shop := M.emit(w,st,"Marquette",mat,540.)
	shop.position = w._at(CORNER,w.Y.main_walk)
