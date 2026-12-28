extends RefCounted
# The two short Reedy crossings meet turning trail junctions. A generic 30 m
# truss ran past those banks and fenced the main SRT off at its side. Fit each
# crossing to its real banks, then carry every connecting trail onto its deck
# through an open, supported mouth. Hagins keeps its own truss. At Willard the
# trail shares the street's 2026 bridge.
const CROSSINGS := [
	[Vector2(-1389.7754,-1004.8803),Vector2(-1388.8004,-1019.016),Vector2(-1404.0004,-1005.516)],
	[Vector2(-837.7855,-485.8261),Vector2(-843.8,-475.0),Vector2(-830.3,-499.3)]]
const Grounds = preload("res://world/unity_grounds.gd")
const WILLARD_BEND := Vector2(-1438.3,-1047.6)
const WILLARD_UPSTREAM := Vector2(-1551.1,-1119.7)
const INLET_LENGTH := 66.0
const BANK_TRAIL_A := Vector2(-1507.6,-1111.8)
const BANK_TRAIL_B := Vector2(-1429.3,-1052.8)
const WILLARD_INLET := Vector2(-1406.6,-1021.8)
const WILLARD_FLOW := Vector2(53.1,53.4)
const EAST_FLOW := Vector2(47.6,29.3)
const HALF_WIDTH := 2.3
# The City replaced Willard's bridge in August 2026. The wooden trail deck
# downstream is gone. Riders share the new bridge on a nine-foot path along
# its upstream edge, behind a curbed median and fence, and cross the street
# on each bank. Stations run from WILLARD_A, offsets are upstream of the
# street's centre. References:
# greenvillejournal.com/construction/willard-street-bridge-near-greenvilles-unity-park-reopens/
# wspa.com/news/work-to-replace-willard-street-bridge-detours-begin/
const OLD_LANDINGS := [Vector2(-1379.3,-1014.0),Vector2(-1396.3,-999.2)]
const WILLARD_JOIN := Vector2(-1386.3,-1020.8)  # the trail from the north, at Willard's upstream curb
const WILLARD_NORTH := Vector2(-1407.5,-1036.2)
const WILLARD_PARK := Vector2(-1397.1,-994.3)   # the park trail on the south bank
const PATH_IN := 3.6
const PATH_OUT := 6.343
const PATH_LIFT := .10   # level with the painted crossings
const SLAB_OUT := 6.6
const APPROACH := 10.0
const MOUTH := 3.0

# Both streets are split at the river in the imported roads but have lost
# their bridge tags. Follow those ways, with the grade of the dry approaches.
# Hudson's mapped seam is partway over the water. Carry the slab out to the
# adjacent vertices so the south end meets the trail on its bank.
const WILLARD_A := Vector2(-1385.5, -1015.3)
const WILLARD_B := Vector2(-1400.7, -1001.8)
const HUDSON_A := Vector2(-819.1, -490.0)
const HUDSON_B := Vector2(-830.0, -469.7)
# Metres in the game's height raster, sampled on the two dry approaches.
const WILLARD_Y := 6.05
const HUDSON_Y := 4.94
# The city sidewalk lines lie up to 5.8 m off Hudson's centre. Leave
# walking room up to the parapet even on the outside of that bend.
const HUDSON_WALK := 2.5
const NO_PROFILE := {}

# A point beside Willard: metres from WILLARD_A toward B, metres upstream.
static func _willard(station: float, offset: float) -> Vector2:
	var axis := WILLARD_A.direction_to(WILLARD_B)
	return WILLARD_A + axis*station - axis.orthogonal()*offset

# How far p lies over the path beside the street. The abutments and the
# graded approaches are that much wider than the carriageway.
static func _over_path(p: Vector2) -> Vector2:
	var out := -WILLARD_A.direction_to(WILLARD_B).orthogonal()
	return out * clampf((p-WILLARD_A).dot(out), 0., SLAB_OUT-3.)

# The new way over: the junction, both ends of the path and the south curb.
static func _willard_way() -> Array:
	return [WILLARD_JOIN,CROSSINGS[0][1],CROSSINGS[0][2],_willard(22.62,2.9)].map(func(p: Vector2): return [p.x,p.y])

# Carry the surveyed trail over the new bridge. Works on the parsed copy of
# world.json, before anything reads it, and leaves a rerouted copy alone.
# All three trails still meet end to end, now at the upstream curb: races
# and long rides follow the trail from line end to line end.
static func reroute(w: Dictionary):
	var deck: Array = []
	var north: Array = []
	var park: Array = []
	for line: Array in w.get("trail",[]):
		if line.size() < 4: continue
		if _is_at(line[0],OLD_LANDINGS[0]) and _is_at(line[1],OLD_LANDINGS[1]) and _is_at(line[3],WILLARD_PARK): deck = line
		elif _is_at(line[-1],OLD_LANDINGS[0]):
			if _is_at(line[-2],WILLARD_JOIN): north = line
			else: park = line
	if deck and north and park:
		deck.assign(_willard_way() + deck.slice(3))
		north.pop_back()
		park.append([WILLARD_JOIN.x,WILLARD_JOIN.y])
	# The city's sidewalk line down the middle of the old wooden deck.
	var walks: Array = w.get("sidewalks",[])
	for i in range(walks.size()-1,-1,-1):
		var walk: Array = walks[i]
		if walk.size() == 4 and _is_at(walk[1],OLD_LANDINGS[0]) and _is_at(walk[2],Vector2(-1395.6,-999.9)): walks.remove_at(i)

# The guidance graph (story_routes.json) has its own copy of that line. Its
# three points on the old deck move to the new path, joined at the junction.
static func reroute_guide(data: Dictionary):
	var points: Array = data.points
	var bank := -1
	var join := -1
	for i in points.size():
		if points[i][0] < -1387. or points[i][0] > -1379.: continue
		if _is_at(points[i],OLD_LANDINGS[0]): bank = i
		elif _is_at(points[i],WILLARD_JOIN): join = i
	if bank < 0 or join < 0 or bank+4 >= points.size(): return
	if not _is_at(points[bank+2],OLD_LANDINGS[1]) or not _is_at(points[bank+4],WILLARD_PARK): return
	var way := _willard_way()
	for i in 3: points[bank+1+i] = way[i+1]
	for edge: Array in data.edges:
		if int(edge[0]) == bank and int(edge[1]) == bank+1: edge[0] = join

static func _is_at(raw: Array, p: Vector2) -> bool:
	return Vector2(raw[0],raw[1]).distance_squared_to(p) < .01

static func near_street(p: Vector2) -> bool:
	return p.distance_squared_to(WILLARD_A) < 26.*26. or p.distance_squared_to(HUDSON_A) < 26.*26.

# The decorative bank ribbon sits higher than asphalt at level abutments.
# Feather it under the slab before the outer edges of the walks.
static func bank_drop(p: Vector2) -> float:
	var west := p.distance_squared_to(WILLARD_A) < 26.*26.
	var a := WILLARD_A if west else HUDSON_A
	var b := WILLARD_B if west else HUDSON_B
	if west: p -= _over_path(p)
	var offset := p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))
	return .35 * (1. - smoothstep(6., 10., offset))

static func is_willard_bridge(pts: PackedVector2Array) -> bool:
	if pts.size() < 2: return false
	return (pts[0].is_equal_approx(WILLARD_A) and pts[-1].is_equal_approx(WILLARD_B)) \
		or (pts[0].is_equal_approx(WILLARD_B) and pts[-1].is_equal_approx(WILLARD_A))

static func road_profile(street: String, pts: PackedVector2Array) -> Dictionary:
	if street == "Willard Street":
		if pts[0].is_equal_approx(WILLARD_A) and pts[-1].is_equal_approx(WILLARD_B):
			# The trail's median and fence guard the upstream edge.
			return {"hw":3., "y":[WILLARD_Y, WILLARD_Y], "walk_m":0., "thick":.55}
		# A few cm of rounding in the imported line open triangular cracks
		# where the square ends of the adjoining asphalt and slab meet.
		var heading := WILLARD_A.direction_to(WILLARD_B)
		if pts[0].is_equal_approx(WILLARD_B): pts[1] = WILLARD_B + heading*pts[1].distance_to(WILLARD_B)
		if pts[-1].is_equal_approx(WILLARD_A): pts[-2] = WILLARD_A - heading*pts[-2].distance_to(WILLARD_A)
		return NO_PROFILE
	if street != "South Hudson Street": return NO_PROFILE
	var seam := Vector2(-821.3, -485.7)
	var joint := Vector2(-827.4, -474.5)
	if pts.size() >= 3 and pts[-1].is_equal_approx(seam) and pts[-2].is_equal_approx(HUDSON_A):
		pts.remove_at(pts.size() - 1)
		pts[-2] = HUDSON_A + HUDSON_B.direction_to(HUDSON_A)*pts[-2].distance_to(HUDSON_A)
	elif pts[0].is_equal_approx(joint) and pts[-1].is_equal_approx(HUDSON_B):
		pts.clear()
	elif pts.size() == 2 and pts[0].is_equal_approx(seam) and pts[-1].is_equal_approx(joint):
		pts[0] = HUDSON_A
		pts[1] = HUDSON_B
		return {"hw":4., "y":[HUDSON_Y, HUDSON_Y], "walk_m":HUDSON_WALK, "thick":.55}
	elif pts.size() >= 2 and pts[0].is_equal_approx(HUDSON_B):
		pts[1] = HUDSON_B + HUDSON_A.direction_to(HUDSON_B)*pts[1].distance_to(HUDSON_B)
	return NO_PROFILE

# HeightMapShape3D and Terrain3D split a square on opposite diagonals.
# On a few approach cells the alternate split drops the last metre of
# asphalt into the bank. Support that short strip at pavement level on
# both backends, keeping the channel and the visible parapets unchanged.
static func support_approaches(world, pts: PackedVector2Array, profile: Dictionary):
	var west := pts[0].is_equal_approx(WILLARD_A)
	if west: _support_bank_trail(world)
	var heading := pts[0].direction_to(pts[1])
	var basis := Basis.looking_at(Vector3(heading.x,0.,heading.y),Vector3.UP)
	for i in 2:
		if i == 0 and not west: continue
		var apron := 1.65 if i == 0 else .8
		var center := pts[i] + heading * apron * (-.5 if i == 0 else .5)
		var slab := BoxShape3D.new()
		slab.size = Vector3((profile.hw+profile.walk_m)*2.,.2,apron+.04)
		var top: float = profile.y[i]+world.Y.roads-.015
		world._collide(slab,Transform3D(basis,Vector3(center.x,top-.1,center.y)))

# The river-facing half of SRT29 shares cells with the inlet. On the
# HeightMapShape3D diagonal these dip beneath the pavement. Follow the
# surveyed trail at the native grade, just below the riding surface.
static func _support_bank_trail(world):
	var heading := BANK_TRAIL_A.direction_to(BANK_TRAIL_B)
	var anchor := Vector3(BANK_TRAIL_B.x,0.,BANK_TRAIL_B.y)
	var strip := PackedVector3Array()
	for i in range(-36,15):
		for across: float in [0.,2.15]:
			var p := BANK_TRAIL_B + heading*i - heading.orthogonal()*across
			strip.append(Vector3(p.x,world.terrain.height(p.x,p.y)-.035,p.y)-anchor)
	var faces := PackedVector3Array()
	for i in range(0,strip.size()-2,2):
		for j in [0,2,3,0,3,1]: faces.append(strip[i+j])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	world._collide(shape,Transform3D(Basis.IDENTITY,anchor))

# Recover the same channel after path and rail grading, before the height
# raster goes to Terrain3D or the streamed terrain. The centre and tangent
# are from the two world.json Reedy segments. Keep the 4 m grid vertices
# supporting each approach level across the street, then cut only between
# the banks and feather back into the adjoining channel.
static func grade(terrain: Node):
	if not terrain.img: return
	_channel(terrain, CROSSINGS[0][0], WILLARD_FLOW.normalized(),
		WILLARD_A, WILLARD_B, WILLARD_Y, 3., Vector2(-21., 15.), 6.4, 7.8)
	_channel(terrain, CROSSINGS[1][0], EAST_FLOW.normalized(),
		HUDSON_A, HUDSON_B, HUDSON_Y, 4. + HUDSON_WALK, Vector2(-5., 29.), 5.6, 8.1)

static func _channel(terrain: Node, centre: Vector2, flow: Vector2, a: Vector2, b: Vector2,
		level: float, half_width: float, reach: Vector2, bed: float, crest: float):
	var img: Image = terrain.img
	var px: float = terrain.px
	var axis := a.direction_to(b)
	var west := a == WILLARD_A
	var length := a.distance_to(b)
	var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(24. if west else 28.)
	var upstream := WILLARD_BEND.direction_to(WILLARD_UPSTREAM)
	if west: bounds = bounds.expand(WILLARD_BEND + upstream*INLET_LENGTH - Vector2(8.,8.))
	var lo := Vector2i(((bounds.position-terrain.origin)/px).floor())
	var hi := Vector2i(((bounds.end-terrain.origin)/px).ceil())
	for j in range(maxi(0,lo.y), mini(hi.y + 1,img.get_height())):
		for i in range(maxi(0,lo.x), mini(hi.x + 1,img.get_width())):
			var p: Vector2 = terrain.origin + Vector2(i,j) * px
			var old := img.get_pixel(i,j).r
			var q := p - _over_path(p) if west else p
			var shoulder := q.distance_to(Geometry2D.get_closest_point_to_segment(q,a,b)) - half_width
			var y := lerpf(level, old, smoothstep(2., 6.5, shoulder))
			# Continue the measured road grades through each approach. A
			# flat circular pad made a steep lip on Hudson and exposed turf
			# through the asphalt on the coarser streamed terrain.
			var u := (p-a).dot(axis)
			var rise := maxf(-u, u-length) if west else -u
			var from_road := absf((q-a).cross(axis))
			var weight := smoothstep(-8.,-3.,rise) * (1.-smoothstep(12. if west else 17.,23.,rise))
			weight *= 1. - smoothstep(6.5 if west else 7., 10., from_road)
			y = lerpf(y,level + rise*(.012 if west else .055),weight)
			# Grade Hudson's south approach from the level abutment across the
			# south-bank trail and smoothly up onto the hillside (< 8% grade,
			# keeping the crossing trail's cross-slope below 4%).
			if not west:
				var south := u - length
				if south > -2.:
					var sr := maxf(0., south)
					var s_target := level + .062 * (sr * sr / 10. if sr < 5. else sr - 2.5)
					if south > 14.: s_target = minf(s_target, old)
					var s_weight := smoothstep(-2., 0., south) * (1. - smoothstep(20., 26., south))
					s_weight *= 1. - smoothstep(7., 10., from_road)
					y = lerpf(y, s_target, s_weight)
			# Hold the inside of the sharp Hagins turn at the dry-bank
			# elevation, including where the 8 m grid spans the corner.
			if not west:
				y = lerpf(4.55,y,smoothstep(2.5,7.,p.distance_to(CROSSINGS[1][2])))
			var station := (p-centre).dot(flow)
			var lateral := flow.cross(p-centre)
			var across := absf(lateral)
			# Willard bends back toward the SRT. End the straight cut
			# sooner there and let the curved inlet below carry the bed.
			var blend := smoothstep(-5. if west else -9.,0.,station-reach.x)
			blend *= smoothstep(-9.,0.,reach.y-station)
			# The trail parallels the south bank just beyond Hudson. Taper
			# this side of the cut before reaching its outer support pixels.
			if not west:
				blend *= 1. - smoothstep(19.,23.,station)*smoothstep(4.8,5.6,lateral)
			# Leave a full triangle under each end of the carriageway.
			var at_end := shoulder < 0. and minf(u, length-u) < 3.2
			if not at_end and across < crest and blend > 0.:
				var bottom := 1.5
				# Under Hudson the alternate grid diagonal connects the
				# south abutment to midstream. Deepen its submerged end
				# while leaving the street and the parallel path supported.
				if not west and lateral > 0. and across < 3. and from_road < 3.:
					bottom -= .4
				var cut := lerpf(bottom, y, smoothstep(bed, crest, across))
				y = minf(y, lerpf(y, cut, blend))
			# Follow the inbound bend in the same Willard reach. SRT
			# grading on the north bank otherwise raises the water into a
			# wall visible through the bridge. Stay clear of the trail bed.
			if west and station < -18.:
				var inlet := Geometry2D.get_closest_point_to_segment(p,WILLARD_BEND,WILLARD_INLET)
				y = lerpf(minf(y,1.5),y,smoothstep(3.5,5.5,p.distance_to(inlet)))
				y = _inlet_height(p,upstream,y)
			if y != old: img.set_pixel(i,j,Color(y,0.,0.))

# On river 0's preceding segment the county channel runs alongside SRT29.
# Restore a roughly two-metre-deep centre and join each bank separately.
static func _inlet_height(p: Vector2, upstream: Vector2, y: float) -> float:
	var along := (p-WILLARD_BEND).dot(upstream)
	var side := (p-WILLARD_BEND).cross(upstream)
	if along <= 0. or along >= INLET_LENGTH or side <= -6. or side >= 8.: return y
	if side > 0.:
		# The low southwest bank has to meet the surface before the
		# 7 m edge of the water mesh, including on the 8 m render grid.
		var bank := lerpf(-.4,2.6,smoothstep(.25,5.,side))
		return lerpf(bank,y,smoothstep(INLET_LENGTH-4.,INLET_LENGTH,along))
	# Only lower the high bank. Keep the vertices carrying the trail.
	var trail := Geometry2D.get_closest_point_to_segment(p,BANK_TRAIL_A,BANK_TRAIL_B)
	var weight := smoothstep(4.8,5.4,p.distance_to(trail)) * (1.-smoothstep(4.25,6.,-side))
	weight *= 1.-smoothstep(INLET_LENGTH-6.,INLET_LENGTH,along)
	var bed := lerpf(-.4,1.5,smoothstep(2.,5.,-side))
	return lerpf(y,minf(y,bed),weight)

# The SC aerial and riverwalk view show a fan of riprap immediately
# upstream of the Hagins southwest landing. Seat it on the visible slope,
# including the coarser streamed grid, in the existing river-stone batch.
static func banks(terrain, groups: Dictionary, small: bool):
	var rng := RandomNumberGenerator.new()
	rng.seed = 963245885
	var flow := EAST_FLOW.normalized()
	var out := -flow.orthogonal()
	var slope_axis := Vector3(out.y, 0., -out.x)
	for band in 4:
		for i in 9:
			if (band == 3 and i < 3) or (band == 0 and i > 6): continue
			var station := -9.55 + i*.81 + rng.randf_range(-.24,.24)
			var across := 5.15 + band*.91 + rng.randf_range(-.28,.28)
			var p: Vector2 = CROSSINGS[1][0] + flow*station + out*across
			var y := Grounds._display_height(terrain,p)
			var size := rng.randf_range(.79,1.34)
			var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(size,size*.76,size))
			var slope := atan2(Grounds._display_height(terrain,p+out*.35) - Grounds._display_height(terrain,p-out*.35),.7)
			if y < 1.55 or (small and (band+i)%3 == 0): continue
			groups.river_stone.append(Transform3D(basis.rotated(slope_axis,-slope),Vector3(p.x,y,p.y)))
	# Willard is upstream of the planted Commons reach. Continue the
	# low river vegetation in patches, leaving both road edges clear.
	flow = WILLARD_FLOW.normalized()
	for side: float in [-1.,1.]:
		var patches := [-17.5,-15.,-12.6,4.7,7.3,10.,14.6]
		for i in patches.size():
			var s: float = patches[i]
			var at: Vector2 = CROSSINGS[0][0] + flow*(s+rng.randf_range(-.65,.65))
			var p := at + flow.orthogonal()*side*rng.randf_range(6.1,7.1)
			var y := Grounds._display_height(terrain,p)
			var size := rng.randf_range(.67,.99)
			var rotation := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size)
			if y > 1.75 and (not small or i%2 == 0):
				groups.winterberry.append(Transform3D(rotation,Vector3(p.x,y,p.y)))
			p += flow*1.1
			y = Grounds._display_height(terrain,p)
			if y > 1.85 and not small:
				groups.switchgrass.append(Transform3D(rotation,Vector3(p.x,y,p.y)))

static func specification(at: Vector2) -> Array:
	for spec: Array in CROSSINGS:
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at,spec[1],spec[2])) < 5.0: return spec
	return []

static func recipe(spec: Array, trails: Array, terrain: Node) -> Dictionary:
	if spec == CROSSINGS[0]: return _willard_recipe(terrain)
	var a: Vector2=spec[1];var b: Vector2=spec[2]
	var ya: float=terrain.height(a.x,a.y)+.2
	var yb: float=terrain.height(b.x,b.y)+.2
	var ramps: Array=[]
	for end_index in 2:
		var end: Vector2=a if end_index==0 else b
		var inward: Vector2=(b-a).normalized() if end_index==0 else (a-b).normalized()
		var edge_y: float=ya if end_index==0 else yb
		for raw: Array in trails:
			for i in raw.size():
				var vertex:=Vector2(raw[i][0],raw[i][1])
				if vertex.distance_to(end)>.08: continue
				for walk: int in [-1,1]:
					var next:=i+walk
					if next<0 or next>=raw.size(): continue
					var first:=Vector2(raw[next][0],raw[next][1])
					if (first-end).normalized().dot(inward)>.85: continue
					var points: Array[Vector3]=[Vector3(end.x,edge_y,end.y)]
					var walked:=0.0
					var previous:=end
					while next>=0 and next<raw.size() and walked<APPROACH:
						var target:=Vector2(raw[next][0],raw[next][1])
						var length:=previous.distance_to(target)
						if length>.001:
							var keep:=minf(length,APPROACH-walked)
							var count:=maxi(1,ceili(keep/.5))
							for step in range(1,count+1):
								var distance:=keep*float(step)/count
								var p:=previous.lerp(target,distance/length)
								# The shallow paved approach meets the physical terrain,
								# rather than ending at the trail's cosmetic 20 cm lift.
								var ground: float=terrain.height(p.x,p.y)+.025
								var blend:=smoothstep(0.,APPROACH,walked+distance)
								var height:=maxf(ground,lerpf(edge_y,ground,blend))
								points.append(Vector3(p.x,height,p.y))
							walked+=keep
						previous=target;next+=walk
					if points.size()>1:
						ramps.append(points)
	var rec := {"a":a, "b":b, "ya":ya, "yb":yb, "ramps":ramps, "quads":[], "bounds":Rect2(a,b-a).abs()}
	_paving(rec,terrain)
	return rec

static func floor_y(records: Array, at: Vector2) -> float:
	var best := NAN
	for rec: Dictionary in records:
		if not rec.bounds.has_point(at): continue
		var high := Vector3(at.x,rec.ya+APPROACH,at.y)
		var low := high - Vector3.UP*APPROACH*2.
		# Use exactly the same diagonal as the deck and ride collider.
		# Projecting onto each centreline separately misses the outsides
		# of turns and can leave sub-millimetre gaps at grade stations.
		for quad: Dictionary in rec.quads:
			if not quad.bounds.has_point(at): continue
			var v: PackedVector3Array = quad.points
			var hit = Geometry3D.segment_intersects_triangle(high,low,v[0],v[3],v[1])
			if hit == null: hit = Geometry3D.segment_intersects_triangle(high,low,v[0],v[2],v[3])
			if hit != null: best = hit.y if is_nan(best) else maxf(best,hit.y)
	return best

static func near(records: Array, a: Vector2,b: Vector2) -> bool:
	for rec: Dictionary in records:
		if Geometry2D.get_closest_point_to_segment(rec.bounds.get_center(),a,b).distance_to(rec.bounds.get_center())<45: return true
	return false

static func _beam(st: SurfaceTool,body: StaticBody3D,a: Vector3,b: Vector3,width: float,depth: float,solid:=true):
	var mesh:=BoxMesh.new();mesh.size=Vector3(width,depth,a.distance_to(b))
	var direction: Vector3=(b-a).normalized()
	var xf:=Transform3D(Basis.looking_at(direction,Vector3.FORWARD if absf(direction.y)>.95 else Vector3.UP),(a+b)*.5)
	st.append_from(mesh,0,xf)
	if solid:
		var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=mesh.size
		shape.transform=xf;body.add_child(shape)

# Use mitres only at the actual bends. Interpolate them over the
# half-metre grade samples, or the inside edge folds back over itself.
static func _edges(path: Array) -> Array[Vector3]:
	var axis: Vector3 = ((path[1]-path[0])*Vector3(1,0,1)).normalized()
	var first := Vector3(axis.z,0,-axis.x)*HALF_WIDTH
	var edges: Array[Vector3] = [first]
	var start := 0
	for i in range(1,path.size()):
		var last := i == path.size()-1
		var after: Vector3 = axis if last else ((path[i+1]-path[i])*Vector3(1,0,1)).normalized()
		if not last and axis.dot(after) > .99999: continue
		var middle := (axis + after).normalized()
		var end := Vector3(middle.z,0,-middle.x)*HALF_WIDTH/maxf(.5,middle.dot(axis))
		for j in range(start+1,i+1):
			edges.append(first.lerp(end,float(j-start)/(i-start)))
		axis = after
		first = end
		start = i
	return edges

static func _paving(rec: Dictionary, terrain: Node):
	var a := Vector3(rec.a.x,rec.ya,rec.a.y)
	var b := Vector3(rec.b.x,rec.yb,rec.b.y)
	var tangent := a.direction_to(b)
	# The mapped abutments are inside the two path junctions. Terminate
	# the planks squarely there and continue the paving round the bends.
	# Both surfaces contribute to the same continuous ride collider.
	var start := a + tangent * MOUTH
	var finish := b - tangent * MOUTH
	var paths: Array=[[start,finish],[a,start],[finish,b]]
	# Each b end has one turning path. Share its corner with the landing
	# so the outside of the elbow has no triangular hole.
	for ramp: Array in rec.ramps:
		if ramp[0].is_equal_approx(b): paths[2].append_array(ramp.slice(1))
		else: paths.append(ramp)
	for index in paths.size():
		var path: Array=paths[index]
		# The Hagins landing, the turn north and the connection to
		# Hudson are concrete. Keep the main SRT's asphalt on the west.
		var poured: bool = index > 0 and (index < 3 or path[-1].x > a.x)
		var edges := _edges(path)
		var left: Array[Vector3]=[];var right: Array[Vector3]=[]
		for i in path.size():
			# A little overlap closes imported-coordinate rounding at the
			# branch and the draped trail. Keep both plank joints square.
			var center: Vector3=path[i]
			if i==0 and (index==1 or index>=3): center-=center.direction_to(path[1])*.025
			if i==path.size()-1 and index>=2: center-=center.direction_to(path[i-1])*.025
			var l := center - edges[i]
			var r := center + edges[i]
			# The arms meet rising ground at the sides. Keep the thin
			# paving above the actual render grid.
			if index >= 2 and i > 0:
				l.y = maxf(l.y,Grounds._display_height(terrain,Vector2(l.x,l.z))+.02)
				r.y = maxf(r.y,Grounds._display_height(terrain,Vector2(r.x,r.z))+.02)
			left.append(l)
			right.append(r)
		var distance := 0.
		for i in path.size()-1:
			var length: float = path[i].distance_to(path[i+1])
			var v := PackedVector3Array([left[i],left[i+1],right[i],right[i+1]])
			var bounds := Rect2(Vector2(v[0].x,v[0].z),Vector2.ZERO)
			for point: Vector3 in v: bounds = bounds.expand(Vector2(point.x,point.z))
			bounds = bounds.grow(.001)
			rec.quads.append({"points":v,"bounds":bounds,"u":Vector2(distance,distance+length),
				"deck":index==0,"poured":poured})
			rec.bounds = rec.bounds.merge(bounds)
			distance += length

static func build(rec: Dictionary,label: String, paving: Material = null) -> Node3D:
	if rec.has("lane"): return _build_willard(rec,label,paving)
	var node:=Node3D.new();node.name=label
	var timber:=ShaderMaterial.new();timber.shader=load("res://world/bridge_timber.gdshader")
	var steel:=StandardMaterial3D.new();steel.albedo_color=Color("70462f");steel.roughness=.8
	var a:=Vector3(rec.a.x,rec.ya,rec.a.y);var b:=Vector3(rec.b.x,rec.yb,rec.b.y)
	var tangent: Vector3=(b-a).normalized();var side:=Vector3(tangent.z,0,-tangent.x).normalized()
	var deck:=SurfaceTool.new();deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ramps:=SurfaceTool.new();ramps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var concrete:=SurfaceTool.new();concrete.begin(Mesh.PRIMITIVE_TRIANGLES)
	for quad: Dictionary in rec.quads:
		var st := deck if quad.deck else (concrete if quad.poured else ramps)
		for corner: int in [0,3,1,0,2,3]:
			var p: Vector3 = quad.points[corner]
			var along: float = quad.u[corner & 1]
			if quad.deck:
				st.set_uv(Vector2((p-a).dot(side),(p-a).dot(tangent)))
			elif quad.poured:
				st.set_color(Color("c7c2b6"))
				st.set_uv(Vector2(along,-HALF_WIDTH if corner<2 else HALF_WIDTH))
				st.set_uv2(Vector2(2.,0.))  # park_grounds brushed concrete
			else:
				st.set_uv(Vector2(along,0. if corner<2 else 1.))
				st.set_uv2(Vector2(0.,HALF_WIDTH*2.))
			st.add_vertex(p)
	deck.set_material(timber)
	deck.generate_normals()
	var mesh := deck.commit()
	ramps.set_material(paving)
	ramps.generate_normals()
	ramps.commit(mesh)
	concrete.set_material(Grounds.Plaza.paint())
	concrete.generate_normals()
	concrete.commit(mesh)
	var top:=MeshInstance3D.new();top.name="TimberDeckAndLandings";top.mesh=mesh;node.add_child(top)
	var body:=StaticBody3D.new();body.name="SupportedTrailDeck"
	var shape:=CollisionShape3D.new();shape.shape=mesh.create_trimesh_shape();shape.shape.backface_collision=true
	body.add_child(shape);node.add_child(body)
	# Low, readable brown trusses keep the river crossing recognizable. All
	# posts and diagonals stop before the branching paths at either bank.
	var truss:=SurfaceTool.new();truss.begin(Mesh.PRIMITIVE_TRIANGLES)
	var guards:=StaticBody3D.new();guards.name="TrussGuards";node.add_child(guards)
	# The open channel exposes the deck edge and soffit. Keep the top
	# and its single, continuous ride collider exactly coincident.
	var frame_end := b - tangent*MOUTH
	_beam(truss,guards,a-Vector3.UP*.16,frame_end-Vector3.UP*.16,HALF_WIDTH*2.,.28,false)
	var length:=a.distance_to(b);var count:=maxi(1,ceili((length-MOUTH*2)/3.0))
	for sign_value: float in [-1.0,1.0]:
		for i in count:
			var d0:=lerpf(MOUTH,length-MOUTH,float(i)/count)
			var d1:=lerpf(MOUTH,length-MOUTH,float(i+1)/count)
			var p:=a+tangent*d0+side*HALF_WIDTH*sign_value
			var q:=a+tangent*d1+side*HALF_WIDTH*sign_value
			_beam(truss,guards,p-Vector3.UP*.16,p+Vector3.UP*1.25,.16,.16)
			_beam(truss,guards,p+Vector3.UP*1.2,q+Vector3.UP*1.2,.14,.14)
			_beam(truss,guards,p+Vector3.UP*.06,q+Vector3.UP*.06,.14,.23)
			_beam(truss,guards,p+Vector3.UP*(.2 if i%2==0 else 1.2),q+Vector3.UP*(1.2 if i%2==0 else .2),.1,.1,false)
			# The Hagins Family Bridge has narrow horizontal rails inside
			# the diagonals, visible from both the path and the Reedy.
			for height: float in [.38,.57,.76,.95]:
				_beam(truss,guards,p+Vector3.UP*height,q+Vector3.UP*height,.055,.055,false)
			if i==count-1: _beam(truss,guards,q-Vector3.UP*.16,q+Vector3.UP*1.25,.16,.16)
	var frame:=MeshInstance3D.new();frame.name="BrownRiverTruss";frame.mesh=truss.commit();frame.material_override=steel;node.add_child(frame)
	# Keep the landmark/reverb node at its real crossing, while all authored
	# vertices and shapes retain the exact world coordinates used by ground_y.
	var origin: Vector3=(a+b)*.5
	node.position=origin
	for child: Node3D in node.get_children(): child.position-=origin
	return node

# One floor for the path and both landings. The landings lie on the graded
# banks, level with the crossing paint, and thin out to the ground where they
# meet the carriageway and the trail so a wheel never finds a lip.
static func _willard_recipe(terrain: Node) -> Dictionary:
	var a: Vector2 = CROSSINGS[0][1]
	var b: Vector2 = CROSSINGS[0][2]
	var length := a.distance_to(b)
	var y := WILLARD_Y + PATH_LIFT
	var rec := {"a":a, "b":b, "ya":y, "yb":y, "lane":true, "quads":[], "bounds":Rect2(a,b-a).abs()}
	var north := WILLARD_JOIN + WILLARD_JOIN.direction_to(WILLARD_NORTH)*4.9
	var south := _willard(22.62,2.9)
	rec.ramps = [
		[a,WILLARD_JOIN,north],
		[WILLARD_JOIN,_willard(-3.2,2.5)],
		[b,south,_willard(22.62,2.5)]].map(func(path): return path.map(func(p): return Vector3(p.x,_landing_y(terrain,p),p.y)))
	var lane := PackedVector3Array()
	# A slight overlap closes the hairline between the lane and the landings.
	for q: Vector2 in [_willard(-.025,PATH_OUT),_willard(length+.025,PATH_OUT),_willard(-.025,PATH_IN),_willard(length+.025,PATH_IN)]:
		lane.append(Vector3(q.x,y,q.y))
	_quad(rec,lane,true)
	# Stations and offsets round each landing. The north one opens up the
	# trail so riders can sweep off it in either direction.
	_landing(rec,terrain,PackedVector2Array([Vector2(-5.6,2.3),Vector2(-1.1,2.3),Vector2(0.,PATH_IN),Vector2(0.,PATH_OUT),Vector2(.1,9.3),Vector2(-4.35,10.2)]))
	_landing(rec,terrain,PackedVector2Array([Vector2(length,PATH_IN),Vector2(20.55,2.3),Vector2(24.7,2.3),Vector2(24.7,5.2),Vector2(23.3,6.9),Vector2(length,PATH_OUT)]))
	var ground := func(station: float, offset: float) -> Vector3:
		var p := _willard(station,offset)
		return Vector3(p.x,maxf(terrain.height(p.x,p.y),Grounds._display_height(terrain,p)),p.y)
	# Fences carry on from the walls along the banks, clear of both trails.
	rec.fences = [
		[ground.call(-.3,6.5),ground.call(.35,9.5)],
		[ground.call(length+.3,6.5),ground.call(length+1.7,7.5)],
		[ground.call(-.1,-3.2),ground.call(-.9,-5.2),ground.call(-1.9,-9.)],
		[ground.call(length+.1,-3.2),ground.call(length-.3,-5.2),ground.call(length-.3,-9.)]]
	var south_way := WILLARD_A.direction_to(WILLARD_B)
	rec.signs = [
		[ground.call(-6.4,3.9),south_way],[ground.call(length+.4,7.1),south_way],
		[ground.call(length+5.4,-3.9),-south_way],[ground.call(-.5,-3.75),-south_way]]
	rec.crossings = [
		{"y":WILLARD_Y+.11,"stations":Vector2(-5.35,-1.45),"from":3.3,"way":-1.},
		{"y":WILLARD_Y+.11,"stations":Vector2(20.67,24.57),"from":3.3,"way":-1.}]
	return rec

static func _landing_y(terrain: Node, p: Vector2) -> float:
	var axis := WILLARD_A.direction_to(WILLARD_B)
	var station := (p-WILLARD_A).dot(axis)
	var offset := axis.cross(p-WILLARD_A)
	var beyond := maxf(-station,station-WILLARD_A.distance_to(WILLARD_B))
	var edge := minf((offset-2.3)/1.3,(9.7-offset)/1.4)
	var ground: float = maxf(terrain.height(p.x,p.y),Grounds._display_height(terrain,p))
	var y := ground + lerpf(.025,PATH_LIFT,smoothstep(0.,1.,edge))
	return lerpf(WILLARD_Y+PATH_LIFT,y,smoothstep(0.,1.,beyond))

static func _quad(rec: Dictionary, points: PackedVector3Array, deck: bool):
	var bounds := Rect2(Vector2(points[0].x,points[0].z),Vector2.ZERO)
	for p: Vector3 in points: bounds = bounds.expand(Vector2(p.x,p.z))
	bounds = bounds.grow(.001)
	rec.quads.append({"points":points,"bounds":bounds,"deck":deck})
	rec.bounds = rec.bounds.merge(bounds)

static func _landing(rec: Dictionary, terrain: Node, outline: PackedVector2Array):
	var box := Rect2(outline[0],Vector2.ZERO)
	for p: Vector2 in outline: box = box.expand(p)
	for i in range(floori(box.position.x),ceili(box.end.x)):
		for j in range(floori(box.position.y),ceili(box.end.y)):
			var cell := PackedVector2Array([Vector2(i,j),Vector2(i+1,j),Vector2(i+1,j+1),Vector2(i,j+1)])
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(outline,cell):
				var top := PackedVector3Array()
				for q: Vector2 in piece:
					var p := _willard(q.x,q.y)
					top.append(Vector3(p.x,_landing_y(terrain,p),p.y))
				# floor_y splits each patch into (0,3,1) and (0,2,3).
				for k in range(1,top.size()-1):
					_quad(rec,PackedVector3Array([top[0],top[k+1],top[0],top[k]]),false)

static func _strip(st: SurfaceTool, y: float, stations: Vector2, offsets: Vector2, color: Color):
	st.set_color(color)
	st.set_normal(Vector3.UP)
	var c := []
	for q: Vector2 in [Vector2(stations.x,offsets.x),Vector2(stations.y,offsets.x),Vector2(stations.y,offsets.y),Vector2(stations.x,offsets.y)]:
		var p := _willard(q.x,q.y)
		# The street climbs gently away from the bridge on both banks.
		var beyond := maxf(0.,maxf(-q.x,q.x-WILLARD_A.distance_to(WILLARD_B)))
		c.append(Vector3(p.x,y+beyond*.012,p.y))
	for k: int in [0,1,2,0,2,3]: st.add_vertex(c[k])

static func _build_willard(rec: Dictionary, label: String, paving: Material) -> Node3D:
	var node := Node3D.new()
	node.name = label
	var length: float = rec.a.distance_to(rec.b)
	var y: float = rec.ya
	var axis := WILLARD_A.direction_to(WILLARD_B)
	var at := func(station: float, offset: float, height: float) -> Vector3:
		var p := _willard(station,offset)
		return Vector3(p.x,height,p.y)
	# The asphalt lane and the concrete landings. The mesh is the ride collider too.
	var lane := SurfaceTool.new(); lane.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pads := SurfaceTool.new(); pads.begin(Mesh.PRIMITIVE_TRIANGLES)
	for quad: Dictionary in rec.quads:
		# The landings are triangles: their second half has no area.
		for corner: int in ([0,3,1,0,2,3] if quad.deck else [0,3,1]):
			var p: Vector3 = quad.points[corner]
			if quad.deck:
				lane.set_uv(Vector2(length*(corner & 1),.16 if corner < 2 else .84))  # plain asphalt, no shoulders
				lane.set_uv2(Vector2(0.,(PATH_OUT-PATH_IN)/.68))
				lane.add_vertex(p)
			else:
				pads.set_color(Color("c7c2b6"))
				var from_a := Vector2(p.x,p.z)-WILLARD_A
				pads.set_uv(Vector2(from_a.dot(axis),axis.cross(from_a)))
				pads.set_uv2(Vector2(2.,0.))
				pads.add_vertex(p)
	lane.set_material(paving)
	lane.generate_normals()
	var mesh := lane.commit()
	pads.set_material(Grounds.Plaza.paint())
	pads.generate_normals()
	pads.commit(mesh)
	var top := MeshInstance3D.new(); top.name = "ProtectedPathAndLandings"; top.mesh = mesh; node.add_child(top)
	var body := StaticBody3D.new(); body.name = "SupportedTrailDeck"; node.add_child(body)
	var shape := CollisionShape3D.new(); shape.shape = mesh.create_trimesh_shape(); shape.shape.backface_collision = true
	body.add_child(shape)
	# Slab, curbed median and the upstream parapet.
	var guards := StaticBody3D.new(); guards.name = "PathGuards"; node.add_child(guards)
	var cast := SurfaceTool.new(); cast.begin(Mesh.PRIMITIVE_TRIANGLES)
	_beam(cast,guards,at.call(0.,4.8,y-.29),at.call(length,4.8,y-.29),SLAB_OUT-3.,.55,false)
	_beam(cast,guards,at.call(.45,3.3,y+.02),at.call(length-.45,3.3,y+.02),.56,.28,false)
	var edge := (PATH_OUT+SLAB_OUT)*.5
	_beam(cast,guards,at.call(-.3,edge,y+.33),at.call(length+.3,edge,y+.33),SLAB_OUT-PATH_OUT,1.48)
	var concrete := StandardMaterial3D.new(); concrete.albedo_color = Color("c4c1b8"); concrete.roughness = .92
	var masonry := MeshInstance3D.new(); masonry.name = "MedianAndParapet"; masonry.mesh = cast.commit(); masonry.material_override = concrete; node.add_child(masonry)
	# Black picket fence down the median and round the ends of the walls.
	var iron := SurfaceTool.new(); iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fence(iron,guards,at.call(.6,3.3,y+.15),at.call(length-.6,3.3,y+.15),.42)
	for run: Array in rec.fences:
		for i in run.size()-1: _fence(iron,guards,run[i],run[i+1],.08)
	var black := StandardMaterial3D.new(); black.albedo_color = Color("191b1c"); black.roughness = .55; black.metallic = .3
	var fence := MeshInstance3D.new(); fence.name = "BlackPicketFence"; fence.mesh = iron.commit(); fence.material_override = black; node.add_child(fence)
	node.add_child(_markings(rec))
	for sign_at: Array in rec.signs: node.add_child(_stop(sign_at[0],sign_at[1]))
	var origin := at.call(length*.5,(PATH_IN+PATH_OUT)*.5,y) as Vector3
	node.position = origin
	for child: Node3D in node.get_children(): child.position -= origin
	return node

static func _fence(st: SurfaceTool, body: StaticBody3D, a: Vector3, b: Vector3, thick: float):
	var length := a.distance_to(b)
	for height: float in [.12,1.02]: _beam(st,body,a+Vector3.UP*height,b+Vector3.UP*height,.05,.05,false)
	var posts := maxi(1,ceili(length/2.4))
	for i in posts+1:
		var p := a.lerp(b,float(i)/posts)
		_beam(st,body,p-Vector3.UP*.15,p+Vector3.UP*1.1,.075,.075,false)
	var pickets := maxi(1,ceili(length/.2))
	for i in range(1,pickets):
		var p := a.lerp(b,float(i)/pickets)
		_beam(st,body,p+Vector3.UP*.12,p+Vector3.UP*1.02,.022,.022,false)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(thick,1.5,length)
	shape.transform = Transform3D(Basis.looking_at(a.direction_to(b),Vector3.UP),(a+b)*.5+Vector3.UP*.4)
	body.add_child(shape)

# Fresh paint: green blocks between the crossings' white bars, the street's
# double centre line and a stop bar for each direction at each crossing.
static func _markings(rec: Dictionary) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length: float = rec.a.distance_to(rec.b)
	var road := WILLARD_Y + .045
	for band: Dictionary in rec.crossings:
		for i in 5:
			# The ladder starts at the crossing's reach, 0.6 m on, 0.6 m off.
			var offset: float = band.from + band.way*(.62+i*1.2)
			_strip(st,band.y+.012,band.stations,Vector2(minf(offset,offset+band.way*.56),maxf(offset,offset+band.way*.56)),Color("3f9a52"))
	var middle := (PATH_IN+PATH_OUT)*.5
	for i in 7: _strip(st,rec.ya+.012,Vector2(.7+i*2.8,2.5+i*2.8),Vector2(middle-.05,middle+.05),Color("e0a526"))
	for offset: float in [-.16,.06]: _strip(st,road+.012,Vector2(.3,length-.3),Vector2(offset,offset+.1),Color("e0a526"))
	_strip(st,road+.012,Vector2(length-.65,length-.3),Vector2(.3,2.85),Color("e9e8e2"))
	_strip(st,road+.012,Vector2(.3,.65),Vector2(-2.75,-.3),Color("e9e8e2"))
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = .8
	var marks := MeshInstance3D.new(); marks.name = "CrossingPaint"; marks.mesh = st.commit(); marks.material_override = paint
	marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return marks

static func _stop(at: Vector3, traffic: Vector2) -> Node3D:
	var post := Node3D.new(); post.name = "AllWayStop"
	# The imported face looks down local -X, back at the traffic.
	post.transform = Transform3D(Basis.looking_at(Vector3(traffic.x,0.,traffic.y),Vector3.UP)*Basis(Vector3.UP,-PI*.5),at)
	post.add_child((load("res://assets/v2/props/stop_sign.glb") as PackedScene).instantiate())
	var plate := MeshInstance3D.new(); plate.mesh = BoxMesh.new(); plate.mesh.size = Vector3(.02,.15,.46); plate.position = Vector3(-.075,1.55,0.)
	var red := StandardMaterial3D.new(); red.albedo_color = Color("b3202a"); red.roughness = .5; plate.material_override = red
	post.add_child(plate)
	var words := Label3D.new(); words.text = "ALL WAY"; words.font_size = 48; words.pixel_size = .0019; words.outline_size = 0
	words.position = Vector3(-.09,1.55,0.); words.rotation.y = -PI*.5; words.double_sided = false; words.shaded = true
	post.add_child(words)
	return post
