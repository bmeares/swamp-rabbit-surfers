extends "res://../tools/bake_meeting_places.gd"
## East Court terrace. Refs-downtown/B04-B05, plus the city art walk.
## Opaque meshes, shared between the differently seated groups.
## godot --headless --path game -s ../tools/bake_court_cafe.gd -- --write
const CAST := Color("303131")
const EDGE := Color("52473b")
const OLIVE := Color("55664b")
const MERLOT := Color("882c28")
const PIMENTO := Color("c44535")
const POT := Color("945437")

func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	for item in ["market_shade","charcoal_shade","terrace_table","court_urn","court_iron","lunch_sign"]:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		rng.seed = 614
		call(item)
		surface.index()
		var mesh := surface.commit()
		mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		print("TERRACE ",item," faces=",tris," ",mesh.get_aabb())
		valid = valid and tris>0 and tris<4120
		if "--write" in OS.get_cmdline_user_args():
			valid = (ResourceSaver.save(mesh,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

func market_shade(): parasol(PIMENTO,MERLOT,Color("fbdc9b"))
func charcoal_shade(): parasol(Color("3a4641"),Color("303632"),Color("c9b784"))

func parasol(canvas: Color, seam: Color, braid: Color):
	rise(Vector3.ZERO,[[-.1,.2,CAST],[.065,.199,CAST],[.132,.073,EDGE],[.19,.042,CAST],
		[2.12,.036,CEDAR],[2.153,.061,BRASS],[2.241,.062,CAST],[2.278,.034,BRASS],
		[2.94,.034,CHERRY],[2.988,.082,BRASS],[3.07,.028,COPPER]],9)
	# Woven canvas hangs at the middle of each section. The brass ferrules,
	# eight thin beech stretchers and second vented crown cast separate shadows.
	for i in 8:
		var a := X.rotated(U,(i-.5)*PI/4)
		var b := X.rotated(U,(i+.5)*PI/4)
		var high := a*1.923 + U*2.341
		var low := b*1.923 + U*2.341
		var cloth := canvas.lightened(.041*(i%2))
		for j in 4:
			var u := j*.25
			var v := u+.25
			var pa := high.lerp(low,u)-U*sin(PI*u)*.067
			var pb := high.lerp(low,v)-U*sin(PI*v)*.067
			var first := a.lerp(b,u)
			var last := a.lerp(b,v)
			var crown_a := first*.235+U*2.814
			var crown_b := last*.235+U*2.814
			var n := (a+b)*.118+U
			tone(cloth)
			quad(crown_a,crown_b,pb,pa,n)
			tone(seam)
			quad(pa,pb,pb-U*.129,pa-U*.129,a+b)
			tone(braid)
			quad(pa-U*.129,pb-U*.129,pb-U*.154,pa-U*.154,a+b)
		tone(cloth)
		quad(a*.027+U*2.993,b*.027+U*2.993,b*.45+U*2.813,a*.45+U*2.813,(a+b)*.183+U)
		tone(seam)
		quad(a*.45+U*2.813,b*.45+U*2.813,b*.45+U*2.789,a*.45+U*2.789,a+b)
		pipe(U*2.78,high-U*.018,.017,ASPEN,5)
		pipe(U*2.185,a*.667+U*2.65,.018,ASPEN,5)
		sphere(high-U*.035,Vector3(.032,.043,.032),BRASS,5)
	taper(U*2.714,U*2.875,.098,.097,8,BRONZE_PEG)
	disk(U*2.759,.253,MERLOT,12,Vector3.DOWN)

const BRONZE_PEG := Color("98672d")
func cafe_chair():
	# Dished seat and curved back. Local -Z points in to the table.
	taper(U*.465,U*.513,.249,.258,16,CAST)
	disk(U*.516,.254,EDGE)
	for i in 9:
		var x := (i-4)*.051
		plank(U*.52+X*x,Vector3(.04,.014,sqrt(.241*.241-x*x)*2),CAST)
	for side in [-1.,1.]:
		for along in [-1.,1.]:
			var a := Vector3(.221*side,-.116,along*.188)
			var b := Vector3(.148*side,.481,along*.145)
			pipe(a,b,.019,CAST)
			pipe(a.lerp(b,.52),U*.249,.011,EDGE,5)
		var arm := Vector3(.26*side,.741,.125)
		pipe(Vector3(.213*side,.472,-.091),arm-Z*.247,.017,EDGE)
		pipe(arm-Z*.247,arm,.022,CAST)
	var last: Vector3
	for i in 9:
		var a := float(i-4)*.277
		var end := Vector3(sin(a)*.288,.988+.061*cos(a),.093+cos(a)*.21)
		var start := Vector3(sin(a)*.217,.496,.041+cos(a)*.159)
		pipe(start,end,.023 if i in [0,8] else .011,CAST,5)
		if i:
			pipe(last,end,.022,CAST)
			pipe(last-U*.061,end-U*.061,.01,EDGE,5)
		last=end

func terrace_table():
	rise(Vector3.ZERO,[[-.103,.224,CAST],[.057,.243,CAST],[.103,.108,EDGE],[.189,.066,CAST],[.606,.052,CAST],
		[.704,.12,EDGE],[.73,.142,CAST]],10)
	taper(U*.714,U*.762,.452,.466,25,CAST)
	disk(U*.762,.466,EDGE,25)
	for i in 13:
		var x := (i-6)*.066
		plank(U*.768+X*x,Vector3(.058,.015,2*sqrt(.443*.443-x*x)),CAST)
	var original := xf
	for s: float in [-1.,1.]:
		xf = original*Transform3D(Basis(U,(.013 if s>0. else PI-.124)),Z*.89*s+X*.072*s)
		cafe_chair()
		xf = original*Transform3D(Basis(U,PI if s<0 else 0.),Vector3(.127*s,.779,.235*s))
		taper(Vector3.ZERO,U*.011,.114,.107,12,CREAM)
		disk(U*.011,.109,CREAM,12)
		taper(U*.01,U*.147,.059,.075,11,RED if s>0. else IVY)
		taper(U*.147,U*.154,.077,.077,11,BISQUE_CUP)
		disk(U*.152,.074,CEDAR,11)
		var last := X*.067+U*.132
		for i in range(1,6):
			var a := i*PI/5
			var now := Vector3(.064+sin(a)*.055,.087+.047*cos(a),0.)
			pipe(last,now,.011,RED if s>0. else IVY,5)
			last = now
	xf = original
	# A small pot of flowers on the two-top.
	var base := U*.779-X*.217
	taper(base,base+U*.137,.064,.088,7,POT)
	taper(base+U*.122,base+U*.143,.096,.096,7,ASPEN)
	sphere(base+U*.166,Vector3(.133,.09,.123),OLIVE)
	for j in 3:
		var leaf := X.rotated(U,j*2.1)
		sphere(base+U*(.231+.014*j)+leaf*.074,Vector3(.053,.042,.051),[SUN,RED,CREAM][j],6)

const BISQUE_CUP := Color("ffe7bd")
func court_urn():
	rise(Vector3.ZERO,[[-.2,.224,DARK_POT],[.089,.278,POT],[.114,.249,ASPEN],[.154,.212,DARK_POT],
		[.214,.237,POT],[.286,.292,POT],[.51,.362,Color("b26f4d")],[.571,.371,POT],
		[.585,.397,ASPEN],[.637,.396,POT],[.656,.342,ASPEN],[.626,.321,DARK_POT]],14)
	spray(U*.689,.329,.35,1)
	for j in 7:
		var d := X.rotated(U,j*TAU/7.)
		var top := U*(.944+.192*sin(2.37*j))+d*.19
		pipe(U*.62+d*.132,top,.014,OLIVE,4)
		petunia(top,.116,(d+U*.56).normalized(),[PETALS[3],Color("eb4531"),SUN][j%3])

const DARK_POT := Color("754532")
func court_iron():
	# Two-metre bay. Cast rosettes below the polished top rail.
	for h in [.132,.772,.917]:
		plank(U*h,Vector3(2.015,.041,.05),CAST)
	for i in 12:
		pipe(X*(i/6.-1.)+U*.117,X*(i/6.-1.)+U*.89,.014,CAST,5)
		disk(X*(i/6.-.918)+U*.846,.045,EDGE,7,Z)
	taper(-X-U*.188,-X+U*.979,.032,.038,7,CAST)
	sphere(-X+U*.986,Vector3.ONE*.056,BRASS_EDGE_COURT)

const BRASS_EDGE_COURT := Color("b89457")
func lunch_sign():
	for s: float in [-1.,1.]:
		var rot := Basis(X,-s*.222)
		var at := U*.602+Z*(s*.139)
		plank(at,Vector3(.793,1.062,.049),CEDAR,rot)
		plank(at+rot.z*.031*s,Vector3(.708,.932,.031),IVY,rot)
		for x in [-.418,.418]:
			plank(at+X*x-U*.055,Vector3(.064,1.437,.083),CHERRY,rot)
	pipe(U*1.241-X*.473,U*1.241+X*.473,.036,BRASS,9)
	for x in [-.409,.409]:
		pipe(U*.28+X*x-Z*.218,U*.28+X*x+Z*.218,.018,BRASS)
	for h in [.38,.558,.782]:
		plank(Vector3(0,h,.195-(h-.602)*.226),Vector3(.34,.017,.015),BISQUE_CUP,Basis(X,-.222))
