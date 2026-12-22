extends RefCounted
## Greenville Downtown Airport, 100 Tower Drive. Fitted to Greenville County
## orthophotography (2025). The road loops around the west face of the lobby.
## Local -Z faces the road, +X runs north, +Z runs out onto Tower Ramp.
const CENTER := Vector2(4554.,-546.6)
const YAW := PI*.5+.0453
const HEIGHT := 34.625
const LOT := Rect2(-35.,-18.,70.,31.)
const APRON := Rect2(-48.,9.,100.,55.)
const STAND := Vector2(12.,36.)
const AREA := Rect2(4518.,-610.,114.,132.)
const BAY := 2.94

static func frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP,YAW),Vector3(CENTER.x,HEIGHT,CENTER.y))

static func plan(p: Vector2) -> Vector2:
	return (p-CENTER).rotated(YAW)

static func world(p: Vector2) -> Vector2:
	return p.rotated(-YAW)+CENTER

static func reserved(p: Vector2) -> bool:
	if not AREA.has_point(p): return false
	var q:=plan(p)
	return LOT.grow(2.).has_point(q) or APRON.grow(3.).has_point(q)

static func grade(terrain):
	var img:Image=terrain.img
	if not img: return
	var px:float=terrain.px
	var corner:=Vector2i((AREA.position-terrain.origin)/px)
	var end:=Vector2i((AREA.end-terrain.origin)/px)+Vector2i.ONE
	for z in range(maxi(corner.y,0),mini(img.get_height(),end.y)):
		for x in range(maxi(corner.x,0),mini(img.get_width(),end.x)):
			var q:=plan(terrain.origin+Vector2(x,z)*px)
			var outside:=INF
			for rect:Rect2 in [LOT,APRON]:
				var d:=((q-rect.get_center()).abs()-rect.size*.5)
				outside=minf(outside,maxf(d.x,d.y))
			var w:=1.-smoothstep(5.,13.,outside)
			if w>0.:
				img.set_pixel(x,z,Color(lerpf(img.get_pixel(x,z).r,HEIGHT,w),0.,0.))

static func reserve(city):
	for rect:Rect2 in [LOT,APRON]:
		city._lm_keep_add(frame(),rect.grow(1.8))

static func paving(p:Vector2) -> float:
	var q:=plan(p)
	if absf(q.x)<19. and absf(q.y)<13.: return .155
	if APRON.has_point(q): return .098
	if LOT.has_point(q):
		if absf(q.x)<4.16 and q.y< -13.: return .135
		return .072
	return 0.

static func park(city):
	var paints:Array=city.TRAFFIC_CARS.PAINTS
	for side:float in [-1.,1.]:
		for i in 8:
			if (i+(1 if side<0 else 0))%4==1: continue
			var at:=world(Vector2((8.55+BAY*i)*side,-15.4))
			var model:String=city._parked_kind(city._hash01(i+31,87+int(side),923))
			var nose:=Vector2.UP.rotated(-YAW)
			city._parked_add(at,nose if i%3==1 else -nose,model,paints[(i*3+5+int(side))%paints.size()],Vector3.ONE)

# Unmarked parts of Tower Ramp just west of the two surveyed taxi lines.
# The two ends join the painted north-south line behind the parking bays.
static func links() -> Array:
	var paths:=[]
	for branch in [[Vector2(44.,55.3),Vector2(44.,59.5),Vector2(42.,65.5),
			Vector2(38.8,70.6),Vector2(34.,74.),Vector2(28.,77.4),Vector2(22.,81.2),Vector2(17.,85.8)],
			[Vector2(-40.,55.3),Vector2(-40.,60.5),Vector2(-39.,67.),Vector2(-36.,74.),
			Vector2(-32.,79.9),Vector2(-26.,85.3),Vector2(-27.,89.7)]]:
		var line:=[]
		for q:Vector2 in branch:
			var p:=world(q)
			line.append([p.x,p.y])
		line.append([4655.9,-557.4] if branch[0].x>0 else [4648.,-514.3])
		paths.append(line)
	return paths
