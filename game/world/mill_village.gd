extends RefCounted
## East side of the old mill. X is along the path toward the river,
## Z along the face of the grocery, south toward Hampton Avenue.
## The three parking bays, attached annex, second mill and coffee bar
## follow the county plan. The porch serves as the origin for this grid.
const BASE := Vector3(-1901.8,10.96875,-2703.7)
const YAW := PI*.04
const LOTS := "res://data/content/mill_village.json"
const RACKS := [Vector2(19.1,-6.2),Vector2(36.9,-6.)]
const REPAIR := Vector2(48.9,-6.7)
const POST := Vector2(52.9,-8.6)
const LAWN_PATH := [
	Vector2(47.9,26.0), Vector2(49.4,27.5), Vector2(51.4,31.2),
	Vector2(52.4,38.2), Vector2(56.2,43.4), Vector2(60.0,47.5), Vector2(65.4,51.6)
]
const SEATS := [Vector2(25.7,-.84),Vector2(31.5,-.84),Vector2(49.1,-.82)]
const RAIL := [Vector2(38.,.5), Vector2(52.,.5),Vector2(52.,18.3),Vector2(37.,18.3),Vector2(37.,13.3)]
const SHADE := [Vector2(25.9,-7.2),Vector2(34.8,1.17),Vector2(46.2,-6.93),
	Vector2(54.,1.5),Vector2(56.4,13.1),Vector2(48.3,22.),Vector2(36.,27.8),
	Vector2(9.8,22.),Vector2(-14.1,45.),Vector2(24.46,-32.2),Vector2(-27.771,-26.488),
	Vector2(28.4,23.89),Vector2(-6.3,-32.51),Vector2(20.35,47.57),Vector2(47.2,31.167),
	Vector2(-27.52,23.),Vector2(52.82,21.45),Vector2(-27.64,3.12),Vector2(51.36,-12.66)]
# Centers, number of bays, gap bitmask, nose direction (clockwise from north).
const PARKING := [
	[Vector2(14.9,-12.94),11,0b01000010010,0.],
	[Vector2(11.65,-26.75),10,0b0001100100,PI],
	[Vector2(-10.2,30.2),7,0b0010001,0.],
	[Vector2(-8.4,41.3),7,0b1001000,PI],
	[Vector2(22.9,22.5),9,0b000111000,PI*.5],
	[Vector2(-20.23,-19.4),11,0b10010001001,-PI*.5],
]
const BAY := 2.925

static func frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP,YAW),BASE)

static func plan(p: Vector2) -> Vector2:
	return (p-Vector2(BASE.x,BASE.z)).rotated(YAW)

static func world(p: Vector2) -> Vector2:
	return p.rotated(-YAW)+Vector2(BASE.x,BASE.z)

# A shallow fall east toward the river leaves the existing trail grade intact.
static func floor_y(u: float) -> float:
	return -.031*maxf(0.,u-15.)+.025*maxf(0.,-u-16.6)

static func foot(p: Vector2, rise := 0.) -> Vector3:
	return Vector3(p.x,floor_y(p.x)+rise,p.y)

static func grade(terrain):
	var img: Image = terrain.img
	if not img: return
	var px: float = terrain.px
	var mid := Vector2i((Vector2(BASE.x,BASE.z)-terrain.origin)/px)
	var span := ceili(88./px)
	for z in range(maxi(0,mid.y-span),mini(img.get_height(),mid.y+span)):
		for x in range(maxi(0,mid.x-span),mini(img.get_width(),mid.x+span)):
			var p := plan(terrain.origin+Vector2(x,z)*px)
			var outside := maxf(maxf(-26.-p.x,p.x-54.),maxf(-32.-p.y,p.y-49.))
			# The yard narrows where the trail curves around the loading
			# ramp. The last section of the walk is fitted to the trail.
			outside = maxf(outside,p.x-55.6-minf(0.,p.y+8.)*.445)
			var weight := 1.-smoothstep(4.85,14.5,outside)
			if weight>0.:
				var y := lerpf(img.get_pixel(x,z).r,BASE.y+floor_y(p.x),weight)
				img.set_pixel(x,z,Color(y,0.,0.))

static func replaces(p: Vector2) -> bool:
	# Both long red warehouses previously had generic four-storey shells.
	return p.distance_squared_to(Vector2(-1906.,-2711.))<55. or p.distance_squared_to(Vector2(-1940.,-2714.))<49.

static func reserve(w):
	for r: Rect2 in [Rect2(-26.2,-32.2,67.,82.5),Rect2(40.8,-16.,12.9,41.),Rect2(-50.,-32.,14.,44.)]:
		w._lm_keep_add(frame(),r)

static func homes(w):
	if not w.profiles.has("MONAGHAN") or w.house_catalog.is_empty(): return
	var profile: Dictionary = w.profiles.MONAGHAN.duplicate(true)
	profile.display_name = "Riverside and the mill villages"
	var pending := []
	for lot in JSON.parse_string(FileAccess.get_file_as_string(LOTS)):
		var pts := PackedVector2Array()
		for p in lot.p: pts.append(Vector2(p[0],p[1]))
		var c: Vector2 = w._centroid(pts)
		if w._under_landmark(c) or w._dt_covers(pts) or w.trail_corridor_hit(pts,w.SRT_CLEAR): continue
		if not w._poly_at(c).is_empty() or w._in_river_water(c,4.) or w._in_pond(c): continue
		var occupied := false
		for pt in pts:
			if not w._poly_at(pt).is_empty() or w.in_carriageway(pt,.5) or w._under_landmark(pt):
				occupied = true
				break
		if occupied: continue
		w._index_poly(pts)
		pending.append([pts,lot.street])
	# The same cottage kit, lot treatments and duplicate checks as the rest
	# of Greenville. Use a local seed so unrelated lots keep their paint.
	var old: int = w.rng.state
	w.rng.state = 805219
	for row in pending:
		var pts: PackedVector2Array = row[0]
		var bld := {"pts":pts, "h0":hash([pts[0].x,pts[0].y]), "type":"house",
			"hub":true,"street":row[1],"height":null,"levels":null,"nb":-1}
		if w._nb_house(bld,pts,profile,"RIVERSIDE"):
			var c: Vector2 = w._centroid(pts)
			w.bld_spots.append(pts[0]+(pts[0]-c).normalized()*2.)
	w.rng.state = old

static func bay_at(row: Array,i: int) -> Vector2:
	return row[0]+(Vector2.DOWN if absf(sin(row[3]))>.5 else Vector2.RIGHT)*i*BAY

static func park(w):
	var paints: Array = w.TRAFFIC_CARS.PAINTS
	var count := 0
	for j in PARKING.size():
		var row: Array = PARKING[j]
		for i in row[1]:
			if (int(row[2]) & (1<<i))!=0: continue
			var q := world(bay_at(row,i))
			var facing := Vector2.UP.rotated(row[3]-YAW)
			if (i+2*j)%3==2: facing *= -1.
			var model: String = w._parked_kind(w._hash01(i*107+37,j*83+21,2209))
			var paint: Color = paints[(i*3+j*7+int(i/3)*2)%paints.size()]
			if w._parked_add(q,facing,model,paint,Vector3.ONE): count+=1
	w.parked_stats["grocery"] = count

const PADS := [
	[Rect2(-26.,-30.,8.8,62.),.052,1],
	[Rect2(-17.2,-31.8,22.,1.1),.052,2],
	[Rect2(5.04,-30.4,35.56,19.89),.052,1],
	[Rect2(40.6,-22.46,4.7,11.95),.052,1],
	[Rect2(45.3,-15.59,3.91,5.08),.052,1],
	[Rect2(5.04,-10.51,44.17,2.91),.052,3],
	[Rect2(12.1,-7.6,42.93,1.75),.052,4],
	[Rect2(12.1,-5.85,43.5,3.86),.073,5],
	[Rect2(12.1,-1.99,8.91,20.),.052,3],
	[Rect2(21.01,-1.99,16.,17.91),.052,6],
	[Rect2(37.01,-1.99,15.1,2.49),.052,3],
	[Rect2(37.01,.5,15.1,17.8),.052,4],
	[Rect2(2.,18.01,19.01,7.81),.052,3],
	[Rect2(-17.2,25.82,38.21,22.78),.052,1],
	[Rect2(21.01,15.92,5.565,32.68),.052,1],
	[Rect2(31.4,18.317,16.51,30.735),.052,3],
	[Rect2(26.575,18.317,4.825,4.228),.052,3],
	[Rect2(26.575,28.101,4.825,16.102),.052,1],
	[Rect2(31.4,15.92,5.61,2.397),.052,6],
	[Rect2(49.21,-10.5,5.82,2.9),.052,3],
]
# Straight endpoints of the three curb cuts, measured in the same plane as the lots.
# Middle control points leave space for the trees by the trail and the power pole.
const ENTRIES := [
	[Vector2(30.55,-30.4),Vector2(31.14,-51.87),Vector2(25.53,-65.95),4.11,-.151],
	[Vector2(-21.6,-30.),Vector2(-20.44,-45.3),Vector2(-22.15,-58.57),4.4,-.157],
	[Vector2(9.25,48.6),Vector2(9.21,60.05),Vector2(13.28,71.31),4.49,.539],
]
const BOUNDS := Rect2(-1941.,-2781.,111.,160.)
static func beside_lawn_path(p: Vector2) -> bool:
	var q := plan(p)
	for i in LAWN_PATH.size() - 1:
		var foot := Geometry2D.get_closest_point_to_segment(q, LAWN_PATH[i], LAWN_PATH[i + 1])
		if foot.distance_squared_to(q) < 2.0 * 2.0:
			return true
	return false

static func paving(p: Vector2) -> float:
	var q:=plan(p)
	for row in PADS:
		if row[0].has_point(q): return row[1]
	return 0.

static func _solid(w, center: Vector3,size: Vector3,yaw:=0.):
	var shape:=BoxShape3D.new()
	shape.size=size
	w._collide(shape,frame()*Transform3D(Basis(Vector3.UP,yaw),center))

# The finger post at the fork north of Unity Park: one trail leads up to the cafe, the other back into the park. It stands
# straight ahead of whoever rides up from the park and points to the left, up the river (tools/bake_cafe_sign.gd).
const SIGN := Vector2(-1375.3,-1018.)
const SIGN_FRONT := Vector2(-.755,.656)
const SIGN_MESH := "res://world/market/cafe_sign.res"

static func signpost(w):
	var at:=Transform3D(Basis(Vector3.UP,SIGN_FRONT.angle_to(Vector2.DOWN)),w._at(SIGN))
	var shape:=BoxShape3D.new()
	shape.size=Vector3(1.96,2.05,.2)
	w._collide(shape,at.translated_local(Vector3.UP*1.025))
	w._multimesh("cafe_sign",SIGN_MESH,[at],"props",[0.,116.,0.,8.,64.],load(SIGN_MESH))

static func register(w):
	signpost(w)
	_solid(w,Vector3(-5.73,3.,-20.61),Vector3(21.34,8.,19.67))
	_solid(w,Vector3(-7.197,3.,18.23),Vector3(18.16,8.,11.62))
	_solid(w,Vector3(-14.34,2.36,1.03),Vector3(4.16,6.954,26.914))
	_solid(w,Vector3(-42.178,4.944,-10.32),Vector3(12.615,8.8,43.82))
	_solid(w,Vector3(15.04,1.37,11.782),Vector3(4.68,3.1,10.498))
	# The wide canvas roof beside the cafe, tilted the way it is built, so that the camera stays below it.
	var canvas:=BoxShape3D.new()
	canvas.size=Vector3(11.348,.24,6.912)
	w._collide(canvas,frame()*Transform3D(Basis(Vector3.UP,PI*.5),Vector3(17.38,0.,11.782))*Transform3D(Basis(Vector3.RIGHT,.07),Vector3(0.,3.24,-1.67)))
	_solid(w,foot(Vector2(39.331,42.16),1.751),Vector3(9.551,4.27,18.12),-PI*.014)
	_solid(w,foot(POST,1.219),Vector3(2.23,2.56,.346),.364)
	_solid(w,foot(REPAIR,.704),Vector3(.68,1.43,.422))
	for p:Vector2 in RACKS:
		_solid(w,foot(p+Vector2(0.,-.637),.512),Vector3(7.81,1.126,1.894))
	for p:Vector2 in SEATS:
		_solid(w,foot(p+Vector2(0.,.279),.528),Vector3(1.926,1.061,.114))
	for x:float in [24.89,30.13]:
		for z:float in [5.27,10.16]:
			_solid(w,foot(Vector2(x,z),.448),Vector3(2.46,.825,1.879),0. if x<25 else .271)
	for x:float in [22.7,32.49]:
		for z:float in [2.611,12.888]: _solid(w,foot(Vector2(x,z),2.22),Vector3(.202,4.56,.202))
	for row in [RAIL,[Vector2(31.877,.395),Vector2(37.,.395),Vector2(37.,9.97)]]:
		for i in row.size()-1:
			var a:Vector2=row[i]
			var b:Vector2=row[i+1]
			_solid(w,foot((a+b)*.5,.628),Vector3(a.distance_to(b),1.45,.154),-(b-a).angle())
	_solid(w,foot(Vector2(46.5,9.5),1.302),Vector3(3.251,2.662,2.526),.262)
	_solid(w,foot(Vector2(43.33,5.413),.51),Vector3(.779,1.,1.479),-.511)
	_solid(w,foot(Vector2(42.277,10.181),.412),Vector3(1.91,.812,3.513))
	for i in 7:
		var h := .275+.147*(i%3)
		_solid(w,foot(Vector2(40.42+i*1.195,14.677+sin(i)*.635),h*.5),Vector3(.57,h,.57))
	for p: Vector2 in SHADE:
		_solid(w,foot(p,1.66),Vector3(.383,3.52,.383))

static func kiosk() -> Vector3:
	return frame() * (foot(POST,.061)+Vector3.BACK.rotated(Vector3.UP,.364)*1.21)

static func curb(w,start:Vector2,dir:Vector2) -> Vector2:
	# Approach the nearest actual curb, including on a compound bend.
	# Stop at the edge of neighboring yards on an unusually deep lot.
	for i in range(1,38):
		var q:=start+dir*float(i)*.68
		if w.in_carriageway(q,.18):
			var end:=q
			for j in 4:
				if w.in_carriageway(end,.024): end-=dir*.17
			return end
		if i>4 and not w._poly_at(q).is_empty(): return q-dir*.78
	return start+dir*4.5

static func paths(w):
	if w.server or w.bakery_stops.is_empty(): return
	var flags: Array=[]
	var beds: Array=[]
	for row in w.bakery_stops:
		var a:Vector2=row[2]
		var b:Vector2=row[3]
		var n:=maxi(1,roundi(a.distance_to(b)/1.169))
		var dir:=a.direction_to(b)
		var xaxis:=Vector3(dir.y,0.,-dir.x)
		var last:=Vector3(a.x,w.surface_y(a),a.y)
		for i in range(1,n+1):
			var p:=a.lerp(b,i/float(n))
			var v:=Vector3(p.x,w.surface_y(p),p.y)
			flags.append(Transform3D(Basis(xaxis,Vector3.UP,v-last),(last+v)*.5+Vector3.UP*.052))
			last=v
		if a.distance_to(b)<4.5: continue
		for s in [-1.,1.]:
			var k:Vector2=a+dir*2.851+dir.orthogonal()*(s*1.556)
			if w.in_carriageway(k,1.) or not w._poly_at(k).is_empty(): continue
			beds.append(Transform3D(Basis(xaxis,Vector3.UP,Vector3(dir.x,0.,dir.y)),w._at(k)))
	for item in [["porch_path",flags,108.],["porch_garden",beds,75.]]:
		var path:="res://world/market/%s.res"%item[0]
		w._multimesh(item[0],path,item[1],"props",[0.,item[2],0.,6.,88.],load(path))
