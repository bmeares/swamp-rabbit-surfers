extends RefCounted
## Offline tailoring for the city player. Run sunday_cast.gd -- --player-only.
## Each piece uses the original Skin, so the existing animations and IK drive it.
const Kit = preload("res://content/char_kit.gd")
const W = preload("res://sunday/workshop.gd")
const Skirt = preload("res://../tools/skirt.gd")
const UP = Vector3.UP
const X = Vector3.RIGHT
const Z = Vector3.BACK
const CREAM = "ffedc8"
const GOLD = "ffb339"
const INK = "29354a"
const RED = "e54632"
const HIDE = "903e28"
const TAN = "cb6834"
const ART = "res://player/art/"
var bake
var skin: Skin

func _init(host):
	bake = host

func sew(piece, bone: String, channel := 0, xf := Transform3D.IDENTITY, waist := false):
	if waist:
		bake.waist_level = bake.joint(skin,"hips").y
		bake.hips_bind = bake.bind
	bake.joint(skin,bone)
	bake.paint_channel = channel
	bake.assemble(piece,xf)
	bake.paint_channel = -1
	bake.hips_bind = -1

func finish() -> ArrayMesh:
	var mesh := Kit.mesh_of(Kit.merge_arrays(bake.parts))
	mesh.set_meta("preserved_head_detail",true)
	bake.parts.clear()
	return mesh

func save_art(key: String):
	var mesh := finish()
	var result := ResourceSaver.save(mesh,ART+key+".res",ResourceSaver.FLAG_COMPRESS)
	assert(result==OK,key)
	print(key," ",mesh.surface_get_array_index_len(0)/3," triangles")

func wardrobe_piece(key: String, rig: Skin, center: Vector3, f: float, colors: Dictionary, build: String) -> ArrayMesh:
	skin = rig
	bake.parts.clear()
	bake.joint(skin,"head")
	match key:
		"helmet_riding": helmet(center,f)
		"hair_tucked": tucked(center,f)
		"hair_afro":
			var puff := W.new()
			puff.ball(Vector3(0,.206,.071),Vector3(.451,.371,.427),"eaeaea")
			for i in 16:
				var angle := TAU*i/16
				var p := Vector3(.376*sin(angle),.121+.143*cos(angle)+.024*sin(i*3.7),-.352*cos(angle)+.064)
				puff.ball(p,Vector3(.111,.129,.117),"e1e1e1" if i%3 else "e9e9e9")
				puff.ball(p*.75+UP*.193,Vector3(.122,.128,.125),"eeeeee")
			puff.ball(Vector3(0,.479,.029),Vector3(.242,.149,.237),"f0f0f0")
			sew(puff,"head",3,Transform3D(Basis.from_scale(Vector3.ONE*f),center))
		"hair_cap":
			tucked(center,f)
			var cap := W.new()
			cap.sew([[.081,.334,.336,0],[.089,.392,.4,0],[.174,.392,.393,0],
				[.271,.351,.34,0],[.352,.249,.246,0],[.391,.161,.155,0],[.422,.004,.004,0]],"bc3829",32)
			cap.ball(Vector3(0,.092,-.327),Vector3(.348,.034,.264),"df5239",Basis(X,-.124))
			cap.ball(UP*.421,Vector3(.045,.022,.045),CREAM)
			cap.ball(Vector3(0,.222,-.378),Vector3(.092,.081,.019),CREAM,Basis(X,.416))
			cap.ball(Vector3(0,.222,-.396),Vector3(.051,.046,.013),GOLD,Basis(X,.416))
			sew(cap,"head",0,Transform3D(Basis.from_scale(Vector3.ONE*f),center))
		"hair_under_long","hair_under_bob":
			var sides := W.new()
			var length := .436 if key=="hair_under_long" else .267
			sides.sew([[-length,.095,.025,.16],[-length+.028,.282,.148,.16],
				[-.17,.32,.171,.16],[-.012,.316,.17,.153],[.055,.262,.099,.163]],"dfdfdf")
			for x in [-1,1]:
				sides.sweep([Vector3(.29*x,.044,.073),Vector3(.325*x,-.074,.085),
					Vector3(.345*x,-length*.73,.042),Vector3(.365*x,-length,-.007),
					Vector3(.347*x,-length-.035,-.027)],[.042,.069,.078,.047,.004],"eeeeee",1.48)
			sew(sides,"head",3,Transform3D(Basis.from_scale(Vector3.ONE*f),center))
		"hair_under_ponytail":
			var hair := W.new()
			var xf := Transform3D(Basis.from_scale(Vector3.ONE*f),center)
			hair.sweep([Vector3(0,-.047,.289),Vector3(0,-.035,.407),
				Vector3(.057,-.042,.494),Vector3(.114,-.132,.549),Vector3(.19,-.225,.551),
				Vector3(.244,-.224,.514)],[.058,.072,.105,.106,.068,.003],"eeeeee",.91,4,14)
			sew(hair,"head",3,xf)
			var tie := W.new()
			tie.ball(Vector3(0,-.034,.392),Vector3(.099,.092,.045),GOLD)
			sew(tie,"head",0,xf)
		"body": hands()
		_:
			if not key.begins_with("outfit_"): return null
			var style := key.trim_prefix("outfit_")
			outfit(style,Color(colors[style]),build)
	return finish()

func tucked(center: Vector3, f: float):
	var locks := W.new()
	locks.sew([[-.242,.011,.021,.163],[-.203,.224,.168,.16],[-.11,.307,.211,.159],
		[-.018,.345,.25,.109],[.132,.342,.284,.05],[.209,.154,.142,.03]],"e0e0e0")
	for s in [-1,1]:
		locks.sweep([Vector3(.053,.19,-.165),Vector3(.176*s,.158,-.243),
			Vector3(.282*s,.092,-.181),Vector3(.328*s,-.032,-.1)],
			[.089,.083,.066,.006],"ffffff",.87)
		for i in 3:
			var p := Vector3(s*(.065+i*.09),-.132+.023*i,.296-.042*i)
			locks.ball(p,Vector3(.09,.088,.055),"ececec",Basis(Z,-s*.39))
	sew(locks,"head",3,Transform3D(Basis.from_scale(Vector3.ONE*f),center))

func helmet(center: Vector3, f: float):
	var xf := Transform3D(Basis.from_scale(Vector3.ONE*f),center)
	var shell := W.new()
	shell.sew([[.095,.345,.341,0],[.106,.401,.405,0],[.155,.415,.414,.005],
		[.232,.404,.404,.003],[.317,.367,.364,0],[.362,.33,.332,0],[.399,.285,.292,0],
		[.432,.226,.24,0],[.454,.164,.185,0],[.477,.055,.056,0],[.479,.001,.001,0]],"ffffff",36)
	sew(shell,"head",4,xf)
	var trim := W.new()
	trim.sew([[.075,.351,.35,0],[.083,.395,.399,0],[.103,.41,.412,0],[.114,.41,.413,0]],INK,36)
	trim.sew([[.116,.411,.414,0],[.138,.416,.418,.004]],CREAM,36)
	trim.ball(Vector3(0,.143,-.238),Vector3(.345,.044,.292),CREAM,Basis(X,-.092))
	for s in [-1,1]:
		var buckle := Vector3(.323*s,-.125,-.132)
		trim.rod(Vector3(.376*s,.119,-.131),buckle,.017,INK)
		trim.rod(Vector3(.367*s,.118,.136),buckle,.015,INK)
		trim.rod(buckle,Vector3(.082*s,-.31,-.105),.016,INK)
		trim.ball(buckle,Vector3.ONE*.026,GOLD)
		var pin := Vector3(s*.391,.228,.032)
		for i in 7:
			var a := TAU*i/7.
			trim.ball(pin+UP.rotated(X,a)*.061,Vector3(.019,.046,.026),CREAM,Basis(X,a))
		trim.ball(pin+X*s*.017,Vector3(.018,.045,.045),GOLD)
	# Inlaid vents follow the dome, with a brass-rimmed reflector at the nape.
	for i in [-1,0,1]:
		var p := Vector3(.134*i,-.021*i*i,0)
		trim.sweep([p+Vector3(0,.432,-.251),p+Vector3(0,.466,-.108),p+UP*.482,
			p+Vector3(0,.46,.127),p+Vector3(0,.41,.253)],[.003,.024,.026,.023,.003],INK,.51)
	for s in [-1,1]:
		for i in 3:
			var angle: float = s*(.385+i*.124)
			var row := Basis(UP,angle)
			var sprig := row*Vector3(0,.228+.033*(i%2),.404-.005*(i%2))
			trim.ball(sprig,Vector3(.035,.014,.011),CREAM,row*Basis(Z,s*(.59 if i%2 else -.38)))
	trim.ball(Vector3(0,.229,.402),Vector3(.106,.048,.023),GOLD)
	trim.ball(Vector3(0,.229,.414),Vector3(.079,.032,.019),RED)
	sew(trim,"head",0,xf)

func hands():
	for side in [".L",".R"]:
		var hand: Vector3 = bake.joint(skin,"hand"+side)
		var mitten := W.new()
		mitten.ball(hand+Vector3(0,-.047,-.012),Vector3(.066,.085,.071),"ffffff")
		mitten.ball(hand+Vector3(-signf(hand.x)*.046,-.037,-.054),Vector3(.035,.047,.037),"ffffff")
		sew(mitten,"hand"+side,2)
	var neck := W.new()
	neck.rod(UP*1.397,UP*1.592,.09,"ffffff")
	sew(neck,"neck",2)

func outfit(style: String, color: Color, build: String):
	var short_arms := style in ["cycling","casual","skater","jogger","sundress","volunteer"]
	var shorts := style in ["cycling","skater","jogger","sundress"]
	var hood := style in ["hoodie","furman","rainshell"]
	var pants := "375675" if style in ["casual","hoodie","furman","flannel","volunteer"] else INK
	var trim := "3e8581" if style=="casual" else CREAM
	var chest := W.new()
	var waist := .205 if build=="female" else .224
	var hem := .94 if style=="wintercoat" else 1.005
	chest.sew([[hem-.044,.014,.012,0],[hem-.042,.229,.167,0],[hem-.02,.261,.185,0],
		[hem+.036,.257,.179,0],[1.18,waist,.157,0],[1.345,.247,.171,-.009],
		[1.414,.255,.15,0],[1.47,.215,.114,0],[1.505,.087,.085,0],[1.51,.004,.004,0]],color)
	if hood:
		chest.ball(UP*1.401+Z*.132,Vector3(.215,.13,.1),color.darkened(.19))
		chest.ball(UP*1.455+Z*.136,Vector3(.234,.077,.119),color)
		chest.ball(UP*1.125-Z*.144,Vector3(.149,.079,.037),color.lightened(.1))
	if style=="business":
		for s in [-1,1]:
			chest.sweep([Vector3(.015*s,1.207,-.163),Vector3(.094*s,1.367,-.177),
				Vector3(.129*s,1.438,-.117),Vector3(.079*s,1.492,-.083)],
				[.003,.053,.044,.007],color.lightened(.17),.42)
	if style=="flannel":
		for x in [-.138,-.046,.046,.138]:
			var inset := .032 if absf(x)>.1 else .002
			chest.sweep([Vector3(x,1.021,-.187+inset),Vector3(x,1.18,-.165+inset),
				Vector3(x,1.351,-.187+inset),Vector3(x,1.447,-.139+inset)],
				[.011,.012,.012,.011],color.darkened(.24),.7)
		for i in 4:
			var h := 1.061+.095*i
			chest.sew([[h,.257,.181,0],[h+.025,.256,.181,0]],color.darkened(.27))
	sew(chest,"spine",1,Transform3D.IDENTITY,true)
	var details := W.new()
	details.sew([[hem-.014,.262,.186,0],[hem+.014,.263,.186,0]],trim)
	# Turn the binding down over the shirt. Follow the shoulder taper
	# closely so it stays continuous when the preview zooms to the face.
	details.sew([[1.455,.225,.127,0],[1.458,.230,.130,0],[1.470,.220,.121,0],
		[1.495,.144,.105,0],[1.506,.090,.091,0]],trim)
	if style in ["cycling","rainshell","wintercoat","volunteer"]:
		details.sweep([Vector3(0,hem,-.19),Vector3(0,1.18,-.16),Vector3(0,1.34,-.184),Vector3(0,1.48,-.115)],[.009,.009,.009,.01],CREAM)
		for i in 3:
			details.ball(Vector3(.029,1.093+.11*i,-.171),Vector3(.014,.014,.013),GOLD)
	if style=="volunteer":
		for x in [-.153,.153]:
			details.sweep([Vector3(x,1.008,-.159),Vector3(x,1.165,-.127),
				Vector3(x,1.338,-.154),Vector3(x,1.458,-.091)],
				[.021,.021,.021,.021],"ffb440",.65)
		details.sew([[1.086,.253,.178,0],[1.119,.246,.173,0]],"ffcf63")
	if style=="business":
		details.sew([[1.225,.008,.008,-.161],[1.392,.087,.026,-.164],[1.476,.091,.014,-.102]],CREAM)
		details.ball(Vector3(0,1.364,-.188),Vector3(.026,.081,.014),RED)
	if hood:
		for s in [-1,1]:
			details.rod(Vector3(.073*s,1.455,-.116),Vector3(.053*s,1.313,-.188),.008,CREAM)
			details.ball(Vector3(.053*s,1.313,-.188),Vector3.ONE*.014,GOLD)
	if style in ["casual","jogger","volunteer","skater","furman","cycling"]:
		var patch := Vector3(.076,1.332,-.174)
		details.ball(patch,Vector3(.048,.045,.012),trim)
		details.ball(patch-Z*.01,Vector3(.029,.028,.011),GOLD)
	if style=="wintercoat":
		details.ball(UP*1.468,Vector3(.217,.083,.197),RED)
		details.ball(Vector3(-.091,1.302,-.18),Vector3(.066,.17,.032),RED,Basis(Z,-.22))
	sew(details,"spine",0,Transform3D.IDENTITY,true)
	if style=="sundress": skirt(color)
	else:
		var seat := W.new()
		seat.ball(UP*.98,Vector3(.233,.145,.151),pants)
		sew(seat,"hips")
	for side in [".L",".R"]:
		var hand: Vector3 = bake.joint(skin,"hand"+side)
		var shoulder: Vector3 = bake.joint(skin,"upper_arm"+side)
		var elbow: Vector3 = bake.joint(skin,"forearm"+side)
		var sleeve := W.new()
		var d := shoulder.direction_to(elbow)
		var end := shoulder.lerp(elbow,.73 if short_arms else 1.)
		shoulder.x *= .885
		sleeve.sweep([shoulder-d*.082,shoulder-d*.049,shoulder,shoulder.lerp(end,.55),
			end,end+d*.032,end+d*(.042 if short_arms else .077)],[.005,.079,.104,.099,.089,.08,.01],color,1.,2,14)
		sew(sleeve,"upper_arm"+side,1)
		if short_arms:
			var cuff := W.new()
			cuff.sweep([end-d*.021,end-d*.017,end+d*.014,end+d*.023],[.091,.096,.094,.087],trim,1.,1,14)
			sew(cuff,"upper_arm"+side)
			var bare := W.new()
			bare.sweep([end,elbow,elbow+d*.061],[.072,.07,.01],"ffffff",1.,2,14)
			sew(bare,"upper_arm"+side,2)
		var fore := W.new()
		d = elbow.direction_to(hand)
		var radius := .071 if short_arms else .088
		fore.sweep([elbow-d*.068,elbow-d*.039,elbow,elbow.lerp(hand,.36),elbow.lerp(hand,.91),hand+d*.02],
			[.009,radius*.86,radius,radius,.054 if short_arms else .071,.049],
			Color.WHITE if short_arms else color,1.,2,14)
		sew(fore,"forearm"+side,2 if short_arms else 1)
		if not short_arms:
			var cuff := W.new()
			cuff.sweep([hand-d*.053,hand-d*.04,hand,hand+d*.005],[.078,.084,.079,.051],color.darkened(.19))
			sew(cuff,"forearm"+side,1)
		var hip: Vector3 = bake.joint(skin,"thigh"+side)
		var knee: Vector3 = bake.joint(skin,"shin"+side)
		var foot: Vector3 = bake.joint(skin,"foot"+side)
		var leg := W.new()
		var seam := hip-X*signf(hip.x)*.032
		var hemline := knee+UP*(.066 if shorts else 0.)
		if style=="sundress":
			# Down to the hem a leg is cloth of the dress, slim at the hip so it
			# stays inside the skirt. Only the shorts' cuffs look out below.
			var top := Vector3(hip.x*.95,hip.y-.105,.016)
			var low := hemline+UP*.068
			leg.sweep([top,top.lerp(low,.08),top.lerp(low,.29),top.lerp(low,.55),
				top.lerp(low,.81),low,low-UP*.004],
				[.001,.04,.066,.08,.086,.0955,.085],color,1.073,1,16)
			leg.sweep([hemline+UP*.084,hemline+UP*.056,hemline,hemline-UP*.045,
				hemline-UP*.052],[.08,.1,.097,.084,.005],pants,1.073,1,16)
		else:
			leg.sweep([seam+UP*.108,seam+UP*.076,seam,seam.lerp(hemline,.45),
				hemline,hemline-UP*.045,hemline-UP*(.052 if shorts else .086)],
				[.01,.093,.121,.118,.097,.084,.005],pants,1.073,2,16)
		if shorts:
			leg.sweep([hemline+UP*.023,hemline+UP*.017,hemline,hemline-UP*.022],
				[.104,.11,.109,.104],"59748a",1.08,1,16)
		sew(leg,"thigh"+side)
		var shin := W.new()
		radius = .077 if shorts else .095
		shin.sweep([knee+UP*.082,knee+UP*.05,knee,knee.lerp(foot,.35),foot+UP*.06,foot-UP*.023],
			[.006,radius*.83,radius,radius,.061 if shorts else .078,.064],"ffffff" if shorts else pants,1.,2,16)
		sew(shin,"shin"+side,2 if shorts else 0)
		var socks := W.new()
		if shorts:
			socks.sweep([foot+UP*.18,foot+UP*.169,foot+UP*.055,foot],[.081,.084,.07,.068],CREAM)
			socks.sweep([foot+UP*.154,foot+UP*.138],[.084,.083],RED)
		else:
			socks.sweep([foot+UP*.074,foot+UP*.064,foot+UP*.016,foot+UP*.008],[.081,.088,.086,.077],"597899" if pants!=INK else "41536b")
		if style=="skater":
			socks.ball(knee-Z*.064,Vector3(.086,.094,.052),INK)
		sew(socks,"shin"+side)
		var shoe := W.new()
		var toe := Vector3(foot.x,.09,-.09)
		shoe.ball(toe,Vector3(.091,.085,.181),RED if style!="business" else HIDE)
		shoe.ball(toe-UP*.053,Vector3(.095,.037,.187),CREAM)
		shoe.ball(toe+Z*.158,Vector3(.052,.036,.026),GOLD)
		for i in 3:
			var lace := toe+UP*(.083-.006*i)-Z*(.024+.031*i)
			shoe.rod(lace-X*.049,lace+X*.049,.007,CREAM)
		sew(shoe,"foot"+side)

# The dress below the belt. Its strips share their edges, so the cream band
# stays on the cloth wherever the legs take it.
func skirt(color: Color):
	var hem := [.67,.301,.206,0]
	var low := [.69,.3145,.219,0]
	var high := [.723,.31,.2125,0]
	var cloth := W.new()
	cloth.sew([hem,[.678,.309,.2135,0],low],color,28)
	cloth.sew([low,[.692,.3185,.223,0],[.721,.3145,.2165,0],high],CREAM,28)
	cloth.sew(Skirt.rings([high,[.74,.308,.209,0],[1.043,.235,.17,0]]),color,28)
	cloth.sew(Skirt.lining(hem),color.darkened(.15),28)
	bake.paint_channel = 0
	bake.drape(cloth,skin)
	bake.paint_channel = -1

func build_art():
	DirAccess.make_dir_recursive_absolute(ART)
	bake.parts.clear()
	skin = Kit.template("res://assets/characters/rider/rider_wardrobe_male.glb").mi.body.skin
	pack()
	scarf()
	var source = load("res://assets/v2/vehicles/bike.glb").instantiate()
	skin = source.find_children("*","MeshInstance3D",true,false)[0].skin
	source.free()
	bicycle()
	basket(false)
	basket(true)
	crate()

func pack():
	var bag := W.new()
	for s in [-1,1]:
		bag.sweep([Vector3(.19*s,1.046,-.046),Vector3(.15*s,1.165,-.125),
			Vector3(.156*s,1.362,-.155),Vector3(.165*s,1.478,-.062),
			Vector3(.169*s,1.474,.049),Vector3(.158*s,1.39,.163)],
			[.023,.028,.028,.03,.029,.024],HIDE,.69)
		bag.ball(Vector3(.155*s,1.354,-.175),Vector3(.017,.018,.009),GOLD)
	bag.sew([[1.007,.001,.001,.236],[1.025,.153,.093,.236],[1.063,.197,.115,.236],
		[1.145,.211,.121,.229],[1.32,.205,.118,.219],[1.406,.162,.087,.207],[1.422,.008,.01,.205]],HIDE)
	bag.ball(Vector3(0,1.169,.294),Vector3(.187,.138,.079),TAN)
	bag.ball(Vector3(0,1.327,.254),Vector3(.217,.125,.113),"ea9349")
	bag.ball(Vector3(0,1.317,.344),Vector3(.061,.042,.025),HIDE)
	bag.ball(Vector3(0,1.31,.365),Vector3(.028,.024,.012),GOLD)
	for s in [-1,1]:
		bag.ball(Vector3(.133*s,1.229,.341),Vector3(.023,.081,.018),HIDE)
		bag.box(Vector3(.133*s,1.206,.358),Vector3(.046,.035,.012),GOLD)
		bag.box(Vector3(.133*s,1.206,.366),Vector3(.028,.015,.006),HIDE)
		for i in 4:
			bag.ball(Vector3(.109*s,1.114+.024*i,.36),Vector3(.005,.007,.004),CREAM)
	# Appliqué rabbit patch sewn onto the raised front pocket.
	bag.ball(Vector3(0,1.136,.368),Vector3(.086,.064,.017),CREAM)
	for s in [-1,1]:
		bag.ball(Vector3(.036*s,1.198,.371),Vector3(.022,.059,.012),CREAM,Basis(Z,-s*.26))
		bag.ball(Vector3(.036*s,1.205,.381),Vector3(.009,.034,.006),"f7a38a",Basis(Z,-s*.26))
		bag.ball(Vector3(.032*s,1.14,.386),Vector3(.009,.012,.005),INK)
	bag.ball(Vector3(0,1.127,.387),Vector3(.012,.008,.005),HIDE)
	sew(bag,"spine")
	save_art("satchel")

func scarf():
	var knit := W.new()
	knit.ball(UP*1.465,Vector3(.231,.081,.196),"bc3027",Basis(Z,-.105))
	knit.ball(UP*1.491,Vector3(.233,.076,.194),RED,Basis(Z,.084))
	knit.ball(Vector3(-.185,1.491,.133),Vector3(.089,.071,.081),"f4543e")
	# Ribbon is swept out to one side to keep the pack visible while pedalling.
	var curve := [Vector3(-.177,1.492,.134),Vector3(-.251,1.463,.221),Vector3(-.299,1.427,.328),
		Vector3(-.363,1.379,.422),Vector3(-.422,1.367,.513),Vector3(-.43,1.365,.526)]
	knit.sweep(curve,[.039,.068,.074,.072,.071,.002],RED,.33,4,16)
	for t in [.29,.55]:
		knit.sweep([curve[3].lerp(curve[4],t),curve[3].lerp(curve[4],t+.14)],[.074,.074],CREAM,.37,1,16)
	knit.sweep([curve[0],Vector3(-.246,1.428,.191),Vector3(-.275,1.351,.27),Vector3(-.341,1.304,.343)],
		[.041,.056,.054,.046],"c83729",.39,4)
	sew(knit,"spine")
	save_art("scarf")

func bicycle():
	var bottom := Vector3(0,.36,-.02)
	var seat := Vector3(0,.854,.16)
	var head := Vector3(0,.858,-.44)
	var rear := Vector3(0,.34,.68)
	var front := Vector3(0,.34,-.67)
	var frame := W.new()
	frame.rod(seat,bottom,.039,GOLD)
	frame.rod(head-UP*.108,bottom,.043,GOLD)
	frame.rod(seat-UP*.127,head-UP*.034,.031,GOLD)
	frame.rod(head-UP*.13,head+UP*.084,.043,GOLD)
	for s in [-1,1]:
		frame.rod(rear+X*.066*s,seat+X*.045*s,.022,GOLD)
		frame.rod(rear+X*.066*s,bottom+X*.046*s,.023,GOLD)
	fender(frame,rear,.36)
	sew(frame,"frame",4)
	var fork := W.new()
	for s in [-1,1]:
		fork.sweep([front+X*.067*s,front+Vector3(.065*s,.079,.074),head+Vector3(.045*s,-.117,.018)],[.019,.025,.026],GOLD)
	fender(fork,front,-.38)
	sew(fork,"handlebar",4)
	var trim := W.new()
	trim.rod(seat,seat+UP*.068,.026,INK)
	trim.ball(seat+UP*.065,Vector3(.159,.059,.208),HIDE)
	trim.rod(head+UP*.035,head+UP*.066,.046,CREAM)
	trim.rod(head-UP*.122,head-UP*.088,.046,CREAM)
	trim.rod(bottom, bottom+X*.079,.05,INK)
	for s in [-1,1]:
		trim.rod(rear+X*.089*s,Vector3(.112*s,.794,.471),.012,CREAM)
		trim.rod(rear+X*.089*s,Vector3(.112*s,.794,.85),.012,CREAM)
		trim.rod(Vector3(.109*s,.799,.421),Vector3(.109*s,.799,.884),.015,CREAM)
		trim.rod(Vector3(.108*s,.799,.44),seat+X*.04*s,.013,CREAM)
	for i in 7:
		trim.box(Vector3(0,.807,.477+.062*i),Vector3(.224,.024,.045),TAN)
	trim.rod(Vector3(0,.73,.854),Vector3(0,.79,.844),.026,INK)
	trim.ball(Vector3(0,.728,.858),Vector3(.074,.057,.041),CREAM)
	trim.ball(Vector3(0,.728,.882),Vector3(.058,.044,.032),RED)
	for h in [-.081,.081]:
		trim.rod(bottom+Vector3(-.091,h,0),rear+Vector3(-.09,h*.45,0),.009,INK)
	trim.part("ring",bottom-X*.091,Vector3.ONE*.091,GOLD,Basis(Z,PI/2))
	sew(trim,"frame")
	var bars := W.new()
	bars.rod(head+UP*.061,Vector3(0,1.075,-.453),.026,CREAM)
	for s in [-1,1]:
		bars.sweep([Vector3(0,1.069,-.453),Vector3(.169*s,1.092,-.514),
			Vector3(.251*s,1.117,-.513),Vector3(.265*s,1.12,-.422)],[.022,.02,.021,.02],CREAM)
		bars.rod(Vector3(.265*s,1.12,-.52),Vector3(.265*s,1.12,-.393),.03,HIDE)
		bars.rod(Vector3(.265*s,1.12,-.404),Vector3(.265*s,1.12,-.39),.034,GOLD)
		bars.rod(Vector3(.257*s,1.116,-.518),Vector3(.19*s,1.072,-.442),.012,INK)
	bars.rod(Vector3(0,.915,-.463),Vector3(0,.899,-.707),.035,INK)
	sew(bars,"handlebar")
	var crank := W.new()
	crank.rod(bottom-X*.11,bottom+X*.11,.043,INK)
	for s in [-1,1]:
		var foot := bottom+Vector3(.145*s,.165*s,0)
		crank.rod(bottom+X*.105*s,foot-X*.04*s,.02,GOLD)
		crank.rod(foot-X*.051*s,foot+X*.052*s,.019,INK)
		crank.ball(foot+X*.054*s,Vector3(.011,.022,.022),GOLD)
	sew(crank,"crank")
	for c in [front,rear]:
		var wheel := W.new()
		wheel.part("ring",c,Vector3(.34,.385,.34),INK,Basis(Z,PI/2))
		wheel.part("ring",c,Vector3(.321,.397,.321),CREAM,Basis(Z,PI/2))
		wheel.part("ring",c,Vector3(.303,.268,.303),"9cb6b8",Basis(Z,PI/2))
		for i in 16:
			var ray := UP.rotated(X,TAU*i/16.)
			wheel.rod(c+X*.038*(-1 if i%2 else 1),c+ray*.272,.0056,"aec6c4")
		wheel.rod(c-X*.093,c+X*.093,.042,GOLD)
		wheel.box(c+UP*.217,Vector3(.015,.069,.032),GOLD)
		sew(wheel,"wheel_front" if c==front else "wheel_rear")
	save_art("touring")
	var battery := W.new()
	battery.sweep([bottom+UP*.03,Vector3(0,.471,-.077),Vector3(0,.687,-.289),Vector3(0,.72,-.318)],
		[.033,.075,.075,.041],INK,1.14)
	for i in 3:
		battery.rod(Vector3(-.075,.577+.029*i,-.18-.029*i),Vector3(.075,.577+.029*i,-.18-.029*i),.012,"7fdac1")
	sew(battery,"frame")
	save_art("battery")

func fender(part, center: Vector3, offset: float):
	var rows := []
	for i in range(-17,18):
		var angle := i*.066+offset
		var radial := UP.rotated(X,angle)
		var basis := Basis(X,Z.rotated(X,angle),-radial)
		var xf := Transform3D(basis,center+radial*.372)
		rows.append([0,.045 if absi(i)<17 else .003,.014,0,0,xf])
	part.sew(rows,GOLD,12)
	for s in [-1,1]:
		part.rod(center+X*.067*s,center+UP.rotated(X,offset*3.)*.37+X*.023*s,.009,GOLD)

func lamp(host, z: float):
	host.rod(Vector3(0,.9,z+.077),Vector3(0,.9,z),.069,HIDE)
	host.rod(Vector3(0,.9,z+.032),Vector3(0,.9,z-.004),.074,GOLD)
	host.ball(Vector3(0,.9,z-.006),Vector3(.058,.058,.025),CREAM)

func basket(peaches: bool):
	var pos := Vector3(0,.974,-.68)
	var box := W.new()
	for i in 6:
		var w := .191+.006*i
		var y := .799+.035*i
		box.sew([[y,w,.139+.004*i,-.68],[y+.026,w+.008,.145+.004*i,-.68],
			[y+.034,w+.005,.144+.004*i,-.68]],"d78036" if i%2 else "f5b956",24)
	for i in 14:
		var d := Vector3(cos(TAU*i/14.),0,sin(TAU*i/14.))
		box.rod(pos-UP*.176+d*Vector3(.191,0,.145),pos+UP*.036+d*Vector3(.229,0,.167),.009,HIDE)
	for s in [-1,1]:
		box.rod(Vector3(.09*s,.887,-.447),Vector3(.139*s,.846,-.628),.016,HIDE)
	lamp(box,-.883)
	box.ball(Vector3(0,.811,-.68),Vector3(.192,.021,.143),HIDE)
	if peaches:
		for i in 7:
			var fruit := pos+Vector3(.151*cos(i*2.4),.048+.023*sin(i*1.7),.083*sin(i*2.4))
			box.ball(fruit,Vector3(.073,.074,.074),"fa7b44" if i%2 else "ffa858")
			box.ball(fruit+Vector3(.022,.068,0),Vector3(.039,.012,.021),"629240",Basis(Z,.37))
	for i in (0 if peaches else 6):
		var head := pos+Vector3(.169*cos(i*2.4),.097+.075*sin(i*1.8),.09*sin(i*2.4))
		box.rod(pos-UP*.134,head,.009,"486137")
		box.ball(head+Vector3(.051,-.059,.004),Vector3(.074,.025,.027),"6d9949",Basis(Z,.46))
		for j in 6:
			var rot := Basis(Z,TAU*j/6.)
			box.ball(head+rot*X*.049,Vector3(.043,.023,.023),[CREAM,"ff7957","ffca3f"][i%3],rot)
		box.ball(head-Z*.021,Vector3(.033,.033,.021),GOLD)
	sew(box,"handlebar")
	save_art("peaches" if peaches else "daisies")

func crate():
	var wood := W.new()
	wood.box(Vector3(0,.814,-.802),Vector3(.63,.046,.529),HIDE)
	for s in [-1,1]:
		for z in [-1.052,-.55]:
			wood.rod(Vector3(.307*s,.809,z),Vector3(.307*s,1.126,z),.027,HIDE)
			wood.ball(Vector3(.307*s,1.128,z),Vector3(.031,.017,.031),GOLD)
		for i in 4:
			var y := .867+i*.072
			var paint := "cc7537" if i%2 else "e6984d"
			wood.box(Vector3(.312*s,y,-.797),Vector3(.024,.061,.512),paint)
			wood.box(Vector3(0,y,-.801+.256*s),Vector3(.622,.061,.026),paint)
			wood.ball(Vector3(.289*s,y,-1.077),Vector3(.011,.011,.006),GOLD)
	lamp(wood,-1.11)
	sew(wood,"frame")
	save_art("crate")
