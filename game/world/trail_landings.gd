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
			26:
				# City of Greenville 2026 aerial at Reedy View Drive. Round
				# the bends within the 4 m paving, holding the tangent under
				# River Street between the girders (falls_district.json).
				_join(line,Vector2(-196.5,-344.9),Vector2(-166.5,-287.8),[
					[-191.67,-338.63],[-190.76,-337.11],[-190.24,-335.43],
					[-190.06,-334.52],[-189.54,-332.84],[-188.62,-331.33],
					[-175.62,-314.71],[-174.26,-312.35],[-173.62,-309.71],
					[-173.4,-307.5],[-170.2,-296.]])
			27:
				# Follow the kerb up to the River Street crosswalk.
				_join(line,Vector2(-204.7,-355.7),Vector2(-198.2,-325.2),[[-200.25,-335.7]])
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

# Approach grades join measured ground at both ends. A four-metre
# heightmap cell can extend several metres beyond the trail shoulder.
# Carry the grade across those cells, then taper into the adjacent bank.
static func _approach(terrain, start: Vector2, end: Vector2):
	var img: Image = terrain.img
	var px: float = terrain.px
	var axis := start.direction_to(end)
	var length := start.distance_to(end)
	var y0: float = terrain._base_height(start.x, start.y)
	var y1: float = terrain._base_height(end.x, end.y)
	var first := Vector2i(((start.min(end) - Vector2.ONE * 11. - terrain.origin) / px).floor())
	var last := Vector2i(((start.max(end) + Vector2.ONE * 11. - terrain.origin) / px).ceil())
	for j in range(maxi(0, first.y), mini(last.y+1, img.get_height())):
		for i in range(maxi(0, first.x), mini(last.x+1, img.get_width())):
			var offset: Vector2 = terrain.origin + Vector2(i,j)*px - start
			var along := offset.dot(axis)
			var across := absf(offset.cross(axis))
			if across >= 11. or along <= 0. or along >= length: continue
			var y := lerpf(y0, y1, along / length)
			y = lerpf(y, img.get_pixel(i,j).r, smoothstep(6., 11., across))
			img.set_pixel(i,j, Color(y, 0., 0.))

# The upper path shares 4 m terrain cells with both Reedy View Drive
# and the lower path. A separate grade for each left a 40% step where
# the ramp meets the bridge walk. Fit both paths and the drive together,
# holding the deck corner and leaving the river and River Street alone.
# Each row gives west X, Z, then bed elevations every 4 m eastward.
const RIVER_STREET := [
	[-212, -352, 4.32, 4.33],
	[-212, -348, 4.35, 4.39, 4.26, 4.19],
	[-212, -344, 4.70, 4.47, 4.38, 4.33, 4.02],
	[-208, -340, 4.68, 4.64, 4.75, 4.07],
	[-208, -336, 5.03, 5.01, 5.14, 4.96, 3.53],
	[-208, -332, 5.37, 5.38, 5.53, 5.47, 3.45],
	[-208, -328, 5.70, 5.71, 5.91, 5.93],
	[-188, -328, 3.17],
	[-208, -324, 5.91, 6.03, 6.26, 6.37],
	[-188, -324, 3.23, 3.04],
	[-200, -320, 6.09, 6.20],
	[-176, -308, 2.93],
	[-176, -304, 3.30, 3.16],
	[-184, -300, 5.79, 5.66, 3.82, 3.50, 3.64],
	[-188, -296, 5.92, 5.60, 5.28, 4.94, 3.84],
	[-184, -292, 5.38, 5.11, 4.96, 4.26, 4.14],
	[-180, -288, 4.54, 4.60, 4.45, 4.17],
	[-176, -284, 4.25, 4.27],
]

static func _river_street(terrain):
	if terrain.px != 4.: return
	var img: Image = terrain.img
	var bounds := Rect2i(Vector2i.ZERO, img.get_size())
	for row in RIVER_STREET:
		var cell := Vector2i((Vector2(row[0], row[1]) - terrain.origin) / terrain.px)
		for i in range(2, row.size()):
			if bounds.has_point(cell):
				img.set_pixelv(cell, Color(row[i], 0., 0.))
			cell.x += 1

static func grade(terrain):
	if not terrain.img: return
	_river_street(terrain)
	# landmarks.json floor_m [-.405, 1.672], slab .16 m and trail lift .20.
	_grade(terrain,SPRINGER,S_AXIS,.6335-.04,2.077/40.,20.,6.8)
	# The turn into the west portal crosses the edge of the tunnel cut.
	_approach(terrain, Vector2(31.,787.4), Vector2(21.9,812.8))
	# East of Church Street the cut ends in the clearing beyond the trees.
	_approach(terrain, Vector2(65.,830.), Vector2(80.,834.))
	# West of Hampton Station, spread the rise from the rail crossing
	# to the level drive over the approach. End before the dock slab.
	_approach(terrain, Vector2(-1456.1,-2294.25), Vector2(-1424.5,-2309.))
	var a:=EAST-E_AXIS*15.
	var b:=EAST+E_AXIS*15.
	var low:float=terrain._base_height(a.x,a.y)
	var high:float=terrain._base_height(b.x,b.y)
	_grade(terrain,EAST,E_AXIS,(low+high)*.5,(high-low)/30.,15.,5.)
	_cafe_bend(terrain)

# Swamp Rabbit Cafe trail 70 bend (Cedar Lane to Hampton Ave Extension).
# mill_village.gd grades the cafe yard after path_grade.json; its eastern
# feather spills across trail 70, tilting cross sections up to 12% toward the
# Reedy River. Re-level the trail corridor along the surveyed bend while
# preserving the brick entrance walk, trailhead kiosk, shade trees and river bank.
const CAFE_BEND := [
	Vector3(-1853.9, 9.166, -2762.8), Vector3(-1858.1, 9.57, -2752.3),
	Vector3(-1858.6, 9.69, -2749.7), Vector3(-1858.4, 9.90, -2744.2),
	Vector3(-1856.4, 9.89, -2739.1), Vector3(-1843.5, 9.72, -2716.3),
	Vector3(-1835.0, 9.08, -2699.7), Vector3(-1832.8, 8.83, -2694.5),
	Vector3(-1829.7, 8.48, -2684.0), Vector3(-1828.0, 8.35, -2673.0),
	Vector3(-1828.4, 8.35, -2664.8), Vector3(-1829.2, 8.54, -2656.7),
	Vector3(-1831.8, 9.03, -2640.5), Vector3(-1836.9, 9.604, -2621.4),
]
const CAFE_RIVER := [
	Vector2(-1840.0, -2777.7), Vector2(-1844.7, -2756.4), Vector2(-1837.1, -2737.8),
	Vector2(-1826.2, -2714.8), Vector2(-1808.2, -2680.0), Vector2(-1793.1, -2656.3),
	Vector2(-1793.0, -2637.0), Vector2(-1796.2, -2624.6),
]

static func _cafe_bend(terrain):
	var img: Image = terrain.img
	var px: float = terrain.px
	var pts := PackedVector2Array()
	var ys := PackedFloat32Array()
	var cum := PackedFloat32Array([0.])
	for k in CAFE_BEND.size():
		var v: Vector3 = CAFE_BEND[k]
		pts.append(Vector2(v.x, v.z))
		ys.append(v.y)
		if k > 0: cum.append(cum[k - 1] + pts[k - 1].distance_to(pts[k]))
	ys[0] = terrain._base_height(pts[0].x, pts[0].y)
	ys[ys.size() - 1] = terrain._base_height(pts[pts.size() - 1].x, pts[pts.size() - 1].y)
	var total := cum[cum.size() - 1]
	var lo := Vector2(-1868., -2772.)
	var hi := Vector2(-1816., -2612.)
	var first := Vector2i(((lo - terrain.origin) / px).floor())
	var last := Vector2i(((hi - terrain.origin) / px).ceil())
	for j in range(maxi(0, first.y), mini(last.y + 1, img.get_height())):
		for i in range(maxi(0, first.x), mini(last.x + 1, img.get_width())):
			var p: Vector2 = terrain.origin + Vector2(i, j) * px
			var best_d2 := INF
			var best_s := 0.
			var best_y := 0.
			var east := false
			for k in pts.size() - 1:
				var a := pts[k]
				var ab := pts[k + 1] - a
				var ab2 := ab.length_squared()
				var t := clampf((p - a).dot(ab) / ab2, 0., 1.)
				var q := a + ab * t
				var d2 := p.distance_squared_to(q)
				if d2 < best_d2:
					best_d2 = d2
					best_s = cum[k] + t * sqrt(ab2)
					best_y = lerpf(ys[k], ys[k + 1], t)
					east = ab.x * (p.y - q.y) - ab.y * (p.x - q.x) < 0.
			var dt := sqrt(best_d2)
			var flat := 4.8 if east else 5.2
			var taper := 7.0 if east else 8.0
			if dt >= taper: continue
			var end_w := smoothstep(0., 10., best_s) * (1. - smoothstep(total - 12., total, best_s))
			var weight := end_w * (1. - smoothstep(flat, taper, dt))
			var old_y: float = img.get_pixel(i, j).r
			if east and best_y > old_y:
				var dr2 := INF
				for r in CAFE_RIVER.size() - 1:
					var rq := Geometry2D.get_closest_point_to_segment(p, CAFE_RIVER[r], CAFE_RIVER[r + 1])
					dr2 = minf(dr2, p.distance_squared_to(rq))
				if dr2 < 9.5 * 9.5:
					weight *= smoothstep(7.5, 9.5, sqrt(dr2))
			if weight > 0.:
				img.set_pixel(i, j, Color(lerpf(old_y, best_y, weight), 0., 0.))

# The trail surface stands 20 cm above its terrain collider. Transfer
# support gradually to the concrete floor, which has its own collider.
# The landmark frame already follows the longitudinal slope of the bore.
static func thresholds(node: Node3D, floor_top: float):
	var body := StaticBody3D.new()
	body.name = "Thresholds"
	for side in [-1., 1.]:
		var inside := Vector3(0., floor_top, side * 19.95)
		# The east exit descends faster than the bore. Bury both outer edges.
		var drop := .37 if side < 0. else .24
		var outside := Vector3(0., floor_top - drop, side * 24.)
		var box := BoxShape3D.new()
		box.size = Vector3(4.4, .12, inside.distance_to(outside))
		var shape := CollisionShape3D.new()
		shape.shape = box
		var basis := Basis.looking_at(outside - inside, Vector3.UP)
		shape.transform = Transform3D(basis, (inside + outside) * .5 - basis.y * .06)
		body.add_child(shape)
	node.add_child(body)

static func finer(a:Vector2,b:Vector2)->bool:
	for c:Vector2 in [SPRINGER,TRUSS,EAST]:
		if c.distance_squared_to(Geometry2D.get_closest_point_to_segment(c,a,b))<42.*42.:
			return true
	return false
