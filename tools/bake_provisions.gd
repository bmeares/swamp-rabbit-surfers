extends "res://../tools/bake_meeting_places.gd"
## Small props used throughout town. Each is one opaque, vertex-painted
## surface in meters, with its feet at the origin and its front along +Z.
## godot --headless --path game -s ../tools/bake_provisions.gd -- --write
const MILK := Color("fff4dc")
const BOARD := Color("1d3835")
const TEA := Color("a85430")
const MINT := Color("a9dca1")
const BLUE := Color("156485")
const LIME := Color("bad548")
const LINK := Color("006356")
const GRAY := Color("849391")
const BUTTER := Color("ffdc85")
const BERRY := Color("bd4536")

func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	for item in ["stool", "menu_board", "coffee_board", "greenlink_stop", "cycle_post", "sling_post", "patio_breakfast"]:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		rng.seed = 71067
		call(item)
		surface.index()
		var mesh := surface.commit()
		mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		print("PROVISIONS ",item," faces=",tris," ",mesh.get_aabb())
		valid = valid and tris>0 and tris < (4500 if item=="patio_breakfast" else 1600)
		if "--write" in OS.get_cmdline_user_args() and valid:
			valid = ResourceSaver.save(mesh,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK
	quit(0 if valid else 1)

func hoop(at: Vector3, r: float, thick: float, paint: Color, axis := U, count := 12):
	var v := X*r
	for i in count:
		var v2 := (X*r).rotated(axis,(i+1)*TAU/count)
		pipe(at+v,at+v2,thick,paint,5)
		v = v2

func stool():
	# Bentwood café stool, brass foot rail, bullnose rim and end caps.
	for i in 4:
		var v := X.rotated(U,(i+.5)*PI/2.)
		var a := v*.213
		var b := v*.143 + U*.425
		taper(a,b,.018,.028,7,CHERRY)
		pipe(a,a.lerp(b,.071),.021,IRON,7)
		pipe(a.lerp(b,.28),a.lerp(b,.34),.024,BRASS)
	hoop(U*.132,.19,.012,BRASS)
	rise(Vector3.ZERO,[[.363,.141,CEDAR],[.402,.177,CEDAR],[.409,.197,COPPER],
		[.426,.21,CHERRY],[.45,.21,ASPEN],[.463,.202,GOLD],[.467,.189,ASPEN]],16)
	disk(U*.467,.189,ASPEN,16)
	disk(U*.363,.141,CEDAR,16,-U)

# Flat enamel and chalk strokes are a few mm in front of the board. A
# ribbon gives us round line work that reads clearly in a single draw.
func line(points: Array, w: float, color: Color):
	tone(color)
	for i in range(1,points.size()):
		var a: Vector3 = points[i-1]
		var b: Vector3 = points[i]
		var d := a.direction_to(b)
		var n := d.cross(Z)*w*.5
		a -= d*w*.16
		b += d*w*.16
		quad(a-n,b-n,b+n,a+n,Z)

func arc(at: Vector3, rad: float, start: float, end: float, w: float, color: Color, n := 16):
	var points := []
	for i in n+1:
		points.append(at+X.rotated(Z,lerpf(start,end,float(i)/n))*rad)
	line(points,w,color)

func lozenge(at: Vector3, span: float, r: float, col: Color):
	tone(col)
	quad(at-X*span-U*r,at+X*span-U*r,at+X*span+U*r,at-X*span+U*r,Z)
	for side: float in [-1.,1.]:
		disk(at+X*span*side,r,col,12,Z)

func menu_board():
	easel(false)

func coffee_board():
	easel(true)

func easel(coffee: bool):
	var lacquer := BLUE if coffee else BERRY
	pipe(Vector3(-.416,1.172,0),Vector3(.416,1.172,0),.041,INK,10)
	for sign_x: float in [-1.,1.]:
		pipe(X*.404*sign_x+U*1.172,X*.432*sign_x+U*1.172,.049,BRASS)
		disk(X*.434*sign_x+U*1.172,.043,GOLD,10,X*sign_x)
		var hinge := X*.345*sign_x+U*.274
		rail(hinge-Z*.24,hinge+Z*.24,.025,.035,CEDAR)
	for side in 2:
		xf = Transform3D(Basis(U,PI*side),U*1.174)
		xf = xf * Transform3D(Basis(X,-.221),Z*.04)
		for d: float in [-1.,1.]:
			var pos := X*.348*d
			plank(pos-U*.593,Vector3(.061,1.22,.071),CHERRY)
			plank(pos+Z*.036-U*.585,Vector3(.051,1.149,.01),COPPER)
			plank(pos-U*1.169,Vector3(.065,.066,.076),BOARD)
			for y: float in [.056,.887]:
				disk(pos-U*y+Z*.043,.014,BUTTER,8,Z)
		for y: float in [.05,.913]:
			plank(-U*y, Vector3(.644,.077,.067),CHERRY)
			plank(-U*y+Z*.032,Vector3(.645,.054,.016),COPPER)
		plank(-U*.48,Vector3(.652,.812,.042),BOARD)
		plank(-U*.131+Z*.024,Vector3(.632,.111,.012),lacquer)
		lozenge(-U*.132+Z*.032,.071,.011,MILK)
		for d: float in [-1.,1.]:
			plank(-U*.133+Z*.033+X*.144*d,Vector3(.032,.032,.006),GOLD,Basis(Z,PI*.25))
		var at := -U*.446+Z*.027
		if coffee:
			line([at-X*.112+U*.045,at-X*.095-U*.052,at-X*.066-U*.085,at+X*.052-U*.085,
				at+X*.089-U*.051,at+X*.098+U*.045,at-X*.118+U*.045],.022,MILK)
			arc(at+X*.096,.051,-PI*.55,PI*.55,.02,MILK,8)
			lozenge(at-U*.126,.137,.012,MILK)
			for i in 3:
				var pt := at+U*.093+X*(i-1)*.057
				line([pt,pt+U*.034-X*.013,pt+U*.065+X*.012,pt+U*.094],.016,GOLD)
		else:
			arc(at,.116,0.,TAU,.02,MILK,24)
			arc(at,.078,0.,TAU,.01,GOLD,16)
			var fork := at-X*.188
			lozenge(at+U*.176,.08,.005,ASPEN)
			line([fork-U*.133,fork+U*.115],.021,MILK)
			line([fork-X*.036+U*.12,fork-X*.033+U*.038,fork,fork+X*.033+U*.038,fork+X*.036+U*.12],.017,MILK)
			var knife := at+X*.179
			line([knife-U*.133,knife+U*.123,knife+X*.033+U*.068,knife+X*.033-U*.01,knife],.024,MILK)
		for y in 3:
			lozenge(-U*(.67+y*.054)+Z*.026,.168-.031*y,.0075,ASPEN if y==1 else MILK)
			disk(-U*(.67+y*.054)+Z*.026-X*.23,.009,SUN,8,Z)
		plank(-U*.865+Z*.037,Vector3(.643,.028,.058),ASPEN)
		pipe(-U*.838+Z*.052+X*.113,-U*.838+Z*.052+X*.204,.011,MILK)
	xf = Transform3D.IDENTITY

func cast_post(h: float, col: Color):
	rise(Vector3.ZERO,[[-.19,.108,INK],[.046,.108,IRON],[.078,.092,col],[.16,.076,col],
		[.181,.056,BRASS],[.212,.043,ENAMEL],[h,.043,col],[h+.016,.051,BRASS],[h+.048,.051,BRASS]],10)
	for y: float in [.215,h-.086]:
		pipe(U*y,U*(y+.029),.047,GOLD,10)

func greenlink_stop():
	# Cast foot, green post and two-sided enamel shield with a bus
	# pictogram. The warm white inset takes live route numbers.
	cast_post(1.789,LINK)
	plank(U*2.094,Vector3(.5,.60,.062),LINK)
	pipe(U*2.389-Z*.031,U*2.389+Z*.031,.25,LINK,24)
	for side in 2:
		xf = Transform3D(Basis(U,PI*side),Z*(.032 if side==0 else -.032))
		disk(U*2.389,.25,LINK,24,Z)
		arc(U*2.389+Z*.002,.225,0.,PI,.018,MILK,14)
		for d: float in [-1.,1.]:
			line([X*.225*d+U*2.393+Z*.002,X*.225*d+U*1.823+Z*.002],.017,MILK)
		line([X*-.231+U*1.824+Z*.002,X*.231+U*1.824+Z*.002],.018,MILK)
		# Transit livery. Wheels, split windshield, destination strip and lights.
		var at := Vector3(0.,2.375,.005)
		plank(at,Vector3(.243,.224,.009),MILK)
		lozenge(at+U*.092+Z*.002,.094,.03,MILK)
		for d: float in [-1.,1.]:
			plank(at+Vector3(.074*d,-.117,0),Vector3(.049,.06,.011),MILK)
			plank(at+Vector3(.054*d,.013,.005),Vector3(.092,.088,.008),BLUE)
			disk(at+Vector3(.071*d,-.069,.008),.019,LINK,10,Z)
			plank(at+Vector3(.145*d,.029,.001),Vector3(.025,.057,.009),MILK)
		lozenge(at+U*.084+Z*.007,.052,.012,LINK)
		lozenge(U*2.17+Z*.006,.122,.013,LIME)
		plank(U*1.999+Z*.003,Vector3(.40,.24,.009),MILK)
	xf = Transform3D.IDENTITY

func cycle_post():
	trail_disk(BLUE,true)

func sling_post():
	trail_disk(IVY,false)

func trail_disk(col: Color, bike: bool):
	cast_post(1.346,col)
	var c := U*1.717
	pipe(c-Z*.044,c+Z*.044,.365,INK,24)
	for i in 2:
		xf = Transform3D(Basis(U,PI*i),c+Z*.045)
		disk(Vector3.ZERO,.365,MILK,28,Z)
		disk(Z*.004,.335,col,28,Z)
		arc(Z*.008,.305,.226,PI-.226,.012,GOLD,19)
		for d: float in [-1.,1.]:
			disk(X*.263*d-U*.156+Z*.007,.019,BRASS,8,Z)
		var a := Vector3(-.154,-.053,.011)
		var b := a+X*.308
		if bike:
			for p in [a,b]: arc(p,.092,0.,TAU,.022,MILK,18)
			var post := a+Vector3(.072,.137,.003)
			var gear := Vector3(-.02,-.055,.013)
			var fork := b+Vector3(-.046,.141,.003)
			line([a,post,gear+U*.014,a],.019,BUTTER)
			line([gear+U*.014,fork,post],.019,BUTTER)
			line([b,fork+U*.049,fork+U*.049+X*.046],.021,MILK)
			lozenge(post+U*.025,.031,.012,MILK)
			disk(gear,.031,MILK,10,Z)
		else:
			for d: float in [-1.,1.]:
				var foot := Vector3(.188*d,-.117,.012)
				line([foot,foot+Vector3(.049*d,.263,0)],.029,GOLD)
				line([foot+Vector3(.04*d,.231,0.),foot+Vector3(-.043*d,.12,0)],.019,MILK)
			arc(U*.157+Z*.013,.214,PI*1.219,PI*1.781,.094,MILK,16)
			arc(U*.157+Z*.016,.23,PI*1.219,PI*1.781,.016,SUN,16)
			disk(U*.132+Z*.009,.056,BUTTER,12,Z)
		lozenge(Z*.012-U*.222,.047,.013,SUN)
	xf = Transform3D.IDENTITY

func patio_breakfast():
	# One plate and a cup in the shadow of the café awning. The mug
	# points out along the bench, clear of the resident opposite.
	var plate := X*.058
	rise(plate,[[.002,.113,MILK],[.017,.136,MILK],[.034,.164,SEA],[.043,.162,CREAM],[.025,.123,MILK]],24,.78)
	disk(plate+U*.025,.124,MILK,24)
	var mug := X*-.216+Z*.016
	rise(mug,[[0.,.063,INK],[.023,.084,IVY],[.145,.092,SEA],[.163,.094,MILK],[.163,.081,CREAM],[.151,.079,CREAM]],20)
	disk(mug+U*.15,.08,Color("593421"),20)
	disk(mug+U*.151,.068,Color("ad6736"),18)
	for side: float in [-1.,1.]:
		disk(mug+U*.153+X*.016*side+Z*.011,.023,CREAM,14)
	tone(CREAM)
	quad(mug+U*.153+Z*.018-X*.035,mug+U*.153+Z*.019+X*.035,mug+U*.153-Z*.033+X*.008,mug+U*.153-Z*.033-X*.008,U)
	hoop(mug-X*.103+U*.088,.049,.013,IVY,Z,13)
	hoop(mug+U*.039,.084,.005,GOLD,U,18)
	# A warm, folded butter roll, three berries and a sprig of mint.
	for i in range(-4,5):
		var k := absf(i/4.)
		var at := plate + X*.024*i + U*(.086-k*.011) - Z*(.052-.074*k*k)
		var size := Vector3(.037,.051,.051)*(1.-k*k*.53)
		sphere(at,size,CHERRY if i%2==0 else TEA,8)
		sphere(at+U*.012,size*.913,Color("f6b34c") if i%2==0 else Color("e79631"),8)
	for i in 3:
		var at := plate+U*.057+Z*(.057 if i<2 else .083)+X*(i-1)*.043
		sphere(at,Vector3(.027,.029,.027),BERRY if i!=1 else Color("454773"),8)
		if i!=1: sphere(at+U*.027,Vector3(.018,.006,.014),LEAVES[2],6)
