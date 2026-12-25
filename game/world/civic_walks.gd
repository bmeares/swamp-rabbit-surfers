extends RefCounted
## The Hyatt's main terrace is part of its landmark. The apron on the
## Main Street side holds Downtown Alive and Main Street Fridays.
const NOMA := Vector2(370.5,-862.9)
const NOMA_YAW := -244.8*PI/180.
const NOMA_COURT := [Vector2(-21,-30.39),Vector2(-21,-43),Vector2(-9,-55.6),
	Vector2(-6,-71.6),Vector2(.4,-79.4),Vector2(35.2,-43.9),Vector2(35.2,-30.39)]
const STAGE_PAD := Rect2(4.,-36.2,16.,7.2)
const STAGE := Vector2(12.,-36.)
const AUDIENCE := Vector2(11.,-48.8)
const BASE := "res://world/market/"
const PLANTED := "res://assets/v3/town/"      # the baked troughs with new plants in them (tools/replant_beds.gd)
const PEACE_SOIL := {-29.:.898,29.:3.020}     # the beds along Main Street before the Peace Center: x and height of the soil
const YOUNG_MAPLE := preload("res://assets/v2/foliage/canopy/red_maple_limbed_young.glb")
const STOPS := {"lanneau":"lanneau_norwood_funderburk_house","sirrine":"sirrine_stadium","noma":"hyatt_regency"}
const SIRRINE := Vector2(316.7,808.4)
const LANNEAU := Vector2(766.6,1366.6)

static func noma_point(q:Vector2)->Vector2:
	return NOMA + q.rotated(-NOMA_YAW)

static func lift(at:Vector2)->float:
	if preload("res://world/heritage_green.gd").BOUNDS.has_point(at):
		return preload("res://world/heritage_green.gd").lift(at)
	if at.distance_squared_to(NOMA)<6700.:
		var p:=(at-NOMA).rotated(NOMA_YAW)
		if p.y< -30.39 and Geometry2D.is_point_in_polygon(p,PackedVector2Array(NOMA_COURT)):
			return .122
	elif at.distance_squared_to(SIRRINE)<15500.:
		var p:=(at-SIRRINE).rotated(deg_to_rad(-9.7))
		if p.y< -87.99 and p.y> -121.39:
			var x:=absf(p.x)
			if p.y> -97. and x<minf(20.26,15.14+(p.y+97.)*1.164): return .084
			if p.y> -105.81 and x>6.2 and x<15.14+(p.y+97.)*1.014 and x>10.36+(p.y+97.)*1.026: return .089
			if x<6.2 or (x<22. and p.y< -118.91): return .123 if p.distance_squared_to(Vector2(0,-109))>18.75 else .178
	elif at.distance_squared_to(LANNEAU)<1040.:
		var p:=(at-LANNEAU).rotated(deg_to_rad(-273.1))
		if p.y< -9.79 and p.y> -31.22 and absf(p.x)<1.523+maxf(.0,13.11+p.y)*.376: return .096
	return 0.

static func build(places):
	var city:Node=places.city
	if city.lmx.has("peace_center"): _peace(places,city.lmx.peace_center)
	for key in STOPS:
		if not city.lmx.has(STOPS[key]): continue
		var frame:Transform3D=city.lmx[STOPS[key]]
		for suffix in ["_walk","_beds"]:
			var item:=MeshInstance3D.new()
			item.name=key+suffix
			item.mesh=load((PLANTED if suffix=="_beds" else BASE)+str(item.name)+".res")
			item.transform=frame
			item.visibility_range_end=225. if suffix=="_walk" else 112.
			item.visibility_range_end_margin=8.
			if suffix=="_walk": item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			places.add_child(item)
		if key=="noma":
			_noma(places)
			_forecourt(places,frame)
		elif key=="sirrine":
			_sirrine(places,frame)

# The hall's model has the stone beds; their plants stand here (assets-src/december24/town/plaza_beds.py).
static func _peace(places,frame:Transform3D):
	var kit:Node=load(PLANTED+"peace_beds.glb").instantiate()
	for x:float in PEACE_SOIL:
		for near:bool in [true,false]:
			var plants:=MeshInstance3D.new()
			plants.name="PeaceBed"
			plants.mesh=(kit.find_child("peace_bed" if near else "peace_bed_far",true,false) as MeshInstance3D).mesh
			plants.material_override=preload("res://world/honor_plaza.gd").paint()
			plants.transform=frame*Transform3D(Basis(),Vector3(x,PEACE_SOIL[x],-23.5))
			plants.visibility_range_begin=0. if near else 48.
			plants.visibility_range_end=48. if near else 240.
			places.add_child(plants)
	kit.free()

static func _noma(places):
	# All-season seating on the edges, leaving the middle for the crowd.
	for p in [Vector2(-14.,-37.82),Vector2(-14.,-42.),Vector2(-9.4,-39.71),Vector2(-10.2,-46.47),
			Vector2(28.42,-40.86),Vector2(24.2,-44.46),Vector2(23.46,-35.68)]:
		var at:=noma_point(p)
		var table:MeshInstance3D=places._at("SquareTable",places.BISTRO,at,NOMA_YAW+sin(p.x+p.y)*.41,false,68.)
		places._solid(table,Vector3(0,.342,0),Vector3(.47,.734,.47))
		places._seat(table,Vector3(0,.513,.837),0.,"NOMA Square")
		places._seat(table,Vector3(0,.513,-.837),PI,"NOMA Square")
	for p in [Vector2(-16.93,-33.84),Vector2(-4.36,-64.52),Vector2(25.41,-38.64)]:
		places._grove(noma_point(p),places.MYRTLE,p.y,7.7)
	for p in [Vector2(-5.97,-56.4),Vector2(22.11,-49.3),Vector2(-7.93,-34.8),Vector2(28.6,-36.7)]:
		var pos:Vector3=places.city.ground(noma_point(p))
		places._solid(places,pos+Vector3.UP*1.71,Vector3(.378,3.42,.378))
	places._bench("NOMA Square",noma_point(Vector2(-5.56,-45.17)),NOMA_YAW+PI/2.)
	places._bench("NOMA Square",noma_point(Vector2(29.84,-33.743)),NOMA_YAW+PI)
	places._bench("NOMA Square",noma_point(Vector2(-3.86,-59.793)),NOMA_YAW+PI/2.)

# The three beds along the hotel's own terrace (assets-src/december24/town/hyatt_beds.py). Their walls are the "planter_*" colliders of
# the landmark; here come the stone, the flowers and, at both ends, a young maple.
static func _forecourt(places,frame:Transform3D):
	var kit:Node=load("res://assets/v3/town/hyatt_beds.glb").instantiate()
	var paint:=preload("res://world/honor_plaza.gd").paint()
	for x:float in [-27.,-20.,27.]:
		var tree:=x!=-20.
		for near:bool in [true,false]:
			var bed:=MeshInstance3D.new()
			bed.name="HyattBed"
			bed.mesh=(kit.find_child(("bed_tree" if tree else "bed") if near else "bed_far",true,false) as MeshInstance3D).mesh
			bed.material_override=paint
			bed.transform=frame*Transform3D(Basis(),Vector3(x,0.,-28.))
			bed.visibility_range_begin=0. if near else 48.
			bed.visibility_range_end=48. if near else 240.
			places.add_child(bed)
		if not tree: continue
		var maple:=YOUNG_MAPLE.instantiate() as Node3D
		var leaves:ShaderMaterial=places.Canopy.material(YOUNG_MAPLE.resource_path,places.Canopy.season)
		for part:MeshInstance3D in maple.find_children("*","MeshInstance3D",true,false):
			part.material_override=leaves
			part.visibility_range_end=240.
		var size:float=6.6/maxf(1.,places.Canopy.limbed_height("red_maple_limbed_young"))
		maple.transform=frame*Transform3D(Basis(Vector3.UP,x).scaled(Vector3.ONE*size),Vector3(x,.72,-28.))
		places.add_child(maple)
	kit.free()

static func _sirrine(places,frame:Transform3D):
	for side:float in [-1.,1.]:
		for pt in [Vector3(15.2*side,0.,-108.1),Vector3(21.34*side,0.,-100.26),
				Vector3(28.81*side,0.,-91.65),Vector3(34.34*side,0.,-112.71)]:
			var pos:Vector3=frame*pt
			places._grove(Vector2(pos.x,pos.z),places.MAPLE,pos.z,11.76+sin(pos.x))
		var at:Vector3=frame*Vector3(8.73*side,0.,-109.56)
		places._bench("Sirrine Stadium",Vector2(at.x,at.z),frame.basis.get_euler().y-side*PI/2.)
