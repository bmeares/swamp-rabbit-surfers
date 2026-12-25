extends RefCounted
## Tie the surveyed SRT centreline to the actual openings of the trusses
## and the Springer Street underpass. Keep the same trail ids and terminals.
const SPRINGER:=Vector2(43.1,823.1)
const TRUSS:=Vector2(-1994.974,-3031.626)
const EAST:=Vector2(669.8753,471.7183)
const S_AXIS:=Vector2(-.932324,-.361625)
const T_AXIS:=Vector2(.356868,.934155)
const E_AXIS:=Vector2(.575597,.817733)

# Allow shoulder room for the outer top chord and a mature maple crown
# above the camera. Keep riverside trees outside the two narrow corridors.
static func canopy_clearance(p:Vector2)->bool:
	if p.x > -1795.0 or p.x < -2020.0: return false
	if absf(p.y - TRUSS.y) < 42.0:
		var q:=p-TRUSS
		return absf(q.dot(T_AXIS)) < 36.5 and absf(q.cross(T_AXIS)) < 8.8
	if absf(p.y + 2077.25) < 23.0:
		var q:=p-Vector2(-1814.903,-2077.251)
		return absf(q.dot(Vector2(-.080957,.996718))) < 21.5 and absf(q.cross(Vector2(-.080957,.996718))) < 8.8
	return false

static func _xz(p:Vector2)->Array:
	return [p.x,p.y]

static func _bend(out:Array,a:Vector2,b:Vector2,c:Vector2,d:Vector2,count:int):
	for i in range(1,count):
		out.append(_xz(a.bezier_interpolate(b,c,d,float(i)/count)))

# If the source trail changes, leave the survey alone. Repeated calls replace
# the reach between the same two landmarks and never add a second bend.
static func _join(line:Array,a:Vector2,b:Vector2,via:Array):
	var first:=-1
	for j in line.size():
		var q:=Vector2(line[j][0],line[j][1])
		if q.distance_squared_to(a)<.001: first=j
		elif first>=0 and q.distance_squared_to(b)<.001:
			line.assign(line.slice(0,first+1)+via+line.slice(j))
			return

static func align(w:Dictionary):
	# Springer Street's own line ran past the tunnel's wing wall and up the
	# embankment beside the portal. The street ends where the trail takes over.
	for road:Dictionary in w.get("roads",[]):
		if road.get("name","")!="Springer Street" or road.pts.size()<3: continue
		if Vector2(road.pts[0][0],road.pts[0][1]).distance_to(Vector2(25.9,822.1))<.5: road.pts.remove_at(0)
	var trails:Array=w.get("trail",[])
	for id in w.get("srt",[]):
		if int(id)<0 or int(id)>=trails.size(): continue
		var line:Array=trails[id]
		if line.size()<3: continue
		match int(id):
			70:
				# Hold the tangent all the way through the last bay. The old
				# line entered the bend beside the final pair of rail posts.
				var lip:=TRUSS+T_AXIS*29.98
				var end:=Vector2(-1972.8,-3000.5)
				var via:=[_xz(lip)]
				_bend(via,lip,lip+T_AXIS*4.6,end-Vector2(4.35,1.55),end,9)
				_join(line,Vector2(-1987.4,-3011.8),end,via)
			79:
				# The two portal centres are 1.8 m off the original survey.
				# A small reverse curve preserves the bend on the west bank.
				var x:=Vector2(S_AXIS.y,-S_AXIS.x)
				var west:=SPRINGER+S_AXIS*19.97
				var east:=SPRINGER-S_AXIS*19.97
				var start:=Vector2(22.1,809.3)
				var end:=Vector2(73.8,836.3)
				var via:=[]
				_bend(via,start,start+x*3.1,west+S_AXIS*2.65,west,7)
				via.append_array([_xz(west),_xz(east)])
				_bend(via,east,east-S_AXIS*5.5,end-Vector2(4.6,3.9),end,8)
				_join(line,start,end,via)

# The scanned bank was up to 1.28 m below the threshold. Carry the
# tunnel floor grade over the approach, then blend back to the street.
# The same raster feeds terrain rendering, physics and trail draping.
static func _grade(terrain,center:Vector2,axis:Vector2,y:float,slope:float,half:float,blend:float):
	var img:Image=terrain.img
	var px:float=terrain.px
	var cell:=Vector2i((center-terrain.origin)/px)
	var steps:=ceili((half+blend+14.)/px)
	for j in range(maxi(0,cell.y-steps),mini(cell.y+steps+1,img.get_height())):
		for i in range(maxi(0,cell.x-steps),mini(cell.x+steps+1,img.get_width())):
			var offset:Vector2=terrain.origin+Vector2(i,j)*px-center
			var length:=offset.dot(axis)
			var lateral:=absf(offset.cross(axis))
			var inset:=maxf(lateral-6.25,absf(absf(length)-half)-4.7)
			if inset>=blend: continue
			var height:=lerpf(y+slope*length,img.get_pixel(i,j).r,smoothstep(0.,blend,inset))
			img.set_pixel(i,j,Color(height,0.,0.))

static func grade(terrain):
	if not terrain.img: return
	# landmarks.json floor_m [-.405, 1.672], slab .16 m and trail lift .20.
	_grade(terrain,SPRINGER,S_AXIS,.6335-.04,2.077/40.,20.,6.8)
	var a:=EAST-E_AXIS*15.
	var b:=EAST+E_AXIS*15.
	var low:float=terrain._base_height(a.x,a.y)
	var high:float=terrain._base_height(b.x,b.y)
	_grade(terrain,EAST,E_AXIS,(low+high)*.5,(high-low)/30.,15.,5.)

static func finer(a:Vector2,b:Vector2)->bool:
	for c:Vector2 in [SPRINGER,TRUSS,EAST]:
		if c.distance_squared_to(Geometry2D.get_closest_point_to_segment(c,a,b))<42.*42.:
			return true
	return false
