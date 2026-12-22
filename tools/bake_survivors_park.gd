extends "res://../tools/bake_meeting_places.gd"
## Cancer Survivors Park. Original geometry from the local spring, summer
## and night references and the survey of the two trail landings. The
## arched pavilion is open to the sky, on the roof of the stone building.
## godot --headless --path game -s ../tools/bake_survivors_park.gd -- --write

const SITE = preload("res://world/survivors_park.gd")
const TOP := SITE.LEVEL - SITE.EAST
const RIM := SITE.RIM
const RING := 7.68
const EAVE := TOP + 3.52
const HOUSE := 6.58
const DECK := 2.26
const PEARL := Color("f2f5f2")
const SILVER := Color("e5e5db")
const ALUMINUM := Color("a9b9b8")
const BLUE := Color("426669")
const SLATE := Color("474e50")
const BRONZE := Color("8c633e")
const STONE := Color("b4a48d")
const CAP := Color("dfcba7")
const BARK := Color("573829")
const TIMBER := Color("91583e")
const SUNWOOD := Color("b37a50")
const MOSS := Color("496530")
const MORTAR := 2.
const CONCRETE := 3.
const WOOD := 4.
const TERRACE := 5.
const PANES := 6.
const CROWN := 7.
const COURTYARD := 8.
var floors := PackedVector3Array()
var barriers := PackedVector3Array()
var walks := []
var terrain: Node

func _initialize():
	bake.call_deferred()

func bake():
	var world := load("res://world/world_builder.gd").new() as Node
	world.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(world.world_json)
	terrain = load("res://world/terrain.gd").new(true)
	world.terrain = terrain
	world.prepare_ground_raster(false)
	for side: float in [-1.,1.]:
		var q := SITE.HIT + SITE.AXIS * SITE.HALF * side
		var bank: float = terrain.height(q.x,q.y) + world.Y.trail
		if absf(bank - (SITE.WEST if side<0. else SITE.EAST)) > .003:
			push_error("Recheck Survivors Park grade before baking the deck")
			valid = false
	var output := {}
	for key in ["pavilion", "bridge"]:
		for distant in [false, true]:
			far = distant
			var id := "survivors_" + str(key) + ("_far" if far else "")
			material = ShaderMaterial.new()
			material.shader = load(DEST+"survivors_park.gdshader")
			material.resource_scene_unique_id = "Finish"
			surface = SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			surface.set_uv2(Vector2.ZERO)
			floors.clear()
			barriers.clear()
			walks = []
			rng.seed = 433827
			xf = Transform3D.IDENTITY
			if key == "bridge": crossing()
			else: pavilion()
			surface.index()
			var mesh := surface.commit()
			mesh.resource_scene_unique_id = "Park"
			mesh.surface_set_material(0, material)
			if not far:
				valid = valid and not floors.is_empty() and not barriers.is_empty()
				if key == "pavilion": valid = valid and not walks.is_empty()
				for id_shape in ["deck", "rails"]:
					var shape := ConcavePolygonShape3D.new()
					shape.resource_scene_unique_id = id_shape
					shape.backface_collision = true
					shape.set_faces(floors if id_shape == "deck" else barriers)
					mesh.set_meta(id_shape, shape)
				if not walks.is_empty(): mesh.set_meta("walks", walks)
			var faces := mesh.surface_get_array_index_len(0) / 3
			var budget := (4050 if far else 34500) if key == "pavilion" else (840 if far else 6800)
			print("SURVIVORS ", id, " faces=", faces, "/", budget, " contact=", (floors.size()+barriers.size())/3, " ", mesh.get_aabb())
			valid = valid and material.shader != null and faces > 0 and faces < budget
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

func at(p: Vector2, h := 0.) -> Vector3:
	return Vector3(p.x-SITE.COURT.x, h, p.y-SITE.COURT.y)

func city(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z) + SITE.COURT

func ground(p: Vector3) -> float:
	var q := city(p)
	return terrain.height(q.x,q.y) - SITE.EAST

func radial(angle: float) -> Vector3:
	return Vector3(cos(angle),0.,sin(angle))

func textured(v: Vector3, normal: Vector3, uv: Vector2):
	surface.set_uv2(uv)
	vertex(v,normal)

# Winding is consistent with Godot's clockwise top faces. Match the
# actual walking plane exactly, including the diagonals of bent strips.
func paving(a: Vector3, b: Vector3, c: Vector3, col: Color, kind: float, solid := true):
	if (b-a).cross(c-a).y > 0.:
		var swap := b
		b = c
		c = swap
	var n := (c-a).cross(b-a).normalized()
	tone(col,0.,kind)
	for p in [a,b,c]:
		textured(p,n,Vector2(p.x,p.z))
		if solid and not far: floors.append(p)

func guard(a: Vector3,b: Vector3,height: float,down := .09):
	if far: return
	var low := U * down
	var high := U * height
	barriers.append_array([a-low,b-low,b+high,a-low,b+high,a+high])

func block(at_point: Vector3, size: Vector3, axes := Basis.IDENTITY):
	if far: return
	var origin := at_point - axes.y * size.y*.5
	var w := axes.x * size.x*.5
	var d := axes.z * size.z*.5
	var corners := [origin-w-d,origin-w+d,origin+w+d,origin+w-d]
	for i in 4: guard(corners[i],corners[(i+1)%4],size.y,0.)
	for i in [0,1,2,0,2,3]: barriers.append(corners[i]+U*size.y)

func path_record(a: Vector3,b: Vector3,width: float,polygon: Array):
	if far: return
	var shape := PackedVector2Array()
	for p in polygon: shape.append(city(p))
	walks.append([city(a),city(b),a.y+SITE.EAST,b.y+SITE.EAST,width,false,shape,0])

# A brushed stainless handrail over eight fine cables. They run through
# the intermediate uprights, so a straight cable is just one strip.
func cable_rail(points: Array, spacing: float, height := 1.13):
	for k in points.size()-1:
		var a: Vector3 = points[k]
		var b: Vector3 = points[k+1]
		var count := maxi(1, ceili(a.distance_to(b)/spacing))
		var axis := a.direction_to(b)
		var rot := Basis(Vector3.UP, atan2(-axis.z, axis.x))
		guard(a,b,height)
		if far:
			rail(a+U*height,b+U*height,.09,.10,PEARL)
		else:
			pipe(a+U*height,b+U*height,.047,ALUMINUM,7)
			rail(a+U*(height-.065),b+U*(height-.065),.046,.048,SLATE)
			rail(a+U*.089,b+U*.089,.048,.064,SILVER)
			var n := U.cross(b-a).normalized()
			for j in 8:
				var up := U*(height*(.157+.098*j))
				tone(ALUMINUM,.0,.65)
				quad(a+up-U*.008,b+up-U*.008,b+up+U*.008,a+up+U*.008,n+U*.36)
		for i in count+int(k==points.size()-2):
			if far and count>2 and i%3!=0 and i!=count: continue
			var p := a.lerp(b,float(i)/count)
			plank(p+U*(height*.5), Vector3(.071,height,.092),SILVER,rot)
			if not far:
				plank(p+U*.037,Vector3(.164,.066,.144),SLATE,rot)
				plank(p+U*(height-.062),Vector3(.098,.113,.119),ALUMINUM,rot,0.,.5)

func masonry(a: Vector3,b: Vector3,h: float,tint := STONE, across := 0.):
	var n := U.cross(b-a).normalized()
	tone(tint,0.,MORTAR)
	var length := a.distance_to(b)
	for i in [0,1,2,0,2,3]:
		var p: Vector3 = [a,b,b+U*h,a+U*h][i]
		textured(p,n,Vector2(across+(length if i in [1,2] else 0.),p.y))

# The concrete is carried on twin plate girders, with the cables visible
# through every bay. Web stiffeners sit over each transverse diaphragm.
func crossing():
	var length := sqrt(pow(SITE.HALF*2.,2.)+pow(SITE.EAST-SITE.WEST,2.))
	var end := length*.5
	var a := -X*end+U*.2
	var b := X*end+U*.2
	var half := Z*DECK
	paving(a-half,b-half,b+half,Color("e0d1bc"),CONCRETE,false)
	paving(a-half,b+half,a+half,Color("e0d1bc"),CONCRETE,false)
	# Two independently transformed collision meshes meet at each sill.
	# Carry contact 1 cm under the landing so the joint has no ray seam.
	var west := a-X*.01
	var east := b+X*.01
	if not far: floors.append_array([west-half,east-half,east+half,west-half,east+half,west+half])
	plank(-U*.014,Vector3(length,.39,DECK*2.),Color("bea484"))
	for side: float in [-1.,1.]:
		var edge := Z*(DECK-.084)*side
		cable_rail([a+edge, b+edge],1.96)
		var base := Z*1.63*side
		plank(base-U*.585,Vector3(length,.842,.156),BLUE)
		plank(base-U*1.014,Vector3(length,.095,.415),SLATE)
		rail(a+half*side-U*.057,b+half*side-U*.057,.073,.112,PEARL)
		if not far:
			plank(base-U*.218,Vector3(length,.096,.412),SLATE)
			plank(base-U*.946,Vector3(length,.055,.355),Color("79958a"))
			for i in 15:
				var center := base + X*lerpf(-end+.16,end-.16,i/14.)
				plank(center-U*.609,Vector3(.074,.726,.318),Color("557777"))
			# Recessed brass marker lights just above the toe rail.
			for j in range(2,22,3):
				var p := (a+edge).lerp(b+edge,j/22.) + U*.18 - Z*side*.054
				plank(p,Vector3(.116,.146,.044),BLUE)
				plank(p-Z*side*.026,Vector3(.081,.07,.029),CREAM,Basis.IDENTITY,.69)
		# At the ends only, stone piers and a bearing cap, outside the water.
		var foot := X*(end-1.62)*side
		plank(foot-U*1.19,Vector3(1.38,.22,4.61),CAP)
		plank(foot-U*3.176,Vector3(1.166,3.772,4.15),STONE)
		plank(foot+X*side*.519-U*.679,Vector3(.338,.962,4.1),BRONZE)
		if far: continue
		var joint := X*(end-.058)*side
		plank(joint+U*.207,Vector3(.112,.015,4.404),SLATE)
		plank(joint+U*.216,Vector3(.057,.007,4.381),ALUMINUM)
		for x in [end-.45, end-4.2]:
			plank(X*x*side - U*.592, Vector3(.16,.732,3.23),BLUE)
	if far: return
	for i in 13:
		var c := X*lerpf(-end+.26,end-.26,i/12.) - U*.707
		plank(c,Vector3(.164,.375,3.43),BLUE)
		for z in [-1.,1.]:
			rail(c+Z*z*1.6-U*.178,c+Z*z*.88+U*.485,.076,.087,ALUMINUM)

func pavilion():
	landings()
	drum()
	terrace()
	spire()
	boardwalk()
	if not far:
		gardens()
		border()

# A single poured surface from the joint in the bridge to the turn of
# the SRT. Register convex outlines so the streaming trail is cut out
# under this paving even where the original GIS line corners sharply.
func court(points: Array, tint: Color):
	var shape := PackedVector2Array()
	for p: Vector3 in points: shape.append(city(p))
	var indices := Geometry2D.triangulate_polygon(shape)
	valid = valid and not indices.is_empty()
	for i in range(0,indices.size(),3):
		paving(points[indices[i]],points[indices[i+1]],points[indices[i+2]],tint,COURTYARD if points[0].y==0. else CONCRETE)
	if far: return
	for part in Geometry2D.decompose_polygon_in_convex(shape):
		var bounds := Rect2(part[0],Vector2.ZERO)
		for v in part: bounds = bounds.expand(v)
		var y: float = SITE.EAST + points[0].y
		walks.append([bounds.position,bounds.end,y,y,bounds.size.length()*.51,false,part,0])

# SRT paint sits 20 cm above the ground, without physical thickness.
# Put a short transition beneath it instead of a step at the joint.
func threshold_ramp(a: Vector3,b: Vector3,dir: Vector3):
	if far: return
	var last_a := a
	var last_b := b
	for j in range(1,9):
		var u := float(j)/8.
		var l := a+dir*u*3.6
		var r := b+dir*u*3.6
		# The rider eases in the trail's visual offset on the last
		# 12 cm. Concentrate the transfer near the middle of the slab.
		var blend := smoothstep(.19,.81,u)
		l.y = lerpf(a.y,ground(l)-.012,blend)
		r.y = lerpf(b.y,ground(r)-.012,blend)
		floors.append_array([last_a,last_b,r,last_a,r,l])
		last_a = l
		last_b = r

func crossing_point(s: float,offset: float,h: float) -> Vector3:
	return at(SITE.HIT + SITE.AXIS*s - SITE.AXIS.orthogonal()*offset,h-SITE.EAST)

# Warm granite endwalls, slightly proud caps and stone coursing. The
# handrail continues past the expansion joint on both sides of the river.
func pier(p: Vector3, axis: Vector3):
	var m := Basis(axis,U,axis.cross(U))
	plank(p+U*.429,Vector3(.656,1.245,.662),STONE,m)
	if not far:
		var corners := [p-m.x*.337-m.z*.341,p+m.x*.337-m.z*.341,p+m.x*.337+m.z*.341,p-m.x*.337+m.z*.341]
		for j in 4:
			masonry(corners[j]-U*.16,corners[(j+1)%4]-U*.16,1.205,STONE,j*.678)
		plank(p+U*.07,Vector3(.728,.14,.729),Color("79614d"),m)
		plank(p+U*1.054,Vector3(.721,.092,.728),BLUE,m)
	plank(p+U*1.14,Vector3(.815,.126,.812),CAP,m)
	block(p+U*.59,Vector3(.71,1.18,.71),m)

func skirt(a: Vector3,b: Vector3):
	var h := maxf(.4,maxf(a.y-ground(a),b.y-ground(b))+.46)
	masonry(a-U*h,b-U*h,h,STONE)
	if not far: rail(a-U*.07,b-U*.07,.058,.138,CAP)

func landings():
	var axis := Vector3(SITE.AXIS.x,0.,SITE.AXIS.y)
	var side := axis.cross(U)
	var w := SITE.WEST
	# Clip the SRT to the exact expansion joints. The streamed SRT's
	# coarser midpoint split otherwise leaves asphalt on the end spans.
	var start := crossing_point(-SITE.HALF,0.,w)
	var finish := crossing_point(SITE.HALF,0.,SITE.EAST)
	var edge := side*DECK
	path_record(start,finish,DECK,[start-edge,start+edge,finish+edge,finish-edge])
	var west_left := []
	var west_right := []
	for row in [[-SITE.HALF,DECK],[-22.18,2.61],[-23.4,3.48],[-24.72,4.14],
				[-26.08,4.41],[-27.79,4.27],[-29.41,3.66],[-30.99,2.83],[-32.46,2.33],[-33.5,2.16]]:
		var s: float = row[0]
		west_left.append(crossing_point(s,-2.26,w))
		west_right.append(crossing_point(s,row[1],w))
	west_left[-1] = crossing_point(-33.5,-2.16,w)
	var west := west_right.duplicate()
	var inward := west_left.duplicate()
	inward.reverse()
	west.append_array(inward)
	court(west,Color("dcc9aa"))
	threshold_ramp(west_left[-1],west_right[-1],-axis)
	for i in west_right.size()-1:
		skirt(west_right[i],west_right[i+1])
		skirt(west_left[i+1],west_left[i])
	# The broad pocket is on the downstream side, looking over the water.
	var a: Vector3 = west_left[0]
	cable_rail([a+side*.08,west_left[6]+side*.08],1.93)
	cable_rail(west_right.slice(0,8),1.99)
	pier(a-axis*.35-side*.28,axis)
	pier(west_right[0]-.21*axis+.35*side,axis)
	pier(west_left[6]-side*.26,axis)
	pier(west_right[7]+side*.27,axis)

	var east := [
		crossing_point(SITE.HALF,DECK,SITE.EAST),
		at(Vector2(292.86,449.28)),at(Vector2(293.48,450.82)),
		at(Vector2(293.95,453.54)),at(Vector2(294.61,455.96)),
		at(Vector2(295.48,458.06)),at(Vector2(296.52,460.22)),
		at(Vector2(297.93,462.39)),at(Vector2(299.58,464.27)),
	]
	var end := at(Vector2(303.,464.2))
	var exit_dir := Vector3(3.4,0.,2.8).normalized()
	var exit_side := exit_dir.cross(U)
	var left := end-exit_side*2.19
	var right := end+exit_side*2.19
	east.append_array([right,left,at(Vector2(306.32,461.98)),at(Vector2(309.66,461.65)),
		at(Vector2(311.94,460.42))])
	# Terminate the ground-level paving inside the wall. Registering the
	# solid interior as a second floor would mask the accessible roof.
	for i in range(4,14): east.append(radial(TAU*i/20.)*(HOUSE-.021))
	east.append_array([at(Vector2(304.06,447.16)),at(Vector2(302.06,447.24)),at(Vector2(299.84,447.36)),
		at(Vector2(297.94,447.04)),at(Vector2(296.21,446.12)),crossing_point(SITE.HALF,-DECK,SITE.EAST)])
	court(east,Color("decbb1"))
	threshold_ramp(left,right,exit_dir)
	for i in east.size()-1:
		if i != 9 and (i<14 or i>=23): skirt(east[i],east[i+1])
	# Leave a break on the outside of the bend for the trailhead kiosk.
	cable_rail(east.slice(0,7),2.6)
	var rail_points := east.slice(-5)
	rail_points.reverse()
	cable_rail(rail_points,2.23)
	pier(east[-1]+axis*.42-side*.31,axis)
	pier(east[0]+axis*.38+side*.295,axis)
	# Keep the lower level open all the way to the doors.
	if not far:
		for i in range(18,26):
			var angle := i*TAU/40.
			var next := (i+1)*TAU/40.
			var p := radial(angle)
			var q := radial(next)
			var r := 9.42
			tone(Color("996744"))
			quad(p*r+U*.005,q*r+U*.005,q*(r+.12)+U*.005,p*(r+.12)+U*.005,U)

# The river-facing wall is recessed almost four metres under the
# overlook. Dark glass between the granite piers catches the tree line.
func drum():
	var bays := 20
	for i in bays:
		var a := radial(TAU*i/bays)*HOUSE
		var b := radial(TAU*(i+1)/bays)*HOUSE
		var dir := (a+b).normalized()
		var edge := a.direction_to(b)
		var rot := Basis(edge,U,edge.cross(U))
		var center := (a+b)*.5
		masonry(a-U*3.1,b-U*3.1,TOP+2.84,STONE,float(i)*a.distance_to(b))
		guard(a,b,TOP-.22,3.1)
		if far: continue
		rail(a+U*.166,b+U*.166,.134,.332,Color("8d765e"))
		rail(a+U*2.81,b+U*2.81,.085,.15,BRONZE)
		if i<6 or i>11: continue
		guard(center-edge*.749+dir*.19,center+edge*.749+dir*.19,2.65)
		var sill := .087 if i in [7,10] else .42
		var span := 2.48-sill
		var p := center+dir*.067+U*(sill+span*.5)
		plank(p,Vector3(1.485,span+.14,.164),INK,rot)
		plank(p+dir*.091,Vector3(1.332,span,.038),GLASS,rot,0.,PANES)
		for h: float in [sill,2.024,2.48]:
			plank(center+dir*.175+U*h,Vector3(1.429,.075,.08),BLUE,rot)
		plank(center+dir*.18+U*((sill+2.036)*.5),Vector3(.047,2.04-sill,.05),INK,rot)
		if sill < .4:
			for sign_x: float in [-1.,1.]:
				plank(center+dir*.25+U*1.05+edge*sign_x*.13,Vector3(.039,.61,.05),BRASS,rot)
		plank(center+dir*.117+U*2.603,Vector3(1.644,.163,.29),CAP,rot)
		var lamp := a+dir*.193+U*2.36
		plank(lamp,Vector3(.238,.402,.267),SLATE,rot)
		plank(lamp+dir*.106,Vector3(.209,.22,.136),CREAM,rot,1.18)
		for lateral: float in [-.094,.094]:
			plank(lamp+dir*.177+edge*lateral,Vector3(.022,.23,.026),BRONZE,rot)
		plank(lamp+U*.211,Vector3(.29,.052,.312),BRONZE,rot)
		tone(Color("b4824c"),.68)
		quad(lamp-U*.21+X*.09,lamp-U*.21+Z*.09,lamp-U*.21-X*.09,lamp-U*.21-Z*.09,-U)

func terrace():
	var n := 40 if far else SITE.SIDES
	var edge := []
	for i in range(1,n-n/20+2):
		var angle := -PI*.45 + float(i-1)*TAU/n
		edge.append(radial(angle)*RIM + U*TOP)
	# The last edge is the straight, open chord at the boardwalk.
	var circle := []
	var balustrade := []
	for i in edge.size():
		var a: Vector3 = edge[i]
		var b: Vector3 = edge[(i+1)%edge.size()]
		var r := (a+b-U*TOP*2.).normalized()
		var top := U*TOP
		paving(top,a,b,Color("dfc8a4"),TERRACE)
		tone(Color("b18c61"))
		for v in [b,a,top]: vertex(v-U*.283,-U)
		tone(CAP)
		quad(b,a,a-U*.283,b-U*.283,r)
		circle.append(a)
		if i%2 == 0 or far: balustrade.append(top+(a-top)*.989)
		if i == edge.size()-1: continue
		if not far:
			tone(PEARL)
			quad(b+r*.016+U*.006,a+r*.016+U*.006,a+r*.016-U*.087,b+r*.016-U*.087,r)
			tone(BRONZE)
			quad(b+r*.014-U*.178,a+r*.014-U*.178,a+r*.014-U*.271,b+r*.014-U*.271,r)
			if i%4 == 0:
				var inner := r*(HOUSE-.09)+U*(TOP-.412)
				var outer := r*(RIM-.18)+U*(TOP-.362)
				rail(inner,outer,.149,.22,Color("c59968"))
				if i%8==0: plank(outer-r*.42-U*.102,Vector3(.116,.094,.118),CREAM,Basis.IDENTITY,.72)
	cable_rail(balustrade,2.87)
	# The route around the rotunda stays below the overhang. Register
	# the roof's centre and its boardwalk independently of the low route.
	# A point and a radius give each lower path priority throughout
	# the overhang. The upper level is selected explicitly by near_y.
	path_record(U*TOP,U*TOP,RIM+.01,circle)
	if far: return
	medallion()
	for i in [1,5,9,13,17,21,25,34,38]:
		var angle: float = TAU*i/40.
		seat(radial(angle)*9.19+U*TOP,angle)
	for i in [3,11,19,27,33,36]:
		var p := radial(TAU*i/40.)*9.63+U*TOP
		rise(p,[[0.,.235],[.084,.296,SLATE],[.45,.405,BRONZE],[.486,.412,CAP],[.556,.425,BLUE]],9)
		disk(p+U*.56,.394,BARK,9)
		planter_box(p+U*.64,i)
		block(p+U*.276,Vector3(.616,.552,.616))

# Low dogwood planters, clear of the view across the river.
func planter_box(p: Vector3, seed_value: int):
	sphere(p,Vector3(.41,.235,.405),MOSS,7)
	for i in 7:
		var d := radial(i*TAU/7.+seed_value)
		var e := d.cross(U)
		var c := p+d*.327+U*.081
		var leaf := c+d*.173-U*(.097+.147*float(i%2))
		tone(LEAVES[(seed_value+i)%4])
		quad(p,c+e*.131,leaf,c-e*.131,d+U*.4)
		var tint: Color = [CREAM,Color("ed754e"),GOLD][(seed_value+i/3)%3]
		petunia(c+U*.073,.105,d+U*.75,tint)
		if i%2: petunia(c-d*.222+U*.089,.114,d+U*1.54,CREAM)

func seat(p: Vector3,angle: float):
	var d := radial(angle)
	var e := d.cross(U)
	var rot := Basis(e,U,-d)
	for j in 5:
		var offset := d*(float(j-2)*.099)
		plank(p+offset+U*.466,Vector3(1.96,.068,.088),[TIMBER,SUNWOOD,CHERRY][j%3],rot)
	for j in 3:
		plank(p+d*(.236+j*.021)+U*(.683+j*.121),Vector3(1.96,.112,.053),[CHERRY,TIMBER,SUNWOOD][j],rot*Basis(X,-.15))
	for sign_x: float in [-1.,1.]:
		var c := p+e*sign_x*.724
		plank(c+U*.203,Vector3(.082,.44,.388),SLATE,rot)
		plank(c+U*.046,Vector3(.181,.09,.522),BRONZE,rot)
		rail(c+U*.361+d*.19,c+U*.975+d*.322,.068,.06,INK)
		plank(c+U*.635,Vector3(.079,.051,.48),BRASS,rot)
		plank(c+U*.557-d*.138,Vector3(.062,.181,.05),INK,rot)
	block(p+U*.236,Vector3(1.96,.472,.511),rot)
	block(p+U*.702+d*.247,Vector3(1.96,.464,.121),rot)

# Pavers and an inlaid dogwood echo the radial steelwork above.
func medallion():
	var c := U*(TOP+.004)
	for band in [[3.05,2.94,BRONZE],[2.94,2.78,CREAM],[2.78,2.51,BLUE],[2.51,2.43,Color("bc7549")]]:
		tone(band[2])
		for i in 64:
			var a := radial(TAU*i/64.)
			var b := radial(TAU*(i+1)/64.)
			quad(c+a*band[0],c+b*band[0],c+b*band[1],c+a*band[1],U)
	disk(c,2.43,Color("efcf9f"),64)
	for i in 32:
		var d := radial(TAU*i/32.)
		var e := U.cross(d)
		tone(GOLD if i%2==0 else CREAM)
		var a := c+U*.003
		quad(a+d*2.584,a+d*2.647+e*.104,a+d*2.715,a+d*2.647-e*.104,U)
		if i%4 != 0: continue
		tone(Color("528778") if i%8 else BLUE)
		quad(a+d*.223,a+d*1.413+e*.46,a+d*2.222,a+d*1.413-e*.46,U)
		tone(Color("8ca87a") if i%8 else Color("d68342"))
		quad(a+d*.334+U*.003,a+d*1.41+e*.276+U*.003,a+d*1.974+U*.003,a+d*1.41-e*.276+U*.003,U)
	for i in 4:
		var d := radial(TAU*i/4.+PI*.125)
		var e := U.cross(d)
		var a := c+U*.009
		tone(PEARL)
		var prev := a
		for k in range(1,17):
			var phi := k*TAU/16.
			var p := a+d*(.74-.73*cos(phi))+e*.445*sin(phi)
			if k>1:
				for v in [a,prev,p]: vertex(v,U)
			prev = p
	disk(c+U*.012,.397,BRONZE,16)
	disk(c+U*.015,.262,GOLD,16)

# A continuous tube with shared rings follows each bent spar from the
# perimeter hoop to the small oculus. No facets or gaps at the bends.
func bent(points: Array, lateral: Vector3, radius: float, count: int, tip_scale := 1.):
	tone(PEARL,0.,CROWN)
	var last := []
	var last_size := radius
	for i in points.size():
		var size := radius * lerpf(1.,tip_scale,smoothstep(.45,1.,float(i)/(points.size()-1)))
		var t: Vector3 = points[mini(points.size()-1,i+1)]-points[maxi(0,i-1)]
		var across := t.cross(lateral).normalized()
		var ring := []
		for j in count:
			var a := TAU*j/count
			ring.append(lateral*cos(a)+across*sin(a))
		if i:
			for j in count:
				var k := (j+1)%count
				var a: Vector3 = points[i-1]
				var b: Vector3 = points[i]
				vertex(a+last[j]*last_size,last[j])
				vertex(b+ring[j]*size,ring[j])
				vertex(a+last[k]*last_size,last[k])
				vertex(a+last[k]*last_size,last[k])
				vertex(b+ring[j]*size,ring[j])
				vertex(b+ring[k]*size,ring[k])
		last = ring
		last_size = size

func spire():
	var ribs := 24 if far else 32
	var steps := 5 if far else 12
	var high := EAVE+8.85
	var hub := U*high
	for i in ribs:
		var d := radial(i*TAU/ribs)
		var end := radial((i+1)*TAU/ribs)
		var foot := d*RING+U*EAVE
		var spine := []
		for j in steps+1:
			var t := float(j)/steps
			spine.append(foot.bezier_interpolate(d*4.62+U*(EAVE+1.192),d*1.79+U*(high-4.32),hub+d*(.076 if far else .597),t))
		bent(spine,d.cross(U),.084 if far else .073,3 if far else 6,.79 if far else .58)
		taper(foot,end*RING+U*EAVE,.109,.109,4 if far else 7,PEARL,CROWN)
		if far: continue
		taper(hub+d*.597,hub+end*.597,.127,.127,6,PEARL,CROWN)
		if i%4 == 0:
			taper(hub+d*.53,hub+U*2.58,.057,.032,5,SILVER,CROWN)
		if i%8 == 0: pipe(hub,hub+d*.587,.052,BRASS,5)
	# The shafts branch into paired arches, with a clear central approach.
	for i in 4:
		var theta := TAU*(i+.5)/4.
		var d := radial(theta)
		var foot := d*RING+U*TOP
		var fork := foot+U*1.76
		taper(foot,fork,.119,.104,7,PEARL,CROWN)
		block(foot+U*1.36,Vector3(.251,2.72,.251))
		if not far:
			rise(foot,[[0.,.246],[.07,.246,BRONZE],[.145,.167,BRASS],[.358,.127,SILVER]],8)
			disk(foot+U*.013,.37,BLUE,12)
		for polarity: float in [-1.,1.]:
			var side := radial(theta+.311*polarity)*RING+U*EAVE
			var plane := (side-fork).cross(U).normalized()
			var curve := []
			var samples := 3 if far else 7
			for j in samples+1:
				curve.append(fork.bezier_interpolate(fork+U*1.067,side.lerp(foot+U*3.52,.52),side,float(j)/samples))
			bent(curve,plane,.096,3 if far else 6)
		if not far:
			taper(foot+U*3.52,d*RING+U*(EAVE+.116),.116,.125,5,BRASS,.5)
			plank(fork+U*.11,Vector3(.197,.095,.199),BRASS)
	rise(hub,[[0.,.115],[.485,.088,BRASS],[2.72,.045,SILVER],[3.01,.008,GOLD]],6)
	if not far: sphere(hub+U*2.64,Vector3.ONE*.135,GOLD,7)

# The upper public walk turns north off trail 52, swings back toward
# the river, then meets the open chord of the balcony. The cross section
# remains level across the bend, even over the steep side of the bank.
func boardwalk():
	var half := RIM*sin(PI*.05)
	var end := SITE.COURT-Vector2.DOWN*RIM*cos(PI*.05)
	# Branch from the side of the city path, leaving the original
	# north exit to the parking lot entirely unobstructed.
	var bend := Vector2(313.65,434.88)
	var count := 12 if far else 28
	var path := []
	var length := 0.
	var arc := PackedFloat32Array([0.])
	for i in count+1:
		var u := float(i)*2./count
		var p := SITE.ENTRY.bezier_interpolate(Vector2(316.8767,440.0978),Vector2(317.37,434.88),bend,u) if u<1. else \
				bend.bezier_interpolate(Vector2(308.30,434.88),end-Vector2.DOWN*1.60,end,u-1.)
		path.append(at(p))
		if i>0:
			length += path[i-1].distance_to(path[i])
			arc.append(length)
	var left := []
	var right := []
	for i in count+1:
		var u := float(arc[i])/length
		var dir: Vector3 = path[mini(count,i+1)]-path[maxi(0,i-1)]
		if i==0: dir = Vector3(-.9703,0.,-.24175)
		if i==count: dir = Z
		var side := dir.cross(U).normalized()
		var p: Vector3 = path[i]+U*lerpf(SITE.ENTRY_Y-SITE.EAST,TOP,u-.022*sin(TAU*u))
		left.append(p-half*side)
		right.append(p+half*side)
		if not i:
			# End the sill exactly on the surveyed outside edge of gis_414_0.
			left[0] = at(Vector2(319.6235,442.4412),-9.976-SITE.EAST)
			right[0] = at(Vector2(320.369,439.287),-9.966-SITE.EAST)
			rail(left[0]-U*.029,right[0]-U*.029,.125,.071,BRONZE)
			continue
		var a: Vector3 = left[i-1]
		var b: Vector3 = right[i-1]
		var c: Vector3 = right[i]
		var d: Vector3 = left[i]
		if not far: floors.append_array([a,b,c,a,c,d])
		path_record((a+b)*.5,p,half+.075,[a,b,c,d])
		var normal := ((b-a).cross(d-a)).normalized()
		if normal.y<0.: normal = -normal
		tone(BARK)
		quad(a-U*.024,d-U*.024,c-U*.024,b-U*.024,normal)
		var planks := 1 if far else maxi(2,roundi((arc[i]-arc[i-1])/.175))
		for j in planks:
			var u0 := (float(j)+.019)/planks
			var u1 := (float(j)+.981)/planks
			var x0 := a.lerp(d,u0)
			var x1 := a.lerp(d,u1)
			var z0 := b.lerp(c,u0)
			var z1 := b.lerp(c,u1)
			var tint := TIMBER if far else [TIMBER,Color("a86e48"),Color("996349"),Color("ad7a57"),Color("8c583c")][rng.randi()%5] as Color
			tone(tint,0.,WOOD)
			for index in [0,2,1,0,3,2]:
				var v: Vector3 = [x0,z0,z1,x1][index]
				textured(v,normal,Vector2(half if index in [1,2] else -half,float(i*6+j)+(.171 if index>1 else 0.)))
			if not far:
				tone(CHERRY)
				quad(x1,z1,z1-U*.034,x1-U*.034,dir.normalized())
		if i%4 == 0 or i==1:
			rail(d-U*.296,c-U*.296,.196,.267,BARK)
			for foot: Vector3 in [d.lerp(c,.12),d.lerp(c,.88)]:
				# The bearer supports the boards. Stop the post inside it
				# so its uphill corners never show through a sloped plank.
				foot -= U*.184
				var h := foot.y-ground(foot)+.35
				plank(foot-U*h*.5,Vector3(.253,h,.253),CHERRY)
				block(foot-U*h*.5,Vector3(.234,h,.234))
				if not far and h>1.:
					rail(foot-U*1.16,p-U*.32,.125,.134,TIMBER)
	for line: Array in [left,right]:
		for i in count+1:
			var v: Vector3 = line[i]
			var inward := (right[i]-left[i]).normalized() as Vector3
			if line==right: inward = -inward
			var post := v+inward*.067
			if i%2==0:
				plank(post+U*.411,Vector3(.151,1.423,.155),CHERRY)
				if not far:
					plank(post+U*1.122,Vector3(.194,.054,.202),BRONZE)
					for y: float in [.28,.94]:
						taper(post+inward*.07+U*y,post+inward*.101+U*y,.023,.022,5,BRASS)
			if i==0: continue
			var q: Vector3 = line[i-1]
			var n := (left[i-1]-right[i-1]).normalized() as Vector3
			if line==left: n = -n
			guard(q+n*.064,post,1.13)
			rail(q-U*.151,v-U*.151,.182,.285,BARK)
			rail(q+n*.064+U*1.101,post+U*1.101,.176,.112,SUNWOOD)
			if far: continue
			rail(q+n*.058+U*.44,post+U*.44,.087,.151,TIMBER)
			rail(q+n*.049+U*.99,v+inward*.049+U*.99,.121,.148,TIMBER)
			rail(q+n*.059+U*.092,v+inward*.059+U*.092,.117,.14,CHERRY)
			pipe(q+n*.197+U*.829,v+inward*.197+U*.829,.037,INK,6)
			if i%2==0: pipe(post+U*.776,post+U*.825+inward*.129,.023,IRON,5)
			for y: float in [.206,.33,.59,.71]:
				tone(SLATE)
				var start := q+n*.038+U*y
				var finish := v+inward*.038+U*y
				quad(start,finish,finish+U*.017,start+U*.017,inward)

func gardens():
	# Drift planting on the west apron and at the foot of the rotunda.
	for row in [
			[Vector2(266.,411.3),Vector2(261.7,406.6),.85],
			[Vector2(259.8,419.2),Vector2(254.1,412.9),.72],
			[Vector2(295.7,443.73),Vector2(302.2,445.94),.64],
			[Vector2(305.87,462.84),Vector2(311.3,462.04),.56],
			[Vector2(292.47,450.76),Vector2(293.41,456.9),.57]]:
		var a := at(row[0])
		var b := at(row[1])
		var amount := floori(a.distance_to(b)/.81)
		for i in amount:
			var p := a.lerp(b,(i+.5)/amount)
			p.y = ground(p)
			var r: float = row[2]*rng.randf_range(.84,1.16)
			var col: Color = [Color("467138"),Color("78953a"),Color("568042"),MOSS][(i+1)%4]
			sphere(p+U*r*.32,Vector3(r,.849*r,r*.93),col,6)
			for k in 5:
				var d := radial(TAU*k/5.+i*1.443)
				var c := p+r*(d*.43+U*.96)
				var v := d.cross(U)
				tone(LEAVES[(i+k)%4])
				quad(c-U*.34,c+d*.16-v*.095,c+d*.33+U*.192,c+d*.16+v*.095,d+U)
				if k%2: continue
				var tint: Color = [Color("ec6b53"),GOLD,CREAM][(i/3)%3]
				petunia(c+U*.094,rng.randf_range(.102,.191),d+U*.28,tint)

# The curve below the balcony follows the granite garden wall on the
# upstream side. Leave a strip between the planting and the cable posts.
func border():
	var line := [at(Vector2(297.68,445.91)),at(Vector2(299.82,446.78)),
		at(Vector2(302.08,446.88)),at(Vector2(304.43,446.72)),at(Vector2(306.1,446.82))]
	var u := 0.
	for i in line.size()-1:
		var a: Vector3 = line[i]
		var b: Vector3 = line[i+1]
		var dir := a.direction_to(b)
		var normal := dir.cross(U)
		var d := normal*.186
		var cap := U*.591
		masonry(b+d-U*.35,a+d-U*.35,.943,STONE,u)
		masonry(a-d-U*.35,b-d-U*.35,.943,STONE,u)
		guard(a+d,b+d,.64,.35)
		guard(b-d,a-d,.64,.35)
		rail(a+cap-dir*.029,b+cap+dir*.029,.476,.104,CAP)
		for t in [a,b]:
			guard(t-d,t+d,.64,.35)
			masonry(t-d-U*.35,t+d-U*.35,.943,STONE,u)
		cap += U*.052
		barriers.append_array([a-d+cap,a+d+cap,b+d+cap,a-d+cap,b+d+cap,b-d+cap])
		u += a.distance_to(b)
	# Dogwoods and flowering azaleas frame the lower windows without
	# blocking sight lines between the two levels.
	for row in [
			[Vector2(296.9,442.6),Vector2(301.,442.4),1.08],
			[Vector2(301.,442.55),Vector2(306.45,443.09),1.57],
			[Vector2(301.1,445.2),Vector2(305.84,445.55),1.08],
			[Vector2(301.9,440.6),Vector2(306.9,439.),1.22],
			[Vector2(305.93,436.5),Vector2(307.55,432.59),.92]]:
		var a := at(row[0])
		var b := at(row[1])
		var n := ceili(a.distance_to(b)/1.25)
		for i in n:
			var p := a.lerp(b,(i+.5)/n)
			p.y = ground(p)
			var r: float = row[2]*rng.randf_range(.79,1.12)
			var leaf: Color = [Color("5e883b"),Color("40714a"),Color("85a540"),Color("5b833d")][i%4]
			sphere(p+U*.39*r,Vector3(r,r*.83,r),leaf,7)
			for j in 3:
				var d := radial(2.08*j+i*1.4)
				var v := p+(d*.526+U*.87)*r
				sphere(v, Vector3(.51,.397,.526)*r,leaf.lightened(rng.randf_range(.04,.17)),5)
				if (i+j)%3==1:
					petunia(v+d*.387*r+U*.294*r,.17,d+U*.61,CREAM if j==1 else Color("f1837d"))
