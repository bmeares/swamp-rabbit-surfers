extends RefCounted
## American Spinning, 300 Hammett Street. Metres in the mill survey frame
## (assets-src/mills/build_mills.py). Positive u follows the spinning room
## to the weave sheds, positive v points from the courtyard to the railway.
## 2026 City of Greenville Pictometry, plus the original site plan on p.38
## of the county application (both linked in mills_manifest.json).
const SHAPES = preload("res://world/civic_mesh.gd")
const BASE := Vector2(-946.96, -3204.29)
const U := Vector2(sin(deg_to_rad(37.7)), -cos(deg_to_rad(37.7)))
const V := Vector2(-U.y, U.x)

static func site(u: float, v: float) -> Vector2:
	return BASE + U*u + V*v

static func _ring(flat: Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		ring.append(site(flat[i], flat[i+1]))
	return ring

# Talley side only. Three short survey ways run past the present dead end
# onto the railway. Keep their indices and shared endpoints for traffic.
const HAMMETT_END := {
	Vector2(-976.7,-3046.4): [-967.57,-3041.89],
	Vector2(-983.8,-3050.9): [-968.91,-3042.29],
	Vector2(-990.8,-3056.1): [-970.24,-3042.69],
	Vector2(-994.1,-3058.4): [-971.64,-3043.01],
}

static func trim_hammett(pts: Array) -> void:
	for i in pts.size():
		var p := Vector2(pts[i][0], pts[i][1])
		if HAMMETT_END.has(p): pts[i] = HAMMETT_END[p].duplicate()

# Joined apron under the water tower and along the office. The office
# projects to u = -120.95, further than the roof edge in the ortho.
const COURT := [-124,-2, -115,-2, -91,-14, -69,-24, -42,-34, -36,-30,
	-36,3.4, -116,3.4, -116,36.4, -124,36.4]
# Existing hardstand between the SRT end and the walk through the lot.
# It stays at the foot of the bank, entirely on the mill side of the fence.
const LANDING := [-171.2,40.1, -160.5,37.9, -143,37.9, -139.5,37, -137.6,37,
	-137.6,40.7, -142.6,43.7, -159,43.7, -170.3,44.1]
const WEST_TRACK := [-261,-42, -197,-55, -135.4,-69.2, -95,-76.8, -60,-84.6,
	-38,-91, -13,-101, 10,-113, 36,-131, 66,-156]

# The 4 m contours include the embankment faces and a deep notch at
# Hammett. Fit just the two rail beds to the surveyed ridge heights,
# before paths, terrain physics and the visual batches read the raster.
static func grade(terrain) -> void:
	if not terrain.img: return
	_grade_strip(terrain, true)
	_grade_strip(terrain, false)

static func _grade_strip(terrain, east: bool) -> void:
	var img: Image = terrain.img
	var limits := _ring([-281,51, -281,80, 264,80, 264,51]) if east else _ring(WEST_TRACK)
	var bounds := Rect2(limits[0],Vector2.ZERO)
	for p in limits: bounds = bounds.expand(p)
	if not east: bounds = bounds.grow(26.)
	var lo := Vector2i(((bounds.position-terrain.origin)/terrain.px).floor())
	var hi := Vector2i(((bounds.end-terrain.origin)/terrain.px).ceil())
	for j in range(maxi(0,lo.y),mini(img.get_height(),hi.y+1)):
		for i in range(maxi(0,lo.x),mini(img.get_width(),hi.x+1)):
			var d: Vector2 = terrain.origin + Vector2(i,j)*terrain.px - BASE
			var u := d.dot(U)
			var v := d.dot(V)
			var weight: float
			var y: float
			if east:
				if v <= 51. or v >= 80.: continue
				# The outside slope ends earlier at the Talley retaining wall.
				var clear := smoothstep(6.,17.,absf(u+142.))
				var shoulder := lerpf(74.35,78.,clear)
				var toe := lerpf(76.6,80.,clear)
				# Preserve even the outer 3 m of the curved spur below the bank.
				var foot := 53.+2.4*(1.-smoothstep(18.,36.,absf(u+211.)))-1.75*smoothstep(10.,180.,u)
				weight = smoothstep(foot,foot+.45,v)*(1.-smoothstep(shoulder,toe,v))
				weight *= smoothstep(-280.,-253.,u)*(1.-smoothstep(235.,262.,u))
				y = 21.06 + .0036*u
			else:
				if v < -184. or v > -18.: continue
				var k := 0
				while k+4 < WEST_TRACK.size() and u > WEST_TRACK[k+2]: k += 2
				var t := inverse_lerp(WEST_TRACK[k],WEST_TRACK[k+2],u)
				var offset := v-lerpf(WEST_TRACK[k+1],WEST_TRACK[k+3],t)
				var blend := 14.+10.*(1.-smoothstep(7.,21.,absf(u+135.)))
				weight = 1.-smoothstep(6.2,blend,absf(offset))
				weight *= smoothstep(-273.,-252.,u)*(1.-smoothstep(59.,78.,u))
				y = 16.25 + .0115*u
			if weight > 0.:
				img.set_pixel(i,j,Color(lerpf(img.get_pixel(i,j).r,y,weight),0,0))

# On native software Vulkan the streamed terrain normally skips every
# other grid point. Restore the same 4 m samples the paving uses where
# the bank meets the spur, along the tracks and through the forecourt.
# Only the terrain mesher consumes these strips.
static func terrain_strips() -> Array:
	var strips := []
	for spec in [[46., [-266,56, -130,54, 40,54, 248,64]],
			[8., WEST_TRACK], [34., [-135,-61, -135,31]],
			[37., [-113,-25, -51,-36, -17,-42]]]:
		var points := []
		for p in _ring(spec[1]): points.append([p.x,p.y])
		strips.append({"class":"living_street","width_m":spec[0],"pts":points})
	return strips

static func reserve(w) -> void:
	w.lm_keep.append(_ring(COURT))
	w.lm_keep.append(_ring(LANDING))
	# The triangular verge at the entrance is open in the orthophoto.
	w.lm_keep.append(_ring([-132,-66, -112,-70, -112,-53.5, -125,-50.5, -132,-54]))
	w.lm_keep.append(_ring([-99,-41,-86,-41,-86,-33,-99,-29]))
	w.lm_keep.append(_ring([-268,56, 252,55, 252,75, -268,73]))
	var line := _ring(WEST_TRACK)
	for i in line.size()-1:
		var n := (line[i+1]-line[i]).normalized().orthogonal()*2.8
		w.lm_keep.append(PackedVector2Array([line[i]-n, line[i+1]-n, line[i+1]+n, line[i]+n]))

# One connected lot. The southern field narrows beside the existing SRT.
# Sidewalk breaks at v = -44, -6 and 34 are the three driveway crossings.
const LOT := [
	-132.2,-67.6, -132.2,-54, -130,-51, -125,-50, -34,-70.5, 18,-80,
	80,-82, 116,-80, 175,-80, 199,-81, 199,-73, 174,-72, 173,-39,
	176,-37, 174,43, 138,46, 52,48, 26,49, 10,53, -7,52, -20,47,
	-126,46, -131,44, -131,38.7, -143,38.7, -146,36.5, -158,36.5, -176,36, -200,37,
	-240,35, -243,32, -243,-17, -247,-21, -264,-16, -264,-24, -197,-39,
	-145,-48, -141,-51, -139,-54, -139,-67.6]
# Inset grass beds. The long voids leave the pond and the mill itself
# outside the parking surface. The engine clips the remaining wall outlines.
const BEDS := [
	[-137,-37.7,-134,-37.7,-132,-19,-136,-12,-140,-12,-142,-17,-142,-34],
	[-130,-38,-123,-40,-33,-60,-8,-64,-4,-60,-6,-54,-41,-54,
		-80,-40,-86,-37,-84,-31,-99,-24,-102,-30,-128,-16,-131,-18],
	[-131,0,-130,1,-130,3,-131,4,-137.3,4,-137.3,26,-130,26,-130,29.6,
		-146,29.6,-146,26,-139.7,26,-139.7,2,-146,2,-146,-1,-131,-1],
	[-129,-4,-129,-7,-128,-8,-124,-8,-124,-3,-128,-3],
	[-129,34,-129,36,-128,37,-124,37,-124,33,-128,33],
	[-153,0,-153,11,-155,11,-155,0], [-153,17,-153,28,-155,28,-155,17],
	[-190,-13,-190,0,-192,0,-192,-13], [-190,9,-190,23,-192,23,-192,9],
	[-215,-17,-215,0,-217,0,-217,-17], [-215,9,-215,25,-217,25,-217,9],
	[-115,4,-115,35,169,35,169,-35,132,-35,132,-5,42,-5,40,6,29,6,29,4],
	[21,-69,91,-71,95,-63,95,-10,26,-10,21,-16,19,-51,17,-62],
	[14,-10,35,-7.5,35,1,-9,1,-11,-17,7,-17],
	[145,-69,164,-69,165,-45,132,-45,132,-62],
]

# Start of curb, end of curb, bay count, side of the aisle, occupied slots.
# Use the city's normal streamed vehicle batches, clearance and collision.
const ROWS := [
	[-124.2,-2.7,-124.2,31.4,12,1,[3,7,10]],
	[-137.1,4.2,-137.1,25.8,8,-1,[3,6]],
	[-140,2.3,-140,25.8,8,1,[5,6]],
	[-155.3,1,-184,1,10,1,[3]], [-155.3,1,-184,1,10,-1,[7]],
	[-155.3,19,-184,19,10,1,[]], [-155.3,19,-184,19,10,-1,[2]],
	[-115,-2.4,-92.5,-13.65,9,-1,[2,6]],
	[-68,-24.8,-43,-34.1,9,-1,[6]],
	[-84,-37.4,-43,-52.1,15,1,[2,8,12]],
	[-40,-53.6,-7,-53.6,12,1,[5,7]],
	[16.5,-55,17.8,-42,5,1,[]],
	[96,-49,96,-18,11,-1,[1,3,4,8]],
]

static func parking() -> Array:
	var cars := []
	for row: Array in ROWS:
		var a := site(row[0],row[1])
		var b := site(row[2],row[3])
		var depth := (a-b).normalized().orthogonal()*float(row[5])
		for slot: int in row[6]:
			var at := a.lerp(b,(slot+.5)/float(row[4])) + depth*2.8
			cars.append([at.x,at.y,depth.angle() if slot%3 else (-depth).angle()])
	return [{"k":"lot","ring":_ring(LOT),"holes":BEDS.map(_ring),"cars":cars}]

static func _plant(w, species: String, u: float, v: float, size: float) -> void:
	var p := site(u,v)
	var basis := Basis(Vector3.UP, 1.7*u+v).scaled(Vector3.ONE*size)
	w.nature.get_or_add(species, []).append(Transform3D(basis, w._plant_at(p)))
	w._inv_cells.get_or_add(Vector2i((p/8.).floor()), PackedVector2Array()).append(p)

static func surfaces(w) -> void:
	# The road has a round end and clips the higher lot. Tuck asphalt under
	# the joint on the mill side of the existing western grade crossing.
	var seam := _ring([-139,-68.2, -132.2,-68.2, -132.2,-63.3, -139,-63.3])
	w._polys("roads_unclassified",[seam],w.Y.roads+.017,w.COL.road)
	w._polys("plaza", [_ring(COURT), _ring(LANDING)], w.Y.main_walk, w.COL.road)
	w._cw_add(site(-170.5,42),site(-160,40.7),2.,"zone")
	w._cw_add(site(-160,40.7),site(-139,40),2.6,"zone")
	w._cw_add(site(-122.4,-.6),site(-122.4,34.8),1.55,"zone")
	var enclosure := BoxShape3D.new()
	enclosure.size = Vector3(21.,2.5,15.2)
	w._collide(enclosure,_pool_frame(w)*Transform3D(Basis.IDENTITY,Vector3(0,.05,1.3)))
	for q in [[-134,2],[-133,27.7],[-144,27.7],[-126,-6],[-140,-29],
			[-122,-25],[-113,-35],[-68,-49],[-154,5],[-154,23],[-191,-6],
			[-191,18],[-216,16],[19,-43],[136,-59]]:
		_plant(w,"dogwood_young",q[0],q[1],.77)
	for q in [[-127,35],[-125.5,35],[-127,-5],[-141,0],[-132,1],[-145,28],
			[-135,28],[-142,28],[-136,2],[-139,-25],[-140,-24],[-139,-22],
			[-158,37.3],[-154,37.3],[-150,37.2],[-146.7,37.2]]:
		_plant(w,"shrub_flowering",q[0],q[1],.7)
	for u in FREIGHT:
		var car := BoxShape3D.new()
		car.size = Vector3(21.35,5.1,3.1)
		w._collide(car,_car_frame(w,u)*Transform3D(Basis.IDENTITY,Vector3.UP*2.55))
	# Broken line of scrub on the bank, uphill of the SRT.
	for i in 48:
		var u := -211.+8.*i
		var v := 53.8+sin(i*2.3)*1.2
		if u > -145. and u < -126.: continue
		_plant(w,"shrub_round",u,v,1.47)
		_plant(w,"shrub_hedge",u+1.4,v-.2,1.14)
		if i%4 == 0 and (u < -155. or u > -60.):
			_plant(w,"dogwood_medium",u+2.8,v,1.08)
	for u in [-182.,-161.,-154.,-131.,-112.,-95.,-79.,-65.,-41.,-20.,8.]:
		_plant(w,"dogwood_medium",u,76.3,1.23)
	for q in [[-156,47],[-152,46],[-149,46],[-145,46],[-140,48],[-137,47],[-119,49]]:
		_plant(w,"shrub_round",q[0],q[1],1.17)
	# Short runs follow the irregular slope. Keep the open aisle beside
	# the fence clear for riders and keep its ends clear of the spur.
	var guard := BoxShape3D.new()
	guard.size = Vector3(3.02,1.42,.115)
	for i in FENCE_SPANS:
		var a := _post(w,i)
		var b := _post(w,i+1)
		var along := a.direction_to(b)
		var normal := along.cross(Vector3.UP).normalized()
		w._collide(guard,Transform3D(Basis(along,normal.cross(along),normal),a.lerp(b,.5)+Vector3.UP*.57))
	var pad := BoxShape3D.new()
	pad.size = Vector3(.8,2.,.8)
	var tower := _tower_frame(w)
	for corner in CORNERS:
		w._collide(pad,tower*Transform3D(Basis.IDENTITY,corner*3.+Vector3.UP*.28))
	var wall := BoxShape3D.new()
	wall.size = Vector3(12.96,4.,CAP_DEPTH)
	var x := Vector3(U.x,0,U.y)
	var center: Vector3 = w._at(site(BANK.x,BANK.y-CAP_DEPTH*.5))
	center.y = CAP_HEIGHT-2.
	w._collide(wall,Transform3D(Basis(x,Vector3.UP,x.cross(Vector3.UP)),center))
	for i in 13:
		_plant(w,"shrub_round",21.7,-51+2.7*i,.72)

static func _strip(w, st: SurfaceTool, a: Vector2, b: Vector2, width: float, up: float) -> void:
	var n := (b-a).normalized().orthogonal()*width*.5
	var end := a.distance_to(b)
	var p := [a-n,0.,-width*.5,0.,0.]
	var q := [a+n,0.,width*.5,0.,0.]
	var r := [b+n,end,width*.5,0.,0.]
	var s := [b-n,end,-width*.5,0.,0.]
	w._tri_terrain_grid(st,p,q,r,up,false,true)
	w._tri_terrain_grid(st,p,r,s,up,false,true)

static func _paint(w, root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var lift: float = w.PARKING_LIFT + .035
	for row: Array in ROWS:
		var a := site(row[0],row[1])
		var b := site(row[2],row[3])
		var depth := (a-b).normalized().orthogonal()*float(row[5])
		for i in row[4]+1:
			var at := a.lerp(b,float(i)/row[4])
			st.set_color(Color("428ac2") if row == ROWS[0] and i<=3 else Color("f1eee3"))
			_strip(w,st,at,at+depth*5.35,.115,lift)
	# Accessible bays flank the striped access aisle beside the office.
	st.set_color(Color("428ac2"))
	_strip(w,st,site(-124.2,-2.7),site(-124.2,5.83),.14,lift)
	for i in 6:
		var u := -124.5-.82*i
		_strip(w,st,site(u,.17),site(u-.73,2.94),.14,lift)
	st.set_color(Color("f6f1db"))
	for gap in [[-133.8,-49.4,-135.1,-37.8],[-138.8,-9.7,-138.3,-2],[-138.5,29.8,-138.6,37.2]]:
		var a := site(gap[0],gap[1])
		var b := site(gap[2],gap[3])
		var axis := (b-a).normalized()
		var n := axis.orthogonal()*1.23
		for side: float in [-1.,1.]:
			_strip(w,st,a+side*n,b+side*n,.13,lift)
		var count := floori(a.distance_to(b))
		for i in count:
			var p := a.lerp(b,(i+.5)/count)
			_strip(w,st,p-n-axis*.35,p+n+axis*.35,.14,lift)
	# Expansion joints follow the splay of the concrete trail landing.
	st.set_color(Color("aa9e8c"))
	var landing := _ring(LANDING)
	for section in [[0,1,8,7,4],[1,2,7,6,6]]:
		for i in range(1,section[4]+1):
			var t: float = float(i)/section[4]
			var a := landing[section[0]].lerp(landing[section[1]],t)
			var b := landing[section[2]].lerp(landing[section[3]],t)
			_strip(w,st,a,b,.029,w.Y.main_walk+.012)
	var paint := SHAPES.emit(root,st,"Bays",SHAPES.material(),330.)
	paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Join the ballast edges at bends. Distance in the UVs stays continuous
# through every splice, so the sleeper pattern follows the line.
static func _track(w, st: SurfaceTool, line: PackedVector2Array) -> void:
	var previous: Array
	var along := 0.
	for i in line.size():
		var before := line[maxi(0,i-1)]
		var after := line[mini(i+1,line.size()-1)]
		var normal := (before.direction_to(line[i])+line[i].direction_to(after)).normalized().orthogonal()
		along += before.distance_to(line[i])
		var left := [line[i]-normal*2.05,along,-2.05,0.,0.]
		var right := [line[i]+normal*2.05,along,2.05,0.,0.]
		if i:
			w._tri_terrain_grid(st,previous[0],previous[1],right,.078,false,true)
			w._tri_terrain_grid(st,previous[0],right,left,.078,false,true)
		previous = [left,right]

# Keep the inner rail clear of the trail shoulder where the bank narrows.
const EAST_TRACKS := [
	[-266,62, -191,62, -154,60.9, -100,60.9, 40,60.1, 248,58.3],
	[-266,66.1, -191,66.1, -154,65, -100,65, 40,65.9, 248,67.2],
	[-266,70.2, -191,70.2, -154,69.1, -100,69.1, 40,70, 248,71.3],
]

static func _tracks(w, root: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/spinning_rail.gdshader")
	# Neither corridor is registered as a road or ride route.
	for east in [true,false]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.UP)
		if east:
			for path in EAST_TRACKS: _track(w,st,_ring(path))
		else:
			_track(w,st,_ring(WEST_TRACK))
		var tracks := SHAPES.emit(root,st,"MainLines" if east else "WestTrack",mat,640.)
		tracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# In the courtyard the coping is level, even though the paved deck falls
# west to the drive. This is a small fenced amenity, separate from the pond.
const POOL := Vector2(-52.7,-19.5)

static func _pool_frame(w) -> Transform3D:
	var along := U.rotated(-.335)
	var x := Vector3(along.x,0,along.y)
	return Transform3D(Basis(x,Vector3.UP,x.cross(Vector3.UP)),w._at(site(POOL.x,POOL.y),.47))

static func _pool(w, root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frame := _pool_frame(w)
	var coping := Color("e6d3b7")
	var metal := Color("303d40")
	SHAPES.box(st,Vector3(0,-.61,0),Vector3(18.2,1.22,9.8),coping)
	SHAPES.box(st,Vector3(0,.015,0),Vector3(17.5,.03,9.1),Color("287a8c"))
	SHAPES.box(st,Vector3(0,.032,0),Vector3(17,.018,8.6),Color("188f9c"))
	for i in 36:
		var x := 7.8*sin(i*2.83)
		var z := 4.*sin(i*4.63)
		var p := Vector3(x,.055,z)
		var half := Vector3(.3+.14*cos(i),0,0)
		var across := Vector3(0,0,.056)
		SHAPES.quad(st,p-half-across,p-half+across,p+half+across,p+half-across,Color("84ded8"))
	var fence := [Vector2(-10.5,-6.3),Vector2(10.5,-6.3),Vector2(10.5,8.9),Vector2(-10.5,8.9)]
	for i in 4:
		var a: Vector2 = fence[i]
		var b: Vector2 = fence[(i+1)%4]
		var count := ceili(a.distance_to(b)/1.8)
		var last := Vector3.ZERO
		for j in count+1:
			var p := a.lerp(b,float(j)/count)
			var q := frame*Vector3(p.x,0,p.y)
			var at := Vector3(p.x,w.terrain.height(q.x,q.z)+w.Y.main_walk-frame.origin.y,p.y)
			if j < count:
				SHAPES.box(st,at+Vector3.UP*.62,Vector3(.088,1.25,.088),metal)
			if j:
				for y in [.23,1.15]:
					SHAPES.beam(st,last+Vector3.UP*y,at+Vector3.UP*y,.07,metal)
				var half := (at-last).normalized()*.021
				for k in range(1,6):
					var p0 := at.lerp(last,float(k)/6.)+Vector3.UP*.23
					var p1 := p0+Vector3.UP*.92
					SHAPES.quad(st,p0-half,p0+half,p1+half,p1-half,metal)
			last = at
	# Loungers on the sunny side, facing the water.
	for i in 9:
		var x := -7.8+1.95*i
		var world := frame*Vector3(x,0,6.8)
		var seat := Vector3(x,w.terrain.height(world.x,world.z)+w.Y.main_walk-frame.origin.y+.34,6.8)
		for end in [-.58,.58]:
			SHAPES.box(st,seat+Vector3(0,-.2,end),Vector3(.67,.4,.075),metal)
		SHAPES.box(st,seat,Vector3(.8,.115,1.45),Color("294556"))
		SHAPES.box(st,seat+Vector3(0,.29,.76),Vector3(.8,.6,.12),Color("345769"))
		SHAPES.box(st,seat+Vector3(0,.49,.68),Vector3(.65,.15,.075),coping)
	var pool := SHAPES.emit(root,st,"Pool",SHAPES.material(),260.)
	pool.transform = frame

# The lattice tower on the wide island by the yard entrance. The arm
# braces are open so the water tank and the two rows of arches stay legible.
const CORNERS := [Vector3(-1,0,-1),Vector3(1,0,-1),Vector3(1,0,1),Vector3(-1,0,1)]

static func _tower_frame(w) -> Transform3D:
	var along := U.rotated(-.235)
	var x := Vector3(along.x,0,along.y)
	return Transform3D(Basis(x,Vector3.UP,x.cross(Vector3.UP)),w._at(site(-92,-37)))

static func _utility(w, root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("657578")
	var pale := Color("929e9d")
	var levels := [Vector2(0,3.1),Vector2(5,2.4),Vector2(9.7,1.75),Vector2(14,1.12),
		Vector2(17.5,.84),Vector2(21,.68),Vector2(24.5,.50),Vector2(27,.25)]
	for i in 4:
		var a: Vector3 = CORNERS[i]
		var b: Vector3 = CORNERS[(i+1)%4]
		SHAPES.box(st,a*3.1-Vector3.UP*.25,Vector3(.78,1.35,.78),Color("918a7e"))
		for j in levels.size()-1:
			var low: Vector2 = levels[j]
			var high: Vector2 = levels[j+1]
			var p := a*low.y+Vector3.UP*low.x
			var q := b*low.y+Vector3.UP*low.x
			var r := a*high.y+Vector3.UP*high.x
			var s := b*high.y+Vector3.UP*high.x
			SHAPES.beam(st,p,r,.125,steel)
			SHAPES.beam(st,p,s,.074,pale)
			SHAPES.beam(st,q,r,.074,pale)
			SHAPES.beam(st,r,s,.084,steel)
	for y in [17.5,21.,24.5]:
		for side in [-1.,1.]:
			var tip := Vector3(0,y,side*4.5)
			SHAPES.beam(st,Vector3.UP*y,tip,.14,steel)
			SHAPES.beam(st,Vector3.UP*(y+2.),tip,.09,pale)
			SHAPES.box(st,tip-Vector3.UP*.45,Vector3(.19,.9,.19),Color("325455"))
	var tower := SHAPES.emit(root,st,"Lattice",SHAPES.material(),425.)
	tower.transform = _tower_frame(w)

# A short cut on the siding. The pale corrugated sides and painted frames
# follow the freight cars in Darrohn Engineering's public overview.
const FREIGHT := [-98.,-76.,-54.]

static func _car_frame(w, u: float) -> Transform3D:
	var along := U.rotated(-.00571)
	var x := Vector3(along.x,.0036,along.y).normalized()
	var z := x.cross(Vector3.UP).normalized()
	return Transform3D(Basis(x,z.cross(x),z),w._at(site(u,60.9-(u+100.)*.00571),.088))

static func _freight(w, root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("303a40")
	var side := Color("879391")
	var paint := Color("c79245")
	SHAPES.box(st,Vector3(0,.84,0),Vector3(21.35,.43,2.76),steel)
	SHAPES.box(st,Vector3(0,3.,0),Vector3(20.9,4.,2.94),side)
	SHAPES.box(st,Vector3(0,5.,0),Vector3(21.15,.2,3.1),Color("bdc2bb"))
	SHAPES.box(st,Vector3(0,1.15,0),Vector3(21.3,.25,3.06),paint)
	for end in [-1.,1.]:
		SHAPES.box(st,Vector3(end*8.,.57,0),Vector3(2.92,.36,2.22),steel)
		SHAPES.box(st,Vector3(end*10.85,.82,0),Vector3(.36,.2,.32),steel)
		for axle in [-.95,.95]:
			for edge: float in [-1.,1.]:
				var center := Vector3(end*8.+axle,.45,edge*.76)
				for i in 10:
					var a := Vector3.RIGHT.rotated(Vector3.BACK,i*TAU/10.)*.45
					var b := Vector3.RIGHT.rotated(Vector3.BACK,(i+1)*TAU/10.)*.45
					var z := Vector3.BACK*edge*.13
					SHAPES.quad(st,center+a-z,center+a+z,center+b+z,center+b-z,steel)
					st.set_color(Color("393f41"))
					st.set_normal(Vector3.BACK*edge)
					for p in [center+z,center+a+z,center+b+z]: st.add_vertex(p)
		SHAPES.box(st,Vector3(end*10.48,3.,0),Vector3(.12,3.42,2.64),Color("6c777c"))
		for edge in [-1.,1.]:
			SHAPES.box(st,Vector3(end*10.56,3.,1.31*edge),Vector3(.1,3.86,.115),paint)
			SHAPES.box(st,Vector3(end*10.56,1.31,.91*edge),Vector3(.1,.17,.46),Color("cc603e"))
		SHAPES.box(st,Vector3(end*10.56,3.,0),Vector3(.07,3.42,.087),steel)
	for i in 6:
		SHAPES.box(st,Vector3(0,1.64+i*.55,0),Vector3(21.2,.088,2.98),Color("596469"))
	for j in 11:
		SHAPES.box(st,Vector3((j-5)*2.09,3.05,0),Vector3(.136,3.85,3.054),paint)
	var mesh := st.commit()
	mesh.surface_set_material(0,SHAPES.material())
	var poses: Array[Transform3D] = []
	for u in FREIGHT: poses.append(_car_frame(w,u))
	SHAPES.batch(root,"Siding",mesh,poses,480.)

# Low rail at the edge of the loading apron, retaining face behind the
# Talley dead end. The spur terminates southwest of both.
const BANK := Vector2(-143.,79.9)
const CAP_DEPTH := 6.
const CAP_HEIGHT := 20.55
const FENCE_SPANS := 45

static func _post(w, i: int) -> Vector3:
	return w._at(site(-160.+3.*i,49.3))

static func _bank(w, root: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color("455358")
	var last := Vector3.ZERO
	for i in FENCE_SPANS+1:
		var p := _post(w,i)
		SHAPES.box(st,p+Vector3.UP*.6,Vector3(.105,1.36,.105),steel)
		if i:
			for h in [.42,1.19]:
				SHAPES.beam(st,last+Vector3.UP*h,p+Vector3.UP*h,.079,steel)
		last = p
	var center: Vector3 = w._at(site(BANK.x,BANK.y))
	var along := Vector3(U.x,0,U.y)
	var out := Vector3(V.x,0,V.y)
	center.y = CAP_HEIGHT
	var half := along*6.48
	var back := center-out*CAP_DEPTH
	SHAPES.quad(st,center-half,center+half,back+half,back-half,Color("847d71"))
	for side in [-1.,1.]:
		var front := center+half*float(side)
		var end := back+half*float(side)
		SHAPES.quad(st,front,end,end-Vector3.UP*4.,front-Vector3.UP*4.,Color("6d6b61"))
		SHAPES.beam(st,front,end,.24,Color("b9b1a0"))
	for i in range(-4,5):
		var p := center+along*i*1.44
		SHAPES.quad(st,p-along*.721-Vector3.UP*4.,p+along*.721-Vector3.UP*4.,
			p+along*.721,p-along*.721,Color("77776e") if i%2 else Color("817f74"))
		SHAPES.beam(st,p-along*.72,p+along*.72,.24,Color("b9b1a0"))
		if abs(i)>2: continue
		var sign_at := p+out*.05-Vector3.UP*1.95
		SHAPES.beam(st,sign_at-along*.72,sign_at+along*.72,.31,Color("eddfc8"))
		SHAPES.beam(st,sign_at-along*.34+out*.032,sign_at+along*.34+out*.032,.32,Color("c8663c"))
	SHAPES.emit(root,st,"RailBank",SHAPES.material(),370.)

static func build(w) -> void:
	var root := Node3D.new()
	root.name = "SpinningYard"
	w.add_child(root)
	w._surface_memo_begin()
	_paint(w,root)
	_tracks(w,root)
	_pool(w,root)
	_bank(w,root)
	_utility(w,root)
	_freight(w,root)
	w._surface_memo_end()
