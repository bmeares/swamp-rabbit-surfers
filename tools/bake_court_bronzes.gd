extends "res://../tools/bake_meeting_places.gd"
## Two small static bronzes on Court Square. Body and coat use the same swept
## sections as our residents. The cast, its base and lettering share a draw.
## References: Greenville Public Art, Statues (a7d64b2605374b3c9cb292a5c0a901f0),
## the McBee plaque, paving and cafe in the B04/B05 street photographs.
## godot --headless --path game -s ../tools/bake_court_bronzes.gd -- --write
const Workshop = preload("res://sunday/workshop.gd")
const CAST := Color("946f53")
const WORN := Color("ad8353")
const HAIR := Color("654532")
const AGED := Color("5a6655")
const FROCK := Color("4c4638")
const FOLD := Color("65513d")
const TROUSER := Color("655643")
const OXIDE := Color("53685b")
const BRASS_EDGE := Color("c79855")
const COAL := Color("312d29")
const GRANITE := Color("433837")
const LIMESTONE := Color("b19b85")
const STONE_TOP := Color("d9c4a8")
const DARK_STONE := Color("81705d")
const COAT := Color("534338")
const FACE_FRONT := Vector3.FORWARD
var sculpt := Workshop.new()
var ball_mesh := SphereMesh.new()

func _initialize():
	ball_mesh.height = 2.
	ball_mesh.radius = 1.
	ball_mesh.rings = 5
	ball_mesh.radial_segments = 11
	material.shader = load(DEST+"bronze.gdshader")
	for item in ["poinsett","mcbee"]:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		call(item)
		surface.index()
		var mesh := surface.commit()
		mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		print("BRONZE ",item," faces=",tris," ",mesh.get_aabb())
		valid = valid and tris>3000 and tris<18500
		if "--write" in OS.get_cmdline_user_args():
			valid = (ResourceSaver.save(mesh,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	sculpt.free()
	quit(0 if valid else 1)

func _piece(mesh: Mesh, colour: Color, at := Vector3.ZERO, basis := Basis.IDENTITY):
	var a := mesh.surface_get_arrays(0)
	var norm := basis.inverse().transposed()
	tone(colour,1.,.83)
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in a[Mesh.ARRAY_INDEX]:
		vertex(at+basis*points[i],norm*normals[i])

func egg(p: Vector3, radii: Vector3, colour: Color, rot := Basis.IDENTITY):
	_piece(ball_mesh,colour,p,rot.scaled_local(radii))

func skin(rings: Array, colour: Color, n := 16):
	var body = sculpt.sew(rings,colour,n)
	_piece(body.mesh,colour)
	body.free()

func sweep(points: Array, radii: Array, colour: Color, depth := 1., steps := 2, n := 8):
	var filament = sculpt.sweep(points,radii,colour,depth,steps,n)
	_piece(filament.mesh,colour)
	filament.free()

# Raised cast letters, in units of one tenth of the cap height. Shape
# boundaries are independent of text shaping, hinting and the host fonts.
const CAPS := {
	"P":[[0,0,0,10,5,10,7,8.5,7,6.5,5,5,0,5]],
	"O":[[2,0,0,2,0,8,2,10,5,10,7,8,7,2,5,0,2,0]],
	"I":[[1,10,6,10],[3.5,10,3.5,0],[1,0,6,0]],
	"N":[[0,0,0,10,7,0,7,10]],
	"S":[[7,9,5.5,10,1.5,10,0,8.4,0,6.6,7,3.4,7,1.6,5.5,0,1.5,0,0,1]],
	"E":[[7,10,0,10,0,0,7,0],[0,5,6,5]],
	"T":[[0,10,7,10],[3.5,10,3.5,0]],
	"M":[[0,0,0,10,3.5,4,7,10,7,0]],
	"c":[[6,5.5,5,6.5,2,6.5,1,5,1,1.5,2,0,5,0,6,1]],
	"B":[[0,0,0,10,5,10,6.5,9,6.5,6,5.25,5,0,5],[5.25,5,7,4,7,1,5.75,0,0,0]],
}

func type_on_plate(line: String, at: Vector3, w: float, h: float):
	var pitch := w/line.length()
	tone(Color("eaca8a"),0.,.89)
	for i in line.length():
		var base := at+X*pitch*((line.length()-1.)*.5-i)-U*h*.5
		for segment: Array in CAPS[line[i]]:
			var prev := Vector3.ZERO
			for j in range(0,segment.size(),2):
				var pt: Vector3 = base+X*pitch*(3.5-segment[j])*.094+U*h*segment[j+1]*.1
				if j>0:
					var d := prev.direction_to(pt)
					var a := prev-d*h*.044
					var b := pt+d*h*.044
					var r := d.cross(Z)*h*.061
					quad(a-r,a+r,b+r,b-r,FACE_FRONT)
				prev = pt

func plaque(at: Vector3, w: float, h: float, title: String):
	plank(at,Vector3(w+.04,h+.043,.036),BRASS_EDGE)
	plank(at-Z*.022,Vector3(w,h,.019),COAL)
	type_on_plate(title,at-Z*.034,w*.82,h*.46)
	for s in [-1.,1.]:
		for j in [-1.,1.]:
			disk(at+Vector3(s*(w*.5-.033),j*(h*.5-.028),-.034),.012,WORN,6,FACE_FRONT)

func poinsett():
	# There is space on the polished stone to sit next to the sculpture.
	plank(Vector3(0.,.029,.02),Vector3(2.896,.092,1.923),LIMESTONE)
	for i in 13:
		plank(Vector3((i-6)*.222,.078,.02),Vector3(.216,.016,1.89),[Color("a85f47"),Color("995343"),Color("965749")][i%3])
	plank(U*.146+Z*.131,Vector3(2.579,.19,.755),COAL)
	plank(U*.346+Z*.131,Vector3(2.721,.377,.791),GRANITE)
	plank(U*.554+Z*.131,Vector3(2.744,.066,.804),Color("60514b"))
	plank(U*.596+Z*.131,Vector3(2.71,.025,.771),GRANITE)
	plaque(Vector3(-.727,.353,-.276),1.024,.249,"POINSETT")
	# A travelling cloak drapes over the left end.
	for i in 7:
		var x := .71+.066*i
		sweep([Vector3(x,.662,.16),Vector3(x+.041,.692,-.158),Vector3(x+.074,.611,-.316),
			Vector3(x+.101,.38,-.348),Vector3(x+.141,.275+.053*cos(i*2.16),-.41)],
			[.083,.076,.073,.054,.015],[FOLD,FROCK,AGED][i%3],1.,2,7)
	xf = Transform3D(Basis(U,-.094),Vector3(.354,.609,.123))
	portrait(false)

func mcbee():
	# Recessed brick field in an octagonal granite curb. A deep footing keeps
	# the east side of the plinth grounded on the falling grade.
	xf = Transform3D(Basis(U,PI/8.),Vector3.ZERO)
	for tier in 2:
		var h := .193+tier*.185
		var r := 1.719-.338*tier
		taper(U*(-.54 if tier==0 else .181),U*(h-.029),r,r,8,LIMESTONE)
		taper(U*(h-.029),U*h,r,r-.022,8,STONE_TOP)
		disk(U*h,r-.022,STONE_TOP,8)
		disk(U*(h+.004),r-.188,Color("9f6550"),8)
		for i in 8:
			var a := X.rotated(U,i*PI/4.)
			plank(a*(r-.106)+U*(h+.002),Vector3(.168,.005,.012),DARK_STONE,Basis(U,i*PI/4.))
	xf = Transform3D.IDENTITY
	plank(Vector3(.0,.437,.162),Vector3(.88,.125,.71),COAL)
	plank(Vector3(.0,.663,.162),Vector3(.838,.376,.672),GRANITE)
	plank(Vector3(.0,.878,.162),Vector3(.879,.087,.702),Color("554841"))
	xf = Transform3D(Basis(U,-PI*.5),Vector3(.427,.676,.16))
	plaque(Vector3.ZERO,.517,.206,"McBEE")
	xf = Transform3D(Basis(U,.136),Vector3(.003,.909,.146))
	portrait(true)

func portrait(crossed: bool):
	# Coat tails, rounded shoulder and turned collar. Local origin is the seat.
	skin([[-.012,.188,.142,.047],[.032,.289,.197,.058],[.133,.284,.195,.051],
		[.268,.262,.18,.038],[.493,.292,.188,.018],[.582,.321,.159,.027],
		[.636,.258,.143,.032],[.677,.166,.119,.01],[.674,.098,.086,-.014]],FROCK,20)
	for side: float in [-1.,1.]:
		sweep([Vector3(side*.185,.217,.02),Vector3(side*.27,.12,-.06),Vector3(side*.295,.06,-.195),
			Vector3(side*.296,-.153,-.273),Vector3(side*.268,-.296,-.263)],
			[.099,.093,.072,.044,.019],COAT,1.6)
		var k := Vector3(side*.164,.098,-.411+.053*side)
		var foot := Vector3(side*.179,-.431,-.486+.052*side)
		if crossed:
			k = Vector3(-.123*side,.126+.079*side,-.383-.052*side)
			foot = Vector3(-.191*side,-.36+.082*side,-.55-.099*side)
		var hip := Vector3(.144*side,.093,-.038)
		sweep([hip,hip.lerp(k,.53)+U*.033,k,k.lerp(foot,.28),foot],
			[.118,.133,.109,.091,.068],TROUSER,.987,3,12)
		var shoe := Basis(U,side*(.175 if not crossed else -.233))*Basis(X,-.05 if side<0 or not crossed else -.44)
		egg(foot+shoe*Vector3(0,-.039,-.066),Vector3(.081,.069,.151),HAIR,shoe)
		egg(foot+shoe*Vector3(0,-.079,-.07),Vector3(.083,.026,.158),COAL,shoe)
		egg(foot+shoe*Vector3(0.,-.013,-.147),Vector3(.069,.032,.071),FOLD,shoe)
		# Raised lapel, cuffs and the fold of each sleeve over the elbow.
		sweep([Vector3(side*.107,.63,-.085),Vector3(side*.171,.533,-.123),Vector3(side*.129,.473,-.162),
			Vector3(side*.03,.298,-.166)],[.024,.062,.043,.012],FOLD,.35)
		var elbow := Vector3(.312*side,.285,-.071)
		var wrist := Vector3(.171*side,.243,-.358) if not crossed else Vector3(-.029*side,.347+.038*side,-.341)
		var arm := Vector3(side*.247,.545,.022)
		sweep([arm,arm.lerp(elbow,.22)+X*.024*side,elbow,elbow.lerp(wrist,.5),wrist],
			[.099,.113,.095,.089,.071],FROCK,1.,3,11)
		var tangent := elbow.direction_to(wrist)
		taper(wrist-tangent*.028,wrist+tangent*.014,.082,.075,11,OXIDE)
		taper(wrist+tangent*.014,wrist+tangent*.04,.067,.061,11,WORN)
		egg(wrist+tangent*.082,Vector3(.062,.05,.086),CAST,Basis(Quaternion(Z,tangent)))
		egg(wrist+tangent*.084+U*.04-X*(side*.034),Vector3(.036,.025,.047),WORN)
	# Waistcoat, cravat, buttons.
	egg(Vector3(0,.49,-.151),Vector3(.09,.143,.037),AGED)
	egg(Vector3(0,.564,-.172),Vector3(.092,.092,.041),WORN)
	for j in 3:
		egg(Vector3(.006,.398-j*.073,-.163),Vector3.ONE*.016,BRASS_EDGE)
	if not crossed:
		var scroll := Basis(X,.32)*Basis(Z,-.044)
		plank(Vector3(.0,.247,-.423),Vector3(.303,.027,.21),WORN,scroll)
		for s in [-1.,1.]:
			var pt := Vector3(s*.148,.247,-.423)
			taper(pt-scroll.z*.111,pt+scroll.z*.111,.021,.021,9,BRASS_EDGE)
	xf *= Transform3D(Basis(U,-.21 if crossed else .232),Vector3(0.,.922,-.024))
	face(crossed)

func face(high: bool):
	skin([[-.317,.027,.028,-.067],[-.301,.116,.132,-.056],[-.252,.207,.197,-.034],
		[-.173,.275,.232,-.02],[-.085,.299,.252,-.013],[.032,.303,.265,0.],
		[.176,.274,.252,.023],[.258,.191,.213,.028],[.299,.026,.036,.039]],CAST,22)
	egg(Vector3(0,.109,.082),Vector3(.319,.253,.266),HAIR)
	egg(Vector3(.039,.215,-.032),Vector3(.269,.16,.245),HAIR)
	if not high:
		# A low tied tail beneath the swept sides.
		egg(Vector3(0.,-.023,.275),Vector3(.154,.163,.132),COAT)
		egg(Vector3(0.,-.144,.302),Vector3(.089,.104,.094),HAIR)
		egg(Vector3(0.,-.106,.306),Vector3(.116,.052,.112),OXIDE)
	for s: float in [-1.,1.]:
		egg(Vector3(.292*s,-.08,.022),Vector3(.047,.072,.056),WORN)
		egg(Vector3(.119*s,-.064,-.248),Vector3(.026,.044,.017),COAL)
		egg(Vector3(.126*s,-.052,-.261),Vector3.ONE*.008,BRASS_EDGE)
		sweep([Vector3(.068*s,.004,-.259),Vector3(.12*s,.018,-.247),Vector3(.176*s,.014,-.216)],
			[.009,.016,.004],HAIR)
		for i in 3:
			var y := i*.09
			sweep([Vector3(.161*s,.171+y*.57,-.189),Vector3(.27*s,.068+y,-.122),Vector3(.316*s,.028+y,-.023),
				Vector3(.309*s,.003+y,.143),Vector3(.24*s,-.108+y,.232)],
				[.016,.036,.054,.065,.02],FOLD if i==1 else HAIR,1.,2,8)
		sweep([Vector3(.247*s,.127,-.12),Vector3(.275*s,.023,-.103),Vector3(.29*s,-.105,-.07)],[.06,.035,.018],HAIR)
	egg(Vector3(0.,-.104,-.258),Vector3(.038,.029,.028),WORN)
	sweep([Vector3(-.065,-.151,-.254),Vector3(0,-.172,-.251),Vector3(.065,-.151,-.254)],[.004,.009,.004],COAL)
	for i in 6:
		var x := (i-2.5)*.073
		var y := (.406 if high else .357)-absf(x)*.387
		if high:
			sweep([Vector3(x,.199-absf(x)*.218,-.177), Vector3(x-.08,y-.08,-.17),
				Vector3(x+.015,y,-.063),Vector3(x+.079,y-.074,.139),Vector3(x+.096,.196,.205)],
				[.018,.076,.059,.055,.011],HAIR if i%3 else FOLD,.91,3)
		else:
			sweep([Vector3(x*.45+.073,.207,-.18),Vector3(x,.168-absf(x)*.4,-.181),
				Vector3(x-.092,y-.107,-.116),Vector3(x-.105,y-.067,.117)],
				[.041,.074,.077,.034],HAIR if i%2 else FOLD,.83,2)
