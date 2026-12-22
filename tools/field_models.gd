extends "res://ui/trinkets.gd"
## Still-life pieces for the Scrapbook. Only the transparent prints ship.
const JADE := "368871"
const PINE := "17463e"
const STONE := "dfb67f"
const LEATHER := "884731"
const SNOW := "fff6dc"

func build(kind: String):
	match kind:
		"chimes": xylophone()
		"coffee": coffee()
		"zoo": giraffe()
		"food": pizza()
		"flyball": baseball()
		"walk": shoes()
		"festival": carnival()
		"garden": watering_can()
	finish()

func xylophone():
	var pigments = preload("res://world/music_garden.gd").COLORS
	for s in [-1.,1.]:
		var a := Vector3(-1.22,-.064,s*.485)
		var b := Vector3(1.22,-.064,s*.26)
		beam(a,b,.161,.152,LEATHER)
		beam(a+UP*.069,b+UP*.069,.124,.063,STONE)
		for p in [a,b]:
			ball(p,Vector3(.099,.089,.098),LEATHER)
			ball(p-UP*.086,Vector3(.067,.06,.071),PINE)
	for i in 8:
		var p := Vector3((i-3.5)*.292,.111,0)
		var length := .859-i*.057
		var tint: String = pigments[i].to_html(false)
		box(p,Vector3(.25,.122,length*2.-.152),tint)
		for s in [-1.,1.]:
			ball(p+Z*s*(length-.076),Vector3(.125,.061,.083),tint)
			var pin:Vector3 = p+Z*s*(.457-.027*i)
			ball(pin+UP*.057,Vector3(.044,.016,.047),CHOCOLATE)
			ball(pin+UP*.072,Vector3(.038,.027,.038),GOLD)
	var end:=Vector3(-.813,.426,.217)
	rod(end,Vector3(.797,.218,.709),.051,STONE)
	ball(Vector3(.797,.218,.709),Vector3.ONE*.06,LEATHER)
	ball(end,Vector3.ONE*.223,CREAM)
	ball(end,Vector3(.214,.179,.245),GOLD)

func coffee():
	sew([[-.48,.01,.01,0],[-.48,.53,.53,0],[-.449,.65,.65,0],[-.4,.91,.91,0],[-.353,.958,.958,0],[-.327,.943,.943,0],[-.41,.511,.511,0],[-.41,.0,.0,0]],JADE,48)
	sew([[-.366,.887,.887,0],[-.347,.91,.91,0]],GOLD,48)
	sweep([Vector3(.454,.164,.04),Vector3(.719,.206,.037),Vector3(.801,.131,.037),Vector3(.776,-.041,.037),Vector3(.61,-.202,.037),Vector3(.451,-.204,.037)],[.084,.073,.069,.068,.064,.088],CREAM)
	sew([[-.426,.37,.37,0],[-.361,.394,.394,0],[-.297,.475,.475,0],[-.217,.513,.513,0],[.229,.587,.587,0],[.271,.574,.574,0],[.268,.521,.521,0],[.232,.516,.516,0],[.016,.452,.452,0]],CREAM,44)
	for y in [-.252,.192]:sew([[y,.551+y*.157,.551+y*.157,0],[y+.034,.559+y*.157,.559+y*.157,0]],JADE,44)
	ball(Vector3(0,.202,0),Vector3(.53,.012,.53),"713321")
	ball(Vector3(0,.215,0),Vector3(.483,.008,.483),"bd6a35")
	for s in [-1.,1.]:
		ball(Vector3(.1*s,.232,-.034),Vector3(.147,.013,.294),SNOW,Basis(UP,-s*.52))
		for i in 3:
			ball(Vector3(s*(.2+.044*i),.236,.142-i*.122),Vector3(.047,.01,.142),CREAM,Basis(UP,s*(-1.+.24*i)))
	_daisy(Vector3(0,-.018,.539),.167)

func giraffe():
	const OCHRE = "ad592c"
	ball(Vector3(.02,-.397,-.133),Vector3(.412,.32,.508),GOLD)
	sweep([Vector3(0,-.4,.158),Vector3(.006,.145,.17),Vector3(-.067,.487,.174)],[.265,.16,.15],GOLD)
	ball(Vector3(-.062,.432,.286),Vector3(.308,.295,.331),GOLD)
	ball(Vector3(-.063,.328,.49),Vector3(.314,.181,.244),STONE)
	for side in [-1.,1.]:
		var x:float=side*.193-.064
		rod(Vector3(x,.598,.204),Vector3(x+.033*side,.854,.239),.046,GOLD)
		ball(Vector3(x+.033*side,.854,.239),Vector3.ONE*.086,OCHRE)
		ball(Vector3(x+.151*side,.598,.243),Vector3(.194,.099,.075),GOLD,Basis(Z,.588*side))
		ball(Vector3(x+.151*side,.598,.274),Vector3(.158,.054,.059),"df8051",Basis(Z,.588*side))
		ball(Vector3(x,.508,.512),Vector3(.039,.057,.027),CHOCOLATE)
		ball(Vector3(x-.01,.524,.537),Vector3.ONE*.014,SNOW)
		ball(Vector3(x-side*.074,.37,.712),Vector3(.033,.024,.015),LEATHER)
		for z in [-.38,.155]:
			var s:=Vector3(side*.227,-.586,z)
			ball(s,Vector3(.116,.263,.136),GOLD)
			ball(s-UP*.21,Vector3(.132,.122,.146),LEATHER)
		for i in 4:
			var t:=Vector3(side*.405,-.432+(i%2)*.12,.081-.153*i)
			ball(t,Vector3(.043,.086,.069),OCHRE)
	for i in 5:
		ball(Vector3(.095*(-1 if i%2 else 1),.122*i-.242,.295),
			Vector3(.083,.059,.073),OCHRE)
		ball(Vector3(-.058,.492-i*.135,.017),Vector3(.066,.088,.113),OCHRE)
	ball(Vector3(-.071,.713,.3),Vector3(.128,.081,.131),OCHRE)

func pizza():
	sew([[-.233,0,0,0],[-.211,.89,.89,0],[-.161,.99,.99,0],[-.082,.99,.99,0],[-.064,.92,.92,0],[-.076,.01,.01,0]],TEAL,44)
	ball(Vector3(0,-.043,0),Vector3(.908,.143,.908),"d67b34")
	part("ring",Vector3(0,.006,0),Vector3(.924,.931,.924),"eb9c45")
	ball(Vector3(0,.072,0),Vector3(.806,.05,.806),"bb4022")
	ball(Vector3(0,.11,0),Vector3(.762,.037,.762),"ffd87e")
	for i in 8:
		var r := Basis(UP,(i+.11)*TAU/8.)
		var s := r.z*(.534 if i%2==0 else .576)
		ball(s+UP*.133,Vector3(.151,.034,.145),CORAL)
		ball(s+UP*.156-X*.049,Vector3(.031,.013,.031),"ffaf68")
		ball(s+UP*.156+X*.062,Vector3(.018,.011,.026),"ffd59d")
		ball(s*.638+UP*.143,Vector3(.131,.021,.081),CREAM)
		if i%2: ball(s*.72+UP*.155,Vector3(.138,.046,.061),JADE,r)
		var blade := Basis(UP,(i+.59)*TAU/8.)
		box(blade.z*.448+UP*.119,Vector3(.019,.055,.774),"b46633",blade)
	for s in [-1.,1.]:
		ball(Vector3(s*.073,.175,0),Vector3(.063,.062,.164),"578c28",Basis(UP,s*.749))

func baseball():
	const RED := "d34832"
	ball(Vector3.ZERO,Vector3.ONE*.72,SNOW)
	for side in [-1.,1.]:
		var pts := []
		var sizes := []
		for i in 25:
			var a := TAU*i/24.
			var v := Vector3(side*(.347-.148*cos(2*a)),sin(a),cos(a)).normalized()
			pts.append(v*.722)
			sizes.append(.012)
			if i == 24: break
			var turn:=Basis(X,-a)*Basis(UP,.233*side)*Basis(Z,.47 if i%2 else -.47)
			ball(v*.722,Vector3(.074,.019,.017),RED,turn)
		sweep(pts,sizes,"af5036",1.,2,5)
	rotation_degrees.z=-26.

func shoes():
	for s in [-1,1]:
		origin = Transform3D(Basis(UP,s*.113),Vector3(.338*s,-.222,-.143*s))
		sew([[-.205,.23,.626,.103],[-.188,.278,.685,.102],[-.102,.294,.704,.103],[-.031,.287,.696,.102]],LEATHER,30).transform = origin
		sew([[-.107,.287,.694,.103],[-.068,.304,.725,.102],[.031,.297,.723,.102],[.054,.281,.704,.102]],SNOW,30).transform = origin
		sew([[.006,.296,.707,.107],[.124,.279,.65,.084],[.214,.238,.478,-.016],[.34,.26,.278,-.286],[.447,.256,.283,-.283],[.448,.176,.212,-.291],[.305,.165,.19,-.291]],JADE,32).transform = origin
		ball(Vector3(0,.369,-.285),Vector3(.185,.096,.222),PINE)
		ball(Vector3(0,.348,-.064),Vector3(.166,.138,.084),TEAL)
		for i in 4:
			var at:=Vector3(0,.339-.044*i,.035+i*.114)
			ball(at,Vector3(.177,.029,.04),SNOW,Basis(Z,.044*(-1 if i%2==0 else 1)))
		for j in [-1,1]:
			ball(Vector3(.246*j,.153,-.151),Vector3(.022,.07,.208),GOLD,Basis(X,.503))
			for k in 3:
				ball(Vector3(.279*j,.054,.209-k*.109),Vector3(.022,.022,.024),PINE)
		sweep([Vector3(0,.329,-.536),Vector3(0,.542,-.569),Vector3(0,.548,-.489),Vector3(0,.397,-.461)],[.045,.035,.035,.043],GOLD).transform = origin

func carnival():
	for s in [-1.,1.]:
		for z in [-.417,.417]:
			rod(Vector3(.69*s,-.686,z),Vector3(.69*s,.355,z),.042,LEATHER)
	# Bunting over a striped market stand.
	box(Vector3(0,-.512,0),Vector3(1.37,.43,.79),JADE)
	box(Vector3(0,-.298,.014),Vector3(1.55,.097,.964),STONE)
	for i in range(-3,4):
		var x:=.236*i
		var color:=CORAL if i%2 else CREAM
		for s in [-1,1]:
			box(Vector3(x,.416,s*.355),Vector3(.237,.056,.847),color,Basis(X,s*.536))
			ball(Vector3(x,.167,s*.716),Vector3(.119,.128,.026),color)
		ball(Vector3(x*.747,-.17,.261),Vector3(.108,.106,.101),GOLD if i%2 else CORAL)
		ball(Vector3(x*.747+.04,-.057,.261),Vector3(.074,.028,.037),TEAL,Basis(Z,.526))
	_daisy(Vector3(0,-.498,.426),.192)
	rod(UP*.569,UP*.991,.018,BRASS)
	part("cone",Vector3(.21,.883,0),Vector3(.133,.432,.054),GOLD,Basis(Z,-PI/2))

func watering_can():
	sweep([Vector3(-.367,.166,.0),Vector3(-.433,.448,.0),Vector3(-.246,.731,0),Vector3(.06,.79,.0),Vector3(.393,.67,.0),Vector3(.46,.165,.0)],[.06,.056,.056,.058,.06,.069],GOLD)
	sweep([Vector3(-.306,.176,0),Vector3(-.668,.23,0),Vector3(-.81,.132,0),Vector3(-.804,-.092,0),Vector3(-.56,-.39,0),Vector3(-.324,-.409,0)],[.078,.058,.062,.059,.066,.077],TEAL)
	sew([[-.591,0,0,0],[-.58,.504,.397,0],[-.53,.542,.417,0],[.083,.499,.367,0],[.228,.452,.33,0],[.291,.35,.273,0],[.214,.33,.24,0]],"388e86",40)
	sew([[-.55,.55,.421,0],[-.49,.55,.425,0]],PINE,40)
	sew([[.234,.465,.335,0],[.296,.384,.302,0],[.293,.351,.28,0]],JADE,40)
	var at:=Vector3(.872,.288,0)
	sweep([Vector3(.386,-.317,0),Vector3(.627,-.052,0),at],[.151,.107,.078],TEAL)
	rod(at,at+Vector3(.126,.128,0),.156,GOLD)
	ball(at+Vector3(.129,.128,0),Vector3(.223,.061,.212),GOLD,Basis(Z,-.773))
	_daisy(Vector3(.028,-.061,.397),.273)
	for s in [-1,1]:
		ball(Vector3(.034+.148*s,-.315,.393),Vector3(.075,.154,.04),"a4c33e",Basis(Z,s*-.916))
