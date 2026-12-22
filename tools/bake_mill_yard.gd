extends "res://../tools/bake_meeting_places.gd"
## Swamp Rabbit Café. Two attached mill wings, the bakehouse, coffee bar
## and the path from the trail. Static geometry in the survey's local frame.
## godot --headless --path game -s ../tools/bake_mill_yard.gd -- --write
const PLAN = preload("res://world/mill_village.gd")
const BROOK := Color("355a57")
const SLATE := Color("525d59")
const ROOF := Color("7a7870")
const ALLOY := Color("adafa7")
const WHITE := Color("f3e7cb")
const CLAY := Color("a75139")
const GLAZE := Color("426266")
const BASALT := Color("726353")
const BRASSY := Color("c48a48")
const TIN := Color("7c8d89")
const BLUE := Color("306c84")
const GREEN := Color("477258")
const DUST := Color("ba9b76")
const ASH := Color("807d76")
const VERGE := Color("9d774e")
const PAINT := [Color("cf5447"),Color("5da6aa"),Color("e9b645"),Color("fff1ce"),Color("407762"),Color("5683a6")]
const WORK := ["mill_yard","mill_east","mill_ground","mill_picnic","mill_play","mill_cycles","mill_borders","mill_post","bread_bag","bread_pair","bread_last","porch_path","porch_garden"]

func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	for item in WORK:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		rng.seed = 8721
		call(item)
		surface.index()
		var mesh := surface.commit()
		if item=="mill_ground":
			var paving:=ShaderMaterial.new()
			paving.shader=load(DEST+"mill_paving.gdshader")
			mesh.surface_set_material(0,paving)
		else:
			mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		print("MILL ",item," faces=",tris," ",mesh.get_aabb())
		valid = valid and tris>0 and tris<38000
		if "--write" in OS.get_cmdline_user_args():
			valid = (ResourceSaver.save(mesh,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

# Facing +Z. The darker upper pane, deep sill and glazing bars catch
# afternoon light across the two stories of original mill sash.
func sash(at: Vector3,width: float,height: float,trim: Color,lit := .0,triplet := false):
	var b := width*.5
	var y := height*.5
	plank(at,Vector3(width+.17,height+.11,.13),BRICK)
	plank(at+Z*.07,Vector3(width,height,.063),GLAZE,Basis.IDENTITY,lit,.487)
	plank(at+Z*.113+U*y*.55,Vector3(width,.835*y,.036),GLASS,Basis.IDENTITY,lit*.56,.63)
	for d: float in [-1.,1.]:
		plank(at+X*(b-.031)*d+Z*.147,Vector3(.083,height+.063,.085),trim)
	for h: float in [-y,0.,y]:
		plank(at+U*h+Z*.151,Vector3(width,.076,.09),trim)
	if triplet:
		for d: float in [-1.,1.]:
			plank(at+X*b*.345*d+Z*.152,Vector3(.043,height,.04),trim)
			plank(at+U*y*.523*d+Z*.154,Vector3(width,.04,.045),trim)
	else: plank(at+Z*.168,Vector3(.049,height,.039),trim)
	plank(at-U*(y+.08)+Z*.122,Vector3(width+.35,.127,.376),ASPEN)
	plank(at+U*(y+.15)+Z*.061,Vector3(width+.265,.174,.238),CHERRY)

func paired_door(at: Vector3,tint: Color):
	plank(at+U*1.38,Vector3(2.59,2.89,.166),CEDAR)
	plank(at+U*2.9,Vector3(2.92,.179,.347),ASPEN)
	for side: float in [-1.,1.]:
		var pt:=at+X*.592*side+Z*.14
		plank(pt+U*1.38,Vector3(1.165,2.74,.138),tint)
		plank(pt+U*1.63+Z*.076,Vector3(.926,1.871,.044),GLASS,Basis.IDENTITY,.283,.65)
		for k in 3: plank(pt+U*(1.158+k*.457)+Z*.112,Vector3(.977,.033,.04),CREAM)
		plank(pt+U*1.635+Z*.114,Vector3(.034,1.902,.044),CREAM)
		plank(pt+U*.381+Z*.081,Vector3(.908,.366,.062),tint.darkened(.215))
		pipe(pt-X*side*.461+Z*.22+U*.915,pt-X*side*.461+Z*.22+U*1.341,.036,BRASS)
		for y:float in [.917,1.34]:
			pipe(pt-X*side*.461+Z*.104+U*y,pt-X*side*.461+Z*.22+U*y,.031,BRASS)
	for side: float in [-1.,1.]: wall_lamp(at+Vector3(1.727*side,2.477,.094))

func mill_face(width: float,depth: float,top: float,levels: int,windows: int,entry:=false):
	for level in levels:
		for i in windows:
			var bay:=width/windows
			var x:float=(i-(windows-1.)*.5)*bay
			if entry and level==0 and i==windows/2:
				paired_door(Vector3(x,0.,.03),IVY)
				continue
			var h:float=1.972+level*3.644
			if width>32: h+=.425
			sash(Vector3(x,h,.03),minf(bay*.437,2.097),1.802,WHITE,rng.randf_range(.06,.465),i%3==0)
	for y:float in [.34,top-.27]:
		plank(Vector3(0,y,.097),Vector3(width+.14,.181,.233),CHERRY)
	if levels==2:
		plank(Vector3(0,3.885,.026),Vector3(width+.069,.125,.136),BRICK)
	for x:float in [-width*.5+.241,width*.5-.241]:
		plank(Vector3(x,(top-.3)*.5,.112),Vector3(.526,top+.326,.344),CLAY.darkened(.073))
		pipe(Vector3(x,-.63,.35),Vector3(x,top-.147,.35),.075,BASALT)
		for k in 4: plank(Vector3(x,1.43*k+.7,.343),Vector3(.231,.066,.243),TIN)
	# Anti-repetition through rows of rebonded bricks, not a flat decal.
	for j in int(width*top*.915):
		var x:=rng.randf_range(.55,width-.55)-width*.5
		var y:=snappedf(rng.randf_range(.56,top-.52),.183)
		plank(Vector3(x,y,.008),Vector3(rng.randf_range(.26,.55),.146,.019),CLAY.lightened(rng.randf_range(-.191,.196)))
	# Shallow metal porch over the walk.
	if entry:
		plank(Vector3(0.,3.548,1.026),Vector3(width-.576,.161,2.26),SLATE,Basis(X,.133))
		plank(Vector3(0.,3.407,2.161),Vector3(width-.596,.178,.08),COPPER)
		for k in int(width/.55)-2:
			plank(Vector3(.72+k*.55-width*.5,3.642,1.019),Vector3(.041,.055,2.226),ROOF,Basis(X,.133))
		for i in windows+1:
			var x:=lerpf(-width*.5+.49,width*.5-.49,float(i)/windows)
			pipe(Vector3(x,3.277,2.07),Vector3(x,4.024,.16),.036,IRON)
			plank(Vector3(x,3.421,1.022),Vector3(.095,.151,2.226),CEDAR,Basis(X,.133))

func wing(p: Vector3,w: float,d: float,h: float,levels: int,slots: int,side: int=0):
	# The front of each wing is on the east edge.
	var old:=xf
	xf=Transform3D(Basis(U,PI*.5),p)
	plank(Vector3(0.,(h-1.82)*.5,-d*.5),Vector3(w,h+1.82,d),CLAY)
	plank(Vector3(0.,-.31,-d*.5),Vector3(w+.13,1.37,d+.13),BASALT)
	mill_face(w,d,h,levels,slots,true)
	plank(Vector3(0.,h+.13,-d*.5),Vector3(w+.887,.234,d+.812),SLATE)
	for s: float in [-1.,1.]:
		var top:=Vector3(0.,h+.279+d*.059,-d*.5+s*d*.254)
		var rot:=Basis(X,.207*s)
		plank(top,Vector3(w+.714,.165,d*.54),ROOF,rot)
		for i in int(w/.76)+1:
			plank(top+X*(w*-.5+i*.76)+U*.112,Vector3(.037,.069,d*.541),ALLOY,rot)
		for a in [-1,1]:
			var x:float=a*(w*.5+.04)
			plank(Vector3(x,h*.5,-d*.5),Vector3(.176,h,d*.983),CLAY)
			plank(Vector3(x,h+d*.034,-d*.5),Vector3(.157,d*.089,d*.72),CHERRY)
	plank(Vector3(0.,h+d*.117+.349,-d*.5),Vector3(w+1.,.206,.491),TIN)
	# North and rear windows.
	var front:=xf
	xf=front*Transform3D(Basis(U,PI),Vector3(0,0,-d))
	mill_face(w,d,h,levels,slots,false)
	for a: int in [-1,1]:
		if a==side: continue
		xf=front*Transform3D(Basis(U,PI*.5*a),Vector3(a*(w*.5+.125),0,-d*.5))
		mill_face(d,w,h,levels,maxi(2,int(d/4.45)),false)
	xf=old

func mill_yard():
	wing(Vector3(4.94,0.,-20.61),19.67,21.34,7.684,2,5,-1)
	wing(Vector3(1.883,0.,18.23),11.62,18.16,6.877,1,3,1)
	# Attached loading spine and older brick chimney.
	plank(Vector3(-14.34,2.408,1.03),Vector3(4.16,6.954,26.914),CLAY.darkened(.168))
	plank(Vector3(-14.303,5.978,1.03),Vector3(4.576,.254,26.978),ALLOY)
	for k in 3: plank(Vector3(-14.3,6.24,4.6*k-5.1),Vector3(2.233,.618,1.533),TIN)
	for pos in [Vector3(-13.14,0.,-16.618),Vector3(-14.16,0.,14.934)]:
		plank(pos+U*4.7,Vector3(1.425,9.976,1.481),CLAY)
		for h: float in [8.984,9.33,9.67]:
			plank(pos+U*h,Vector3(1.86,.187,1.896),CHERRY)
		plank(pos+U*9.823,Vector3(1.335,.122,1.381),SLATE)
	# Second warehouse to the west of the service alley. The stone base
	# extends into the uphill side, where the ground rises toward the road.
	wing(Vector3(-35.87,2.413,-10.32),43.82,12.615,6.883,1,9)

func mill_east():
	# The freestanding coffee bar and the canvas-roofed pickup annex.
	xf=Transform3D(Basis(U,-PI*.014),PLAN.foot(Vector2(39.73,33.11)))
	plank(Vector3(0.,1.751,9.06),Vector3(9.551,4.27,18.12),BROOK)
	plank(Vector3(0.,.114,9.06),Vector3(9.689,.697,18.27),BASALT)
	for i in 3: plank(Vector3(0.,3.445+i*.214,9.06),Vector3(9.678,.092,18.24),GREEN)
	for side: float in [-1.,1.]:
		var rot:=Basis(Z,-.212*side)
		plank(Vector3(2.416*side,4.418,9.06),Vector3(5.178,.25,19.8),SLATE,rot)
		for j in 33: plank(Vector3(2.416*side,4.555,j*.608-.632),Vector3(5.196,.05,.044),TIN,rot)
	var cafe:=xf
	xf=cafe*Transform3D(Basis(U,PI),Vector3.ZERO)
	paired_door(Vector3.ZERO,SEA)
	for d in [-1,1]: sash(Vector3(3.287*d,1.82,0.),2.17,2.219,WHITE,.366,true)
	plank(Vector3(0.,3.324,1.191),Vector3(10.078,.192,2.916),TIN,Basis(X,.217))
	plank(Vector3(0.,3.085,2.633),Vector3(4.223,.756,.141),CHERRY)
	plank(Vector3(0.,3.085,2.71),Vector3(4.111,.655,.046),BROOK)
	for side: float in [-1.,1.]:
		plank(Vector3(4.375*side,1.398,2.331),Vector3(.165,3.29,.184),CHERRY)
		xf=cafe*Transform3D(Basis(U,PI*.5*side),Vector3(4.78*side,0.,9.06))
		for j in 5: sash(Vector3(-7.04+3.52*j,1.684,.022),2.77,1.936,BRASSY,.451,true)
		xf=cafe*Transform3D(Basis(U,PI),Vector3.ZERO)
	xf=Transform3D(Basis(U,PI*.5),Vector3(17.38,0.,11.782))
	plank(Vector3(0.,1.373,-2.34),Vector3(10.498,3.119,4.68),CHERRY)
	for i in 42:
		plank(Vector3(-5.125+i*.25,1.415,.054),Vector3(.196,3.217,.127),ASPEN.darkened(rng.randf_range(.01,.194)))
	plank(Vector3(0.,3.189,-1.67),Vector3(11.348,.185,6.912),WHITE,Basis(X,.07))
	for i in 23:
		plank(Vector3(-5.48+i*.5,3.321,-1.67),Vector3(.056,.057,6.912),ALLOY,Basis(X,.07))
	for i in [-1,1]:
		var q:Vector3=X*2.661*i+U*1.849+Z*.132
		plank(q,Vector3(3.578,1.597,.145),IVY)
		plank(q+Z*.089,Vector3(3.275,1.347,.063),GLASS,Basis.IDENTITY,.272)
		plank(q-U*.745+Z*.251,Vector3(3.798,.146,.786),ASPEN)
		for j in 7:
			var a:=q+Vector3(-1.282+.412*j,-.666,.41)
			pipe(a,a+U*rng.randf_range(.231,.506),.114,PAINT[j%6])
		for k in range(-1,2):
			plank(q+Z*.182+X*k*.848,Vector3(.078,1.366,.077),CREAM)
	xf=Transform3D.IDENTITY

func pad(x: float,z: float,w: float,d: float,color: Color, h := .052, kind := 0):
	var end:=x+w
	for edge: float in [-16.6,15.,end]:
		var stop:=minf(end,edge)
		if stop<=x: continue
		var a:=PLAN.foot(Vector2(x,z),h)
		var b:=PLAN.foot(Vector2(stop,z),h)
		var c:=b+Z*d
		var e:=a+Z*d
		tone(color,kind)
		quad(a,b,c,e,(b-a).cross(a-e).normalized())
		x=stop

func mill_ground():
	# Concrete bay edges, gravel yards, brick path and the mulched play area.
	# Each pad stops at the next one so the pavement never shimmers.
	var colors := [ASH,ASH,BASALT,DUST,VERGE,Color("c5af94"),Color("b4986e")]
	for row in PLAN.PADS:
		var r:Rect2=row[0]
		pad(r.position.x,r.position.y,r.size.x,r.size.y,colors[row[2]],row[1],row[2])
	# Cut brick borders and the bloom of the walk into the entrance.
	for z:float in [-5.69,-2.16]:
		pad(12.03,z-.137,43.076,.274,BRICK,.087)
		for i in 87:
			pad(12.057+i*.491,z-.117,.464,.234,CLAY.lightened(rng.randf_range(-.14,.34)),.094)
	for i in 18:
		pad(12.52+i*2.411,-5.53,.021,3.22,DUST,.081)
	# Paver joints and aprons tie into the slab at the service window.
	pad(12.016,-10.318,1.31,21.915,Color("b99776"),.082)
	for i in 10:
		pad(12.025,-10.26+i*2.336,1.297,.02,BASALT,.087)
	for row: Array in PLAN.PARKING:
		for i in row[1]+1:
			var p: Vector2 = PLAN.bay_at(row,i)
			if absf(sin(row[3]))>.5:
				pad(p.x-2.361,p.y-PLAN.BAY*.5,4.722,.073,WHITE,.072)
			else:
				pad(p.x-PLAN.BAY*.5,p.y-2.398,.074,4.796,WHITE,.072)
	for item in [Vector2(5.608,-21.),Vector2(-14.151,34.223),Vector2(25.82,23.571),
			Vector2(36.272,21.64),Vector2(19.19,33.268)]:
		pad(item.x-.219,item.y-.386,.438,.772,SLATE,.067)
		for i in 5: pad(item.x-.171,item.y-.32+i*.152,.342,.047,IRON,.079)
	for i in 660:
		var p:=Vector2(rng.randf_range(37.22,51.77),rng.randf_range(.789,17.635))
		var h:=rng.randf_range(.076,.244)
		pad(p.x,p.y,h,h*.412,pick_color(),.057+rng.randf()*.008)

func pick_color() -> Color:
	return VERGE.lightened(rng.randf_range(-.31,.319))

func rail_fence(a: Vector2,b: Vector2,height := 1.282):
	var n:=ceili(a.distance_to(b)/2.295)
	for i in n:
		var one:=PLAN.foot(a.lerp(b,i/float(n)),.04)
		var two:=PLAN.foot(a.lerp(b,(i+1)/float(n)),.04)
		for h:float in [.272,height-.114,height]:
			rail(one+U*h,two+U*h,.125,.095,CHERRY if h<height else ASPEN)
		for j in 12:
			var p:=one.lerp(two,j/12.)
			var w:=.166 if j==0 else .109
			var y:=height+(.133 if j==0 else -.038)
			plank(p+U*(y*.5),Vector3(w,y,w),CHERRY if j==0 else ASPEN.darkened(rng.randf_range(.063,.278)))
			if j==0: plank(p+U*y,Vector3(.208,.063,.208),BASALT)

func mill_play():
	for i in PLAN.RAIL.size()-1: rail_fence(PLAN.RAIL[i],PLAN.RAIL[i+1])
	rail_fence(Vector2(37.,.5),Vector2(37.,9.97))
	rail_fence(Vector2(31.877,.395),Vector2(37.,.395))
	# A little green push tractor, a yellow cottage with a Dutch door,
	# tunnel and tree-stump stepping stones on the play yard mulch.
	xf=Transform3D(Basis(U,.262),PLAN.foot(Vector2(46.5,9.5),.074))
	plank(U*.171,Vector3(3.303,.276,2.622),CHERRY)
	plank(U*1.215+Z*1.167,Vector3(3.292,2.178,.146),SUN)
	for i in [-1,1]:
		var rot:=Basis(Z,-i*.536)
		plank(Vector3(1.561*i,1.183,.025),Vector3(.149,2.17,2.456),SUN)
		plank(Vector3(.897*i,2.521,0.),Vector3(2.245,.173,3.242),CREAM,rot)
		plank(Vector3(i*1.039,1.154,-1.176),Vector3(1.117,2.047,.169),SUN)
		plank(Vector3(i*1.053,1.287,-1.303),Vector3(.782,.847,.106),WHITE)
		plank(Vector3(i*1.053,1.287,-1.376),Vector3(.647,.714,.098),GLASS)
		for a in 2: plank(Vector3(i*1.053,1.287,-1.432),Vector3(.089,.793,.065),WHITE,Basis(Z,PI*.5*a))
		plank(Vector3(i*1.069,.863,-1.406),Vector3(.874,.111,.221),RED)
	for i in 6:
		plank(Vector3(0,2.223+i*.152,-1.194),Vector3(3.23-i*.51,.157,.154),SEA)
	plank(Vector3(-.088,.646,-1.195),Vector3(.858,.812,.184),SEA,Basis(U,.061))
	sphere(Vector3(.246,.875,-1.32),Vector3.ONE*.076,BRASS)
	xf=Transform3D(Basis(U,-.511),PLAN.foot(Vector2(43.334,5.413),.08))
	for i:float in [-1.,1.]:
		for j:float in [-1.,1.]:
			var h:=.303 if j>0. else .212
			var p:=Vector3(i*.397,h,j*.542)
			pipe(p-X*.114,p+X*.114,h,INK,14)
			disk(p+X*.117*i,h*.712,SUN,14,X*i)
			disk(p+X*.123*i,h*.365,RED,10,X*i)
	plank(U*.343,Vector3(.663,.348,1.41),GREEN)
	plank(Vector3(0,.651,-.35),Vector3(.591,.47,.846),SEA)
	plank(Vector3(0,.625,-.782),Vector3(.423,.306,.045),INK)
	for i in 5: plank(Vector3(.075*i-.15,.625,-.807),Vector3(.028,.282,.027),ALLOY)
	plank(Vector3(0.,.706,.343),Vector3(.623,.186,.464),BRASSY)
	plank(Vector3(0.,.849,.551),Vector3(.608,.471,.141),BRASSY,Basis(X,.082))
	pipe(Vector3(.167,.857,-.569),Vector3(.167,1.21,-.569),.061,SLATE)
	xf=Transform3D.IDENTITY
	for i in 7:
		var p:=PLAN.foot(Vector2(40.42+i*1.195,14.677+sin(i)*.635))
		var h:=.275+.147*(i%3)
		taper(p,p+U*h,.36,.31,9,CHERRY)
		disk(p+U*h,.312,ASPEN,9)
		disk(p+U*(h+.004),.236,DUST,9)
	# A tunnel of hoops, open at each end.
	for k in 9:
		var c:=PLAN.foot(Vector2(42.277,8.5+.42*k))
		var tint: Color = PAINT[k%PAINT.size()]
		for j in 12:
			var a:=X.rotated(Z,j*PI/12.)
			var b:=X.rotated(Z,(j+1)*PI/12.)
			pipe(c+a*.949,c+b*.949,.083,tint,5)

func cafe_seat(p: Vector2):
	xf=Transform3D(Basis.IDENTITY,PLAN.foot(p,.068))
	for d: float in [-1.,1.]:
		var q:=X*.715*d
		for z: float in [-.186,.185]:
			pipe(q+Z*z,q+U*.509+Z*z,.047,IRON)
		pipe(q+Z*.187,q+U*1.013+Z*.289,.049,IRON)
		pipe(q+U*.66+Z*.219,q+U*.669-Z*.211,.042,IRON)
		pipe(q+U*.644-Z*.211,q+U*.439-Z*.203,.042,IRON)
		plank(q+U*.419,Vector3(.064,.082,.566),IRON)
	for k in 4:
		plank(Vector3(0.,.469,.196-k*.123),Vector3(1.967,.097,.104),ASPEN.darkened(.07*k))
		plank(Vector3(0.,.61+k*.123,.254+k*.019),Vector3(1.94,.103,.084),ASPEN.darkened(.07*k),Basis(X,.148))
	xf=Transform3D.IDENTITY

func mill_picnic():
	for p:Vector2 in PLAN.SEATS: cafe_seat(p)
	# Party-light cables and two saddle-shaped canvas shades. The open
	# side toward the trail frames the picnic benches on the walk in.
	for x: float in [22.7,32.49]:
		for z:float in [2.611,12.888]:
			var p:=PLAN.foot(Vector2(x,z))
			pipe(p,p+U*4.45,.118,CHERRY,9)
			pipe(p+U*4.227,p+U*4.478,.134,TIN,9)
	for i in 14:
		for j in 14:
			var a:=canvas_pt(i,j)
			var b:=canvas_pt(i+1,j)
			var c:=canvas_pt(i+1,j+1)
			var d:=canvas_pt(i,j+1)
			tone(CREAM.darkened(.028 if (i/2)%2==0 else .061))
			quad(a,b,c,d,(d-a).cross(b-a).normalized())
	for k in 2:
		var x:=22.7+k*9.79
		var a:=PLAN.foot(Vector2(x,2.611),3.73)
		for i in 1+12:
			var t:float=(i+1)/13.
			var b:=PLAN.foot(Vector2(x,2.611+10.277*t),3.73-1.012*sin(PI*t))
			pipe(a,b,.016,IRON,5)
			pipe(b-U*.079,b,.044,INK)
			taper(b-U*.192,b-U*.072,.074,.058,6,CREAM,.2,1.)
			a=b
	for x in [24.89,30.13]:
		for z in [5.27,10.16]:
			xf=Transform3D(Basis(U,0. if x<25 else .271),PLAN.foot(Vector2(x,z),.056))
			for a:float in [-1.,1.]:
				rail(Vector3(.842*a,.731,0.),Vector3(.842*a,.021,-.733),.116,.144,CHERRY)
				rail(Vector3(.842*a,.731,0.),Vector3(.842*a,.021,.733),.116,.144,CHERRY)
				plank(Vector3(.842*a,.398,0.),Vector3(.14,.145,1.934),CHERRY)
				plank(Vector3(0.,.504,.78*a),Vector3(2.49,.105,.385),ASPEN)
			for j in range(-2,3):
				plank(Vector3(0.,.79,j*.176),Vector3(2.47,.11,.16),ASPEN.darkened(rng.randf_range(.0,.12)))
			rise(Vector3(.317,.849,.146),[[0.,.06],[.139,.089,RED],[.17,.09,BRICK]],9)
			spray(Vector3(.31,1.044,.139),.116,.08,2)
	xf=Transform3D.IDENTITY

func canvas_pt(i: int,j: int) -> Vector3:
	var s:=i/14.
	var t:=j/14.
	var x:=22.7+s*9.79+.692*sin(t*PI)*(1.-2.*s)
	var z:=2.611+t*10.277+.692*sin(s*PI)*(1.-2.*t)
	return PLAN.foot(Vector2(x,z),4.23-1.14*(s+t-2.*s*t)-.61*sin(s*PI)*sin(t*PI))

func mill_cycles():
	# Two separate bicycle corrals. Frames turn toward alternating ends
	# of the rail, leaving the center of the trail connector unobstructed.
	for bank in 2:
		var at:Vector2=PLAN.RACKS[bank]
		for k in 7:
			var pt:=PLAN.foot(at+Vector2((k-3)*1.168,-.637),.069)
			xf=Transform3D(Basis(U,PI*.489),pt)
			if (k+bank)%5==1:
				for s: float in [-1.,1.]: pipe(X*.316*s-U*.07,X*.316*s+U*.736,.035,IRON)
				for j in 8:
					pipe(U*.736+X.rotated(Z,PI*j/8.)*.316,U*.736+X.rotated(Z,PI*(j+1)/8.)*.316,.035,IRON)
			else:
				if (k+bank)%2: xf.basis=xf.basis*Basis(U,PI)
				delivery_cycle(PAINT[(bank*2+k)%6])
				if k in [2,6]:
					var basket:=Vector3(-.599,.771,0.)
					plank(basket,Vector3(.414,.257,.348),BRASSY)
					plank(basket+U*.121,Vector3(.38,.039,.291),CHERRY)
					for j in 3: plank(basket+U*(j*.095-.089),Vector3(.43,.021,.362),ASPEN)
	for i in 2:
		xf=Transform3D(Basis(U,-.617+i*.462),PLAN.foot(Vector2(54.,2.739+i*2.323),.05))
		delivery_cycle(PAINT[i*3+2])
	xf=Transform3D.IDENTITY
	# Repair stand and pump.
	var base:=PLAN.foot(PLAN.REPAIR)
	pipe(base,base+U*1.46,.128,RED,12)
	pipe(base+U*1.41-Z*.154,base+U*1.41+Z*.243,.066,RED)
	for j:float in [-.155,.155]:
		pipe(base+U*1.41+Z*j,base+U*1.41+Z*j-X*.492,.039,IRON)
		pipe(base+U*1.329,base-X*.342+U*.383+Z*j,.012,INK)
		pipe(base+U*.49+Z*j-X*.342,base+U*.279+Z*j-X*.342,.029,ALLOY)
	pipe(base+X*.257,base+X*.257+U*.82,.053,ALLOY)
	pipe(base+X*.257+U*.821-Z*.198,base+X*.257+U*.821+Z*.198,.032,INK)
	plank(base+U*.086,Vector3(.688,.116,.537),BASALT)

func mill_post():
	xf=Transform3D(Basis(U,.364),PLAN.foot(PLAN.POST,.063))
	for s:float in [-1.,1.]:
		plank(X*s*.993+U*1.179,Vector3(.178,2.581,.177),CHERRY)
		plank(X*s*.993+U*.25,Vector3(.216,.486,.188),BASALT)
		var rot:=Basis(X,.438*s)
		plank(Vector3(0.,2.577,.404*s),Vector3(2.67,.117,1.034),GREEN,rot)
		for i in 12: plank(Vector3(-1.243+.229*i,2.649,.404*s),Vector3(.051,.038,1.034),BROOK,rot)
		rail(Vector3(s*.987,1.971,0.),Vector3(s*.987,2.319,.646),.14,.122,CHERRY)
	plank(U*2.821,Vector3(2.717,.123,.147),BROOK)
	plank(U*1.541,Vector3(2.,1.429,.171),CEDAR)
	plank(U*1.481+Z*.073,Vector3(1.823,1.172,.043),DUST)
	for i in 4:
		for j in 2:
			var rot:=Basis(Z,rng.randf_range(-.08,.076))
			var p:=Vector3(-.644+i*.429,1.248+j*.53,.109+j*.009)
			plank(p,Vector3(.384,.496,.024),CREAM,rot)
			plank(p+rot.y*.161+Z*.019,Vector3(.36,.119,.026),PAINT[(i*2+j)%6],rot)
			for k in 4:
				plank(p-rot.y*(.133+.021*k)+Z*.017,Vector3(.284-.014*k,.008,.027),CEDAR,rot)
			disk(p-rot.y*.015+Z*.028,.088,PAINT[(i+2)%6],9,Z)
			sphere(p+rot.y*.221+Z*.04,Vector3.ONE*.023,IRON)
	plank(U*2.276+Z*.116,Vector3(2.091,.355,.071),IVY)
	plank(Vector3(0.,.839,.167),Vector3(2.224,.114,.341),CHERRY)
	xf=Transform3D.IDENTITY

func bread_pair(): bread_bag(2)
func bread_last(): bread_bag(1)
func bread_bag(loaves:=3):
	# Canvas grocery pannier and three scored baguettes. Also used for
	# the bakery job portrait, with no billboard or screenshot on a bike.
	for i in 3:
		if loaves==1 and i!=1 or loaves==2 and i==0: continue
		var p:=Vector3((i-1)*.115,.219,i*.043-.036)
		var tilt:=Basis(Z,(1-i)*.298-.088)
		var end:=p+tilt.y*(.369+.076*(i%2))
		pipe(p,end,.069,Color("c5782c"),11)
		sphere(end,Vector3(.069,.073,.069),Color("c5782c"),11)
		for k in 4:
			var q:=end-tilt.y*(.018+k*.057)+Z*.065
			plank(q,Vector3(.088,.019,.008),GOLD,tilt*Basis(Z,-.43))
	for i in 6:
		var y:=i*.049+.051
		plank(U*y,Vector3(.436+.02*i,.068,.324+.011*i),Color("cb8541").darkened(.017*i))
	for x in [-.184,.184]:
		plank(X*x+U*.182,Vector3(.047,.311,.382),CEDAR)
	for d:float in [-1.,1.]:
		var p:=Z*.198*d+U*.165
		disk(p,.113,IVY,18,Z*d)
		disk(p-U*.01+Z*d*.005,.057,CREAM,15,Z*d)
		for side:float in [-1.,1.]:
			var q:=p+X*.023*side+U*.059+Z*d*.012
			pipe(q-U*.028,q+U*.031+X*.008*side,.018,CREAM,7)
		plank(p+U*.169,Vector3(.558,.043,.041),ASPEN)

# A narrow drift of day lilies, grasses and black-eyed Susans. Sparse blades
# sit on each side of a darker core, with a low reclaimed timber edge.
func hedgerow(from:Vector2,to:Vector2,depth:float,clusters:int,flowers:=true):
	var delta:=to-from
	var axis:=Vector3(delta.x,0.,delta.y).normalized()
	var side:=axis.cross(U)
	if depth<.6:
		var a:=PLAN.foot(from,.129)
		var b:=PLAN.foot(to,.129)
		rail(a+side*depth,b+side*depth,.093,.176,CHERRY)
		rail(a-side*depth,b-side*depth,.093,.176,CHERRY)
		for end in [a,b]: rail(end-side*depth,end+side*depth,.104,.176,CHERRY)
	for i in clusters:
		var t:float=(i+.5)/clusters
		var p:=PLAN.foot(from+delta*t,rng.randf_range(.17,.288))+side*depth*rng.randf_range(-.24,.24)
		var r:=depth*rng.randf_range(.789,1.198)
		sphere(p,Vector3(r,r*.66,r),LEAVES[i%3],6)
		for j in 7:
			var dir:=X.rotated(U,j*TAU/7.+i*.917)
			var branch:=p+dir*r*rng.randf_range(.42,.81)
			var tip:=branch+U*depth*rng.randf_range(.42,1.)
			var span:=dir.cross(U)*.088
			tone(LEAVES[1+(i*j+j)%3])
			quad(branch-span,tip+dir*.135,tip+span,branch+span,dir+U)
			if not flowers or (i+j*3)%4!=0: continue
			var dye:Color=[SUN,CREAM,Color("e78458"),GOLD][(i/3)%4]
			petunia(tip+U*.017,rng.randf_range(.082,.135),dir+U*.29,dye)
			sphere(tip+U*.064,Vector3(.047,.037,.039),CEDAR,4)

func mill_borders():
	for row in [
		[Vector2(13.99,-6.82),Vector2(15.08,-6.82),.482,2],
		[Vector2(23.282,-6.956),Vector2(25.51,-6.956),.459,4],
		[Vector2(26.36,-6.884),Vector2(32.44,-6.884),.502,10],
		[Vector2(41.41,-6.841),Vector2(45.965,-6.841),.507,8],
		[Vector2(49.831,-6.871),Vector2(51.26,-6.871),.461,3],
		[Vector2(53.963,-6.721),Vector2(54.99,-6.721),.505,2],
		[Vector2(19.923,-.774),Vector2(24.32,-.774),.485,7],
		[Vector2(27.1,-.619),Vector2(29.977,-.619),.495,5],
		[Vector2(33.07,-.418),Vector2(36.56,-.418),.419,6],
		[Vector2(37.83,-.175),Vector2(47.314,-.175),.454,15],
		[Vector2(50.73,-.23),Vector2(52.03,-.23),.475,2],
		[Vector2(28.175,23.741),Vector2(28.175,26.851),.794,6],
		[Vector2(32.332,23.81),Vector2(32.332,27.181),.483,7],
		[Vector2(35.477,25.227),Vector2(35.477,29.083),.462,7],
		[Vector2(44.711,22.066),Vector2(44.711,30.335),.69,9],
		[Vector2(15.197,-31.793),Vector2(24.781,-31.793),.739,9],
		[Vector2(36.65,-31.773),Vector2(40.785,-31.773),1.07,4],
		[Vector2(-14.34,46.615),Vector2(-4.35,46.615),.967,10]]:
		hedgerow(row[0],row[1],row[2],row[3],row[2]<.72)
	# A stop at the front of each space, with through holes and
	# reflectors picking up the evening light.
	for row in PLAN.PARKING:
		for i in row[1]:
			var q:Vector2=PLAN.bay_at(row,i)+Vector2.UP.rotated(row[3])*2.176
			var at:=PLAN.foot(q,.119)
			var rot:=Basis(U,-row[3])
			plank(at,Vector3(1.97,.112,.24),DUST,rot)
			plank(at+U*.064,Vector3(1.903,.044,.176),Color("c4b7a3"),rot)
			for x in [-.606,.606]:
				plank(at+rot*Vector3(x,.09,0.),Vector3(.141,.011,.15),GOLD,rot,.079)
	# Two half-barrels just outside the coffee counter.
	for q:Vector2 in [Vector2(37.27,30.73),Vector2(42.446,30.894)]:
		var p:=PLAN.foot(q,.055)
		rise(p,[[0.,.312],[.41,.396,CHERRY],[.461,.396,IRON],[.529,.388,CHERRY]],12)
		spray(p+U*.557,.458,.278,2)

func porch_path():
	# A one metre flag with a narrow running course of reclaimed brick.
	plank(-U*.071,Vector3(1.315,.137,.984),Color("c6ab89"))
	for side in [-1,1]:
		for j in 4:
			plank(Vector3(.734*side,-.062,j*.25-.375),Vector3(.146,.155,.241),CLAY.lightened(rng.randf_range(.014,.251)))

func porch_garden():
	plank(-U*.043,Vector3(1.126,.198,.734),CHERRY)
	for i in 3:
		var p:=Vector3(i*.348-.348,.276,.042*sin(i))
		sphere(p,Vector3(.34,.283,.396),LEAVES[i%3],7)
		for j in 5:
			var n:=Z.rotated(U,j*TAU/5.+i*.883)
			var leaf:=p+n*.236+U*.103
			sphere(leaf,Vector3(.116,.164,.14),LEAVES[(j+i)%3+1],5)
			if j%2 or i%2: petunia(leaf+U*.172,.104,n+U*.416,PETALS[(i+j)%5])
