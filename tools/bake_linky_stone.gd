extends "res://../tools/bake_unity_garden.gd"
## Children's Garden at the bend of Reedy View Drive. Approach, circular
## path and river connection traced from Greenville County 2023 imagery.
## Architectural details from the Linky Stone Park reference photos.
## godot --headless --path game -s ../tools/bake_linky_stone.gd -- --write
const PARK = preload("res://world/linky_stone.gd")
const LIME := Color("c5ce63")
const WOOD := Color("70442e")
const CLOVE := Color("884026")
const CANNA := [Color("bb3420"),Color("eb5030"),Color("f87336"),Color("f53929")]
const LEAF := [Color("3b6c31"),Color("73943e"),Color("9caa48"),Color("285634")]

func bake():
	rng.seed = 13554
	save = "--write" in OS.get_cmdline_user_args()
	city = load("res://world/world_builder.gd").new()
	city.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	city.terrain = load("res://world/terrain.gd").new(true)
	city.prepare_ground_raster(false)
	var success := true
	for section in ["garden_entrance","garden_borders","viaduct_beds","river_meadow"]:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		call(section)
		surface.index()
		material = ShaderMaterial.new()
		var shader := "ironwork" if section.begins_with("garden") else "switchgrass"
		material.shader = load(DEST+shader+".gdshader")
		var baked := surface.commit()
		baked.surface_set_material(0,material)
		print("LINKY ",section," ",baked.surface_get_array_index_len(0)/3," faces ",baked.get_aabb())
		if save: success = ResourceSaver.save(baked,DEST+section+".res",ResourceSaver.FLAG_COMPRESS)==OK and success
	city.terrain.free()
	city.free()
	quit(0 if success else 1)

func walk_at(q: Vector2, lift: float) -> Vector3:
	return PARK.at(q,city.terrain.height(q.x,q.y)+lift)

func garden_entrance():
	# Three brick piers on each side of a vine-covered wood arbor.
	xf = Transform3D(PARK.axes(PARK.ARCH_YAW),walk_at(PARK.ARCH,PARK.ARCH_LIFT))
	for side: float in [-1.,1.]:
		for n in 3:
			var p:=Vector3(side*1.98,0.,(n-1)*2.47)
			plank(p-U*.35,Vector3(.719,3.12,.719),CLOVE)
			for course in range(-10,10):
				plank(p+U*(.034+.12*course),Vector3(.74,.105,.74),[BRICK,TERRA,CLOVE][(n+course)%3])
			plank(p+U*1.24,Vector3(.831,.127,.831),SAND)
			plank(p+U*1.97,Vector3(.334,1.4,.334),WOOD)
			for k: float in [-1.,1.]:
				rail(p+U*2.05,p+Z*.59*k+U*2.728,.136,.153,CHERRY)
		for e: float in [-1.,1.]:
			plank(X*side*1.98+X*e*.184+U*2.696,Vector3(.168,.25,6.35),CEDAR)
		for j in 8:
			var q:=X*(side*rng.randf_range(1.56,2.06))+Z*(j*.79-2.75)+U*2.86
			sphere(q,Vector3(.664,.251,.78),LEAF[(j+2)%4],6)
			for k in 3:
				sphere(q+Vector3(side*.39,-rng.randf_range(.12,.46),k*.241),Vector3(.238,.273,.233),LEAF[(k+j)%4],5)
	for i in 13:
		plank(Vector3(0,2.893,(i-6)*.48),Vector3(5.24,.203,.115),CHERRY)
	# Weatherboard pickets with pointed tops echo the storybook garden.
	for side: float in [-1.,1.]:
		var mid:=X*side*4.53+Z*2.48
		for y in [.35,.927]:
			plank(mid+U*y,Vector3(4.5,.114,.14),SAND)
		for i in 19:
			var p:=mid+X*(i-9)*.232
			var h:=1.374+.107*cos((i-9)*.35)
			plank(p+U*(h-1.79)*.5,Vector3(.202,h+1.79,.086),CREAM)
			plank(p+U*h,Vector3(.136,.136,.086),CREAM,Basis(Z,PI*.25))
		for shift: float in [-1.,1.]:
			plank(mid+X*shift*2.23-U*.17,Vector3(.172,3.364,.172),CREAM)
			sphere(mid+X*shift*2.23+U*1.583,Vector3(.141,.127,.141),CREAM)
		mural(mid+Z*.103+U*(.172 if side<0. else .0),side)
		var axis:=PARK.axes(PARK.ARCH_YAW)
		var origin:=PARK.at(PARK.ARCH,0.)
		for i in 13:
			var slope:=origin+axis*(mid+X*(i-6)*.34+Z*.283)
			var pos:=Vector2(slope.x+PARK.BASE.x,slope.z+PARK.BASE.z)
			var leaf:=xf.affine_inverse()*walk_at(pos,.16)
			var h:=maxf(.11,-leaf.y*.44) if side>0. else .121
			sphere(leaf+U*(h*.54 if side>0. else -.084),Vector3(.375,h+.19,.317),LEAF[i%4],6)
			if i%2: petunia(leaf+U*(h*1.31+.12 if side>0. else .169)+Z*.218,.148,Z,PETALS[(i+2)%5])
			if leaf.y<-.417: canna(leaf+Z*.04,maxf(.619,-leaf.y+.02))
	gingerbread()
	xf=Transform3D(PARK.axes(),walk_at(PARK.GATE,0.))
	for side: float in [-1.,1.]:
		plank(X*1.26*side+U*.635,Vector3(.153,2.04,.15),WOOD)
		plank(X*1.26*side+U*1.69,Vector3(.224,.079,.194),COPPER)
		sphere(X*1.26*side+U*1.79,Vector3(.086,.086,.086),GOLD)
	plank(U*1.232,Vector3(2.81,.803,.17),WOOD)
	plank(U*1.232+Z*.045,Vector3(2.67,.689,.138),GOLD)
	plank(U*1.232+Z*.086,Vector3(2.626,.641,.096),IVY)
	xf=Transform3D.IDENTITY

func garden_borders():
	pier_art()
	terrace_beds()
	# A low retaining lip around the central azalea bed.
	for i in 24:
		var a := TAU*i/24.
		var q: Vector2 = PARK.RING+Vector2.from_angle(a)*4.71
		var pt := walk_at(q,.055)
		plank(pt,Vector3(.27,.36,1.243),SAND if i%3 else ASPEN,Basis(U,-a))
	for path in PARK.RAILS:
		var a: Vector2 = path[0]
		var b: Vector2 = path[1]
		var spans := ceili(a.distance_to(b)/2.36)
		for i in spans+1:
			var q := a.lerp(b,float(i)/spans)
			var p := walk_at(q,0.)
			plank(p+U*.33,Vector3(.12,1.27,.12),WOOD,Basis(U,PARK.YAW))
			if i==0: continue
			var last:=walk_at(a.lerp(b,float(i-1)/spans),0.)
			for height in [.36,.857]:
				rail(last+U*height,p+U*height,.083,.143,CHERRY)
		for n in ceili(a.distance_to(b)*1.67):
			var q := a.lerp(b,(n+.5)/ceilf(a.distance_to(b)*1.67))
			var normal := Vector2(-.52,.854)
			canna(walk_at(q-normal*rng.randf_range(.18,.48),.047),rng.randf_range(1.33,2.09))
			sphere(walk_at(q+normal*.12,.188),Vector3(.46,.317,.51),LEAF[n%4],5)
	for i in 31:
		var radial:=Vector2.from_angle(TAU*i/31.)
		var q: Vector2=PARK.RING+radial*4.17
		var p:=walk_at(q,.12)
		sphere(p,Vector3(.77,.384,.694),LEAF[(i+1)%4])
		for j in 4:
			var f:=Vector3(radial.x,.34,radial.y).rotated(U,rng.randf_range(-.65,.65))
			petunia(p+U*.304+f*.391,.229,f,[GOLD,ROSE,CREAM][i%3])

func canna(p:Vector3,h:float):
	var stem:=p+U*h+X*rng.randf_range(-.24,.24)
	pipe(p-U*.078,stem,.021,LEAF[1],4)
	for i in 7:
		var a:=rng.randf()*TAU
		var along:=Vector3(cos(a),0.,sin(a))
		var width:=along.cross(U)*rng.randf_range(.117,.183)
		var length:=rng.randf_range(.44,.79)
		var from:=p.lerp(stem,i*.084)
		var middle:=from+(along*.39+U*.61)*length
		var tip:=from+(along*.85+U*rng.randf_range(.12,.87))*length
		for side: float in [-1.,1.]:
			tone(LEAF[(i+int(side))%4].lightened(.077 if side>0 else 0.))
			var n:=(U+along*.3+width*side).normalized()
			var edge:=middle+width*side-U*.046
			for v in [from,middle,edge,edge,middle,tip]: vertex(v,n)
	for j in 4:
		var dir:=Vector3(.68,.36,0.).rotated(U,j*2.33)
		petunia(stem+U*(j*.058)+dir*.087,.114,dir,CANNA[j])

# Raised folk-art cutouts painted on the fence, all in the arbor mesh.
func mural(at: Vector3, side: float):
	var c:=at+U*.66
	if side<0.:
		# A brown marsh rabbit with a warm cream bib and two differently tilted ears.
		for e: float in [-1.,1.]:
			var a:=c+Vector3(.126*e,.256,0.)
			var b:=a+Vector3(e*(.173 if e>0 else .088),(.337 if e>0 else .395),0.)
			pipe(a,b,.101,CHERRY,8)
			pipe(a+Z*.069,b+Z*.069,.058,ROSE,8)
			disk(b,.104,CHERRY,12,Z)
		disk(c,.379,CEDAR,20,Z)
		disk(c+Z*.009,.34,COPPER,20,Z)
		for e: float in [-1.,1.]:
			disk(c+Z*.013-U*.098+X*.093*e,.136,CREAM,14,Z)
			disk(c+Vector3(e*.143,.048,.023),.048,INK,10,Z)
			disk(c+Vector3(e*.156,.062,.029),.016,CREAM,7,Z)
		disk(c-U*.036+Z*.025,.062,BRICK,9,Z)
	else:
		var axis:=Vector3(.385,-.923,0.)
		taper(c-axis*.32,c+axis*.443,.19,.024,10,Color("e77122"))
		for e in range(-1,2):
			var stem:=c-axis*.263
			taper(stem,stem+Vector3(e*.155-.099,.32,0.),.023,.085,7,LEAF[e+1])
	for sign:float in [-1.,1.]:
		for i in 2:
			var foot:=at+X*sign*(.903+i*.64)+Z*.019
			var h:=.672+i*.226
			var bud:=foot+U*h+X*sign*.12
			rail(foot-U*.294,bud,.043,.044,IVY)
			for k:float in [-1.,1.]:
				var pt:=foot+U*(h*.39+.076*k)+X*sign*.032
				taper(pt,pt+Vector3(k*.199,.131,0.),.026,.076,5,LEAF[i+1])
			petunia(bud+Z*.042,.217,Z,[GOLD,RED][i])

func gingerbread():
	# Cookie-brown weatherboards, overhanging pitched roof, icing drips
	# and candy cane trim from the Children's Garden playhouse.
	xf=Transform3D(PARK.axes(PARK.COTTAGE_YAW),walk_at(PARK.COTTAGE,0.))
	var biscuit:=Color("b36e42")
	var toast:=Color("9b552e")
	var sugar:=Color("fff1c3")
	var berry:=Color("c73428")
	var roof:=Color("46554d")
	plank(U*.72,Vector3(3.12,3.217,3.32),toast)
	plank(-U*.191,Vector3(3.285,.968,3.432),CEDAR)
	for row in 5:
		var y:=.32+.437*row
		plank(U*y,Vector3(3.15,.407,3.35),biscuit if row%2 else toast)
		plank(U*(y+.204),Vector3(3.18,.059,3.39),sugar)
	for i in 11:
		var y:=2.249+.072*i
		plank(U*y,Vector3(3.087-i*.278,.092,3.38),biscuit)
	for side:float in [-1.,1.]:
		for back:float in [-1.,1.]:
			var v:=X*1.549*side+Z*1.649*back
			pipe(v-U*.55,v+U*2.34,.098,sugar,8)
		# Narrow scalloped eaves and shadow courses on each slope.
		var ridge:=U*3.118
		var eave:=X*(1.869*side)+U*2.156
		rail(ridge,eave,3.931,.172,roof)
		for i in 7:
			var at:=ridge.lerp(eave,(i+.36)/7.)+U*.082
			plank(at,Vector3(.331,.071,3.917),[SHALE,roof,Color("425f57")][i%3],Basis(Z,-.412*side))
			for end:float in [-1.,1.]:
				var lip:=at+Z*end*1.986-U*.14
				sphere(lip,Vector3(.166,.18,.062),sugar,5)
		for end:float in [-1.,1.]:
			var z0:=Z*1.989*end
			rail(ridge+z0,eave+z0,.143,.225,sugar)
		rail(eave+Z*2.03,eave-Z*2.03,.111,.183,sugar)
		for j in 13:
			var at:=eave+Z*(j-6)*.307
			taper(at-U*.09,at-U*(.182+.141*sin(j*4.)*.76),.094,.037,6,sugar)
		# Red and cream sash windows with flower boxes.
		var base:=xf
		xf=xf*Transform3D(Basis(U,side*PI*.5),X*side*1.608)
		window(U*1.229)
		xf=base
	pipe(Vector3(0,3.125,-2.074),Vector3(0,3.125,2.074),.102,IVY,9)
	var gable:=U*2.518+Z*1.704
	disk(gable,.282,sugar,24,Z)
	disk(gable+Z*.012,.235,berry,24,Z)
	for i in 6:
		var axis:=X.rotated(Z,TAU*i/6.)
		pipe(gable+Z*.028, gable+axis*.218+Z*.028,.026,sugar,5)
	disk(gable+Z*.056,.066,SUN,10,Z)
	# A recessed door on the gable end with a diamond pane and brass pull.
	var door:=Z*1.721
	plank(door+U*1.045,Vector3(1.21,2.09,.164),CEDAR)
	for i in 7:
		plank(door+Vector3((i-3)*.151,1.055,.098),Vector3(.147,1.981,.073),IVY.darkened(.042*(i%3)))
	for side:float in [-1.,1.]:
		var bottom:=door+X*.605*side+Z*.103
		for i in 16:
			pipe(bottom+U*(i*.132),bottom+U*((i+1)*.132),.073,sugar if i%2 else berry,8)
	plank(door+U*2.109+Z*.075,Vector3(1.384,.132,.171),sugar)
	plank(door+U*1.531+Z*.157,Vector3(.5,.5,.067),sugar,Basis(Z,PI*.25))
	plank(door+U*1.531+Z*.198,Vector3(.392,.392,.068),GOLD,Basis(Z,PI*.25),.55)
	pipe(door+Vector3(-.449,.931,.122),door+Vector3(-.449,.931,.227),.035,BRASS)
	sphere(door+Vector3(-.449,.931,.248),Vector3.ONE*.078,GOLD,7)
	plank(door+Z*.144+U*.075,Vector3(1.646,.226,.61),SAND)
	for side:float in [-1.,1.]: cookie(door+U*1.163+X*1.087*side,side)
	xf=Transform3D.IDENTITY
	# Border the two sides of the short flight down to the cottage.
	# Closest edges stay beyond the wall, leaving the whole walk clear.
	var start:=Vector2(-236.65,-398.14)
	var corner:=Vector2(-232.63,-403.11)
	var end:=Vector2(-233.69,-406.76)
	for i in 17:
		var t:=float(i)/16.
		var at:=start.lerp(corner,t).lerp(corner.lerp(end,t),t)
		var perp:=start.lerp(corner,t).direction_to(corner.lerp(end,t)).orthogonal()
		for side:float in [-1.,1.]:
			var bank:=at+perp*(1.62*side)
			if side>0.: bank+=Vector2(-.55,-.44)
			if bank.distance_to(PARK.COTTAGE)<2.52 or i<3:continue
			var plant:=walk_at(bank,.236)
			var h:=lerpf(.827,.289,t)
			sphere(plant,Vector3(.682,h,.649),LEAF[(i+int(side))%4],7)
			for j in 3:
				var d:=Z.rotated(U,i*.667+j*2.094)
				petunia(plant+U*(h*.766)+d*.374,.185,d,PETALS[(i/3+int(side))%5])
	# A ring of small field stones along the foundation.
	for i in 12:
		var shift:=PARK.axes(PARK.COTTAGE_YAW)*Vector3(-1.782,0.,i*.304-1.534)
		fieldstone(PARK.COTTAGE+Vector2(shift.x,shift.z),rng.randf_range(.173,.193),SAND if i%2 else ASPEN)

func fieldstone(v:Vector2, radius:float, col:Color):
	var c:=walk_at(v,.068)
	var last:=walk_at(v+Vector2.RIGHT*radius,.072)
	for i in range(1,10):
		var q:=v+Vector2.from_angle(TAU*i/9.)*radius
		var current:=walk_at(q,.072)
		tone(col)
		for pt in [c,last,current]: vertex(pt,U)
		var n:=((last+current)*.5-c).normalized()
		tone(col.darkened(.276))
		for pt in [last,current,last-U*.254,current,current-U*.254,last-U*.254]:
			vertex(pt,n)
		last=current


func window(p: Vector3):
	plank(p,Vector3(1.451,1.133,.151),CEDAR)
	plank(p+Z*.081,Vector3(1.224,.903,.083),LAGOON,Basis.IDENTITY,.44,.27)
	for i in [-1.,1.,0.]:
		plank(p+X*i*.652+Z*.147,Vector3(.081,1.02,.074),CREAM)
		plank(p+U*i*.47+Z*.144,Vector3(1.363,.062,.071),CREAM)
	for side in [-1.,1.]:
		for i in 9:
			plank(p+X*side*.76+U*(i-4)*.126+Z*.082,Vector3(.123,.126,.157),RED if i%2 else CREAM)
	plank(p-U*.695+Z*.237,Vector3(1.533,.28,.427),CHERRY)
	for i in 8:
		var c:=p-U*.521+Z*.346+X*(i-3.5)*.176
		sphere(c,Vector3(.18,.143,.173),LEAF[i%4],5)
		petunia(c+Vector3(0,.091,.121),.121,Z,PETALS[i%3])

func cookie(c: Vector3,side:float):
	var biscuit:=Color("e39342")
	for k:float in [-1.,1.]:
		var ankle:=c+Vector3(k*.18,-.453,0.)
		var hand:=c+Vector3(k*.253,.128-.09*side*k,0.)
		for limb in [ankle,hand]:
			pipe(c,limb,.083,biscuit,8)
			disk(limb,.094,biscuit,10,Z)
			pipe(c.lerp(limb,.69),c.lerp(limb,.81),.091,CREAM,8)
	disk(c+U*.304,.188,biscuit,17,Z)
	for k:float in [-1.,1.]:
		disk(c+Vector3(k*.073,.347,.009),.027,INK,8,Z)
		disk(c+Vector3(0,k*.062,.126),.036,RED,8,Z)
		pipe(c+Vector3(.071*k,.248,.013),c+Vector3(0,.222,.013),.014,CREAM,4)
	plank(c+Z*.087-U*.089,Vector3(.242,.352,.064),SEA if side>0 else RED)

# Little bluestem, goldenrod and coneflowers in drifts. The garden walk is
# graded by FallsDistrict. The river verges stay on the underlying terrain.
# Reserve the first three metres on either side of the SRT centre line.
func viaduct_beds():
	verge(-312.,-253.,true)

func river_meadow():
	verge(-417.,-312.,false)

func verge(left:float, right:float, shaded:bool):
	var trail:=PackedVector2Array()
	var drives: Array=[]
	for road in city.world_json.roads:
		if not road.name in ["Reedy View Drive","West Broad Street","Richardson Street","South Hudson Street"]: continue
		var pts: Array=road.pts
		for j in range(1,pts.size()):
			var a:=Vector2(pts[j-1][0],pts[j-1][1])
			var b:=Vector2(pts[j][0],pts[j][1])
			drives.append([a,b])
	for idx in city.world_json.srt:
		var pts:Array=city.world_json.trail[int(idx)]
		if not [-247.6,-393.5] in pts:continue
		for point in pts:
			var q:=Vector2(point[0],point[1])
			if q.x>=-434. and q.x<=-246. and q.y>=-401. and q.y<=-295.:
				trail.append(q)
	if trail.size()<4:
		push_error("Missing Academy Street stretch of the Swamp Rabbit Trail")
		quit(1)
		return
	if trail[0].x>trail[-1].x: trail.reverse()
	var palette:=[Color("789352"),Color("4b773e"),Color("98b755"),Color("eff0b2")] if shaded else [
		Color("a0b446"),Color("87953b"),Color("c3ba57"),Color("e1ac4e")]
	var dist:=0.
	for k in range(1,trail.size()):
		var start:=trail[k-1]
		var end:=trail[k]
		var d:=start.direction_to(end)
		var side:=d.orthogonal()
		var len:=start.distance_to(end)
		for i in ceili(len/.56):
			var q:=start+d*i*.56
			if q.x<left or q.x>right: continue
			var walk:=dist+i*.56
			for sign:float in [-1.,1.]:
				# Leave drive and crosswalk approaches open. Smooth transitions
				# vary the space between the verge and the path.
				var drift:=sin(walk*.214+sign*3.79)+cos(walk*.417-sign*1.45)*.43
				var width:=2.55+drift*1.05
				if shaded and sign>0.:width*=.61
				var edge:=2.66+.57*cos(walk*.32+sign*.87)
				var plant:=q+sign*side*(edge+rng.randf_range(.18,width))
				var crown:=rng.randf_range(.584,.944)
				if not clear_ground(plant,trail,drives,shaded):continue
				var p:=walk_at(plant,-.054)
				var h:=rng.randf_range(.35,.88)*(1.+drift*.18)
				# Basal mass in tufted clumps. Keep the foreground edge soft.
				if i%2==0:
					tuft(p,crown,h,palette[rng.randi_range(0,2)])
				for j in 4:
					var b:=plant+d*rng.randf_range(-.54,.54)+side*rng.randf_range(-.47,.47)
					var pt:=walk_at(b,-.118)
					var grass:Color=palette[(i+j)%3]
					var stems:=rng.randf_range(.49,1.04)
					for blades in 5:
						var a:=rng.randf()*TAU
						var lean:=Vector3(cos(a),0.,sin(a))
						var w:=lean.cross(U)*rng.randf_range(.025,.065)
						var base:=pt+lean*.096
						var tip:=pt+U*h*stems+lean*rng.randf_range(.214,.585)
						var normal:=(U+lean*.6).normalized()
						tone(grass.darkened(.35),.0)
						vertex(base-w,normal)
						vertex(base+w,normal)
						tone(grass.lightened(.089),1.)
						vertex(tip,(normal+U*.3).normalized())
					if drift<-.33 and j!=1: continue
					if (j+i)%4==0:
						var tone_id:=int(walk*.239+sign*1.2)
						coneflower(pt,h*(.61+stems*.62),PETALS[tone_id%5] if not shaded else [GOLD,CREAM,ROSE][tone_id%3])
		dist+=len

func clear_ground(q:Vector2, trail:PackedVector2Array, drives:Array, shaded:bool)->bool:
	for i in range(1,trail.size()):
		if Geometry2D.get_closest_point_to_segment(q,trail[i-1],trail[i]).distance_to(q)<2.89: return false
	if shaded and q.y< -388.4:return false
	for pair in drives:
		if Geometry2D.get_closest_point_to_segment(q,pair[0],pair[1]).distance_to(q)<5.23: return false
	return true

func tuft(p:Vector3,r:float,h:float,c:Color):
	var last:=X
	for i in 7:
		var dir:=X.rotated(U,(i+1)*TAU/7.)
		tone(c.darkened(.234),.0)
		vertex(p+r*last,(U+last).normalized())
		vertex(p+r*dir,(U+dir).normalized())
		tone(c,.22)
		vertex(p+U*h*.674,U)
		last=dir

func coneflower(p:Vector3,h:float,c:Color):
	var lean:=Z.rotated(U,rng.randf()*TAU)
	var pt:=p+U*h+lean*.179
	var w:=lean.cross(U)*.022
	var n:=(U+lean).normalized()
	tone(LEAF[0],0.)
	vertex(p-w,n)
	vertex(p+w,n)
	tone(LEAF[1],1.)
	vertex(pt,n)
	var r:=rng.randf_range(.082,.149)
	var up:=(U+lean*.81).normalized()
	var u:=up.cross(Z).normalized()
	var v:=up.cross(u)
	var last:=pt+u*r
	for i in 14:
		var t:=(i+1.)*TAU/14.
		var edge:=pt+(cos(t)*u+sin(t)*v)*r*(1. if i%2 else .67)
		var hue:=c if i%2 else c.darkened(.075)
		tone(hue,1.)
		for e in [pt-up*.023,last,edge]:vertex(e,up)
		last=edge
	tone(CLOVE,1.)
	for i in 5:
		vertex(pt+up*.037,up)
		for j in [i,i+1]:
			vertex(pt+(cos(j*TAU/5.)*u+sin(j*TAU/5.)*v)*r*.393,up)

# Raised flower medallions follow the ellipse of the actual Academy
# supports. Use the surveyed pier centres and orientation. The two
# nearest the bike trail carry a trail of blooms around the river band.
func pier_art():
	var grade:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/path_grade.json"))
	for bridge in grade.bridges:
		if bridge.name!="South Academy Street":continue
		for support in bridge.piers:
			if support.cols[0][1]<-424. or support.cols[0][1]>-384.:continue
			var forward:=Vector3(support.dir[0],0.,support.dir[1])
			for col in support.cols:
				var foot:=PARK.at(Vector2(col[0],col[1]),col[2])
				xf=Transform3D(Basis.looking_at(forward),foot)
				for j in 7:
					var t:=TAU*j/7.+foot.z
					var y:=1.37+.84*float(j%2)+.319*cos(t*2.)
					bloom(t,y,.245 if j%2 else .15,CREAM if j%2 else GOLD)
	xf=Transform3D.IDENTITY

func painted_point(p:Vector2, lift:float):
	var d:=Vector3(cos(p.x),0.,sin(p.x))
	vertex(Vector3(.55*d.x,p.y,.7*d.z)+d*lift,Vector3(.7*d.x,0.,.55*d.z))

func bloom(t:float,y:float,r:float, hue:Color):
	var c:=Vector2(t,y)
	for z in 2:
		var n:=30 if z==0 else 9
		var lift:=.012+z*.007
		tone(hue if z==0 else TERRA)
		for i in n:
			painted_point(c,lift)
			for k in [i,i+1]:
				var a:float=TAU*k/n
				var radius:=r*((.69-.31*cos(a*5.)) if z==0 else .249)
				painted_point(c+Vector2(cos(a)*1.54,sin(a))*radius,lift)

func terrace_beds():
	# Underplanting beds at the long edges of the raised walk, with
	# arching leaves and small new growth between larger mound shapes.
	var rows:=[
		[Vector2(-236.89,-400.8),Vector2(-234.83,-403.2),.884,7],
		[Vector2(-234.12,-399.06),Vector2(-228.12,-394.61),.704,10],
		[Vector2(-243.31,-399.55),Vector2(-247.71,-403.45),.589,9],
		[Vector2(-251.84,-408.62),Vector2(-266.42,-409.28),.466,17],
		[Vector2(-245.71,-397.73),Vector2(-242.87,-395.95),.673,6],
		[Vector2(-254.23,-392.66),Vector2(-263.36,-379.7),.705,22],
	]
	for row in rows:
		var a:Vector2=row[0]
		var b:Vector2=row[1]
		for i in int(row[3]):
			var q:=a.lerp(b,(i+.5)/float(row[3]))
			var rootlet:=walk_at(q,.137)
			var h:float=row[2]*rng.randf_range(.83,1.22)
			if row==rows[0]: h*=1.53-i*.114
			var green:Color=LEAF[(i+3)%4]
			sphere(rootlet,Vector3(.762,h,.703),green,7)
			for j in 11:
				var angle:=j*2.473
				var d:=X.rotated(U,angle)
				var w:=d.cross(U)*.123
				var tip:=rootlet+d*.66+U*(h*rng.randf_range(.51,.931))
				var mid:=tip.lerp(rootlet,.35)+U*h*.451
				var normal:=(d+U).normalized()
				tone(green.lightened(.142 if j%2 else .091))
				for pt in [rootlet,mid-w,mid+w,tip,mid-w,mid+w]: vertex(pt,normal)
				if j%4==0 and i%3:
					petunia(tip+U*.021,.158,d,[CREAM,GOLD,ROSE][i%3])
