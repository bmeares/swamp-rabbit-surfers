extends RefCounted
## The two lawns on Heritage Green. Coordinates in city metres, traced
## against the county's 2025 orthophoto and the street footway network.
## Both the offline paver and the rider use the same walk centrelines.
const THEATRE := Vector3(-24.885,25.481,-1199.188)
const YAW := -.42242
# Step-free walk along the south face of the Children's Museum.
const SOUTH_CORNER := Vector2(31.66,-1142.34)
const CHILDRENS_STEPS := Vector2(56.13,-1131.55)
const RETURN_FORK := Vector2(-67.,-1249.58)
const BUILDING := "dt_m0025_m1199"
const BOUNDS := Rect2(-174.,-1304.,269.,214.)
const WALK := .119
const COURT := .142
const CROSSOVER := .054
const MESH := "res://world/market/"
const WEST := Vector2(-112.,-1231.)
const EAST := Vector2(9.,-1183.)
const SPINE := Vector2(-101.,-1224.7)
const ART := Vector2(7.,-1153.3)
const TICKET := Vector2(-42.1,-1160.94)
const LIBRARY := Vector2(-56.85,-1255.65)
const PLAY := Vector2(53.43,-1125.46)
const MUSIC := Vector2(-136.8,-1202.8)
const HISTORY := Vector2(-141.32,-1277.28)
# The three entrances to Heritage Green Place use the same coordinates
# for the paint, the drops in the kerbs and the directions on the map.
const CROSSINGS := [Vector2(-44.33,-1240.95),Vector2(-66.44,-1214.11),Vector2(-83.89,-1192.21)]
const ACROSS := Vector2(.782078,.62318)
const KERB := 2.99
const MIDDLE_WEST := Vector2(-70.59,-1217.42)
const MIDDLE_EAST := Vector2(-61.31,-1210.02)
const SOUTH_WEST := Vector2(-88.76,-1196.09)
const SOUTH_EAST := Vector2(-79.07,-1188.37)
const NORTH_WEST := Vector2(-48.83,-1244.54)
const NORTH_EAST := Vector2(-39.29,-1236.94)
const NORTH_BEND := Vector2(-23.53,-1256.50)

# Last column selects the brick-bordered primary alleys or a secondary
# walk. Leave a generous open lawn on the south side for cycling.
const WEST_LINKS := [
	[Vector2(-147.52,-1283.08),HISTORY,8.8,true],
	[HISTORY,Vector2(-113.1,-1250.72),3.16,false],
	[Vector2(-113.1,-1250.72),SPINE,3.16,false],
	[Vector2(-143.3,-1279.9),Vector2(-132.64,-1251.8),2.85,false],
	[Vector2(-132.64,-1251.8),Vector2(-117.38,-1236.2),2.85,false],
	[Vector2(-117.38,-1236.2),SPINE,2.85,false],
	[Vector2(-163.15,-1224.65),Vector2(-110.95,-1172.4),3.05,false],
	[Vector2(-146.77,-1208.3),MUSIC,3.38,false],
	[MUSIC,Vector2(-118.8,-1221.5),2.6,false],
	[Vector2(-118.8,-1221.5),Vector2(-117.38,-1236.2),2.6,false],
	[SPINE,Vector2(-118.8,-1221.5),2.58,false],
	[SPINE,MIDDLE_WEST,3.93,true],
	[SPINE,Vector2(-109.69,-1172.74),3.8,true],
	[Vector2(-104.61,-1200.11),SOUTH_WEST,2.21,false],
	[SPINE,Vector2(-79.6,-1242.05),4.09,true],
	[Vector2(-79.6,-1242.05),LIBRARY,4.09,true],
	[Vector2(-63.05,-1262.19),LIBRARY,9.4,true],
	[LIBRARY,NORTH_WEST,4.22,true],
	[Vector2(-70.77,-1247.26),Vector2(-57.44,-1238.73),2.54,false],
	[Vector2(-85.49,-1237.24),Vector2(-59.85,-1241.66),2.62,false],
	[Vector2(-93.38,-1223.29),Vector2(-76.26,-1209.98),2.28,false],
]
const EAST_LINKS := [
	[Vector2(-39.74,-1165.72),TICKET,16.04,true],
	[Vector2(-65.74,-1172.04),Vector2(-28.96,-1155.04),3.8,true],
	[Vector2(-28.96,-1155.04),Vector2(7.,-1139.12),3.8,true],
	[Vector2(7.,-1139.12),PLAY,3.31,true],
	[TICKET,Vector2(-50.97,-1146.41),4.17,true],
	[Vector2(-48.58,-1163.87),SOUTH_EAST,2.63,false],
	[SOUTH_EAST,MIDDLE_EAST,2.63,false],
	[Vector2(-28.96,-1155.04),ART,2.61,false],
	[Vector2(1.98,-1220.36),Vector2(-21.39,-1167.41),2.32,false],
	[Vector2(-21.39,-1167.41),Vector2(7.,-1153.3),2.32,false],
	[Vector2(7.,-1121.32),Vector2(7.,-1195.59),4.42,true],
	[Vector2(7.,-1195.59),Vector2(8.1,-1249.13),3.18,false],
	[Vector2(1.98,-1220.36),Vector2(7.49,-1221.34),2.32,false],
	[Vector2(8.1,-1249.13),Vector2(-3.,-1259.88),3.18,false],
	[Vector2(7.,-1195.59),Vector2(29.7,-1191.77),3.25,false],
	[Vector2(29.7,-1191.77),Vector2(33.78,-1200.65),8.96,true],
	[Vector2(29.7,-1191.77),ART,4.35,true],
	[Vector2(29.7,-1191.77),Vector2(58.41,-1187.38),2.16,false],
	[Vector2(38.48,-1158.11),ART,2.67,false],
	[Vector2(38.48,-1158.11),Vector2(29.7,-1191.77),2.67,false],
	[PLAY,Vector2(57.46,-1134.69),10.8,true],
	[PLAY,Vector2(56.27,-1100.),4.31,true],
	[PLAY,Vector2(83.39,-1115.29),2.92,false],
	[NORTH_BEND,Vector2(-3.,-1259.88),3.18,false],
	[Vector2(38.48,-1158.11),SOUTH_CORNER,2.67,false],
	[ART,CHILDRENS_STEPS,2.67,false],
]
const WEST_CIRCLES := [[HISTORY,6.4],[SPINE,7.22],[LIBRARY,6.91],[MUSIC,3.77],[Vector2(-117.38,-1236.2),3.42]]
const EAST_CIRCLES := [[PLAY,7.18],[ART,5.42],[TICKET,4.91],[Vector2(29.7,-1191.77),6.32],[Vector2(7.,-1139.12),3.37]]
const BENCHES := [
	[Vector2(-110.11,-1228.02),2.356,"Heritage Green"],
	[Vector2(-95.47,-1218.86),-2.31,"Heritage Green"],
	[Vector2(-65.56,-1238.33),-2.945,"Hughes Main Library"],
	[Vector2(-147.72,-1272.8),1.99,"Upcountry History Museum"],
	[Vector2(-129.94,-1202.57),-0.785,"Sigal Music Museum"],
	[Vector2(12.71,-1148.03),2.945,"Heritage Green"],
	[Vector2(45.83,-1121.47),2.06,"Children's Museum"],
	[Vector2(-53.6,-1161.73),1.852,"Greenville Theatre"],
	[Vector2(38.52,-1192.72),-0.393,"County Museum of Art"],
]

static func frame()->Transform3D:
	return Transform3D(Basis(Vector3.UP,YAW),THEATRE)

static func grade(terrain:Node):
	# Keep the building's surveyed datum. Ease in under the front walk
	# and the service road and leave the adjacent green at its own grade.
	var img:Image = terrain.img
	if img==null: return
	var origin:Vector2=terrain.origin
	var px:float=terrain.px
	var hub:=Vector2(THEATRE.x,THEATRE.z)
	var lo:=Vector2i(((hub-Vector2(47.,58.)-origin)/px).floor())
	var hi:=Vector2i(((hub+Vector2(47.,58.)-origin)/px).ceil())
	for j in range(maxi(lo.y,0),mini(img.get_height(),hi.y)):
		for i in range(maxi(lo.x,0),mini(img.get_width(),hi.x)):
			var p:=(origin+Vector2(i,j)*px-hub).rotated(YAW)
			var outside:=Vector2(maxf(0.,absf(p.x)-13.76),maxf(0.,absf(p.y-1.25)-38.08))
			var weight:=1.-smoothstep(5.72,14.16,outside.length())
			if weight>0.0: img.set_pixel(i,j,Color(lerpf(img.get_pixel(i,j).r,THEATRE.y-.07,weight),0.,0.))

static func _on_line(at:Vector2,links:Array,margin:float)->bool:
	for row in links:
		var a:Vector2=row[0]
		var b:Vector2=row[1]
		var w:float=row[2]*.5+margin
		if at.x < minf(a.x,b.x)-w or at.x > maxf(a.x,b.x)+w: continue
		if at.y < minf(a.y,b.y)-w or at.y > maxf(a.y,b.y)+w: continue
		if at.distance_squared_to(Geometry2D.get_closest_point_to_segment(at,a,b))<w*w: return true
	return false

static func lift(at:Vector2,margin:=0.)->float:
	if not BOUNDS.has_point(at): return 0.
	for line:Vector2 in CROSSINGS:
		var q:=at-line
		var offset:=absf(q.dot(ACROSS))
		if offset>=KERB-margin and offset<6.6+margin and absf(q.cross(ACROSS))<1.53+margin:
			return WALK
	var west:=at.x < -37. and at.y < -1170.
	if west or at.x < -65.:
		for row in WEST_CIRCLES:
			if at.distance_to(row[0])<float(row[1])+margin:
				return COURT + (CROSSOVER if row[0]==LIBRARY else 0.)
		if _on_line(at,WEST_LINKS,margin): return WALK
	if at.x > -92.:
		for row in EAST_CIRCLES:
			if at.distance_to(row[0])<float(row[1])+margin: return COURT
		if _on_line(at,EAST_LINKS,margin): return WALK
	return 0.

# The six locations have different doors and existing seat markers. Keep
# the stamped stone on the way in and put the furniture off the riding line.
const GROVES := [
	Vector2(-151.32,-1268.23),Vector2(-127.71,-1273.31),Vector2(-147.93,-1254.16),
	Vector2(-116.95,-1247.44),Vector2(-91.82,-1238.21),Vector2(-96.62,-1209.04),
	Vector2(-123.89,-1198.03),Vector2(-117.05,-1191.31),Vector2(-93.67,-1194.09),
	Vector2(-80.47,-1226.44),Vector2(-51.12,-1267.18),
	Vector2(-60.79,-1159.26),Vector2(-39.62,-1151.16),Vector2(-21.6,-1159.98),
	Vector2(17.13,-1179.88),Vector2(13.22,-1131.9),Vector2(31.63,-1122.04),
	Vector2(74.82,-1122.02),Vector2(65.23,-1110.42),
]
const LIGHTS := [
	Vector2(-134.12,-1276.33),Vector2(-128.71,-1244.94),Vector2(-98.46,-1232.13),
	Vector2(-104.66,-1217.55),Vector2(-88.82,-1217.72),Vector2(-74.1,-1249.22),
	Vector2(-46.75,-1257.93),Vector2(-135.16,-1207.14),Vector2(-109.12,-1190.48),
	Vector2(-57.2,-1173.07),Vector2(-33.,-1153.48),Vector2(-12.14,-1164.61),
	Vector2(3.81,-1146.14),Vector2(12.61,-1157.57),Vector2(3.66,-1178.32),
	Vector2(23.39,-1194.99),Vector2(37.01,-1188.35),Vector2(36.29,-1142.4),
	Vector2(46.12,-1129.81),Vector2(61.41,-1124.8),
]

static func _theatre(places):
	var house:=Node3D.new()
	house.name="GreenvilleTheatre"
	house.transform=frame()
	places.add_child(house)
	for lod in 2:
		var item:=MeshInstance3D.new()
		item.name="Theatre" if lod==0 else "TheatreFar"
		item.mesh=load(MESH+("theatre.res" if lod==0 else "theatre_far.res"))
		item.visibility_range_begin=0. if lod==0 else 139.
		item.visibility_range_end=139. if lod==0 else 488.
		item.visibility_range_end_margin=4.
		item.visibility_range_begin_margin=4. if lod==1 else 0.
		house.add_child(item)
	# One compound body. Keep the ticket doors recessed and all three
	# double-column bays clear, including the actual width of the steps.
	var solid:=StaticBody3D.new()
	house.add_child(solid)
	var boxes:=[
		[Vector3(0.,5.13,-6.18),Vector3(26.72,10.56,60.36)],
		[Vector3(-2.72,16.31,-13.3),Vector3(18.18,11.82,14.98)],
		[Vector3(0.,5.05,27.06),Vector3(21.34,10.4,6.12)],
		[Vector3(0.,.17,29.815),Vector3(26.28,.76,11.63)],
		[Vector3(0.,10.03,30.4),Vector3(27.48,.76,12.72)],
	]
	for side:float in [-1.,1.]:
		for x:float in [2.286,6.858,11.43]:
			boxes.append([Vector3(x*side,5.4,34.45),Vector3(1.84,9.7,.84)])
		boxes.append([Vector3(7.53*side,.348,35.89),Vector3(.66,.996,1.88)])
	for j in 3:
		var tread:=.10+.15*j
		boxes.append([Vector3(0.,(tread-.11)*.5,36.63-j*.4),Vector3(14.4,tread+.11,.4)])
	for box in boxes:
		var shape:=BoxShape3D.new()
		shape.size=box[1]
		var face:=CollisionShape3D.new()
		face.shape=shape
		face.position=box[0]
		solid.add_child(face)

static func install(places):
	if not places.city.lmx.has("hughes_main_library"): return
	for sector in ["green_west","green_east"]:
		for key in ["walk","garden"]:
			var part:=MeshInstance3D.new()
			part.name=sector+"_"+key
			part.mesh=load(MESH+String(part.name)+".res")
			var p:=WEST if sector=="green_west" else EAST
			part.position=Vector3(p.x,24.,p.y)
			part.visibility_range_end=224. if key=="walk" else 117.
			part.visibility_range_end_margin=5.
			if key=="walk": part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			places.add_child(part)
	for row in BENCHES:
		places._bench(row[2],row[0],row[1])
	for k in GROVES.size():
		var pt:Vector2=GROVES[k]
		var plant:PackedScene=[places.DOGWOOD,places.MAPLE,places.MYRTLE][k%3]
		places._grove(pt,plant,.942*k,[6.24,11.32,6.85][k%3]+.65*sin(1.4*k))
	for pt in LIGHTS:
		var top:Vector3=places.city.ground(pt)
		places._solid(places,top+Vector3.UP*1.25,Vector3(.295,2.58,.295))
	if ResourceLoader.exists(MESH+"theatre.res"):
		_theatre(places)
