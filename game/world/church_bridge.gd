extends RefCounted
## South Church Street over the river. Two carriageways with separate
## grades, sharing the trail below. Reference from September 25, 2026.
## Concrete and beams live in each existing bridge mesh.
const WARM := Color("b2997b")
const SOFFIT := Color("786353")
const STRUT := Color("59483a")
const SEAM := Color("80644e")
const EDGE := Color("dcc6a3")
const STEEL := Color("394547")
const PIER := Color("b6a183")
const U := Vector3.UP

# The sidewalk grade mask normally stops at a road. Church crosses on two
# decks, so the trail has its own longitudinal profile below them. Join the
# undisturbed approaches at the measured bed elevations on either side.
const PATH := [Vector2(196.6,339.1),Vector2(210.3,341.8),Vector2(233.,348.9),
	Vector2(236.7,351.7),Vector2(241.9,358.7),Vector2(243.7,364.2)]
const BED := [-12.31,-13.17,-13.992,-13.93,-13.48,-13.12]

static func grade(terrain: Node):
	var img: Image = terrain.img
	if img == null: return
	var px: float = terrain.px
	var origin: Vector2 = terrain.origin
	var lo := Vector2i(((Vector2(187.,329.)-origin)/px).floor())
	var hi := Vector2i(((Vector2(253.,387.)-origin)/px).ceil())
	var tangent := WEST.direction_to(WEST_JOIN)
	var join_y: float = terrain.height(WEST_JOIN.x,WEST_JOIN.y)
	for j in range(maxi(0,lo.y),mini(img.get_height(),hi.y)):
		for i in range(maxi(0,lo.x),mini(img.get_width(),hi.x)):
			var q := origin+Vector2(i,j)*px
			# The outside tyre line straddles two 4 m cells at the south
			# joint. Carry the same 5% tangent through those bank samples.
			# Only cut the high shoulder, leaving the centre line fixed.
			var along := (q-WEST_JOIN).dot(tangent)
			var outer := -(q-WEST_JOIN).dot(tangent.orthogonal())
			if outer>1.8 and outer<11.5 and along>-13. and along<9.:
				var cut := smoothstep(1.8,3.2,outer)*(1.-smoothstep(7.5,11.5,outer))
				cut *= smoothstep(-13.,-7.,along)*(1.-smoothstep(2.,9.,along))
				var existing := img.get_pixel(i,j).r
				var grade_y := join_y+.05*along
				if existing>grade_y: img.set_pixel(i,j,Color(lerpf(existing,grade_y,cut),0.,0.))
			var distance := INF
			var height := 0.
			for k in PATH.size()-1:
				var foot := Geometry2D.get_closest_point_to_segment(q,PATH[k],PATH[k+1])
				var d := foot.distance_to(q)
				if d<distance:
					distance = d
					var run: float = PATH[k].distance_to(PATH[k+1])
					height = lerpf(BED[k],BED[k+1],PATH[k].distance_to(foot)/run)
			# Include the grid corners on either edge before feathering
			# into the bank. Outside this patch no samples are touched.
			if distance>=9.: continue
			var weight := (1.-smoothstep(6.,9.,distance))*smoothstep(190.,203.,q.x)*(1.-smoothstep(355.,367.,q.y))
			var y := lerpf(img.get_pixel(i,j).r,height,weight)
			img.set_pixel(i,j,Color(y,0.,0.))

# At the south abutment the highway profile and the trail are separated
# by less than two terrain cells. Extend the two approaches along their
# surveyed centre lines so the trail can stay below the highway. The old
# draped road folded through the wall and put the lane markings on it.
const WEST := Vector2(213.8,350.7)
const EAST := Vector2(222.3,354.)
const WEST_START := Vector2(227.2,312.3)
const RUN := 24.35
const WEST_JOIN := WEST + Vector2(-0.35390880,0.93527994)*RUN
const EAST_JOIN := EAST + Vector2(-0.33600305,0.94186090)*RUN

# Both mapped halves run in the direction of travel between the
# four-lane viaduct and Augusta. Keep the median on the left and the
# outside lane centred between the edge stripe and the dashed line.
const HALF_WIDTH := 3.72
const OUTER_LANE := HALF_WIDTH * .5
const MARKS := 5.
const DECK_MARKS := -3.

static func divided(street: String, pts: PackedVector2Array) -> bool:
	return street == "South Church Street" and pts.size()>=2 and minf(pts[0].y,pts[-1].y)>=18.4

static func matches(start: Vector2) -> bool:
	return start.distance_squared_to(WEST_START)<.2 or start.distance_squared_to(EAST_JOIN)<.2

static func join_approaches(pts: PackedVector2Array, bridge: bool):
	if bridge:
		if pts[0].distance_squared_to(EAST)<.2: pts.insert(0,EAST_JOIN)
		elif pts[-1].distance_squared_to(WEST)<.2: pts.append(WEST_JOIN)
	else:
		if pts[-1].distance_squared_to(EAST)<.2: pts[-1]=EAST_JOIN
		if pts[0].distance_squared_to(WEST)<.2: pts[0]=WEST_JOIN

static func approach(pg: Dictionary, first: Vector2, terrain: Node) -> Dictionary:
	var east := first.distance_squared_to(EAST_JOIN)<.2
	var span := float(pg.len)
	var covered := span+RUN
	var south := EAST_JOIN if east else WEST_JOIN
	var finish: float = terrain.height(south.x,south.y)
	var start: float = float(pg.y1 if east else pg.y0)
	var copy := pg.duplicate(true)
	var heights := []
	const CREST := -8.736
	# Keep a smooth tangent over each joint and merge into the uphill
	# slope at the south end, where both carriageways meet the ground.
	for i in 41:
		var distance := covered*((40-i) if east else i)/40.
		if distance<=span:
			var t := distance/span
			heights.append(lerpf(start,CREST,smoothstep(0.,1.,t))+.057*span*t*(1.-t)*(1.-t))
		else:
			var t := (distance-span)/RUN
			heights.append(lerpf(CREST,finish,smoothstep(0.,1.,t))-.05*RUN*t*t*(1.-t))
	copy.y=heights
	copy.len=covered
	for pier in copy.piers:
		if east: pier.u+=RUN
		var u := clampf(float(pier.u)/covered*40.,0.,39.99)
		pier.top=lerpf(heights[int(u)],heights[int(u)+1],u-int(u))
	return copy

static func _block(city: Node, st: SurfaceTool, p: Vector3, dir: Vector3, size: Vector3, tint: Color):
	st.set_color(tint.srgb_to_linear())
	city._bridge_box_add(st,p,dir,size)

static func beams(city: Node, st: SurfaceTool, centre: Vector3, direction: Vector3, side: Vector2, width: float, depth: float, length: float):
	var axis := Vector3(side.x,0,side.y)
	var soffit := centre - U*depth*.5
	var span := length+.125
	var xz := Vector2(centre.x,centre.z)
	if (xz-EAST).dot(EAST.direction_to(EAST_JOIN)) > -.75:
		var mass := width-.32
		_block(city,st,soffit-U*2.09,direction,Vector3(mass,4.245,span+.18),PIER)
		_block(city,st,soffit-U*.203,direction,Vector3(mass+.18,.452,span+.18),WARM)
		_block(city,st,soffit-U*.46,direction,Vector3(mass+.099,.094,span+.18),SEAM)
		return
	# Thin rolled webs and a dark toe. Keep at least three metres of
	# headroom and let daylight reach between the decks.
	for i in 7:
		var p := soffit+axis*width*(float(i)-3.)/7.
		_block(city,st,p-U*.064,direction,Vector3(.096,.154,span),STRUT)
		_block(city,st,p-U*.155,direction,Vector3(.256,.05,span),SOFFIT)
	for sd: float in [-1.,1.]:
		var p := centre+axis*width*.5*sd
		_block(city,st,p-U*.32,direction,Vector3(.116,.154,span),SEAM)
		_block(city,st,p+U*.313,direction,Vector3(.091,.139,span),EDGE)

static func parapet(city: Node, st: SurfaceTool, centre: Vector3, direction: Vector3, width: float, height: float, length: float):
	var base := centre-U*height*.5
	var span := length+.125
	_block(city,st,base+U*.178,direction,Vector3(width,.393,span),WARM)
	_block(city,st,base+U*.383,direction,Vector3(width+.043,.089,span),EDGE)
	for i in 2:
		var post := base+direction*(float(i)*.5-.25)+U*.73
		_block(city,st,post,direction,Vector3(.094,.728,.125),STEEL)
	for y in [.708,1.044]:
		_block(city,st,base+U*y,direction,Vector3(.144,.098,span),STEEL)

static func column(city: Node, st: SurfaceTool, centre: Vector3, direction: Vector3, height: float):
	var top := centre+U*height*.5
	_block(city,st,centre,direction,Vector3(1.1,height,1.4),PIER)
	_block(city,st,top-U*.876,direction,Vector3(1.247,.36,1.48),WARM)
	_block(city,st,top-U*1.042,direction,Vector3(1.282,.103,1.57),SEAM)
