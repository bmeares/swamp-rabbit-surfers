extends "res://../tools/bake_meeting_places.gd"
## The portable bandstand at NOMA Square. The audience is on the -Z side.
## Every instrument is registered to the hands in bake_festival_people.gd.
## godot --headless --path game -s ../tools/bake_live_stage.gd -- --write
const LIVE := "res://events/live/"
const PINE := Color("17493f")
const TEAL := Color("2f796b")
const MELON := Color("da593c")
const AMBER := Color("f6b043")
const OAT := Color("fff0ce")
const SEAT := Color("abc438")
const BLACK := Color("1e2731")
const WIRE := Color("65504e")
const SKY := Color("548ba9")
const BOARD := Color("ba7449")
const SILVER := Color("c1caba")
const DECK := .756

func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	for piece in ["bandstand","keyboard","microphone","guitar","green_chair","festoon"]:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf=Transform3D.IDENTITY
		rng.seed=25410
		call(piece)
		surface.index()
		var mesh:=surface.commit()
		mesh.surface_set_material(0,material)
		var faces:=mesh.surface_get_array_index_len(0)/3
		valid=valid and faces>0 and faces < 19000
		print("MUSIC ",piece," ",faces," triangles  ",mesh.get_aabb())
		if "--write" in OS.get_cmdline_user_args():
			valid=valid and ResourceSaver.save(mesh,LIVE+piece+".res",ResourceSaver.FLAG_COMPRESS)==OK
	quit(0 if valid else 1)

func face(c:Vector3,r:float,d:float,tint:Color,glow:=0.,n:=14):
	taper(c,c-Z*d,r,r,n,tint,.65,glow)
	disk(c-Z*d,r,tint,n,-Z,glow)

func blossom(p:Vector3,r:float,petal:Color):
	# Four notched bracts around a honey-coloured centre.
	for i in 4:
		var tilt:=Basis(Z,PI*.5*i+.25)
		var c:=p+tilt*U*r*.13
		tone(petal,.036)
		for j in 12:
			vertex(c,-Z)
			for k in [j,j+1]:
				var t:float=TAU*k/12.
				var q:=Vector3(.36*sin(t),.42-.47*cos(t)-(.097 if k==6 else .0),-.09*(1.-cos(t)))
				vertex(c+tilt*q*r,-Z+tilt*q*.29)
	face(p-Z*r*.07,r*.24,r*.1,AMBER,.12,10)

func bandstand():
	# Planked stage, routed apron and compact stairs behind the monitors.
	plank(U*.354,Vector3(10.6,.708,5.36),PINE)
	for j in 18:
		var z:float=(j-8.5)*.298
		plank(Vector3(0,.72,z),Vector3(10.7,.072,.294),
			[Color("d9985f"),Color("c98a56"),Color("c78049"),Color("c38153")][(3*j+j/3)%4])
	for j in 27:
		plank(Vector3((j-13)*.391,.35,-2.684),Vector3(.385,.61,.038),
			[Color("245747"),Color("236152"),Color("195343")][j%3])
	for y in [.084,.642]:
		plank(Vector3(0,y,-2.714),Vector3(10.66,.046,.074),BRASS)
	plank(Vector3(.0,DECK-.034,-2.699),Vector3(10.72,.068,.06),ASPEN)
	for j in 25:
		var c:=Vector3((j-12)*.42,DECK-.146,-2.751)
		face(c,.046,.022,AMBER,.72,8)
	for side:float in [-1.,1.]:
		for i in 3:
			var h:=.189*(3-i)
			var p:=Vector3(side*(5.48+i*.36),0.,1.55)
			plank(p+U*h*.5,Vector3(.36,h,1.7),PINE)
			plank(p+U*(h-.024),Vector3(.397,.048,1.712),ASPEN)
		for z:float in [-2.37,2.37]:
			var p:=Vector3(4.75*side,DECK,z)
			for dx in [-.119,.119]:
				pipe(p+X*dx,p+X*dx+U*3.44,.046,BLACK)
			for i in 10:
				var dx:=.119 if i%2 else -.119
				pipe(p+X*dx+U*(.34*i),p-X*dx+U*(.34*i+.34),.023,BRASS)
			plank(p+U*.098,Vector3(.432,.196,.41),INK)
			plank(p+U*3.137,Vector3(.39,.08,.302),BRASS)
		var back:=Vector3(4.78*side,3.962,0.)
		pipe(back+Z*2.9,back-Z*2.9,.077,INK)
		for column in 2:
			var p:=Vector3(side*(3.9-column*.58),DECK+.2+column*.205,2.283)
			var color:Color=[MELON,AMBER][column]
			plank(p+U*1.41,Vector3(.448,2.82,.054),color)
			for h in 3: blossom(p+Vector3(0,.354+h*.68,-.036),.164,OAT)
		for j in 2:
			speaker(Vector3(side*4.313,DECK+.878*j,-1.96))
		monitor(Vector3(side*1.635,DECK,-2.26))
		tub(Vector3(side*4.796,0.,-3.215))
		for j in 2:
			var q:=Vector3(side*(1.14+2*j),4.222,-2.48)
			var dir:=(Vector3(-side*.19,-1,.5)).normalized()
			pipe(q+U*.213,q,.047,BLACK)
			taper(q,q+dir*.33,.139,.201,14,INK,.52)
			taper(q+dir*.33,q+dir*.367,.20,.201,14,GOLD,.41)
			# Light the face of the lens instead of placing a lamp per lens.
			taper(q+dir*.367,q+dir*.373,.163,.0,14,OAT,.73,1.2)
	# Teal folded backdrop with a warm path of late sunlight.
	for j in 42:
		var x:float=.22*(j-20.5)
		var z:float=2.436+(.044 if j%2==0 else -.044)
		plank(Vector3(x,2.415,z),Vector3(.223,3.32,.083),[PINE,TEAL,Color("215f54")][(j+j/7)%3])
	face(Vector3(0,2.585,2.29),1.459,.076,AMBER,.043,48)
	face(Vector3(0,2.585,2.20),1.366,.064,MELON,.06,48)
	blossom(Vector3(0.,2.644,2.122),1.15,OAT)
	for side:float in [-1.,1.]:
		for j in 4:
			var c:=Vector3(side*(1.88+j*.316),2.557,2.14)
			pipe(c-U*.091*(j+1),c+U*.091*(j+1),.039,AMBER)
	canopy()

func roof_at(i:int,z:float)->Vector3:
	var rate:float=(i-12)/12.
	return Vector3(5.67*rate,5.013-1.157*rate*rate,z)

func canopy():
	# Curved roof. Alternating rows have a narrow, stitched canvas seam.
	for i in 24:
		var a:=roof_at(i,-2.945)
		var b:=roof_at(i+1,-2.945)
		var d:=b-a
		var angle:=atan2(d.y,d.x)
		var rot:=Basis(Z,angle)
		var up:=rot*U
		plank((a+b)*.5+Z*2.945,Vector3(d.length()+.019,.103,5.89),
			[Color("1e574e"),Color("24655a"),Color("235d52")][i%3],rot)
		pipe(a+up*.054,a+up*.054+Z*5.89,.022,TEAL)
		for z in [-.023,5.91]:
			var edge:Vector3=a+Z*z
			pipe(edge,edge+d,.053,GOLD)
			plank(edge+d*.5-U*.21,Vector3(d.length()+.016,.395,.055),TEAL,rot)
			pipe(edge-U*.39,edge+d-U*.39,.027,COPPER)
		var bulb:Vector3=a+d*.5-U*.264-Z*.061
		face(bulb,.053,.045,AMBER,.9,8)
		for edge:float in [-.07,5.92]:
			var p:Vector3=a+Z*edge-U*.025
			taper(p,p+d-U*.35,.018,.018,6,BRASS)
	plank(Vector3(0,4.645,-3.064),Vector3(4.872,.998,.136),PINE)
	for y in [4.159,5.131]:
		plank(Vector3(0,y,-3.152),Vector3(4.9,.051,.067),GOLD)
	# Raised letters built in the same gold and cream as the stage trim.
	var glyphs:=[
		[[0.,0.,0.,1.],[0.,1.,.73,0.],[.73,0.,.73,1.]],
		[[.14,0.,.57,0.],[.14,0.,.0,.15],[.0,.15,.0,.85],[.0,.85,.14,1.],[.14,1.,.57,1.],[.57,1.,.73,.85],[.73,.85,.73,.15],[.73,.15,.57,0.]],
		[[0.,0.,0.,1.],[0.,1.,.418,.44],[.418,.44,.836,1.],[.836,1.,.836,0.]],
		[[0.,0.,.367,1.],[.367,1.,.734,0.],[.11,.295,.621,.295]]
	]
	for i in 4:
		var pen:=Vector3(1.272-.68*i,4.331,-3.166)
		for stroke in glyphs[i]:
			var a:Vector3=pen+.639*Vector3(-stroke[0],stroke[1],0)
			var b:Vector3=pen+.639*Vector3(-stroke[2],stroke[3],0)
			taper(a,b,.061,.061,10,OAT,.63,.23)
			sphere(a,Vector3.ONE*.0609,OAT)
			sphere(b,Vector3.ONE*.0609,OAT)
	for side:float in [-1.,1.]:
		blossom(Vector3(side*1.89,4.673,-3.168),.302,OAT)

func tub(p:Vector3):
	rise(p,[[.01,.269],[.468,.384,BRICK],[.509,.407,MELON],[.53,.38,COPPER]],10)
	spray(p+U*.628,.479,.298,2)

func speaker(p:Vector3):
	plank(p+U*.439,Vector3(.617,.878,.489),BLACK)
	for s:float in [-1.,1.]:
		plank(p+Vector3(s*.293,.439,-.25),Vector3(.024,.859,.031),WIRE)
	for j in 2:
		var c:=p+Vector3(0.,.29+.401*j,-.247)
		var r:=.231-.099*j
		face(c,r+.023,.018,WIRE)
		face(c-Z*.018,r,.025,INK)
		face(c-Z*.044,r*.39,.017,BLACK)
	face(p+Vector3(-.235,.812,-.256),.019,.009,AMBER,.93,6)

func monitor(p:Vector3):
	plank(p+U*.17,Vector3(.733,.259,.459),BLACK,Basis(X,.405))
	plank(p+Vector3(0.,.13,-.202),Vector3(.479,.036,.074),BRASS)

func keyboard():
	var p:=Vector3(0,.782,-.43)
	# The two rails of a folding X stand, felt pads and rubber feet.
	for s:float in [-1.,1.]:
		var q:=Vector3(.51*s,.037,-.39)
		pipe(q+Z*.232,q-Z*.232,.036,INK)
		for dz:float in [-.14,.14]:
			pipe(q+Z*dz,p+Vector3(-.51*s,-.039,dz+.04),.027,BLACK)
		face(Vector3(.81*s,.729,-.617),.048,.032,GOLD)
	plank(p,Vector3(1.74,.159,.441),MELON)
	plank(p-U*.087,Vector3(1.731,.025,.442),BRICK)
	plank(p+Z*.075+U*.072,Vector3(1.585,.035,.274),BLACK)
	for s:float in [-1.,1.]:
		plank(p+X*s*.827+U*.027,Vector3(.081,.181,.453),CHERRY)
		plank(p+X*s*.827+U*.124,Vector3(.085,.018,.455),BOARD)
	plank(p-Z*.218,Vector3(1.553,.121,.015),RED)
	plank(p-Z*.231,Vector3(.4,.036,.009),OAT)
	for j in 35:
		var q:=p+Vector3(.044*(j-17),.092,.08)
		plank(q,Vector3(.0421,.023,.252),OAT)
		if j%7 in [0,1,3,4,5]:
			plank(q+Vector3(.022,.023,-.041),Vector3(.026,.038,.157),INK)
	for j in 9:
		var q:=p+Vector3((j-4)*.121,.079,-.131)
		taper(q,q+U*.032,.021,.017,8,BLACK)
		disk(q+U*.033,.015,AMBER if j%2 else SILVER,8)
	for s:float in [-1.,1.]:
		for j in 6:
			plank(p+Vector3(s*(.548+.023*j),.083,-.127),Vector3(.009,.014,.102),BLACK)

func microphone():
	# Art deco, with a warm metal case and cardan yoke.
	var foot:=Vector3(.063,0.,-.39)
	rise(foot,[[.0,.196],[.033,.197,INK],[.067,.113,BLACK],[.068,.042,BRASS],
		[.116,.042,BRASS],[.117,.024,INK],[.864,.024,INK],[.866,.038,BRASS],
		[.942,.038,BRASS],[.944,.021,SILVER],[1.202,.021,SILVER]],12)
	var m:=foot+Vector3(0.,1.316,-.003)
	plank(m-U*.122,Vector3(.206,.029,.046),BRASS)
	for s:float in [-1.,1.]:
		plank(m+Vector3(s*.095,-.068,0.),Vector3(.018,.109,.044),GOLD)
		sphere(m+X*(.096*s),Vector3.ONE*.028,GOLD,8)
	plank(m,Vector3(.139,.143,.12),SILVER)
	for s:float in [-1.,1.]:
		sphere(m+U*.069*s,Vector3(.079,.047,.065),SILVER,10)
	for i in 5:
		plank(m+Vector3(0.,.027*(i-2),-.061),Vector3(.133,.016,.012),BLACK)
	plank(m-Z*.071,Vector3(.027,.156,.013),GOLD)
	face(m-Z*.081,.023,.013,MELON,0.,10)
	var c:=foot+U*.012
	for i in 24:
		var f:float=(i+1.)/24.
		var q:=foot+Vector3(-1.713*f+.199*sin(f*3.*PI),.011,1.72*f+.31*sin(f*2.*PI))
		pipe(c,q,.011,BLACK)
		c=q

func guitar():
	# A parlor guitar. The neck tips back towards the raised hand.
	var center:=Vector3(-.172,.924,-.336)
	var along:=Vector3(.646,.161,.063).normalized()
	var up:=(-Z).cross(along).normalized()*-1.
	xf=Transform3D(Basis(along,up,along.cross(up)),center)
	var last:=Vector3.ZERO
	for i in 49:
		var t:=i*TAU/48.
		var bulge:float=(1.-.317*exp(-pow((cos(t)-.178)/.32,2.)))
		var c:=Vector3(.319*cos(t),.264*sin(t)*bulge*(1.-.173*cos(t)),.0)
		if i>0:
			tone(BRICK)
			quad(last+Z*.067,c+Z*.067,c-Z*.072,last-Z*.072,(last+c).normalized())
			for s:float in [-1.,1.]:
				var d:=Z*(.067 if s>0. else -.072)
				tone(OAT)
				quad(last+d,c+d,c*.946+d,last*.946+d,Z*s)
				tone(Color("f2a53e") if s<0 else CHERRY)
				vertex(d,Z*s)
				vertex(last*.946+d,Z*s)
				vertex(c*.946+d,Z*s)
		last=c
	var hole:=Vector3(.073,0.,-.074)
	face(hole,.091,.002,PINE)
	face(hole-Z*.002,.084,.003,OAT)
	face(hole-Z*.005,.074,.003,Color("402434"))
	plank(Vector3(.46,0.,-.013),Vector3(.487,.094,.069),CHERRY)
	plank(Vector3(.438,0.,-.067),Vector3(.529,.089,.034),Color("472b2a"))
	plank(Vector3(-.148,0.,-.079),Vector3(.051,.158,.024),CHERRY)
	plank(Vector3(-.149,.0,-.091),Vector3(.012,.121,.004),OAT)
	for j in 14:
		var x:=.683-.0327*j-.0006*j*j
		plank(Vector3(x,0.,-.085),Vector3(.005,.091,.003),BRASS)
		if j in [3,5,7,10]:
			face(Vector3(x+.015,0.,-.087),.008,.006,OAT,0.,6)
	plank(Vector3(.787,.0,-.038),Vector3(.197,.13,.065),BOARD)
	for j in 3:
		for s:float in [-1.,1.]:
			var p:=Vector3(.732+.053*j,.041*s,-.062)
			pipe(p,p+U*.048*s,.01,BRASS)
			sphere(p+U*.048*s,Vector3(.019,.012,.022),OAT)
			face(p,.017,.017,SILVER)
	for i in 6:
		var p:=Vector3(-.152,(i-2.5)*.0117,-.096)
		pipe(p,p+.882*X,.00186,OAT,4)
	xf=Transform3D.IDENTITY
	# Woven strap behind the picking arm.
	rail(Vector3(.119,1.02,-.276),Vector3(.191,1.295,-.031),.073,.016,CEDAR)
	rail(Vector3(-.427,.974,-.303),Vector3(-.20,1.297,.041),.069,.018,CEDAR)

func green_chair():
	# The seat origin is .34 m above the tiles, level with the underside
	# of a seated guest. The rolled back is split into lime slats.
	for s:float in [-1.,1.]:
		var foot:=X*.262*s+U*.018
		pipe(foot-Z*.245,foot+Z*.206+U*.29,.018,SEAT)
		pipe(foot+Z*.234,foot-Z*.208+U*.295,.018,SEAT)
		pipe(foot+Z*.185+U*.286,foot+Z*.27+U*.783,.019,SEAT)
		for dz:float in [-.245,.234]:
			taper(foot+Z*dz-U*.018,foot+Z*dz+U*.018,.021,.021,6,INK)
	for i in 5:
		plank(Vector3(0.,.328,(i-2)*.1),Vector3(.512,.024,.094),SEAT)
	for i in 3:
		plank(Vector3(0.,.592+i*.076,.221+i*.016),Vector3(.525,.069,.017),SEAT,Basis(X,.167))

func festoon():
	# One 9 m span with a gentle catenary. Fabric pennants alternate with lamps.
	var p:=Vector3.ZERO
	for i in 32:
		var s:float=(i+1.)/32.
		var q:=Vector3(9.*s,.514*(cosh((s-.5)*2.65)-cosh(1.325)),.0)
		pipe(p,q,.014,INK,5)
		if i%2==0:
			pipe(q,q-U*.101,.034,INK)
			rise(q-U*.209,[[0.,.0],[.038,.057,OAT],[.074,.058,OAT],[.112,.031,OAT]],7)
			taper(q-U*.21,q-U*.145,.015,.064,7,OAT,.41,1.02)
			taper(q-U*.145,q-U*.095,.064,.032,7,OAT,.52,1.02)
		else:
			var tint:Color=[MELON,AMBER,SKY,OAT,SEA][(i/2)%5]
			var d:=(q-p).normalized()*.152
			tone(tint)
			vertex(p-d,-Z)
			vertex(p+d,-Z)
			vertex(p-U*(.23+.09*sin(i))+Z*.071,-Z)
		p=q
