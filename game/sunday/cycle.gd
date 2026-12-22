extends "res://sunday/workshop.gd"
## Touring bicycle. Coordinates are relative to the pedal rig, front along -Z.
const INK = "273344"
const BRASS = "efa447"
const LEATHER = "9e4c2c"
const IVORY = "ffedc7"
const W = preload("res://sunday/workshop.gd")
var wheels := []
var phase := 0.0
var legs := []
var crank: Node3D
var rider: Node3D
var scarf: Node3D

static func child(host: Node3D, at: Vector3):
	var part_set := W.new()
	part_set.position = at
	host.add_child(part_set)
	return part_set

func bicycle(paint: String, parked := false):
	var bottom := Vector3(0,.36,-.02)
	var seat := Vector3(0,.84,.16)
	var head := Vector3(0,.85,-.44)
	for sign_x in [-1,1]:
		var x: Vector3 = X * sign_x
		for z in [-.67,.68]:
			var axle: Vector3 = Z*z + UP*.34
			rod(axle+x*.065, (head if z < 0 else seat)+x*.038, .021,paint)
			if z > 0: rod(axle+x*.07, bottom+x*.045,.021,paint)
		rod(head+x*.04, Vector3(.25*sign_x,1.025,-.4),.018,IVORY)
		rod(Vector3(.25*sign_x,1.025,-.4),Vector3(.25*sign_x,1.025,-.265),.024,LEATHER)
	for z in [-.67,.68]:
		var center: Vector3 = Z*z + UP*.34
		var wheel = child(self,center)
		wheels.append(wheel)
		wheel.part("ring",Vector3.ZERO,Vector3(.345,.302,.345),INK,Basis(Z,PI/2))
		wheel.part("ring",Vector3.ZERO,Vector3(.322,.31,.322),IVORY,Basis(Z,PI/2))
		for i in 14:
			var ray := UP.rotated(X,TAU*i/14)
			wheel.rod(X*.034*(-1 if i%2 else 1),ray*.292,.005,"b3cbc2")
		wheel.rod(-X*.09,X*.09,.045,BRASS)
		wheel.box(UP*.22,Vector3(.015,.08,.027),BRASS)
		wheel.finish()
		for i in range(-6,6):
			var offset := -.32 if z<0 else .28
			beam(center+UP.rotated(X,i*.15+offset)*.375,center+UP.rotated(X,(i+1)*.15+offset)*.375,.077,.022,paint)
	rod(seat,bottom,.036,paint)
	rod(head,bottom,.038,paint)
	rod(seat-UP*.16,head-UP*.04,.029,paint)
	rod(head-UP*.12,head+UP*.15,.033,paint)
	rod(seat,seat+UP*.075,.024,INK)
	ball(seat+UP*.079,Vector3(.135,.045,.16),LEATHER)
	rod(Vector3(0,.93,-.51),Vector3(0,.93,-.61),.068,BRASS)
	ball(Vector3(0,.93,-.62),Vector3(.058,.058,.022),IVORY)
	# Slatted willow basket, curved bail and a handful of daisies.
	for i in 6:
		var k := float(i)/5
		box(Vector3(0,.795+.15*k,-.69),Vector3(.36+.07*k,.023,.25+.05*k),"c67e38" if i%2 else "eda653")
	for s in [-1,1]:
		rod(Vector3(.15*s,.77,-.83),Vector3(.18*s,.97,-.85),.014,LEATHER)
	for i in (0 if parked else 9):
		var tip := Vector3(cos(i*2.4)*.19,.99+.11*absf(sin(i*7)), -.70+sin(i*2.4)*.10)
		rod(Vector3(0,.85,-.67),tip,.009,"456438")
		for j in 6:
			var v := Vector3(cos(j*PI/3),sin(j*PI/3),-.35)
			ball(tip+v*.051,Vector3(.043,.026,.027),[IVORY,"ff7155","ffce52"][i%3],Basis(Z,j*PI/3))
		ball(tip-Z*.046,Vector3.ONE*.033,BRASS)
		ball(tip-UP*.085+X*.033,Vector3(.053,.018,.023),"669742",Basis(Z,.63))
	for x in [-.162,-.108,-.054,0,.054,.108,.162]:
		rod(Vector3(x,.78,-.821),Vector3(x,.964,-.848),.009,"88532c")
	for s in [-1,1]:
		rod(Vector3(.178*s,.785,-.682),Vector3(.22*s,.969,-.682),.014,LEATHER)
		rod(Vector3(.25*s,1.036,-.335),Vector3(.195*s,1.008,-.28),.013,INK)
		rod(Vector3(.096*s,.36,.68),Vector3(.096*s,.852,.59),.011,IVORY)
		box(Vector3(.094*s,.843,.699),Vector3(.021,.023,.37),IVORY)
	for i in 6: box(Vector3(0,.852,.53+i*.064),Vector3(.19,.016,.023),LEATHER)
	ball(Vector3(0,.779,.894),Vector3(.057,.041,.031),"d43729")
	for h in [-.082,.082]:
		rod(bottom+Vector3(-.102,h,0),Vector3(-.101,.34+h*.43,.68),.008,INK)
	part("ring",bottom-X*.097,Vector3.ONE*.091,BRASS,Basis(Z,PI/2))
	crank = child(self,bottom)
	crank.rod(-X*.12,X*.12,.057,INK)
	for s in [-1,1]:
		crank.rod(X*.12*s,Vector3(.12*s,.15*s,0),.017,BRASS)
	crank.finish()
	finish()
func build(paint: String, skin: String, hair: String, coat: String):
	bicycle(paint)
	rider = child(self,Vector3(0,.99,.12))
	rider.sew([[-.054,.11,.15,.016],[-.042,.222,.198,.0],[-.015,.246,.202,0],
		[.021,.228,.19,-.008],[.17,.191,.162,-.062],[.32,.232,.171,-.093],
		[.394,.21,.14,-.115],[.44,.117,.11,-.133],[.44,.01,.01,-.133]],coat)
	rider.sew([[.007,.236,.197,-.009],[.033,.229,.19,-.012]],IVORY)
	rider.rod(Vector3(0,.067,-.207),Vector3(0,.403,-.275),.009,IVORY)
	for s in [-1,1]:
		rider.rod(Vector3(s*.134,.04,-.173),Vector3(s*.165,.364,-.22),.024,LEATHER)
		rider.ball(Vector3(s*.165,.371,-.22),Vector3(.022,.019,.02),BRASS)
		for i in 4:
			rider.ball(Vector3(s*.107,.177,.264)+UP*i*.023,Vector3.ONE*.006,IVORY)
	rider.ball(Vector3(0,.225,.153),Vector3(.202,.235,.126),"a95532")
	rider.ball(Vector3(0,.315,.193),Vector3(.213,.13,.112),"d98443")
	rider.box(Vector3(0,.247,.306),Vector3(.048,.06,.015),BRASS)
	rider.ball(Vector3(0,.157,.277),Vector3(.084,.059,.014),IVORY)
	for s in [-1,1]:
		rider.ball(Vector3(.024*s,.198,.281),Vector3(.014,.038,.012),IVORY,Basis(Z,-s*.28))
		rider.ball(Vector3(.022*s,.164,.291),Vector3(.007,.009,.004),INK)
	rider.ball(Vector3(0,.151,.292),Vector3(.009,.006,.005),LEATHER)
	for s in [-1,1]:
		var shoulder := Vector3(.16*s,.354,-.08)
		var elbow := Vector3(.246*s,.17,-.18)
		var hand := Vector3(.25*s,.036,-.452)
		rider.sweep([shoulder+UP*.062-X*s*.042,shoulder,shoulder.lerp(elbow,.48),elbow,elbow.lerp(hand,.11)],
			[.014,.097,.095,.084,.063],coat)
		rider.sweep([elbow.lerp(shoulder,.19),elbow.lerp(shoulder,.1),elbow,elbow.lerp(hand,.047)],[.087,.09,.086,.077],IVORY)
		rider.sweep([elbow,elbow.lerp(hand,.32),elbow.lerp(hand,.86),hand],[.066,.065,.049,.05],skin)
		rider.ball(hand,Vector3(.069,.064,.075),skin)
		rider.ball(hand+Vector3(-.045*s,.036,-.032),Vector3(.035,.027,.043),skin)
		var leg = child(self,Vector3.ZERO)
		leg.sew([[-.18,.037,.037,0],[-.105,.108,.117,0],[.08,.121,.136,0],
			[.74,.1,.097,0],[.89,.107,.104,0],[.95,.103,.104,0],[.95,.01,.01,0]],"324d60",16)
		leg.sew([[.76,.105,.103,0],[.9,.111,.108,0]],"587389",16)

		leg.finish()
		var shin = child(self,Vector3.ZERO)
		shin.ball(Vector3.ZERO,Vector3(.078,.174,.077),skin)
		shin.sew([[0,.068,.069,0],[.34,.077,.081,0],[.81,.048,.046,0],[1,.053,.052,0]],skin,16)
		shin.sew([[.54,.073,.075,0],[.59,.074,.075,0],[.72,.06,.063,0],[1,.056,.056,0]],IVORY,16)
		shin.sew([[.623,.073,.075,0],[.67,.072,.073,0]],paint,16)
		shin.finish()
		var shoe = child(self,Vector3.ZERO)
		shoe.ball(Vector3(0,.039,-.03),Vector3(.075,.065,.13),"da5635")
		shoe.ball(Vector3(0,.008,-.03),Vector3(.081,.029,.138),IVORY)
		for i in 3:
			shoe.rod(Vector3(-.041,.097-i*.006,-.042-i*.025),Vector3(.041,.097-i*.006,-.042-i*.025),.006,IVORY)
		shoe.finish()
		legs.append([s,leg,shin,shoe])
	var face := Vector3(0,.679,-.165)
	var sculpt := preload("res://sunday/face.gd").add_to(rider,{"hair":"lowbun","face":"freckles","outfit_style":"","skin_colour":skin},false,true)
	var rot := Basis(UP,PI).scaled(Vector3(.78,.86,.852))
	sculpt.transform = Transform3D(rot,face-rot*UP*1.575)
	rider.ball(face+Z*.084+UP*.058,Vector3(.31,.312,.264),hair)
	for s in [-1,1]:
		rider.ball(face+Vector3(s*.274,-.035,0),Vector3(.05,.065,.05),skin)
		rider.rod(face+Vector3(.287*s,.103,-.08),face+Vector3(.174*s,-.212,-.065),.017,INK)
	for s in [-1,1]:
		rider.sweep([face+Vector3(-.04,.21,-.12),face+Vector3(.123*s,.135,-.204),
			face+Vector3(.223*s,.071,-.154),face+Vector3(.279*s,.004,-.067)],
			[.09,.103,.074,.012],hair,.82)
	rider.ball(face+Vector3(0,.058,.354),Vector3(.176,.171,.177),hair)
	rider.ball(face+Vector3(0,.072,.289),Vector3(.16,.166,.107),BRASS)
	rider.sew([[.766,.334,.33,-.165],[.797,.355,.349,-.165],[.835,.352,.35,-.165],
		[.929,.33,.325,-.165],[1.033,.217,.209,-.165],[1.074,.105,.121,-.165],[1.091,.001,.001,-.165]],paint,32)
	rider.sew([[.777,.35,.345,-.165],[.794,.358,.354,-.165]],"145452",32)
	for s in [-1,1]:
		rider.ball(face+Vector3(s*.345,.184,.014),Vector3(.014,.065,.067),BRASS)
		for i in 6:
			rider.ball(face+Vector3(s*.363,.184+cos(i)*.033,.014+sin(i)*.033),Vector3(.009,.019,.019),IVORY)
		rider.ball(face+Vector3(s*.368,.184,.014),Vector3(.009,.022,.022),"e87632")
	rider.ball(face+UP*.151-Z*.162,Vector3(.321,.046,.293),IVORY)
	for i in [-1,0,1]:
		rider.ball(face+Vector3(i*.128,.409-absf(i)*.017,0),Vector3(.027,.009,.121),INK)
	rider.ball(UP*.45-Z*.094,Vector3(.245,.091,.214),"e74434")
	rider.finish()
	scarf = child(rider,UP*.46)
	scarf.ball(Z*.228,Vector3(.075,.027,.24),"eb4832")
	scarf.ball(Z*.363,Vector3(.074,.029,.021),IVORY)
	scarf.finish()
	shade(Vector3.ZERO,1.22,2.87)
	for z in [-.67,.68]: shade(Z*z,.25,.78)
	ride(.43,0)

func ride(distance: float, t: float):
	phase += distance*2.45
	crank.rotation.x = -phase
	for wheel in wheels: wheel.rotation.x -= distance/.34
	for leg in legs:
		var s: int = leg[0]
		var hip := Vector3(.13*s,1.025,.135)
		var foot := crank.position + Vector3(.158*s,.15*s,0).rotated(X,-phase)
		var d := foot-hip
		var knee := (hip+foot)*.5+Vector3(0,-d.z,d.y).normalized()*sqrt(maxf(0,.432*.432-d.length_squared()*.25))
		for i in [1,2]:
			var a: Vector3 = hip if i==1 else knee
			var b: Vector3 = knee if i==1 else foot
			leg[i].transform = Transform3D(Basis(Quaternion(UP,a.direction_to(b))).scaled_local(Vector3(1,a.distance_to(b),1)),a)
		leg[3].position = foot
	rider.position.y = .99+.012*sin(t*2)+.009*cos(phase*2)
	scarf.rotation = Vector3(.05*sin(t*7),.24*sin(t*4)+.29,0)
