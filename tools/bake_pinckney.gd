extends "res://../tools/bake_meeting_places.gd"
## Pinckney Street cottage. The porch, divided lights and verge boards borrow
## proportions from a Hampton-Pinckney porch in the local reference library.
## godot --headless --path game -s ../tools/bake_pinckney.gd -- --write
const TRIM := Color("fff0cc")
const HIGH := Color("fff6de")
const SIDING := Color("edcd98")
const SLATE := Color("434347")
const STONE := Color("865f49")
const SILL := Color("c4a67d")
const WINE := Color("903b2a")
const TEAL := Color("194039")
const POPPY := Color("e4613d")
const GREEN := Color("1b6254")
const PORCH := Color("ad714a")
const SOFFIT := Color("82bbae")
const MAIL := Color("9d3727")
const H := .6
const SEGMENT := PI*.5
const BASE := "res://home/"

func _initialize():
	material.shader = load(BASE+"pinckney.gdshader")
	for part in ["house","distance","garden","rocker","mailbox","flag","spring","summer","fall","winter"]:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		rng.seed = 2998
		xf = Transform3D.IDENTITY
		far = part == "distance"
		match part:
			"house","distance":
				shell()
				porch()
			"garden": garden()
			"rocker": rocker()
			"mailbox": mailbox()
			"flag": flag()
			_: seasonal(part)
		surface.index()
		var mesh := surface.commit()
		mesh.surface_set_material(0,material)
		var count := mesh.surface_get_array_index_len(0)/3
		print("PINCKNEY ",part," ",count," triangles ",mesh.get_aabb())
		if count > (2450 if far else 27000) or count < 10: valid=false
		if "--write" in OS.get_cmdline_user_args():
			var path: String = BASE+"pinckney_"+part+".res"
			if ResourceSaver.save(mesh,path,ResourceSaver.FLAG_COMPRESS)!=OK: valid=false
	quit(0 if valid else 1)

func board(p: Vector3, size: Vector3, paint: Color, finish:=0., light:=0.):
	plank(p,size,paint,Basis.IDENTITY,light,finish)

func triangle(a: Vector3,b: Vector3,c: Vector3,normal: Vector3,paint: Color,finish:=0.):
	tone(paint,0.,finish)
	vertex(a,normal)
	vertex(b,normal)
	vertex(c,normal)

# A column with simple Tuscan capitals, turned fillets and square plinths.
func column(base: Vector3):
	board(base+U*.26,Vector3(.297,.52,.297),TRIM)
	board(base+U*2.23,Vector3(.336,.17,.336),TRIM)
	if far:
		taper(base+U*.5,base+U*2.2,.117,.088,7,HIGH)
		return
	for m in [[.055,.36,.11,TEAL],[.123,.34,.038,CREAM],[.485,.325,.046,SILL],[.527,.351,.06,TRIM],[.568,.32,.031,TEAL],[2.19,.37,.05,TEAL],[2.252,.36,.072,HIGH]]:
		board(base+U*m[0],Vector3(m[1],m[2],m[1]),m[3])
	rise(base,[[.58,.13,TRIM],[.614,.14,TRIM],[.651,.122,SILL],[.7,.108,TRIM],
		[1.97,.093,HIGH],[1.993,.102,TEAL],[2.018,.108,TEAL],[2.085,.108,CREAM],[2.139,.159,HIGH],[2.17,.159,TRIM]],12,.1)
	for side: float in [-1.,1.]:
		var a := base + U*1.995 + X*side*.1
		if absf(base.x)>2. and signf(base.x)==side: continue
		rail(a,base+U*2.34+X*side*.495,.072,.062,TEAL)
		disk(base+X*side*.205+U*2.206+Z*.016,.054,BRASS,10,Z)

func shell():
	# Keep the original 8 by 7 footprint, sill height and exact porch approach.
	board(Vector3(0,.015,-1),Vector3(7.96,1.12,6.94),STONE,5.)
	board(Vector3(0,2.05,-1),Vector3(8.,2.9,7.),SIDING,3.)
	for y in [.613,3.405]:
		board(Vector3(0,y,-1),Vector3(8.13,.132,7.12),TRIM)
	for s in [-1.,1.]:
		var x: float = s*4.
		triangle(Vector3(x,3.45,2.5),Vector3(x,3.45,-4.5),Vector3(x,5.,-1.),X*s,SIDING,3.)
		for z in [-4.483,2.483]:
			board(Vector3(x,2.05,z),Vector3(.156,2.91,.19),TRIM)
		if not far:
			var center := Vector3(x+s*.05,4.15,-1.)
			board(center,Vector3(.082,.535,.775),TRIM)
			board(center+X*s*.05,Vector3(.071,.415,.64),TEAL)
			for i in 5:
				plank(center+X*s*.11+U*(i*.075-.155),Vector3(.065,.022,.615),SOFFIT,Basis(Z,-.22*s))
	# Ridge, gable verge boards and a brick chimney with two corbelled courses.
	var pitch := atan2(1.5,3.5)
	for side: float in [-1.,1.]:
		var turn := Basis(X,side*pitch)
		var middle := Vector3(0,4.25,-1.+1.75*side)
		plank(middle+U*.05,Vector3(8.81,.15,4.77),SLATE,turn,0.,6.)
		var lip := middle+turn*(Z*2.31*side)
		board(lip-U*.078,Vector3(8.94,.165,.14),TEAL)
		for s in [-1.,1.]:
			plank(middle+X*4.365*s-U*.047,Vector3(.174,.152,4.74),TRIM,turn)
			if not far: plank(middle+X*4.354*s+U*.065,Vector3(.218,.08,4.82),TEAL,turn)
		if not far:
			board(lip-U*.17,Vector3(8.916,.038,.083),TRIM)
			for i in 16:
				plank(middle+X*(i-7.5)*.54+U*.066,Vector3(.025,.165,4.71),SLATE.lightened(.055),turn)
	board(Vector3(0,5.116,-1),Vector3(8.96,.143,.235),SLATE)
	board(Vector3(-3.4,4.65,-1.6),Vector3(.708,2.412,.71),BRICK,5.)
	board(Vector3(-3.4,5.855,-1.6),Vector3(.89,.115,.871),WINE)
	if not far:
		board(Vector3(-3.4,5.736,-1.6),Vector3(.8,.134,.8),BRICK)
		board(Vector3(-3.4,5.91,-1.6),Vector3(.838,.059,.832),SILL)
		for x in [-3.59,-3.21]:
			board(Vector3(x,6.004,-1.6),Vector3(.25,.188,.29),COPPER)
			board(Vector3(x,6.101,-1.6),Vector3(.18,.01,.221),INK)
	# Clipped cross gable over the front window pair.
	dormer()
	for x in [-2.04,.26]:
		window(Vector3(x,2.073,2.54),0.,true)
	for s in [-1.,1.]:
		for z in [-3.05,.34]:
			window(Vector3(s*4.04,2.073,z),SEGMENT*s,true)
	for x in [-2.25,2.25]:
		window(Vector3(x,2.073,-4.54),PI,false)
	door()

func window(p: Vector3, angle: float, shutters: bool):
	xf = Transform3D(Basis(U,angle),p)
	board(Vector3.ZERO,Vector3(1.103,1.563,.10),TRIM)
	board(Z*.064,Vector3(.913,1.371,.069),GLASS,4.,.624)
	if shutters:
		for side: float in [-1.,1.]:
			var center := X*.762*side+Z*.052
			board(center,Vector3(.354,1.52,.070),GREEN)
			if not far:
				board(center+Z*.04,Vector3(.24,1.418,.017),TEAL)
				for i in 12:
					board(center+Z*.061+U*(-.64+i*.112),Vector3(.246,.045,.032),GREEN.lightened(.07))
	if not far:
		board(U*.794,Vector3(1.27,.069,.32),TEAL)
		board(U*.847,Vector3(1.31,.052,.35),TRIM)
		board(-U*.793+Z*.059,Vector3(1.231,.092,.299),SILL)
		for i in [0.,.345,-.345]:
			board(Z*.105+U*i,Vector3(.967,.045,.043),TRIM)
		for x in [-.147,.147]:
			board(X*x+Z*.105,Vector3(.034,1.40,.042),TRIM)
	xf = Transform3D.IDENTITY

func dormer():
	# A cropped peak, fish-scale barge caps, fanlight and double rake.
	var before := xf
	xf = Transform3D(Basis.IDENTITY,Vector3(-.933,3.67,1.8))
	var edge := Vector3(1.557,0.,0.)
	var brow := Vector3(.425,1.24,0.)
	var crown := Vector3(.0,1.54,0.)
	tone(TEAL)
	quad(-edge,edge,brow,Vector3(-brow.x,brow.y,0),Z)
	triangle(brow,crown,Vector3(-brow.x,brow.y,0),Z,TEAL)
	board(U*.076,Vector3(3.27,.132,.207),HIGH)
	for sx: float in [-1.,1.]:
		var a := edge*sx
		var b := Vector3(brow.x*sx,brow.y,.0)
		for ends in [[a,b],[b,crown]]:
			var low: Vector3 = ends[0]
			var high: Vector3 = ends[1]
			var normal := Vector3(sx*(high.y-low.y),absf(high.x-low.x),0).normalized()
			tone(SLATE,0.,6.)
			quad(low+Z*.2,high+Z*.2,high-Z*2.8,low-Z*2.8,normal)
			rail(low+Z*.16,high+Z*.16,.13,.122,TRIM)
			if not far:
				rail(low+normal*.066+Z*.178,high+normal*.066+Z*.178,.153,.042,TEAL)
				rail(low-normal*.123+Z*.067,high-normal*.123+Z*.067,.086,.058,SILL)
	if not far:
		var cen := Vector3(0,.319,.058)
		disk(cen,.512,TRIM,28,Z)
		disk(cen+Z*.006,.42,GLASS,28,Z,.28)
		board(Vector3(0,.303,.085),Vector3(1.22,.111,.225),HIGH)
		for i in range(1,6):
			var radial := X.rotated(Z,float(i)*PI/6.)
			pipe(cen+Z*.03,cen+radial*.436+Z*.03,.022,HIGH)
		disk(cen+Z*.037,.12,TRIM,12,Z)
		disk(cen+Z*.041,.077,GOLD,12,Z)
		for x in [-1.,1.]:
			board(Vector3(x*.62,.637,.085),Vector3(.067,.66,.083),TRIM)
			disk(Vector3(x*.78,.417,.086),.073,SILL,10,Z)
	xf = before

func door():
	xf = Transform3D(Basis.IDENTITY,Vector3(2.3,H,2.509))
	board(U*1.16,Vector3(1.325,2.32,.12),TEAL)
	board(U*1.15+Z*.034,Vector3(1.207,2.29,.162),HIGH)
	board(U*1.087+Z*.116,Vector3(1.01,2.165,.087),GREEN)
	board(U*1.586+Z*.16,Vector3(.799,.79,.031),GLASS,4.,1.)
	if not far:
		for sx: float in [-1.,1.]:
			board(Vector3(.403*sx,1.586,.2),Vector3(.045,.858,.056),TEAL)
			board(Vector3(.136*sx,1.586,.2),Vector3(.027,.79,.033),TRIM)
			for y in [.346,.884]:
				board(Vector3(sx*.202,y,.161),Vector3(.369,.44,.034),TEAL)
				board(Vector3(sx*.202,y,.179),Vector3(.286,.369,.047),GREEN.lightened(.085))
		for y in [1.181,2.006,1.59]:
			board(Vector3(0,y,.2),Vector3(.859,.043,.047),TRIM)
		board(Vector3(0,2.287,.122),Vector3(1.418,.09,.201),SILL)
		board(Vector3(-.414,1.,.197),Vector3(.081,.238,.057),BRASS,.88)
		sphere(Vector3(-.414,1.026,.256),Vector3(.057,.057,.068),GOLD)
		board(Vector3(0,.025,.489),Vector3(1.018,.035,.532),TEAL)
		board(Vector3(0,.046,.489),Vector3(.968,.013,.482),ASPEN)
		for x in [-.372,-.293,.293,.372]:
			board(Vector3(x,.055,.489),Vector3(.036,.011,.459),CHERRY)
		wall_lamp(Vector3(-.844,1.909,.227))
	xf = Transform3D.IDENTITY

func railing(a: Vector3,b: Vector3,sticks: int):
	rail(a+U*.849,b+U*.849,.101,.071,TEAL)
	rail(a+U*.793,b+U*.793,.079,.043,TRIM)
	rail(a+U*.116,b+U*.116,.09,.066,TRIM)
	if far: return
	for i in sticks:
		var p := a.lerp(b,float(i+1)/(sticks+1))
		board(p+U*.459,Vector3(.042,.628,.042),HIGH)
		if i%2==1:
			taper(p+U*.333,p+U*.594,.037,.022,6,SILL)
			taper(p+U*.316,p+U*.35,.039,.039,6,TEAL)

func porch():
	# Full-width veranda with soft blue soffit and a button course of pearl trim.
	board(Vector3(0,.051,3.521),Vector3(6.344,.936,2.086),STONE,5.)
	board(Vector3(0,.52,3.555),Vector3(6.49,.159,2.16),PORCH,2.)
	board(Vector3(0,.521,4.647),Vector3(6.474,.12,.078),HIGH)
	for i in 2:
		var top := H-(i+1)*.2
		var z := 4.779+i*.34
		board(Vector3(2.03,top-.43,z),Vector3(1.69,.802,.356),STONE,5.)
		board(Vector3(2.03,top-.042,z),Vector3(1.83,.085,.372),SILL)
	for x in [-3.05,-1.,1.,3.05]: column(Vector3(x,H,4.5))
	railing(Vector3(-3.,H,4.5),Vector3(-1.04,H,4.5),11)
	for s in [-1.,1.]:
		railing(Vector3(s*3.05,H,2.59),Vector3(s*3.05,H,4.41),10)
	var tilt := Basis(X,.166)
	var roof_at := Vector3(0,H+2.656,3.677)
	plank(roof_at,Vector3(6.99,.127,2.666),SLATE,tilt,0.,.46)
	board(Vector3(0,3.001,4.95),Vector3(7.046,.133,.145),TEAL)
	board(Vector3(0,2.932,4.935),Vector3(7.011,.073,.09),HIGH)
	board(Vector3(0,2.932,4.513),Vector3(6.73,.193,.161),TRIM)
	if far: return
	plank(roof_at-tilt*U*.075,Vector3(6.96,.034,2.637),SOFFIT,tilt)
	board(Vector3(0,2.848,4.514),Vector3(6.639,.042,.191),TEAL)
	for x in [-3.4,3.4]:
		plank(roof_at+X*x,Vector3(.21,.189,2.676),TRIM,tilt)
	for i in 18:
		plank(roof_at+tilt*Vector3((i-8.5)*.383,.076,.0),Vector3(.034,.049,2.659),SLATE.lightened(.09),tilt)
	for i in 37:
		board(Vector3((i-18)*.179,2.931,4.617),Vector3(.099,.13,.087),SILL)
	for i in 36:
		board(Vector3((i-17.5)*.175,.601,3.557),Vector3(.009,.006,2.127),CEDAR)
	for x in [-2.802,.662]:
		var pot := Vector3(x,H+1.766,4.12)
		for side: float in [-1.,1.]:
			pipe(pot+X*.172*side,pot+U*.621,.008,TEAL)
		taper(pot-U*.187,pot,.124,.228,10,COPPER)
		taper(pot-U*.05,pot+U*.018,.239,.243,10,BRASS)
		spray(pot+U*.037,.229,.256,1 if x<0. else 2)

# Local origin is the resting contact between the runners and porch.
func rocker():
	for side: float in [-1.,1.]:
		var offset := X*side*.283
		var q := offset+Vector3(0,.11,-.5)
		for i in range(1,9):
			var t := float(i)/8. - .5
			var next := offset+Vector3(0,.024+.344*t*t,t)
			rail(q,next,.054,.045,TEAL)
			q=next
		rail(offset+Vector3(0,.06,-.251),offset+Vector3(0,1.098,-.404),.067,.055,CHERRY)
		board(offset+Vector3(0,.341,.199),Vector3(.055,.594,.055),CHERRY)
		board(offset+Vector3(0,.666,-.034),Vector3(.082,.059,.774),ASPEN)
	board(Vector3(0,.405,-.019),Vector3(.617,.094,.57),CHERRY)
	board(Vector3(0,.479,-.018),Vector3(.516,.094,.522),Color("e59648"))
	for i in 5:
		rail(Vector3(.105*(i-2),.45,-.265),Vector3(.12*(i-2),1.054,-.4),.048,.061,ASPEN)
	plank(Vector3(0,1.06,-.389),Vector3(.646,.155,.061),CHERRY,Basis(X,-.148))

func mailbox():
	# Rounded enamel post box with a brass letter slot.
	board(U*.509,Vector3(.113,1.267,.124),TEAL)
	board(U*.407-Z*.079,Vector3(.189,.85,.031),GREEN)
	board(U*.934,Vector3(.142,.10,.749),HIGH)
	board(U*.951,Vector3(.424,.065,.661),TEAL)
	rail(U*.655,U*.9+Z*.254,.078,.081,SILL)
	for height in [.095,.177,.791,.909]:
		board(U*height,Vector3(.161,.056,.162),TRIM)
	board(U*1.067,Vector3(.352,.167,.604),MAIL,.64)
	var c := U*1.147
	taper(c-Z*.29,c+Z*.29,.174,.174,24,MAIL,.57)
	for side: float in [-1.,1.]:
		var face := c+Z*.304*side
		disk(face,.175,BRASS,24,Z*side)
		disk(face+Z*.006*side,.153,MAIL,24,Z*side)
		taper(c+Z*.261*side,c+Z*.292*side,.182,.182,24,GOLD,.64)
	board(c+Z*.321-U*.034,Vector3(.315,.225,.03),MAIL,.49)
	board(c+Z*.343+U*.015,Vector3(.226,.041,.033),BRASS,.66)
	board(c+Z*.362+U*.013,Vector3(.196,.016,.008),INK)
	board(c+Z*.347+U*.148,Vector3(.093,.052,.061),GOLD,.65)
	sphere(c+X*.18,Vector3(.033,.034,.035),BRASS)

func flag():
	board(U*.165,Vector3(.034,.357,.048),WINE,.48)
	board(U*.313+Z*.067,Vector3(.039,.136,.184),POPPY,.39)
	board(U*.36+Z*.081+X*.022,Vector3(.011,.014,.146),CREAM)
	disk(X*.029,.037,GOLD,13,X)

const BEDS := [
	[-3.814,3.337,.489],[-3.526,4.263,.609],[-3.35,4.932,.483],
	[-2.785,4.937,.637],[-1.995,4.987,.508],[-1.25,5.015,.61],
	[-.536,4.985,.531],[.241,4.893,.55],[.798,5.036,.372],
	[3.417,5.014,.44],[3.701,4.391,.561],[3.752,3.708,.475]
]

# An ellipsoid with tapered shoulders. Vary value down through the stems,
# so the overlapping hollies have shadows even with dynamic shadows off.
func bush(center: Vector3, radii: Vector3, leaf: Color):
	var around := 9
	var rings := 6
	var phase := rng.randf_range(0.,TAU)
	for j in rings:
		var low := PI*(float(j)/rings-.5)
		var high := low+PI/rings
		for k in around:
			var a := TAU*k/around+phase
			var b := a+TAU/around
			var u := X*cos(a)+Z*sin(a)
			var v := X*cos(b)+Z*sin(b)
			var start := u*cos(low)+U*sin(low)
			var end := v*cos(low)+U*sin(low)
			var top := u*cos(high)+U*sin(high)
			var right := v*cos(high)+U*sin(high)
			var points := [start,right,top] if j==0 else ([start,end,right] if j==rings-1 else [start,end,right,start,right,top])
			for d: Vector3 in points:
				var light := smoothstep(-.76,.98,d.y)
				tone(leaf.darkened(.24).lerp(leaf.lightened(.11),light))
				vertex(center+d*radii,d/radii)

func garden():
	for i in BEDS.size():
		var start: Array=BEDS[i]
		var root_pos := Vector3(start[0],-.113,start[1])
		var rad: float = start[2]
		for k in 5:
			var dir := Z.rotated(U,TAU*k/5.)
			bush(root_pos+dir*Vector3(.47,.0,.392)*rad+U*(.37*rad+.04),Vector3(.65,.828,.574)*rad,LEAVES[(k+i)%2])
		bush(root_pos+U*.948*rad,Vector3(.941,.618,.831)*rad,LEAVES[1])
		for k in 11:
			var dir := Z.rotated(U,TAU*k/11.)
			var a := root_pos+U*rad+dir*rad*.735
			var tip := a+dir*(.24*rad)+U*rad*.284
			var rib := dir.cross(U)*.088
			tone(LEAVES[1+(k+i)%3])
			quad(a-rib*.4,a+rib+dir*.073,tip,a-rib+dir*.079,(dir+U).normalized())
	# A low brick edging against the lawn. Leave the public sidewalk and
	# the exact approach to the door free of foliage.
	for row in [[-4.196,.934],[3.11,4.171]]:
		var count := roundi((row[1]-row[0])/.342)
		for i in count:
			var x := lerpf(float(row[0]),float(row[1]),(float(i)+.5)/count)
			var z := 5.623+.058*sin(x*3.)
			plank(Vector3(x,-.114,z),Vector3(.338,.416,.129),[BRICK,WINE,Color("a65439")][i%3],Basis(U,-.16*cos(x*3.)))
	# Paired stone urns marking the front steps.
	for x in [.801,3.325]:
		var p := Vector3(x,-.083,5.35)
		board(p,Vector3(.337,.228,.337),STONE,5.)
		rise(p,[[.107,.126,TRIM],[.174,.148,SILL],[.235,.112,TRIM],[.304,.169,TRIM],
			[.473,.254,SILL],[.531,.244,TRIM],[.549,.275,HIGH],[.591,.275,TRIM]],12,.07)
		sphere(p+U*.592,Vector3(.314,.154,.273),LEAVES[0],8)
	# Layered verge around the back rather than a bare box.
	for sx: float in [-1.,1.]:
		for i in 5:
			var r := rng.randf_range(.478,.636)
			var q := Vector3(sx*4.193,.19,-4.039+i*1.223)
			bush(q,Vector3(.61,.69,.88)*r*1.45,LEAVES[0])
			bush(q+U*.236+Z*.264,Vector3(.466,.39,.676),LEAVES[1])

func seasonal(season: String):
	for i in BEDS.size():
		var start: Array = BEDS[i]
		var rad: float=start[2]
		var p := Vector3(start[0],-.113,start[1])
		for k in (2 if season=="winter" else 10):
			var dir := (Z.rotated(U,k*2.399)+U*(.57+.152*k)).normalized()
			var tip := p+dir*Vector3(1.071,.846,.947)*rad+U*(.749*rad)
			pipe(tip-dir*.13-U*.08,tip,.011,LEAVES[0])
			match season:
				"spring":
					var color: Color = [Color("dc4268"),Color("fa91a1"),Color("fff1d5"),Color("ec6c60")][(i+k/5)%4]
					petunia(tip,.135,dir,color)
					petunia(tip+U*.046+X*.095,.073,dir,color.lightened(.16))
				"summer":
					var color: Color = [Color("a68bc4"),Color("87afe9"),CREAM][i%3]
					sphere(tip,Vector3(.121,.103,.121),color,5)
					for m in 3:
						var off := X.rotated(U,TAU*m/3.)
						petunia(tip+off*.085+U*.079,.073,off.lerp(U,.51),color.lightened(.11))
				"fall":
					if k%2==0: petunia(tip,.127,dir,GOLD)
				"winter":
					for t in 3: sphere(tip+X.rotated(U,t*2.09)*.053,Vector3.ONE*.043,RED,5)
	for x in [.801,3.325]:
		var center := Vector3(x,.556,5.35)
		for i in 17:
			var n := (U+Z.rotated(U,i*2.399)*(i*.129)).normalized()
			var where := center+n*.307
			var color: Color = PETALS[i%5] if season!="winter" else HIGH
			taper(center,where,.018,.009,4,LEAVES[0])
			petunia(where,.093,n,color)
	for i in 19:
		var dir := X.rotated(Z,i*TAU/19.)
		var mid := Vector3(2.3,H+1.562,2.733)
		sphere(mid+dir*.256,Vector3(.073,.071,.057),LEAVES[i%3],5)
		if i%2:
			var col: Color = {"spring":Color("f9aaa1"),"summer":HIGH,"fall":GOLD,"winter":RED}[season]
			petunia(mid+dir*.257+Z*.051,.053,Z,col)
	if season=="fall":
		for i in 3:
			var center := Vector3(-.62+i*.381,H+.133,4.31)
			for k in 7:
				var dir := Z.rotated(U,TAU*k/7.)
				sphere(center+dir*.094,Vector3(.087,.139,.081),[POPPY,CREAM,Color("e07c24")][i],6)
			pipe(center,center+U*.195,.026,TEAL)
