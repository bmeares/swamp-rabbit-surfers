extends RefCounted
## Rock Quarry Garden. The county water line (including its 4.5 m drop),
## OSM footways 66724409 / 66724396 and bridge 66724376 are in city metres.
## Keep the mown oval west of the stream and the slopes up to both streets.
const NAME := "Rock Quarry Garden"
const ORIGIN := Vector3(734.,-17.,295.)
const BOUNDS := Rect2(704.,208.,56.,177.)
const HOME := "res://world/market/quarry_"
const WALK := .055
const PHOTO := Vector2(729.2,266.1)
const PICNIC := Vector2(724.6,319.45)
const SIGN := Vector2(715.52,350.84)
const SIGN_YAW := -1.134
const SEATS := [
	[Vector2(729.91,271.76),2.864],
	[Vector2(722.82,329.45),2.245],
	[Vector2(730.74,352.97),.855],
]
# End points include the stone approaches. The lower bridge is centred
# on the survey span. A smaller crossing looks out over the lip upstream.
const UPPER_W := Vector2(728.,249.5)
const UPPER_E := Vector2(742.2,248.1)
const LOWER_W := Vector2(731.3,363.44)
const LOWER_E := Vector2(746.48,357.28)
# West, east, elevation of both landings, crown, clear half-width.
const BRIDGES := [
	[UPPER_W,UPPER_E,-12.16,.26,1.39],
	[LOWER_W,LOWER_E,-16.78,.57,1.43],
]
const N := 16
const SAPLINGS := [
	Vector4(725.46,256.04,5.93,2.),Vector4(743.82,259.22,5.11,1.),
	Vector4(741.27,328.71,5.39,2.),Vector4(718.8,347.8,4.74,1.)]
const TABLE := Vector2(720.28,313.5)
# City X, grade, city Z. Lane widths and centres drive vegetation
# clearance, the ground query and the offline paving alike.
const TRAILS := [
	[2.72,[Vector3(731.3,-16.78,363.44),Vector3(729.54,-16.82,364.15),Vector3(728.94,-16.84,361.19),
		Vector3(728.73,-16.91,358.3),Vector3(727.41,-17.12,350.09),
		Vector3(725.12,-17.34,345.6),Vector3(720.2,-17.39,336.5),Vector3(716.18,-17.49,327.),
		Vector3(714.62,-17.8,318.3),Vector3(714.15,-18.,307.8),Vector3(713.98,-16.88,298.51),
		Vector3(714.7,-15.57,290.),Vector3(716.94,-14.04,275.),Vector3(717.8,-13.87,268.8),
		Vector3(720.17,-13.69,262.34),Vector3(721.47,-13.19,255.15),Vector3(722.9,-12.55,250.86),
		Vector3(728.,-12.16,249.5)]],
	[2.58,[Vector3(742.2,-12.16,248.1),Vector3(744.11,-12.22,247.91),Vector3(748.32,-12.47,250.38),Vector3(753.46,-12.93,253.46),
		Vector3(756.18,-13.71,258.09),Vector3(754.43,-14.63,263.),Vector3(750.81,-15.36,267.33),
		Vector3(747.7,-16.46,276.1),Vector3(745.65,-17.39,288.67),Vector3(745.,-17.8,300.),
		Vector3(745.14,-18.01,315.),Vector3(746.11,-17.65,327.6),Vector3(746.52,-17.07,343.54),
		Vector3(746.43,-16.94,350.91),Vector3(747.9,-16.82,354.2),Vector3(748.03,-16.78,356.65),Vector3(746.48,-16.78,357.28)]],
	[2.52,[Vector3(714.7,-15.57,290.),Vector3(721.73,-16.35,283.75),Vector3(725.84,-16.82,280.87),
		Vector3(726.65,-17.04,275.22),Vector3(726.86,-17.0,271.1),Vector3(729.2,-16.98,266.1),Vector3(729.26,-16.93,261.12),
		Vector3(729.17,-16.93,258.7)]],
	[2.27,[Vector3(720.17,-13.69,262.34),Vector3(721.66,-15.46,267.46),Vector3(724.13,-16.53,272.31),
		Vector3(726.65,-17.04,275.22)]],
	[2.28,[Vector3(726.65,-17.04,275.22),Vector3(728.81,-17.59,286.15),Vector3(729.45,-18.02,294.1),
		Vector3(731.69,-18.18,305.25),Vector3(732.01,-18.18,319.78),Vector3(731.32,-18.03,333.64),
		Vector3(729.51,-17.68,343.7),Vector3(727.41,-17.12,350.09)]],
	[2.48,[Vector3(729.54,-16.82,364.15),Vector3(730.63,-16.61,366.79),Vector3(733.1,-16.27,369.48),Vector3(735.16,-15.55,375.41),Vector3(737.82,-15.13,381.61)]],
	[2.25,[Vector3(721.7,-13.84,370.94),Vector3(725.21,-14.51,370.08),Vector3(729.44,-15.57,369.61),Vector3(733.1,-16.27,369.48)]],
	[2.18,[Vector3(712.97,-12.78,354.25),Vector3(718.06,-14.1,354.26),Vector3(722.83,-15.68,353.16),Vector3(727.41,-17.12,350.09)]],
	[2.34,[Vector3(748.03,-16.78,356.65),Vector3(749.31,-16.62,357.16),Vector3(752.53,-16.31,357.89)]],
	[2.28,[Vector3(744.11,-12.22,247.91),Vector3(744.49,-12.14,244.03),Vector3(745.32,-11.83,237.93),Vector3(749.35,-11.02,224.06),Vector3(751.11,-10.55,219.51)]],
	[2.12,[Vector3(721.47,-13.19,255.15),Vector3(721.92,-12.43,249.22),Vector3(724.38,-11.55,235.71)]],
	[2.12,[Vector3(709.62,-10.9,252.36),Vector3(715.85,-12.05,253.53),Vector3(721.47,-13.19,255.15)]],
	[2.12,[Vector3(707.61,-11.35,263.42),Vector3(714.29,-12.53,263.34),Vector3(720.17,-13.69,262.34)]],
]
# Surveyed longitudinal section. The channel under the bridges is cut
# before Terrain3D and physics load the raster. Y is the water surface.
const BROOK := [
	Vector3(730.5,-11.58,223.4),Vector3(733.68,-12.18,242.),
	Vector3(735.26,-12.49,250.91),Vector3(734.53,-16.99,253.69),
	Vector3(735.63,-17.06,259.45),Vector3(735.63,-17.29,268.22),
	Vector3(736.55,-17.98,285.08),Vector3(736.92,-18.89,341.1),
	Vector3(738.56,-19.12,359.96),Vector3(743.69,-19.2,373.5),
]
# Leave all nodes that support the roads, kerbs and existing footways
# untouched, including the approach to the Ridgeland intersection.
const CUT := [Vector2(718.,216.),Vector2(740.,216.),Vector2(756.,236.),
	Vector2(756.,268.),Vector2(749.,364.),Vector2(746.,370.),Vector2(728.,370.),
	Vector2(706.8,326.),Vector2(708.,296.)]

static func xz(v:Vector3)->Vector2:
	return Vector2(v.x,v.z)

static func stream(z:float)->Vector3:
	for i in range(1,BROOK.size()):
		var b:Vector3=BROOK[i]
		if z<=b.z:
			var a:Vector3=BROOK[i-1]
			return a.lerp(b,(z-a.z)/(b.z-a.z))
	return BROOK[-1]

static func bridge_y(row:Array,t:float)->float:
	return row[2]+row[3]*4.*t*(1.-t)

static func _lane(p:Vector2,margin:float)->bool:
	for lane in TRAILS:
		var r:float=lane[0]*.5+margin
		var pts:Array=lane[1]
		var a:=xz(pts[0])
		for i in range(1,pts.size()):
			var b:=xz(pts[i])
			if p.y>=minf(a.y,b.y)-r and p.y<=maxf(a.y,b.y)+r and p.x>=minf(a.x,b.x)-r and p.x<=maxf(a.x,b.x)+r:
				if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,a,b))<=r*r: return true
			a=b
	return false

static func lift(p:Vector2)->float:
	if not BOUNDS.has_point(p): return 0.
	if p.distance_squared_to(PHOTO)<8.41: return WALK
	for row in SEATS:
		var q:Vector2=(p-row[0]).rotated(row[1])
		if absf(q.x)<2.17 and absf(q.y)<1.28: return WALK
	return WALK if _lane(p,0.) else 0.

static func clear(p:Vector2,margin:=0.)->bool:
	if not BOUNDS.has_point(p): return false
	if p.y>=219. and p.y<371. and absf(p.x-stream(p.y).x)<3.46+margin: return true
	if p.y>=245. and p.y<276. and p.x>724.-margin and p.x<745.4+margin: return true
	if p.distance_squared_to(PICNIC)<8.35*8.35: return true
	if p.distance_to(SIGN)<2.6+margin: return true
	for tree:Vector4 in SAPLINGS:
		if p.distance_to(Vector2(tree.x,tree.y))<1.63+margin: return true
	if p.distance_squared_to(TABLE)<3.5*3.5: return true
	for row in BRIDGES:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,row[0],row[1]))<2.1+margin: return true
	for seat in SEATS:
		if p.distance_to(seat[0])<2.35+margin: return true
	return _lane(p,margin)

# Between the upper turn and the water, adjacent terrain knots can
# belong to walks on opposite levels. Hold the landings level and put
# the break in slope under the rock face. Rows run north to south by
# 4 m from z=244, columns west to east from x=716.
const SHELF := [
	[-11.27,-12.11,-12.11,-12.2,-12.56,-12.56,-12.22,-12.11,-12.24,-12.39],
	[-11.62,-12.34,-12.27,-12.22,-12.62,-12.62,-12.22,-12.22,-12.33,-12.87],
	[-12.00,-12.77,-12.63,-12.22,-17.25,-17.25,-14.88,-12.22,-12.62,-13.02],
	[-12.34,-13.10,-13.30,-16.9,-17.25,-17.25,-17.25,-15.86,-14.88,-13.65],
	[-13.19,-13.54,-14.05,-16.92,-17.3,-17.3,-17.29,-16.21,-15.37,-14.29],
	[-13.23,-13.86,-14.70,-16.95,-17.41,-17.41,-17.34,-16.49,-15.68,-14.93],
	[-14.14,-14.78,-15.84,-17.07,-17.07,-17.49,-17.19,-16.55,-15.98,-15.46],
	[-14.08,-14.65,-16.85,-17.07,-17.07,-17.66,-17.35,-16.58,-16.09,-15.77],
	[-14.15,-14.38,-16.94,-17.07,-17.07,-17.82,-17.48,-16.7,-16.54,-16.11],
	[-14.69,-15.33,-16.61,-17.26,-17.58,-17.98,-17.69,-16.88,-16.79,-16.2],
	[-15.23,-15.76,-16.60,-17.45,-17.77,-18.14,-17.88,-17.07,-17.02,-16.36],
	[-15.57,-15.98,-16.33,-17.7,-17.88,-18.23,-18.12,-17.34,-17.32,-16.31],
]

static func _level(q:Vector2,current:float)->float:
	if q.y==364. and q.x>=736. and q.x<=744.: return -19.36
	if q.y>=244. and q.y<=288. and q.x>=716. and q.x<=752.:
		return SHELF[int((q.y-244.)/4.)][int((q.x-716.)/4.)]
	var y:=current
	var nearest:=5.8
	for lane in TRAILS:
		var line:Array=lane[1]
		var u:Vector3=line[0]
		for i in range(1,line.size()):
			var v:Vector3=line[i]
			var a:=xz(u)
			var b:=xz(v)
			var p:=Geometry2D.get_closest_point_to_segment(q,a,b)
			var d:=q.distance_to(p)
			if d<nearest:
				y=lerpf(u.y,v.y,a.distance_to(p)/a.distance_to(b))
				nearest=d
			u=v
	y=lerpf(y,current,smoothstep(2.4,5.8,nearest))
	if q.distance_to(PICNIC)<8.:
		y=lerpf(-18.14,y,smoothstep(4.3,8.,q.distance_to(PICNIC)))
	y=lerpf(-18.14,y,smoothstep(4.,5.8,q.distance_to(TABLE)))
	y=lerpf(-17.91,y,smoothstep(3.,5.2,q.distance_to(SEATS[1][0])))
	y=lerpf(-17.04,y,smoothstep(3.55,5.2,q.distance_to(SEATS[2][0])))
	for p:Vector2 in [LOWER_W,LOWER_E]:
		y=lerpf(-16.835,y,smoothstep(3.1,5.95,q.distance_to(p)))
	var reach:=stream(q.y)
	var spread:=absf(q.x-reach.x)
	var mouth:=smoothstep(348.,360.,q.y)
	var width:=2.87-mouth*.24
	var bed:=reach.y-.21
	var w:=(1.-smoothstep(width,width+2.84,spread))*smoothstep(218.,225.,q.y)
	return lerpf(y,bed,w)

static func grade(terrain:Node):
	var img:Image=terrain.img
	if not img: return
	var origin:Vector2=terrain.origin
	var px:float=terrain.px
	var lo:=Vector2i(((BOUNDS.position-origin)/px).floor())
	var hi:=Vector2i(((BOUNDS.end-origin)/px).ceil())
	var inside:=PackedVector2Array(CUT)
	for j in range(maxi(0,lo.y),mini(img.get_height(),hi.y)):
		for i in range(maxi(0,lo.x),mini(img.get_width(),hi.x)):
			var q:=origin+Vector2(i,j)*px
			if not Geometry2D.is_point_in_polygon(q,inside): continue
			img.set_pixel(i,j,Color(_level(q,img.get_pixel(i,j).r),0.,0.))

static func seating(places):
	for row in SEATS: places._bench(NAME,row[0],row[1])
	var marker:=Node3D.new()
	marker.name="QuarryGardenSign"
	marker.position=places.city.ground(SIGN)
	marker.rotation.y=SIGN_YAW
	places.add_child(marker)
	places._letter(marker,NAME,Vector3(0.,1.259,.141),.261,true)
	places._letter(marker,"C L E V E L A N D   P A R K",Vector3(0.,.965,.141),.132)

static func install(district):
	var garden:=Node3D.new()
	garden.name="RockQuarryGarden"
	garden.position=ORIGIN
	district.add_child(garden)
	for part in [["walk",207.,false],["stone",190.,true],["water",191.,false],
			["borders",155.,false],["azaleas",57.,false],["meadow",64.,false]]:
		var art:=MeshInstance3D.new()
		art.name="quarry_"+str(part[0])
		art.mesh=load(HOME+str(part[0])+".res")
		art.visibility_range_end=part[1]
		art.visibility_range_end_margin=4.
		if not part[2]: art.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		garden.add_child(art)
	var solid:=StaticBody3D.new()
	solid.name="Stonework"
	garden.add_child(solid)
	var hit:=CollisionShape3D.new()
	hit.shape=load(HOME+"collision.res")
	solid.add_child(hit)
	district.collision_count+=1
	for row in BRIDGES:
		var left:Vector2=row[0]
		var right:Vector2=row[1]
		for i in N:
			var a:=float(i)/N
			var b:=float(i+1)/N
			district.bench_segs.append([left.lerp(right,a),left.lerp(right,b),bridge_y(row,a),bridge_y(row,b),row[4]])
	if district.terrain.has_method("falls_bench_register"):
		district.terrain.falls_bench_register(district.bench_segs)
