extends "res://../tools/bake_meeting_places.gd"
## Welborn Street along the Swamp Rabbit Trail. Dimensions from the county
## footprints, trail-facing deck, stair and awning details from Calin's photo
## and the Commons site plan. A second silhouette carries the roofline afar.
## godot --headless --path game -s ../tools/bake_welborn.gd -- --write
const SITE = preload("res://world/welborn.gd")
const STEEL := Color("25373a")
const ZINC := Color("58656a")
const SLAB := Color("baa689")
const OAK := Color("ba8152")
const PINE := Color("d09b62")
const TERRA := Color("ba6748")
const OXIDE := Color("9a5138")
const INLAY := Color("f2e0b9")
const SHADOW := Color("3b2c24")
const CLOTH := Color("19604d")
const LIGHTS := Color("ffe5a0")
const GLAZING := [Color("36494b"),Color("234243"),Color("426067"),Color("24383c")]
const SKINS := [Color("a2a993"),Color("787d70"),Color("647374"),TERRA,Color("52615f"),Color("637171"),OXIDE,Color("b17750")]

func _initialize():
	material.shader = load(DEST + "commons.gdshader")
	for region in SITE.PARTS.size():
		for distant in [false,true]:
			far = distant
			rng.seed = 147+region
			surface = SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in range(SITE.BREAKS[region],SITE.BREAKS[region+1]):
				warehouse(i)
			match region:
				0: pavilion()
				1: food_hall()
				2: cycle_shop()
				3: workshops()
			surface.index()
			var mesh := surface.commit()
			mesh.surface_set_material(0,material)
			var tris := mesh.surface_get_array_index_len(0)/3
			var path: String = SITE.DIR+SITE.PARTS[region]+("_far" if distant else "")+".res"
			print("COMMONS ",path," triangles ",tris," ",mesh.get_aabb())
			if tris < 25 or tris > (4600 if distant else 32000): valid=false
			if "--write" in OS.get_cmdline_user_args():
				valid = ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS)==OK and valid
	quit(0 if valid else 1)

func slab(p: Vector3, size: Vector3, col: Color, finish := 0., glow := 0.):
	plank(p,size,col,Basis.IDENTITY,glow,finish)

# One elevation of a recessed steel sash, with a lit ceiling behind the glass.
func sash(center: Vector3, width: float, height: float, panes: int, door := false, canopy := false):
	var lit := rng.randf_range(.059,.24)
	var glass: Color = GLAZING[rng.randi_range(0,3)]
	slab(center,Vector3(width+.25,height+.2,.156),SHADOW)
	slab(center+Z*.096,Vector3(width,height,.07),glass,2.,lit)
	if far: return
	for i in panes+1:
		slab(center+Vector3(width*(float(i)/panes-.5),0,.16),Vector3(.066,height,.105),STEEL,.43)
	for ratio in [-.495,.24,.495]:
		slab(center+Vector3(0,height*ratio,.161),Vector3(width,.079,.11),STEEL,.43)
	slab(center+Vector3(0,height*.37,.141),Vector3(width-.085,.078,.046),Color("cfa97e"),.22,.59)
	if door:
		for side in [-1,1]:
			slab(center+Vector3(side*.16,-.12,.224),Vector3(.045,.56,.053),BRASS,.74)
	else:
		slab(center+Vector3(0,-height*.5-.026,.14),Vector3(width+.27,.106,.318),SLAB)
	if canopy:
		slab(center+Vector3(0,height*.5+.18,.54),Vector3(width+.6,.158,1.31),STEEL,.41)
		for side in [-1.,1.]:
			var corner: Vector3 = center+X*side*width*.39+U*(height*.5+.21)
			pipe(corner+Z*1.04,corner+U*.72,.03,IRON)

func warehouse(i: int):
	var lot: Array = SITE.LOTS[i]
	var a: float = lot[0]
	var b: float = lot[1]
	var front: float = lot[2]
	var back: float = lot[3]
	var ground: float = lot[4]
	var top: float = lot[5]
	var width := b-a
	var depth := front-back
	var center := (a+b)*.5
	var at := Vector3(center,0.,(front+back)*.5)
	var masonry := (i==3 or i>=6)
	slab(at+U*((top+3.)*.5),Vector3(width,top-3.,depth),SKINS[i],3. if masonry else 5.)
	slab(at+U*((ground+3.)*.5),Vector3(width+.04,ground-3.,depth+.11),SLAB)
	slab(at+U*(top+.07),Vector3(width+.47,.165,depth+.42),ZINC,.45)
	slab(at+U*top,Vector3(width-.44,.32,depth-.67),Color("66645e"),.23)
	if not far:
		for j in int(width/11.):
			var unit := Vector3(a+5.5+11.*j,top+.67,back+9.5+(j%3)*3.)
			slab(unit,Vector3(2.65,1.04,1.9),Color("b5ae9b"),.15)
			slab(unit+Z*.961,Vector3(2.2,.7,.065),Color("514f4a"),.42)
			slab(unit+U*.55,Vector3(2.73,.13,2.),ZINC)
		for face in [back-.154,front+.154]:
			for x in [a+.31,b-.31]:
				slab(Vector3(x,(top+ground)*.5,face),Vector3(.145,top-ground,.14),ZINC,.35)
	# Welborn street side, with loading doors, clerestory lights and vent hoods.
	xf = Transform3D(Basis(U,PI),Vector3(center,0,back))
	var count := roundi(width/7.)
	for j in count:
		var mid := width*((j+.5)/count-.5)
		if j==1 and not far:
			slab(Vector3(mid,ground+1.54,.064), Vector3(4.3,3.27,.17),STEEL)
			for k in 8:
				slab(Vector3(mid,ground+.195+.38*k,.174),Vector3(4.,.362,.147),Color("8e8d81"),.35)
			slab(Vector3(mid,ground+3.35,.55),Vector3(4.73,.133,1.42),STEEL)
		else:
			sash(Vector3(mid,ground+1.72,.053),4.78,2.414,4,j%3==0,j%3==0)
		if not masonry: sash(Vector3(mid,top-1.74,.053),5.34,1.79,4)
	xf = Transform3D.IDENTITY

func balustrade(a: Vector3,b: Vector3, posts: int):
	var high := U*1.043
	rail(a+high,b+high,.095,.085,OAK)
	var count := 2 if far else posts
	for i in count+1:
		var post_at := a.lerp(b,float(i)/count)
		slab(post_at+high*.5,Vector3(.076,1.05,.076),STEEL,.33)
	if not far:
		for y in [.18,.43,.68,.91]:
			rail(a+U*y,b+U*y,.029,.029,IRON)

func stairs(i: int):
	var params: Array = SITE.STEPS[i]
	var x: float=params[0]
	var z: float=params[1]
	var y: float=params[2]
	var length: float=params[3]
	var width: float=params[4]
	var bottom: float=params[5]
	var n := 3 if far else ceili((y-bottom)/.185)
	for k in n:
		var level := lerpf(y,bottom,(k+.5)/n)
		var mid := Vector3(x,level-.093,z+length*(k+.5)/n)
		slab(mid,Vector3(width,.186,length/n+.01),OAK if k%2 else PINE,4.)
		if not far: slab(mid-U*.105,Vector3(width-.02,.081,length/n),CEDAR)
	for side in [-1.,1.]:
		var start := Vector3(x+side*width*.5,y,z)
		var end := Vector3(start.x,bottom,z+length)
		balustrade(start,end,3)
		rail(start-U*.195,end-U*.195,.141,.245,STEEL)

func trestle(x: float, y: float, z: float, open := true):
	var p := Vector3(x,y,z)
	slab(p+U*.733,Vector3(2.56,.12,.89),OAK,4.)
	for side in [-1.,1.]:
		slab(p+Vector3(0,.414,.68*side),Vector3(2.55,.082,.34),PINE,4.)
		if not far:
			var leg: Vector3 = p+X*side*.867
			slab(leg+U*.319,Vector3(.117,.105,1.738),STEEL)
			rail(leg+Z*.726,leg+U*.73-Z*.352,.139,.12,STEEL)
			rail(leg-Z*.726,leg+U*.73+Z*.352,.139,.12,STEEL)
	pipe(p+U*.782,p+U*3.024,.047,STEEL)
	if open:
		for k in 8:
			var tx := Vector3(cos(TAU*k/8.),0,sin(TAU*k/8.))
			var ty := Vector3(cos(TAU*(k+1)/8.),0,sin(TAU*(k+1)/8.))
			var c := p+U*3.116
			var e := p+U*2.535+tx*1.673
			var f := p+U*2.535+ty*1.673
			var shade: Color = CLOTH if k%2 else Color("287361")
			tone(shade)
			quad(c,e,f,c+ty*.029,(tx+ty)*.15+U)
			tone(Color("114d41"))
			quad(e,e-U*.134,f-U*.134,f,(tx+ty).normalized())
			if not far: pipe(c,e,.016,Color("a9b982"),4)
	else:
		taper(p+U*1.154,p+U*2.955,.271,.061,8,CLOTH)
	sphere(p+U*3.119,Vector3.ONE*.085,BRASS)

func pendants(a: Vector3, b: Vector3, bulbs: int):
	if far: return
	var at:=a
	for k in range(1,bulbs+1):
		var f := float(k)/bulbs
		var next := a.lerp(b,f)-U*.41*sin(PI*f)
		pipe(at,next,.017,STEEL,4)
		slab(next-U*.054,Vector3(.06,.098,.06),STEEL)
		taper(next-U*.11,next-U*.216,.059,.038,5,LIGHTS,0.,.865)
		at=next

func pavilion():
	# Dark standing seam facade, glazed upper story and the projecting
	# steel portal of the newer market and adaptive sports center.
	for i in 3:
		var lot: Array=SITE.LOTS[i]
		var a: float=lot[0]
		var b: float=lot[1]
		var face: float=lot[2]
		for bay in 5:
			var x := a+(b-a)*((bay+.5)/5.)
			var w := (b-a)/5.-.52
			sash(Vector3(x,12.961,face+.052),w,2.975,4)
			sash(Vector3(x,9.023,face+.055),w,3.155,4,bay%2==0)
		slab(Vector3(.5*(a+b),11.075,face+.2),Vector3(b-a,.298,.421),STEEL)
	for wing in [[-86.9,-56.],[-55.8,-25.1]]:
		var x: float = (wing[0]+wing[1])*.5
		slab(Vector3(x,10.853,.411),Vector3(wing[1]-wing[0],.31,1.621),STEEL)
		for j in 4:
			var u := lerpf(wing[0]+.85,wing[1]-.85,j/3.)
			slab(Vector3(u,8.258,.982),Vector3(.164,5.5,.162),STEEL)
	slab(Vector3(-41.,11.062,1.223),Vector3(12.,1.07,.244),Color("245348"))
	slab(Vector3(-12.38,6.777,2.715),Vector3(24.54,1.384,5.462),CEDAR,4.)
	slab(Vector3(-12.38,7.397,2.715),Vector3(24.54,.166,5.462),OAK,4.)
	for x in [-24.27,-17.94,-6.64,-.34]:
		slab(Vector3(x,10.46,4.83),Vector3(.256,6.795,.254),STEEL,.47)
		slab(Vector3(x,12.94,2.45),Vector3(.251,.298,4.784),STEEL,.47)
		if not far:
			rail(Vector3(x,11.27,4.83),Vector3(x,12.9,3.245),.147,.148,STEEL)
			slab(Vector3(x,7.83,4.83),Vector3(.426,.687,.426),SLAB)
	for y in [12.58,13.911]:
		slab(Vector3(-12.34,y,4.83),Vector3(24.332,.244,.28),STEEL)
	slab(Vector3(-12.,13.356,4.77),Vector3(11.67,1.525,.348),STEEL)
	if not far:
		for k in 31: slab(Vector3(-24.10+k*.792,12.979,2.39),Vector3(.096,.196,4.68),OAK)
		for j in 3: pendants(Vector3(-24.,12.61,1.+j*1.4),Vector3(-.42,12.61,1.+j*1.4),17)
	balustrade(Vector3(-24.61,7.48,5.32),Vector3(-14.,7.48,5.32),6)
	balustrade(Vector3(-10.3,7.48,5.32),Vector3(-.09,7.48,5.32),6)
	stairs(0)
	if not far:
		for x in SITE.BAYS: trestle(x,7.48,3.27,false)

func food_hall():
	# Tall industrial lintels, old brick piers and a timber loading platform.
	for i in 11:
		var left := .37 + i*6.186
		var center := left+3.093
		slab(Vector3(left,9.42,.525),Vector3(.56,7.56,.377),OXIDE,3.)
		if i==1: continue
		sash(Vector3(center,9.911,.554),5.1,3.99,6,i in [3,4,7,8,10])
		slab(Vector3(center,12.174,.71),Vector3(5.94,.5,.668),SLAB)
		slab(Vector3(center,11.914,.848),Vector3(5.99,.132,.391),STEEL)
		if not far:
			slab(Vector3(center,7.739,.781),Vector3(5.91,.332,.512),SHADOW)
			for side in [-1.,1.]:
				var fixture: Vector3=Vector3(center+side*2.73,11.35,.885)
				pipe(fixture+U*.568,fixture+Z*.28+U*.568,.047,STEEL,5)
				taper(fixture+Z*.27+U*.411,fixture+Z*.27+U*.57,.213,.06,7,STEEL)
				sphere(fixture+Z*.27+U*.392,Vector3(.092,.071,.092),LIGHTS,5)
	slab(Vector3(8.65,10.45,.587),Vector3(4.79,3.13,.171),INLAY,3.)
	slab(Vector3(50.2,12.405,.985),Vector3(11.252,1.443,.27),Color("263d37"))
	slab(Vector3(40.85,6.839,2.83),Vector3(54.3,1.821,4.78),CEDAR,4.)
	slab(Vector3(40.85,7.816,2.83),Vector3(54.3,.188,4.78),OAK,4.)
	for span in [[13.7,22.64],[26.16,47.73],[51.57,62.1],[65.,68.]]:
		var l: float = span[1]-span[0]
		balustrade(Vector3(span[0],7.91,5.12),Vector3(span[1],7.91,5.12),ceili(l/2.))
		slab(Vector3(span[0]+l*.5,7.53,5.24),Vector3(l,.21,.137),SHADOW)
	for i in range(1,4): stairs(i)
	var a := Vector3(2.,6.41,3.9)
	var b := Vector3(13.7,7.91,3.9)
	rail(a-U*.089,b-U*.089,2.646,.18,OAK)
	for side in [-1.,1.]:
		var d: Vector3 = Z*1.255*side
		balustrade(a+d,b+d,7)
		rail(a+d-U*.24,b+d-U*.24,.105,.37,STEEL)
	for j in SITE.TABLES.size(): trestle(SITE.TABLES[j],7.91,3.32,j != 2)
	if not far:
		var previous:=Vector3.ZERO
		for i in 7:
			var post_at := Vector3(14.32+i*8.785,11.741,5.056)
			pipe(post_at-U*3.89,post_at,.043,STEEL)
			if i>0: pendants(previous,post_at,8)
			previous=post_at
			pendants(post_at,post_at-Z*4.023,4)

func cycle_shop():
	for i in 10:
		var mid:=72.54+i*7.503
		var z:=1.555 if i<6 else 2.28
		sash(Vector3(mid,12.935,z),6.94,2.242,5)
		sash(Vector3(mid,8.324,z),6.75,3.241,6,i in [1,3,6,8])
		slab(Vector3(mid-3.662,9.452,z+.108),Vector3(.268,9.67,.32),INLAY)
	for x in [75.41,83.24,91.07,98.9,106.73,114.56]:
		slab(Vector3(x,8.,4.10),Vector3(.229,4.861,.248),STEEL)
		slab(Vector3(x,10.188,2.82),Vector3(.229,.324,2.61),OAK)
	slab(Vector3(94.985,10.451,2.874),Vector3(41.8,.391,3.075),IRON)
	slab(Vector3(94.985,10.443,4.372),Vector3(41.914,.784,.144),Color("384a44"))
	slab(Vector3(94.84,10.61,4.414),Vector3(13.42,1.357,.101),Color("943f2d"))
	if not far:
		for x in [82.94,89.24,100.89,105.46]:
			var c := Vector3(x,7.611,1.97)
			xf = Transform3D(Basis(Z,.115 if x<92. else -.105),c)
			# Two-hoop window display, alternating road and step-through frames.
			for side in [-1.,1.]:
				var center: Vector3 = X*side*.662
				for j in 19:
					var a:=center+U.rotated(Z,TAU*j/19.)*.365
					var b:=center+U.rotated(Z,TAU*(j+1)/19.)*.365
					pipe(a,b,.034,INK,5)
					if j%3==0: pipe(a,center,.008,INLAY,3)
				pipe(center,center-Z*.154,.066,OAK,6)
			var pedal := Vector3(-.09,-.053,.077)
			var saddle := Vector3(-.263,.567,.073)
			var stem := Vector3(.447,.524,.076)
			var frame := Color("ee8e35") if x<86. or x>103. else Color("81cdb0")
			pipe(-X*.662,pedal,.029,frame)
			pipe(-X*.662,saddle-U*.138,.024,frame)
			pipe(X*.662,stem,.034,frame)
			pipe(pedal,stem-U*.078,.042,frame)
			pipe(pedal,saddle,.031,frame)
			pipe(saddle-U*.168,stem,.033,frame)
			slab(saddle,Vector3(.294,.08,.116),CEDAR)
			pipe(stem,stem+U*.09+X*.171,.037,INLAY)
			pipe(pedal,pedal+Z*.046,.095,IRON,9)
			xf=Transform3D.IDENTITY
		for x in [83.24,91.07,98.9,106.73,114.56]:
			pendants(Vector3(x-7.83,10.188,4.1),Vector3(x,10.188,4.1),8)
		for i in 3:
			var mid := 120.43+i*9.23
			slab(Vector3(mid,10.451,3.039),Vector3(7.45,.265,1.843),ZINC)

func workshops():
	for i in 10:
		var x:=148.37+6.036*i
		sash(Vector3(x,9.52,2.342),5.14,3.211,4,i%4==2,i%3==0)
		slab(Vector3(x,11.258,2.381),Vector3(5.643,.231,.43),INLAY)
		slab(Vector3(x-2.99,9.53,2.473),Vector3(.374,7.36,.412),OXIDE,3.)
