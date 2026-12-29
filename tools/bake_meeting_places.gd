extends "res://../tools/bake_main_street.gd"
## Small architectural pieces at the story stops. Local +Z faces the visitor,
## X is along the frontage. One opaque indexed surface per piece, no runtime
## primitives. godot --headless --path game -s ../tools/bake_meeting_places.gd -- --write
const U := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const CREAM := Color("ffefc9")
const RED := Color("b64229")
const BRICK := Color("933827")
const ASPEN := Color("dfae75")
const CHERRY := Color("865036")
const CEDAR := Color("643d2b")
const IVY := Color("18594b")
const INK := Color("212d2e")
const COPPER := Color("c98247")
const SEA := Color("348475")
const SUN := Color("ffc748")
const GLASS := Color("264042")
var xf := Transform3D.IDENTITY
var cubes := BoxMesh.new().get_mesh_arrays()

func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	for item in ["trail_shelter","valet","delivery_cycle","pizzeria","bistro","one_bistro","one_table","shade","reading_bench","plaza_tree"]:
		if "--one" in OS.get_cmdline_user_args() and item not in ["one_bistro","one_table","shade"]: continue
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		rng.seed = 29601
		call(item)
		surface.index()
		var mesh: ArrayMesh = load("res://../tools/bake_valet.gd").outward(surface.commit())
		if item in ["shade", "one_bistro", "one_table"]:
			var mesh_metal := ShaderMaterial.new()
			mesh_metal.shader = load(DEST+"plaza_screen.gdshader")
			mesh.surface_set_material(0,mesh_metal)
		else:
			mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		print("PLACE ",item," faces=",tris," ",mesh.get_aabb())
		valid = valid and tris>0 and tris<12000
		if "--write" in OS.get_cmdline_user_args():
			valid = (ResourceSaver.save(mesh,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

func vertex(v: Vector3, n: Vector3):
	super.vertex(xf*v,xf.basis*n)

func plank(p: Vector3, size: Vector3, col: Color, rot := Basis.IDENTITY, glow := .0, shine := .0):
	tone(col,glow,shine)
	for i in cubes[Mesh.ARRAY_INDEX]:
		vertex(p + rot*(cubes[Mesh.ARRAY_VERTEX][i]*size), rot*cubes[Mesh.ARRAY_NORMAL][i])

func pipe(a: Vector3, b: Vector3, r: float, col: Color, sides := 6):
	taper(a,b,r,r,sides,col,.53)

func rail(a: Vector3,b: Vector3,w: float,h: float,col: Color):
	var dir := a.direction_to(b)
	var across := dir.cross(U if absf(dir.y)<.97 else Z).normalized()
	plank((a+b)*.5,Vector3(w,h,a.distance_to(b)),col,Basis(across,dir.cross(across),dir))

func disk(at: Vector3, r: float, color: Color, n := 16, axis := U, glow := 0.):
	tone(color,glow)
	var base := X if absf(axis.dot(X))<.95 else Z
	var a := base*r
	for i in range(1,n+1):
		var b := (base*r).rotated(axis,i*TAU/n)
		vertex(at,axis)
		vertex(at+b,axis)
		vertex(at+a,axis)
		a=b

func dot_trim(a: Vector3, b: Vector3, r: float, col: Color, count: int):
	for i in count: sphere(a.lerp(b,float(i)/(count-1)),Vector3.ONE*r,col,5)

func post(x: float,y: float,thick: float,col: Color):
	var at := X*x
	plank(at+U*(y*.5-.08),Vector3(thick,y+.16,thick),col)
	for i in [-1,1]:
		plank(at+U*(y*.5-.08)+Z*thick*.5+X*thick*.34*i,Vector3(.014,y-.13,.01),CHERRY)
	for h in [.12,y-.13]:
		plank(at+U*h,Vector3(thick+.035,.073,thick+.035),INK)
		plank(at+U*(h+.035),Vector3(thick+.041,.012,thick+.041),COPPER)
	plank(at+U*y,Vector3(thick+.058,.054,thick+.058),BRASS)
	taper(at+U*(y+.025),at+U*(y+.128),thick*.89,.012,4,COPPER,.56)

func trail_shelter():
	# A timber trail kiosk. The lit route dots and Orange Line dashes are
	# separate live objects, so the whole face between the rails is left open.
	plank(Vector3(0,1.55,-.005),Vector3(3.5,2.2,.16),Color("173f38"))
	for i in 6:
		plank(Vector3(0,.605+i*.362,-.103),Vector3(3.46,.347,.06),[CEDAR,CHERRY][i%2])
	for side in [-1,1]:
		post(1.807*side,2.78,.15,CEDAR)
		plank(Vector3(1.692*side,1.558,.086),Vector3(.025,2.10,.014),ASPEN)
		plank(Vector3(1.65*side,2.411,.081),Vector3(.062,.063,.021),GOLD,Basis(Z,PI*.25))
		for z in [-.34,.34]:
			rail(Vector3(side*1.78,2.42,0),Vector3(side*1.78,2.818,z),.072,.077,CHERRY)
	for h in [.466,2.64]:
		plank(Vector3(0,h,0),Vector3(3.755,.092,.24),CHERRY)
		plank(Vector3(0,h+.041,.124),Vector3(3.73,.017,.012),ASPEN)
		dot_trim(Vector3(-1.805,h,.117),Vector3(1.805,h,.117),.027,GOLD,2)
	for h in [.82,2.165]:
		plank(Vector3(0,h,.082),Vector3(3.345,.015,.008),BRASS)
	for h in [1.015,1.395,1.775]:
		plank(Vector3(0,h,.081),Vector3(3.13,.007,.006),Color("446652"))
	# Standing seams and drip edge on both slopes.
	for sign_z in [-1,1]:
		var r := Basis(X,sign_z*.455)
		plank(Vector3(0,2.921,.22*sign_z),Vector3(4.015,.077,.532),IVY,r)
		plank(Vector3(0,2.808,.447*sign_z),Vector3(4.05,.085,.068),COPPER)
		for k in 15:
			plank(Vector3((k-7)*.28,2.969,.22*sign_z),Vector3(.022,.034,.542),SEA,r)
	pipe(U*3.056-X*2.04,U*3.056+X*2.04,.052,COPPER,9)
	for x in [-1.69,1.69]:
		plank(Vector3(x,.117,.127),Vector3(.626,.355,.55),CHERRY)
		for h in [.013,.273]:
			plank(Vector3(x,h,.127),Vector3(.663,.052,.599),COPPER)
		far=true
		spray(Vector3(x,.352,.162),.31,.19,2 if x<0 else 1)
		far=false

func valet():
	# A pair of bent steel stands beside a hand-lettered Bike Walk sign.
	# Keep enough daylight under the sign to see the river beyond.
	for x in [-1.14,1.14]: post(x,2.515,.115,CHERRY)
	for i in 5:
		plank(Vector3(0,1.427+.232*i,0),Vector3(2.135,.229,.095),IVY.lightened(.014*(i%2)))
	for h in [1.32,2.478]:
		plank(U*h,Vector3(2.37,.072,.18),CEDAR)
		plank(U*(h+.027),Vector3(2.41,.028,.21),ASPEN)
	for x in [-1.,1.]:
		for h in [1.42,2.373]:
			sphere(Vector3(x,h,.05),Vector3.ONE*.022,GOLD)
	for sign_x in [-1,1]:
		for y in [1.752,2.168]:
			plank(Vector3(sign_x*.862,y,.053),Vector3(.13,.013,.009),BRASS)
	# Fabric pennants attached to a curved cord. No overhead mesh across the trail.
	for i in 9:
		var a := Vector3(-1.14+i*.253,1.294-.13*sin(PI*i/9.),.016)
		var b := Vector3(-1.14+(i+1)*.253,1.294-.13*sin(PI*(i+1)/9.),.016)
		pipe(a,b,.013,ASPEN,4)
		tone([RED,SUN,CREAM,SEA][i%4])
		for p in [a.lerp(b,.083),a.lerp(b,.917),(a+b)*.5-U*(.223+.037*(i%2))+Z*.035]:
			vertex(p,Z+U*.18)
	# Small timber check-in counter with fluted sides and a stack of claim tags.
	for k in 9:
		plank(Vector3((k-4)*.127,.38,.333),Vector3(.122,.958,.491),CHERRY.lightened(.056*(k%2)))
	for h in [.11,.769]:
		plank(Vector3(0,h,.333),Vector3(1.198,.058,.521),CEDAR)
	plank(Vector3(0,.886,.333),Vector3(1.294,.102,.662),ASPEN)
	for off in [Vector3(.255,.966,.355),Vector3(.383,.971,.261)]:
		plank(off,Vector3(.174,.054,.241),CREAM,Basis(U,.23))
		plank(off+U*.03,Vector3(.17,.01,.093),SUN,Basis(U,.23))
	rise(Vector3(-.371,.939,.335),[[0,.094],[.181,.131,RED],[.193,.163,BRICK],[.228,.163,RED]],9)
	spray(Vector3(-.38,1.197,.334),.142,.11,0)

func delivery_cycle(paint := SEA):
	# One parked bike. Fewer spokes and sides than the actual rider uses.
	var hub := Vector3(0,.342,0)
	for s in [-1,1]:
		var c: Vector3 = hub+X*(s*.628)
		for j in 24:
			var a := U.rotated(Z,TAU*j/24.)
			var b := U.rotated(Z,TAU*(j+1)/24.)
			pipe(c+.312*a,c+.312*b,.032,INK,5)
			pipe(c+.287*a,c+.287*b,.013,CREAM,4)
			if j%2==0: pipe(c,c+a*.277,.005,Color("c2d4c6"),3)
		pipe(c-Z*.086,c+Z*.086,.037,BRASS)
	var pedal := Vector3(-.087,.318,0)
	var seat := Vector3(-.234,.826,0)
	var fork := Vector3(.42,.827,0)
	for s in [-1,1]:
		var a: Vector3 = Z*(.052*s)
		pipe(hub-X*.628+a,pedal,.016,paint)
		pipe(hub-X*.628+a,seat,.017,paint)
		pipe(hub+X*.628+a,fork,.02,paint)
	pipe(pedal,seat+U*.086,.026,IVY)
	pipe(pedal,fork-U*.092,.035,paint)
	pipe(seat-U*.198,fork,.021,paint)
	pipe(fork-U*.093+X*.035,fork+U*.15-X*.065,.024,BRASS)
	pipe(fork+U*.135-X*.055-Z*.24,fork+U*.135-X*.055+Z*.24,.022,CREAM)
	for s in [-1,1]:
		pipe(Vector3(.368,.961,.243*s),Vector3(.229,1.007,.248*s),.026,CEDAR)
	sphere(seat+U*.083,Vector3(.152,.05,.082),CHERRY)
	disk(pedal+Z*.075,.092,COPPER,12,Z)
	pipe(pedal+Z*.088,pedal+Z*.088+U*.138,.018,INK)
	plank(pedal+Z*.105+U*.138,Vector3(.082,.023,.098),INK)
	# Inverted U rack with a painted enamel stripe at the rails.
	for x in [-.24,.24]:
		pipe(Vector3(x,-.088,-.144),Vector3(x,.594,-.144),.033,INK)
		pipe(Vector3(x,.33,-.144),Vector3(x,.478,-.144),.035,BRASS)
	for k in 10:
		var a := Vector3(.24,.0,0).rotated(Z,k*PI/10.)
		var b := Vector3(.24,.0,0).rotated(Z,(k+1)*PI/10.)
		pipe(Vector3(0,.594,-.144)+a,Vector3(0,.594,-.144)+b,.034,INK)

func canvas(a: float,b: float,y: float,depth: float,panels: int):
	# Fabric goes taut over three rails, with a rolled scallop on each bay.
	var w := (b-a)/panels
	var spine := [Vector3(0,y+.76,.282),Vector3(0,y+.525,depth*.53),Vector3(0,y+.12,depth*.84),Vector3(0,y,depth)]
	for k in panels:
		var c: Color = [RED,CREAM,RED,CREAM,BRICK,CREAM][k%6]
		var left := X*(a+k*w)
		var right := left+X*w
		tone(c)
		for j in spine.size()-1:
			var top: Vector3 = spine[j]
			var low: Vector3 = spine[j+1]
			quad(top+left,top+right,low+right,low+left,(low-top).cross(-X))
		for i in 7:
			var u := float(i)/7.
			var v := float(i+1)/7.
			var l := left.lerp(right,u)+Vector3(0,y,depth)
			var r := left.lerp(right,v)+Vector3(0,y,depth)
			var hl := .126+.116*sqrt(1.-pow(2*u-1,2))
			var hr := .126+.116*sqrt(1.-pow(2*v-1,2))
			quad(l,r,r-U*hr,l-U*hl,Z)
			tone(CREAM)
			quad(l-U*hl,r-U*hr,r-U*(hr+.025),l-U*(hl+.025),Z)
			tone(c)
	for x in [a+.05,b-.05]:
		pipe(Vector3(x,y-.33,.325),Vector3(x,y-.07,depth-.05),.024,INK)
		pipe(Vector3(x,y-.07,depth-.05),Vector3(x,y+.684,.314),.019,INK)
	pipe(Vector3(a,y-.032,depth-.055),Vector3(b,y-.032,depth-.055),.036,CEDAR)

func wall_lamp(at: Vector3):
	plank(at-Z*.157,Vector3(.12,.46,.071),INK)
	pipe(at+U*.179-Z*.168,at+U*.242,.039,BRASS)
	taper(at+U*.147,at+U*.255,.173,.028,7,INK)
	taper(at-U*.166,at+U*.144,.097,.125,7,CREAM,0.,.88)
	taper(at-U*.203,at-U*.166,.024,.127,7,INK)
	for side in [-1,1]:
		pipe(at-U*.174+X*.098*side,at+U*.142+X*.123*side,.017,INK)

func pizzeria():
	# Washington Street. Shallow shopfront overlay follows the actual wall.
	# Cornice shadow, recessed kick plates, warm kitchen, reeded pilasters.
	plank(Vector3(0,1.83,.018),Vector3(8.535,4.48,.155),IVY)
	for layer in [[.122,.28,.275,CEDAR],[.276,.073,.268,ASPEN],[2.827,.126,.36,INK],
			[3.585,.243,.31,INK],[3.657,.07,.346,COPPER],[4.14,.082,.391,BRASS],
			[4.217,.125,.462,INK],[4.302,.057,.52,CREAM]]:
		plank(Vector3(0,layer[0],.174),Vector3(8.74,layer[1],layer[2]),layer[3])
	for mid in [-2.522,2.522]:
		# A row of amber shelves, stacked napkins, sauce tins and basil pots.
		plank(Vector3(mid,1.57,.149),Vector3(2.94,2.579,.072),GLASS,Basis.IDENTITY,.035)
		for pane in 4:
			var x: float = mid+(pane-1.5)*.716
			plank(Vector3(x,1.694,.197),Vector3(.681,1.871,.015),Color("345554"),Basis.IDENTITY,.128)
			plank(Vector3(x,2.655,.211),Vector3(.637,.193,.022),COPPER,Basis.IDENTITY,.41)
			plank(Vector3(x,.52,.194),Vector3(.689,.372,.08),INK)
			plank(Vector3(x,.52,.254),Vector3(.598,.303,.06),IVY)
			plank(Vector3(x+.349,1.593,.26),Vector3(.043,2.52,.055),INK)
			var dish := Vector3(x,2.3,.234)
			pipe(dish+U*.247,dish+U*.083,.009,INK)
			taper(dish-U*.035,dish+U*.084,.174,.031,8,BRASS)
			taper(dish-U*.101,dish-U*.047,.047,.121,8,CREAM,0.,.87)
			for j in 3:
				var p := Vector3(x+(j-1)*.16,.951,.224)
				plank(p,Vector3(.116,.222,.082),[BRICK,RED,BRICK][j])
				plank(p+U*.015+Z*.047,Vector3(.116,.087,.02),CREAM)
				plank(p+U*.124,Vector3(.122,.038,.095),BRASS)
		for level in [.739,.802,1.947,2.508]:
			plank(Vector3(mid,level,.252),Vector3(2.95,.051,.078),INK)
		plank(Vector3(mid,.7,.301),Vector3(3.051,.067,.191),ASPEN)
		canvas(mid-1.563,mid+1.563,2.714,1.367,11)
		# Planted boxes with wire brackets.
		plank(Vector3(mid,.524,.451),Vector3(2.294,.343,.356),CHERRY)
		for h in [.398,.541,.674]:
			plank(Vector3(mid,h,.647),Vector3(2.335,.038,.051),CEDAR)
		for x in [-.92,.92]:
			plank(Vector3(mid+x,.548,.672),Vector3(.06,.385,.048),BRASS)
		for k in 5:
			far=k%2==0
			spray(Vector3(mid+(k-2)*.43,.769,.483),.243,.238,k)
			far=false
	# Glazed double door and two brass handles.
	for s in [-1,1]:
		plank(Vector3(.435*s,1.561,.147),Vector3(.786,2.432,.103),INK,Basis.IDENTITY,.09)
		plank(Vector3(.435*s,1.556,.217),Vector3(.664,1.746,.056),GLASS,Basis.IDENTITY,.117)
		for h in [.67,1.906,2.47]:
			plank(Vector3(.435*s,h,.268),Vector3(.75,.043,.044),BRASS)
		plank(Vector3(.437*s,1.57,.255),Vector3(.031,1.767,.032),INK)
		plank(Vector3(.428*s,.395,.236),Vector3(.638,.413,.109),IVY)
		plank(Vector3(.101*s,1.165,.292),Vector3(.086,.456,.096),BRASS)
		for x in [.942*s,4.141*s]:
			plank(Vector3(x,1.664,.24),Vector3(.169,3.928,.297),INK)
			plank(Vector3(x,1.56,.383),Vector3(.121,2.384,.048),SEA)
			plank(Vector3(x,1.56,.413),Vector3(.048,2.332,.036),IVY)
			for h in [.315,2.793,3.491]:
				plank(Vector3(x,h,.269),Vector3(.233,.085,.335),BRASS)
			wall_lamp(Vector3(x,2.087,.611))
	pipe(Vector3(-.43,1.885,.287),Vector3(-.686,1.714,.287),.01,BRASS)
	pipe(Vector3(-.43,1.885,.287),Vector3(-.19,1.714,.287),.01,BRASS)
	plank(Vector3(-.432,1.587,.294),Vector3(.566,.24,.064),RED)
	# A painted pizza roundel on each end of the fascia.
	for x in [-3.48,3.48]:
		var c := Vector3(x,3.905,.284)
		disk(c,.191,ASPEN,20,Z)
		disk(c+Z*.012,.158,Color("ffda72"),18,Z)
		for j in 5: disk(c+Z*.024+U.rotated(Z,j*TAU/5)*.107,.031,BRICK,6,Z)

func one_bistro():
	bistro(true)

func one_table():
	bistro(true,false)

func bistro(at_one := false, refreshments := true):
	# Blue after the 2025 repaint at ONE. The district café retains its yellow set. Seat height and the offset from
	# the table match the sit markers in meeting_places.gd.
	var enamel := Color("237cbb") if at_one else Color("ffc928")
	var oxide := Color("174781") if at_one else Color("c57614")
	var top := Color("318dd4") if at_one else Color("ffda43")
	rise(Vector3.ZERO,[[0.,.254],[.038,.256,oxide],[.065,.16,enamel],
		[.101,.044,enamel],[.732,.035,enamel],[.748,.418,oxide],[.785,.427,enamel]],14)
	disk(U*.785,.427,top,22)
	for i in 2:
		xf = Transform3D(Basis(U,PI*i),Vector3(0,0,.837*(1-2*i)))
		for s in [-1,1]:
			var x: float = s*.232
			pipe(Vector3(x,0,-.23),Vector3(x,.551,.188),.016,enamel)
			pipe(Vector3(x,.517,.176),Vector3(x,.891,.253),.017,enamel)
			pipe(Vector3(x,.012,.265),Vector3(x,.491,-.217),.016,enamel)
			pipe(Vector3(x,.446,-.214),Vector3(x,.446,.19),.016,oxide)
			sphere(Vector3(x,.264,-.012),Vector3.ONE*.034,BRASS)
		for k in 5:
			plank(Vector3(0,.474,(k-2)*.091),Vector3(.463,.029,.077),enamel)
		for k in 3:
			plank(Vector3(0,.686+k*.083,.21+k*.016),Vector3(.456,.071,.027),top,Basis(X,.19))
		for z in [-.229,.256]:
			pipe(Vector3(-.229,.043,z),Vector3(.229,.043,z),.015,enamel)
	xf = Transform3D.IDENTITY
	if not refreshments: return
	for p in [Vector3(-.233,.786,-.098),Vector3(.19,.786,.112)]:
		rise(p,[[0.,.092],[.017,.096,CREAM],[.026,.054,CREAM],[.123,.073,CREAM],[.137,.073,BRASS]],10)
		disk(p+U*.132,.068,CEDAR,10)
		for j in 6:
			var a: Vector3 = p+U*.078+X*.06
			pipe(a+U.rotated(Z,-PI*j/6)*.039,a+U.rotated(Z,-PI*(j+1)/6)*.039,.01,CREAM,4)
	rise(Vector3(.0,.786,-.077),[[0.,.061],[.122,.096,RED],[.14,.1,BRICK]],9)
	sphere(Vector3(.0,.95,-.077),Vector3(.107,.106,.11),LEAVES[2])
	for k in 5:
		var d := Z.rotated(U,TAU*k/5.)
		petunia(Vector3(.0,1.006,-.077)+d*.092,.054,d,PETALS[k%5])

const ONE = preload("res://world/one_city_plaza.gd")

func roof_point(s: float, t: float) -> Vector3:
	# The Banker Wire specification is 20 by 125 feet. The two long rails
	# come together around a shallow bow at each end of the sail.
	var edge := maxf(0., absf(s)-16.05)/3.
	var w := sqrt(maxf(.0001,1.-edge*edge))
	return Vector3(s, 4.455 + ONE.GRADE*s + .19*cos(s*.16) + w*(.34-.55*t*t-.12*t),
		t*3.045*w + ONE.sweep(s))

func shade():
	var pewter := Color("a0abb5")
	var iron := Color("202632")
	for s: float in ONE.MASTS:
		var mid := roof_point(s,0.)
		for side: float in [-1.,1.]:
			var p := Vector3(s,0.,mid.z + side*ONE.MAST_HALF)
			var y := ONE.GRADE*s
			rise(p,[[y-.26,.134],[y+.08,.134,iron],[y+.14,.11,IRON],
				[mid.y+1.01,.108,iron],[mid.y+1.03,.111,INK]],9)
			for d: float in [-1.,1.]:
				pipe(p+U*(mid.y-.36), roof_point(s+d*.83,side*.53)-U*.11,.051,pewter)
		# Transverse beam and a row of small, warm downlights.
		for j in 8:
			var t := j*.25-1.
			var p := roof_point(s,t)-U*.175
			var q := roof_point(s,t+.25)-U*.175
			rail(p,q,.12,.136,pewter)
			var c := (p+q)*.5-U*.042
			taper(c,c-U*.152,.066,.08,6,IRON)
			disk(c-U*.156,.067,CREAM,7,-U,.93)
	# Each narrow screen has a folded lip and a gap to the next one.
	# The metal weave is shaded separately from the supports.
	var length := 19.05
	for i in 40:
		var a := -length + 2.*length*i/40.
		var b := -length + 2.*length*(i+1)/40.
		for band in 10:
			var t := band*.2-1.
			var p := roof_point(a,t)
			var q := roof_point(b,t)
			var r := roof_point(b,t+.186)-U*.18
			var h := roof_point(a,t+.186)-U*.18
			# Negative UV.x marks the woven stainless panels.
			tone(Color("b2b6bb") if band%2 else Color("a3a9af"),-1.,.83)
			quad(p,q,r,h,(h-p).cross(q-p))
			tone(Color("646f81"),.0,.69)
			quad(h,r,r+U*.034,h+U*.034,U.cross(r-h))
		for side: float in [-1.,1.]:
			pipe(roof_point(a,side),roof_point(b,side),.062,pewter,6)
		if i%2 == 1:
			for j in 10:
				var t := j*.2-1.
				pipe(roof_point(a,t), roof_point(a,t+.186)-U*.18,.027,IRON,4)
	# The blade and silver return at the Main Street end. The lettering
	# uses the game's live type system beside this mesh.
	var board := Vector3(ONE.TOTEM.x, 3.25, ONE.sweep(ONE.MASTS[-1])+ONE.TOTEM.y)
	plank(board,Vector3(.265,2.02,.59),Color("f2f1ec"))
	for rise_y: float in [-.78,.78]:
		pipe(board+U*rise_y-X*.36,board+U*rise_y,.064,iron)
	plank(board+Vector3(.142,.767,0),Vector3(.023,.118,.53),iron,Basis(X,-.79))


func reading_bench():
	# Deep-green loop arms, cast legs, sapele slats and brass carriage bolts.
	for s in [-1,1]:
		var x: float = .819*s
		for z in [-.168,.168]:
			taper(Vector3(x,-.16,z*1.4),Vector3(x,.482,z),.049,.065,7,INK)
			plank(Vector3(x,.016,z*1.3),Vector3(.098,.043,.129),IRON)
		pipe(Vector3(x,.45,-.252),Vector3(x,.45,.257),.046,INK)
		pipe(Vector3(x,.44,-.212),Vector3(x,1.141,-.376),.042,INK)
		for k in 10:
			var p := Vector3(x,.461,-.021)
			pipe(p+Z.rotated(X,-k*PI/10.)*.287,p+Z.rotated(X,-(k+1)*PI/10.)*.287,.029,IVY)
	for k in 6:
		var c := Vector3(0,.513,.243-.094*k)
		plank(c,Vector3(2.018,.065,.081),CHERRY.lightened((k%3)*.062))
		dot_trim(c-X*.821+U*.03,c+X*.821+U*.03,.014,BRASS,2)
	for k in 5:
		var p := Vector3(0,.594+.112*k,-.2-.027*k)
		plank(p,Vector3(2.026,.098,.054),CHERRY.lightened((k%2)*.09),Basis(X,-.228))
		dot_trim(p-X*.821+Z*.026,p+X*.821+Z*.026,.015,BRASS,2)
	for s in [-1.,1.]:
		var vase: Vector3 = X*s*1.523
		rise(vase,[[-.14,.212],[.086,.231,BRICK],[.492,.343,RED],[.512,.398,BRICK],[.615,.398,RED],[.638,.347,COPPER]],12)
		spray(vase+U*.701,.371,.32,1 if s<0 else 0)

func plaza_tree():
	# An oval of pale cast stone around each tree, edged in low greenery.
	var stone := Color("cab69b")
	var light := Color("f5dfb6")
	rise(Vector3.ZERO,[[-.33,1.865],[.112,1.865,stone],[.185,1.912,light],
			[.285,1.912,light],[.297,1.686,stone]],26,.07)
	disk(U*.278,1.713,Color("716240"),28)
	disk(U*.301,1.651,Color("7c913c"),32)
	for j in 11:
		var radial := Z.rotated(U,TAU*j/11.)
		var mid := radial*rng.randf_range(1.17,1.421)+U*.439
		far = true
		spray(mid,rng.randf_range(.243,.421),.19,j)
		far = false
		for k in 11:
			var d := radial.rotated(U,k*TAU/11.)
			var root := mid-U*.176
			var reach := rng.randf_range(.43,.897)
			var elbow := root+U*reach*.74+d*.14
			var wing := d.cross(U)*.051
			tone(LEAVES[k%4])
			quad(root,elbow+wing,elbow+d*.16+U*reach*.21,elbow-wing,d+U*.38)
