extends RefCounted
## The circular Lower Amphitheater directly west of Liberty Bridge.
## The ring in the county ortho surrounds a turf performance floor. Keep
## it open all year, including the two gaps leading into the garden walks.
const CENTER := Vector2(-71.24,74.44)
const APRON := 6.09
const RIM := 11.46
const RISER := .168
const FIRST := 8.34
const SECOND := 7.84
const STEPS := 96
const REGION := Rect2(-101.,52.,53.,78.)
const RES := "res://world/market/"
const PATHS := ["gis_0_0","gis_260_0"]
const FLOOR := "reedy_circle"
const SET := "summer_set"
const DECK := Vector3(CENTER.x,APRON+2.*RISER,CENTER.y)

static func grade(terrain:Node):
	var image:Image=terrain.img
	if not image: return
	var origin:Vector2=terrain.origin
	var px:float=terrain.px
	var a:=Vector2i(((CENTER-origin-Vector2(33.,22.))/px).floor())
	var b:=Vector2i(((CENTER-origin+Vector2(22.,54.))/px).ceil())
	for j in range(maxi(a.y,0),mini(b.y+1,image.get_height())):
		for i in range(maxi(a.x,0),mini(b.x+1,image.get_width())):
			var p:=origin+Vector2(i,j)*px-CENTER
			var r:=p.length()
			var w:=1.-smoothstep(14.2,21.6,r)
			if p.y>4.:
				# The lower lawn joins the river walk 9 m below the stage.
				# The old 4 m grid had a 2.9 m drop under the last panel of
				# the crosswalk, making it end abruptly on top of a wall.
				var south:=smoothstep(4.,13.,p.y)*(1.-smoothstep(41.,51.,p.y))
				var side:=smoothstep(-31.,-19.,p.x)*(1.-smoothstep(6.,15.2,p.x))
				w=maxf(w,side*south)
			if w>0.:
				var down:=smoothstep(14.22,46.62,p.y)
				var shelf:=smoothstep(13.,23.,-p.x)*(1.-smoothstep(25.,38.,p.y))
				var y:=APRON-.052-9.62*down*(1.-.51*shelf)
				image.set_pixel(i,j,Color(lerpf(image.get_pixel(i,j).r,y,w),0.,0.))

# The split GIS sections end either side of planting beds. Round the
# south walk around the lawn and bring its ends onto the two landings.
static func path_line(line:Dictionary)->Dictionary:
	if line.id not in ["gis_57_0","gis_53_0"]: return line
	var copy:=line.duplicate(true)
	if line.id=="gis_57_0":
		copy.pts=[[-63.8,82.4],[-64.4,85.2],[-66.1,87.63],[-69.7,88.65],
			[-72.55,88.55],[-75.69,88.83],[-78.30,90.14],[-80.4,93.05]]
	else:
		copy.pts.append_array([[-61.25,65.31],[-63.,67.7]])
	return copy

static func clear(p:Vector2, margin:=0.)->bool:
	if not REGION.has_point(p): return false
	if p.distance_squared_to(CENTER)<(RIM+margin+.50)*(RIM+margin+.50): return true
	# The lawn runs south to the junction by the river. Keep the
	# flanking trees, particularly those between the park and Main.
	var t:=Geometry2D.get_closest_point_to_segment(p,Vector2(-70.28,92.4),Vector2(-72.64,111.5))
	return t.distance_squared_to(p)<(8.6+margin)*(8.6+margin)

static func floor_y(p:Vector2)->float:
	var d:=p-CENTER
	if d.length_squared()>RIM*RIM: return NAN
	# Use the actual polygon's apothem on the two small steps. A circular
	# test would miss up to 6 mm at the centre of a stone.
	var sector:=TAU/STEPS
	var k:=d.length()*cos(fposmod(d.angle(),sector)-sector*.5)/cos(sector*.5)
	if k>RIM: return NAN
	return APRON + (2.*RISER if k<SECOND else RISER if k<FIRST else 0.)

static func connect_paths(profiles:Array):
	for path in profiles:
		if path.id not in ["gis_55_0","gis_57_0","gis_53_0"]: continue
		for i in path.P.size():
			var p:Vector2=path.P[i]
			if path.id=="gis_53_0":
				# The full bend takes up the height difference so the west
				# terrace joins without a step or a kink across its width.
				path.h[i]=lerpf(path.h[i],APRON-.018,smoothstep(40.,61.,p.y))
				continue
			if not REGION.has_point(p): continue
			var r:=p.distance_to(CENTER)
			if r>15.8: continue
			# The GIS paths stop inside the stone border. Slip the last
			# panel just beneath the flagstones, with a shallow approach.
			path.h[i]=lerpf(APRON-.018,path.h[i],smoothstep(11.72,15.8,r))

static func install(district:Node3D):
	var stage:=MeshInstance3D.new()
	stage.name="LowerAmphitheater"
	stage.mesh=load(RES+FLOOR+".res")
	stage.position=Vector3(CENTER.x,APRON,CENTER.y)
	district.add_child(stage)
	var body:=StaticBody3D.new()
	body.name="StageSteps"
	stage.add_child(body)
	var shape:=CollisionShape3D.new()
	shape.shape=load(RES+FLOOR+"_collision.res")
	body.add_child(shape)
	district.collision_count+=1
