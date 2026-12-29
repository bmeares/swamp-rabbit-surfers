extends "res://../tools/bake_survivors_park.gd"
## The Leap of Faith Overlook at the hairpin of the Survivors Park boardwalk.
## Original geometry. The plan follows the City's 2017 aerial, the railing
## and the boards follow public photographs of the walk (see the QA notes).
## godot --headless --path game -s ../tools/bake_leap_overlook.gd -- --write

const PINE := Color("c08a58")
const BOARDS := [Color("b98556"), Color("c4925f"), Color("ad7a4e"), Color("bf8a5c"), Color("a87650")]
const GUARD := 1.1
const NORTH := [0,1,2,3,4,5,6,7,8,9,10,11,12,13,14]
const SLOT := [15,16,17,18,19,20,21]
var edge: Array[Vector3] = []

func at(p: Vector2, h := 0.) -> Vector3:
	return Vector3(p.x-SITE.LEAP.x, h, p.y-SITE.LEAP.y)

func city(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) + SITE.LEAP

func ground(p: Vector3) -> float:
	var q := city(p)
	return terrain.height(q.x,q.y) - SITE.LEAP_Y

# The streamed ground uses every second survey sample. Reach both.
func footing(p: Vector3) -> float:
	return SITE.garden_footing(terrain, city(p)) - SITE.LEAP_Y - .3

func bake():
	var world := load("res://world/world_builder.gd").new() as Node
	world.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(world.world_json)
	terrain = load("res://world/terrain.gd").new(true)
	world.terrain = terrain
	world.prepare_ground_raster(false)
	for p in SITE.LEAP_EDGE: edge.append(at(p))
	# The legs meet the level deck, and no ground shows through.
	for i in 2:
		var pair: Array = [[edge[0],edge[21]],[edge[14],edge[15]]][i]
		var joint: Array = SITE.LEAP_JOINTS[i]
		var gap: float = at(joint[0]).distance_to((pair[0]+pair[1])*.5)
		print("LEAP joint ", gap, " ground ", ground(at(joint[0])))
		valid = valid and gap < .02 and absf((pair[1]-pair[0]).normalized().dot(at(SITE.LEAP+joint[1]))) < .02
	var high := -INF
	for x in range(0,42):
		for z in range(0,28):
			var p := SITE.LEAP_AREA.position + Vector2(x,z)*.5
			if Geometry2D.is_point_in_polygon(p, SITE.LEAP_EDGE):
				for cell: float in [terrain.px, terrain.px*2.]:
					high = maxf(high, SITE._grid_y(terrain,p,cell,Vector2.ZERO)-SITE.LEAP_Y)
	print("LEAP highest ground under the boards ", high)
	valid = valid and high < -.1
	var output := {}
	for distant in [false, true]:
		far = distant
		var id := "survivors_leap" + ("_far" if far else "")
		material = ShaderMaterial.new()
		material.shader = load(DEST+"survivors_park.gdshader")
		material.resource_scene_unique_id = "Finish"
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_uv2(Vector2.ZERO)
		floors.clear()
		barriers.clear()
		walks = []
		rng.seed = 396567
		xf = Transform3D.IDENTITY
		overlook()
		surface.index()
		var mesh := surface.commit()
		mesh.resource_scene_unique_id = "Leap"
		mesh.surface_set_material(0, material)
		if not far:
			valid = valid and not floors.is_empty() and not barriers.is_empty() and not walks.is_empty()
			for id_shape in ["deck", "rails"]:
				var shape := ConcavePolygonShape3D.new()
				shape.resource_scene_unique_id = id_shape
				shape.backface_collision = true
				shape.set_faces(floors if id_shape == "deck" else barriers)
				mesh.set_meta(id_shape, shape)
			mesh.set_meta("walks", walks)
		var faces := mesh.surface_get_array_index_len(0) / 3
		var budget := 900 if far else 13000
		print("LEAP ", id, " faces=", faces, "/", budget, " contact=", (floors.size()+barriers.size())/3, " ", mesh.get_aabb())
		valid = valid and faces > 0 and faces < budget
		output[id] = mesh
	terrain.free()
	world.free()
	if valid and "--write" in OS.get_cmdline_user_args():
		for key in output:
			var tmp := ProjectSettings.globalize_path(DEST + "." + key + "-%d.res" % OS.get_process_id())
			if ResourceSaver.save(output[key], tmp, ResourceSaver.FLAG_COMPRESS) != OK \
					or DirAccess.rename_absolute(tmp, ProjectSettings.globalize_path(DEST + key + ".res")) != OK:
				valid = false
				break
	quit(0 if valid else 1)

func overlook():
	decking()
	posts()
	balustrade(NORTH, [0,1,2,12,13,14])
	balustrade(SLOT, [15,16,17,18,19,20,21])
	if not far:
		benches()
		slot_garden()
		tracks()
	approach(SITE.LEAP_RAMPS[0], edge[0], edge[21])
	approach(SITE.LEAP_RAMPS[1], edge[15], edge[14])

func flat(points: PackedVector2Array) -> PackedVector2Array:
	for i in points.size(): points[i] -= SITE.LEAP
	return points

# One level floor for the feet, then separate boards over a dark underlay.
# Each leg is boarded across the walk. The platform is laid on the diagonal,
# with the change of direction on a mitre at the end of each leg.
func decking():
	var outline := flat(SITE.LEAP_EDGE.duplicate())
	var indices := Geometry2D.triangulate_polygon(outline)
	valid = valid and not indices.is_empty()
	for i in range(0,indices.size(),3):
		var tri := [edge[indices[i]],edge[indices[i+1]],edge[indices[i+2]]]
		tone(PINE if far else BARK, 0., WOOD if far else 0.)
		for k in [0,1,2]:
			textured(tri[k]-U*(0. if far else .03),U,Vector2(tri[k].x,tri[k].z))
		if not far: floors.append_array(tri)
	if far: return
	for part in Geometry2D.decompose_polygon_in_convex(SITE.LEAP_EDGE):
		var bounds := Rect2(part[0],Vector2.ZERO)
		for v in part: bounds = bounds.expand(v)
		walks.append([bounds.position,bounds.end,SITE.LEAP_Y,SITE.LEAP_Y,bounds.size.length()*.51,false,part,0])
	for joint in [[21,0,20,1],[14,15,13,16]]:
		var a: Vector3 = edge[joint[0]]
		var b: Vector3 = edge[joint[1]]
		var inward: Vector3 = (edge[joint[2]]+edge[joint[3]]-a-b).normalized()
		# Carry contact 3 cm under the start of the ramp, so no ray finds a seam.
		var under := -inward*.03-U*.004
		floors.append_array([a,b,b+under,a,b+under,a+under])
		plank((a+b)*.5-U*.02,Vector3(a.distance_to(b),.05,.16),SLATE,Basis((b-a).normalized(),U,(b-a).normalized().cross(U)))
	var e := outline
	var lower := PackedVector2Array([e[0],e[1],e[2],e[18],e[19],e[20],e[21]])
	var upper := PackedVector2Array([e[17],e[18],e[12],e[13],e[14],e[15],e[16]])
	var platform := PackedVector2Array([e[2],e[3],e[4],e[5],e[6],e[7],e[8],e[9],e[10],e[11],e[12],e[18]])
	boards(lower,Vector2(-.1196,.993))
	boards(upper,Vector2(-.1305,.9915))
	boards(platform,Vector2(.79,.613))

func boards(region: PackedVector2Array, run: Vector2):
	var across := run.orthogonal()
	var low := INF
	var high := -INF
	for p in region:
		low = minf(low,p.dot(across))
		high = maxf(high,p.dot(across))
	var n := ceili((high-low)/.17)
	for i in n:
		var h0 := low+i*.17+.006
		var strip := PackedVector2Array([across*h0-run*20.,across*h0+run*20.,across*(h0+.158)+run*20.,across*(h0+.158)-run*20.])
		var tint: Color = BOARDS[rng.randi()%BOARDS.size()]
		var grain := rng.randf()*7.
		for piece in Geometry2D.intersect_polygons(region,strip):
			var ids := Geometry2D.triangulate_polygon(piece)
			tone(tint,0.,WOOD)
			for k in ids:
				var p: Vector2 = piece[k]
				textured(Vector3(p.x,0.,p.y),U,Vector2(p.dot(run)+grain,p.dot(across)))

func bearer(a: Vector3, b: Vector3):
	rail(a-U*.33,b-U*.33,.19,.27,BARK)

func pile(p: Vector3) -> float:
	var foot := footing(p)
	var h := maxf(.3,p.y-.2-foot)
	if far:
		tone(CHERRY)
		for n in [X,Z]:
			quad(p-n*.12,p+n*.12,p+n*.12-U*(h+.2),p-n*.12-U*(h+.2),n.cross(U))
		return foot
	plank(p-U*(.2+h*.5),Vector3(.24,h,.24),CHERRY)
	block(p-U*(.2+h*.5),Vector3(.24,h,.24))
	return foot

func brace(a: Vector3, b: Vector3):
	if far: return
	var low := maxf(footing(a),footing(b))+.5
	if low > -1.5: return
	rail(a-U*.55,Vector3(b.x,low,b.z),.075,.17,TIMBER)
	rail(b-U*.55,Vector3(a.x,low,a.z),.075,.17,TIMBER)

# Bents every 2.8 m under the legs, then two rows and an outer ring at
# the platform. Crossed bracing appears as the hill drops away.
func posts():
	for pair in [[1,20,2,19],[13,16,12,17]]:
		var last := []
		for i in 4:
			var u := i/3.*.93+.02
			var a: Vector3 = edge[pair[0]].lerp(edge[pair[2]],u)
			var b: Vector3 = edge[pair[1]].lerp(edge[pair[3]],u)
			var row := [a.lerp(b,.07),a.lerp(b,.93)]
			if far and i%2==0: continue
			if not far: bearer(a.lerp(b,.01),a.lerp(b,.99))
			for p in row: pile(p)
			brace(row[0],row[1])
			if not last.is_empty(): brace(last[0],row[0])
			last = row
	var center := at(Vector2(272.4,520.4))
	var ring := []
	for i in [4,6,7,8,9,10,11]:
		ring.append(edge[i].lerp(center,.08))
	for i in ring.size():
		pile(ring[i])
		if i:
			bearer(ring[i-1],ring[i])
			brace(ring[i-1],ring[i])
	for z: float in [518.3,522.4]:
		if far: continue
		var west := at(Vector2(269.4,z))
		var east := at(Vector2(275.1 if z<520. else 274.8,z))
		bearer(west,east)
		pile(west)
		pile(west.lerp(east,.5))
		brace(west,west.lerp(east,.5))
	if far: return
	for i in 7: # joists, visible from the river, cut to the rounded edge
		var x := 270.1+i*.72
		for line in Geometry2D.intersect_polyline_with_polygon([Vector2(x,514.),Vector2(x,527.)],SITE.LEAP_EDGE):
			rail(at(line[0],-.125),at(line[-1],-.125),.055,.17,TIMBER)

# Square posts with a broad flat cap, a middle board and tight cables.
# The steel handrail follows the two legs only.
func balustrade(ids: Array, walk: Array):
	for k in ids.size()-1:
		var a := edge[ids[k]]
		var b := edge[ids[k+1]]
		rail_span(a,b,ids[k] in walk and ids[k+1] in walk,k==ids.size()-2)
	# Copper lantern caps mark the ends of the rails and the outer corners.
	for i in ids:
		if i in [1,2,3,5,12,13,16,17,19,20]: continue
		if far: continue
		var p := edge[i]
		var inside: Vector3 = (at(Vector2(272.2,520.6))-p if i in range(4,12) else at(Vector2(262.5,517.4 if i in [0,21] else 522.9))-p).normalized()*.08
		if i==18: inside = Vector3(-.08,0.,0.)
		p += inside+U*(GUARD+.03)
		plank(p+U*.03,Vector3(.2,.06,.2),COPPER)
		plank(p+U*.12,Vector3(.12,.13,.12),CREAM,Basis.IDENTITY,.82)
		taper(p+U*.185,p+U*.27,.13,.02,4,COPPER,.5)

func rail_span(a: Vector3, b: Vector3, handrail: bool, last: bool, skip_first := false):
	var dir := a.direction_to(b)
	var inward := dir.cross(U).normalized() # the outline runs clockwise on the map
	var q := a+inward*.07
	var r := b+inward*.07
	var bays := maxi(1,roundi(a.distance_to(b)/1.65))
	guard(q,r,GUARD+.04)
	if far:
		for band in [[TIMBER,-.29,-.005,0.],[PINE,.46,.6,.07],[SUNWOOD,GUARD-.03,GUARD+.03,.07]]:
			tone(band[0])
			var shift: Vector3 = inward*band[3]
			quad(a+shift+U*band[2],b+shift+U*band[2],b+shift+U*band[1],a+shift+U*band[1],-inward)
		tone(SUNWOOD)
		quad(q-inward*.1+U*(GUARD+.03),r-inward*.1+U*(GUARD+.03),r+inward*.1+U*(GUARD+.03),q+inward*.1+U*(GUARD+.03),U)
		tone(CHERRY)
		quad(q-dir*.07-U*.29,q+dir*.07-U*.29,q+dir*.07+U*GUARD,q-dir*.07+U*GUARD,inward)
		return
	rail(a-U*.15-dir*.02,b-U*.15+dir*.02,.07,.29,TIMBER)
	rail(q+U*GUARD-dir*.045,r+U*GUARD+dir*.045,.21,.055,SUNWOOD)
	rail(q+U*.53,r+U*.53,.05,.14,PINE)
	rail(q+U*.985,r+U*.985,.05,.13,PINE)
	rail(q+U*.1,r+U*.1,.05,.12,PINE)
	tone(ALUMINUM,0.,.65)
	for y: float in [.23,.32,.41,.66,.75,.84]:
		quad(q+U*(y-.006),r+U*(y-.006),r+U*(y+.006),q+U*(y+.006),inward)
	if handrail:
		var g := inward*.13+U*.88
		pipe(q+g,r+g,.024,INK,5)
	var rot := Basis(U.cross(inward),U,inward)
	for i in range(int(skip_first),bays+int(last)):
		var p := q.lerp(r,float(i)/bays)
		plank(p-inward*.02+U*.4,Vector3(.12,1.38,.12),CHERRY,rot)
		if handrail:
			rail(p+U*.86,p+U*.86+inward*.13,.022,.022,IRON)

# An unbroken sloping floor, with transverse planks fanned round each
# bend. The same two triangles drive contact, camera and walker heights.
func approach(line: PackedVector3Array, north: Vector3, south: Vector3):
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for k in line.size()-1:
		var p := line[k] - Vector3(SITE.LEAP.x,SITE.LEAP_Y,SITE.LEAP.y)
		var dir := line[k+1] - line[maxi(0,k-1)]
		var side := dir.cross(U).normalized() * SITE.LEAP_HW
		left.append(p-side)
		right.append(p+side)
	left.append(north)
	right.append(south)
	var high := -INF
	for i in line.size()-1:
		var a := left[i]
		var b := right[i]
		var c := right[i+1]
		var d := left[i+1]
		var start := (a+b)*.5
		var end := (c+d)*.5
		var length := start.distance_to(end)
		var outline := PackedVector2Array([city(a),city(b),city(c),city(d)])
		var slab := [city(start),city(end),line[i].y,line[i+1].y,SITE.LEAP_HW,false,outline,0,true]
		if far:
			paving(a,b,c,PINE,WOOD,false)
			paving(a,c,d,PINE,WOOD,false)
		else:
			walks.append(slab)
			floors.append_array([a,c,b,a,d,c])
			tone(BARK)
			quad(a-U*.03,d-U*.03,c-U*.03,b-U*.03,U)
			if i == 0:
				var under := end.direction_to(start)*.03-U*.004
				floors.append_array([a,b,b+under,a,b+under,a+under])
				plank(start-U*.02,Vector3(a.distance_to(b),.05,.16),SLATE,Basis(a.direction_to(b),U,a.direction_to(b).cross(U)))
			var n := roundi(length/.17)
			var normal := (b-a).cross(d-a).normalized()
			for k in n:
				var t := (k+.035)/n
				var u := (k+.965)/n
				var grain := rng.randf()*7.
				tone(BOARDS[rng.randi()%BOARDS.size()],0.,WOOD)
				for q in [a.lerp(d,t),a.lerp(d,u),b.lerp(c,u),a.lerp(d,t),b.lerp(c,u),b.lerp(c,t)]:
					textured(q,normal,Vector2((q-start).dot(a.direction_to(b))+grain,(q-start).dot(start.direction_to(end))))
			for j in ceili(length*5.)+1:
				var t := minf(1.,j*.2/length)
				for k in 19:
					var p := city(a.lerp(d,t).lerp(b.lerp(c,t),k/18.))
					var level := SITE.paving_y(p,slab)
					for cell: float in [terrain.px,terrain.px*2.,terrain.px*8.]:
						var origin: Vector2 = terrain.origin if cell == terrain.px*8. else Vector2.ZERO
						high = maxf(high,SITE._grid_y(terrain,p,cell,origin)-level)
		rail_span(a,d,true,false)
		rail_span(c,b,true,i==0,i==line.size()-2)
		var bents := 1 if far else ceili(length/3.)
		for k in bents:
			var t := (k+.25)/bents
			var l := a.lerp(d,t)
			var r := b.lerp(c,t)
			if not far: bearer(l,r)
			for u: float in [.07,.93]: pile(l.lerp(r,u))
	if not far:
		print("LEAP approach ",line[0]," highest ground relative to deck ",high)
		valid = valid and high < -.06

# Two long contour benches, backs to the hill rail and the south corner,
# so the whole river side of the platform stays open.
func benches():
	for i in [9,10]:
		var a := edge[i]
		var b := edge[i+1]
		var dir := a.direction_to(b)
		var inward := dir.cross(U)
		var length := a.distance_to(b)-.62
		var m := Basis(dir,U,dir.cross(U))
		var c := (a+b)*.5+inward*.43
		for j in 4:
			plank(c+inward*(j-1.5)*.115+U*.45,Vector3(length-.05*absf(j-1.5),.05,.1),[SEA,Color("3b8f7f"),SEA,Color("44998a")][j],m)
		for s: float in [-.36,.36]:
			plank(c+dir*length*s+U*.21,Vector3(.09,.42,.36),SLATE,m)
		block(c+U*.235,Vector3(length,.47,.46),m)

# Low ferns and a run of flowers fill the narrow opening between the legs.
func slot_garden():
	for i in 11:
		var u := (i+.6)/11.
		var p := at(Vector2(lerpf(258.7,265.3,u),lerpf(520.33,521.36,u)))
		p.y = ground(p)
		var r := rng.randf_range(.24,.31)
		sphere(p+U*r*.4,Vector3(r*1.25,r,r),[MOSS,Color("568042"),Color("467138")][i%3],6)
		for k in 6:
			var d := radial(TAU*k/6.+i*.9)
			var v := d.cross(U)
			tone(LEAVES[(i+k)%4])
			quad(p+U*r*.8,p+d*r*.7+U*r*1.55-v*.06,p+d*r*1.35+U*r*1.15,p+d*r*.7+U*r*1.55+v*.06,d*.4+U)
		if i%2==0:
			petunia(p+U*r*1.75,.1,U+radial(i)*.3,[CREAM,GOLD,Color("ec6b53")][(i/2)%3])

# A swamp rabbit has bounded across the boards to the rail: pale inlaid
# prints, two long hind feet ahead of two small ones.
func tracks():
	var from := at(Vector2(266.9,519.35))
	var bend := at(Vector2(270.,519.9))
	var to := at(Vector2(274.2,517.35))
	for i in 5:
		var t := i/4.
		var p := from.lerp(bend,t).lerp(bend.lerp(to,t),t)
		var d := (bend-from).lerp(to-bend,t).normalized()
		var s := d.cross(U)
		for side: float in [-1.,1.]:
			print_mark(p+d*.2+s*side*.12,d,.15,.055)
			print_mark(p-d*(.13+.08*side)+s*side*.045,d,.062,.042)

func print_mark(p: Vector3, d: Vector3, long: float, wide: float):
	var s := d.cross(U)
	tone(Color("ead2a2"))
	var last := p+d*long
	for i in range(1,11):
		var a := TAU*i/10.
		var q := p+d*long*cos(a)+s*wide*sin(a)
		for v in [p,last,q]: vertex(v+U*.005,U)
		last = q
