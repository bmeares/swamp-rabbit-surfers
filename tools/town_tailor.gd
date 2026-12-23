extends RefCounted
## Cut the city's interchangeable garments directly in bind space. This tool
## is offline only. A loaded resident still takes one skinned surface.
const Face = preload("res://sunday/face.gd")
const Skirt = preload("res://../tools/skirt.gd")
const FIXED = 0
const CLOTH = 1
const SKIN = 2
const HAIR = 3
const ACCENT = 4
const CANVAS = "fff0cf"
const LEATHER = "874737"
const INK = "34262d"
const BRASS = "ffc16a"
const DENIM = "354d65"
const PINE = "246450"
const WHITE = "ffffff"
const RABBIT = "ffc875"

var far: bool
var kid: bool
var f: float
var face_at: Vector3
var head_size: float
var xyz := {}
var index := {}
var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var b := PackedInt32Array()
var w := PackedFloat32Array()
var tri := PackedInt32Array()

var ink: Color
var dye: int
var anchor: int
var partner := 0
var blend_center := 0.
var blend_extent := 0.
var hanging := false    # set while a skirt is cut: the hips and both thighs carry it
var shade := 1.

func _init(skin: Skin, distant: bool):
	far = distant
	for i in skin.get_bind_count():
		var name := String(skin.get_bind_name(i))
		index[name] = i
		xyz[name] = skin.get_bind_pose(i).inverse().origin
	f = xyz.head.y / 1.55
	kid = f < .8
	for key in xyz: xyz[key] /= f
	head_size = .93 if kid else .78
	face_at = xyz.head + Vector3(0,.152 if not kid else .175,-.011)

func finish() -> Array:
	var item := [[v.size(),tri.size(),v,n,c,uv,b,w,tri]]
	v = PackedVector3Array()
	n = PackedVector3Array()
	c = PackedColorArray()
	uv = PackedVector2Array()
	b = PackedInt32Array()
	w = PackedFloat32Array()
	tri = PackedInt32Array()
	return item

func attach(bone: String, lower := "", center := 0., radius := .0):
	anchor = index[bone]
	partner = index.get(lower,0)
	blend_center = center
	blend_extent = radius
	hanging = false
	shade = 1.

func paint(color: String, channel := FIXED):
	ink = Color(color).srgb_to_linear()
	dye = channel

func point(p: Vector3, normal: Vector3):
	v.append(p*f)
	n.append(normal)
	c.append(ink)
	uv.append(Vector2(dye/8.,(.922+.078*normal.y)*shade))
	if hanging:
		var share := Skirt.hold(p-xyz.hips)
		b.append_array([anchor,index["thigh.L"],index["thigh.R"],0])
		w.append_array([share.x,share.y,share.z,0.])
		return
	var u := 0. if blend_extent==0. else 1.-smoothstep(blend_center-blend_extent,blend_center+blend_extent,p.y)
	b.append_array([anchor,partner,0,0])
	w.append_array([1.-u,u,0.,0.])

func band(start: int, sides: int):
	for i in sides:
		var a := start+i
		var d := start+(i+1)%sides
		tri.append_array([a,a+sides,d,d,a+sides,d+sides])

# Smooth profile around a vertical axis. Rows go from hem to collar.
func loft(p: Vector3, rows: Array, sides := 12):
	if far: sides = maxi(6, sides/2)
	for j in rows.size():
		var row: Array = rows[j]
		var lo: Array = rows[maxi(0,j-1)]
		var hi: Array = rows[mini(rows.size()-1,j+1)]
		var slope := Vector2(hi[1]-lo[1],hi[2]-lo[2])/maxf(.001,hi[0]-lo[0])
		for i in sides:
			var a := TAU*i/sides
			var x := sin(a)
			var z := cos(a)
			var ratio := float(row[1])/maxf(.001,row[2])
			point(p+Vector3(x*row[1],row[0],z*row[2]+(row[3] if row.size()>3 else 0.)),
				Vector3(x,-slope.x*x*x-slope.y*z*z*ratio,z*ratio).normalized())
		if j>0: band(v.size()-2*sides,sides)

func oval(p: Vector3, r: Vector3, sides := 9, rings := 5, rotation := Basis.IDENTITY):
	if far:
		sides = maxi(5,sides/2)
		rings = maxi(3,rings/2)
	for j in rings+1:
		var a := PI*(float(j)/rings-.5)
		var radius := maxf(cos(a),.004)
		for i in sides:
			var theta := TAU*i/sides
			var d := Vector3(sin(theta)*radius,sin(a),cos(theta)*radius)
			point(p+rotation*(d*r),rotation*(d/r).normalized())
		if j>0: band(v.size()-2*sides,sides)

# Parallel-transported rings also work for arched straps and curling locks.
func sweep(path: Array, radii: Array, sides := 8, depth := 1.):
	if far: sides = maxi(4,sides/2)
	var across := Vector3.ZERO
	for j in path.size():
		var axis: Vector3 = (path[mini(j+1,path.size()-1)]-path[maxi(j-1,0)]).normalized()
		if j==0:
			across = axis.cross(Vector3.BACK if absf(axis.z)<.9 else Vector3.UP).normalized()
		else:
			across = across.slide(axis).normalized()
		var front := across.cross(axis)
		var k := maxi(j-1,0)
		var l := mini(j+1,path.size()-1)
		var slope: float = (radii[l]-radii[k])/maxf(.0001,path[k].distance_to(path[l]))
		for i in sides:
			var angle := TAU*i/sides
			var normal := across*sin(angle)+front*cos(angle)/depth-axis*slope
			point(path[j]+(across*sin(angle)+front*cos(angle)*depth)*radii[j],normal.normalized())
		if j>0: band(v.size()-2*sides,sides)

func cord(path: Array, radius: float, sides := 6):
	var radii := []
	radii.resize(path.size())
	radii.fill(radius)
	sweep(path,radii,sides)

func body():
	attach("neck")
	paint(WHITE,SKIN)
	oval(xyz.neck,Vector3(.097,.125,.097))
	for s in [-1.,1.]:
		var hand := "hand.L" if s>0 else "hand.R"
		attach(hand)
		var at: Vector3 = xyz[hand]+Vector3(0,-.036,-.007)
		oval(at,Vector3(.068,.094,.075),10,6)
		if not far: oval(at+Vector3(-s*.047,.004,-.053),Vector3(.035,.055,.038),7,4)
		attach("head")
		oval(face_at+Vector3(s*.35,-.067,0)*head_size,Vector3(.061,.084,.052)*head_size)
		if not far:
			paint("ffb69e",SKIN)
			oval(face_at+Vector3(s*.37,-.069,-.037)*head_size,Vector3(.024,.041,.017)*head_size,7,4)
			paint(WHITE,SKIN)

func face(style: String):
	attach("head")
	var root := Node3D.new()
	var look := {"face":style, "hair":"", "outfit_style":""}
	var model := Face.add_to(root,look,true,false,10 if far else 24)
	var a := model.mesh.surface_get_arrays(0)
	var rot := Basis(Vector3.UP,PI)
	paint(WHITE,SKIN)
	for i in a[0].size():
		var loc: Vector3 = a[0][i]-Face.CENTER
		point(face_at+rot*loc*head_size,rot*a[Mesh.ARRAY_NORMAL][i])
		c[-1] = Color(1.,1.,1.,a[Mesh.ARRAY_COLOR][i].a)
		uv[-1] = a[Mesh.ARRAY_TEX_UV][i]
	tri.append_array(a[Mesh.ARRAY_INDEX])
	root.free()
	if far: return
	if style=="glasses": glasses(false)
	if style=="stubble":
		paint("d4c5c3",HAIR)
		for j in 9:
			var x := float(j-4)*.031
			oval(face_at+Vector3(x,-.261+1.5*x*x,-.243-.3*x*x)*head_size,Vector3.ONE*.0055,5,3)

func glasses(shades: bool):
	paint(INK)
	var at := face_at
	var h := head_size
	for s in [-1.,1.]:
		var path := []
		for i in 19:
			var a := TAU*i/18.
			var x: float = .142+.108*sin(a)
			path.append(at+Vector3(s*x,-.038+.094*cos(a),-.352+.95*x*x)*h)
		cord(path,.010*h,5)
		cord([at+Vector3(.248*s,-.025,-.29)*h,at+Vector3(.356*s,-.021,-.122)*h,
			at+Vector3(.367*s,-.008,.012)*h],.009*h)
		if shades:
			paint("35516a")
			oval(at+Vector3(s*.142,-.038,-.33)*h,Vector3(.12,.094,.013)*h,12,5,Basis(Vector3.UP,-s*.275))
			paint(INK)
	cord([at+Vector3(-.042,-.029,-.35)*h,at+Vector3(0,-.021,-.36)*h,
		at+Vector3(.042,-.029,-.35)*h],.011*h)

func lock(path: Array, radii: Array, highlight := false, sides := 9):
	var curve := []
	var width := []
	for i in path.size():
		curve.append(face_at+path[i]*head_size)
		width.append(radii[i]*head_size)
	paint(WHITE if highlight else "ede3de",HAIR)
	sweep(curve,width,sides,.84)

func hair(style: String):
	attach("head")
	var p := face_at
	var h := head_size
	var long_hair := style in ["bob","long","mane","wavy"]
	var curl := style in ["afro","curls"]
	var close := style in ["lowbun","cap"]
	if style=="bald":
		for s in [-1.,1.]:
			paint("e4ded4",HAIR)
			oval(p+Vector3(.315*s,.032,.068)*h,Vector3(.056,.119,.127)*h)
		return

	# Scalp with a raised asymmetric hairline and a fitted edge at the nape.
	var rows := 4 if far else 8
	var sides := 12 if far else 26
	var volume := .94 if close else (1.09 if long_hair or curl else 1.)
	for j in rows+1:
		paint("c1b8b0" if j==0 else ("ece0d8" if j<=2 else WHITE),HAIR)
		for i in sides:
			var theta := TAU*i/sides
			var fringe := smoothstep(.29,.81,-cos(theta))
			var hem := lerpf(-.48 if long_hair else -.31,.51+.13*sin(theta),fringe)
			var latitude := lerpf(hem,1.569,maxf(0.,float(j-1)/(rows-1)))
			var dir := Vector3(sin(theta)*cos(latitude),sin(latitude),cos(theta)*cos(latitude))
			var radial := Vector3(.402,.406,.372)*volume
			if j==0: radial *= .84
			point(p+dir*radial*h,(dir if j!=0 else Vector3.DOWN))
		if j>0: band(v.size()-2*sides,sides)

	if curl:
		var afro := style=="afro"
		var count := 7 if far else 12
		for i in count:
			var a := TAU*i/count
			var k := .135+sin(5*a+.3)*.012+(.052 if afro else 0.)
			var y := .095+.172*smoothstep(.27,.86,-cos(a))
			paint(WHITE if i%3==0 else "e9dfdb",HAIR)
			oval(p+Vector3(sin(a)*.331,y,cos(a)*.305)*h,Vector3(k,k*1.09,k)*h,8,5)
		paint(WHITE,HAIR)
		oval(p+Vector3.UP*.307*h,Vector3(.39,.209 if afro else .155,.344)*h,11,6)
		return
	if long_hair:
		var end := -.296 if style=="bob" else (-.50 if style=="wavy" else -.594)
		paint("cbc0b9",HAIR)
		loft(p,[[end*h,.21*h,.076*h,.19*h],[(end+.064)*h,.36*h,.134*h,.173*h],
			[-.087*h,.423*h,.17*h,.166*h],[.165*h,.365*h,.16*h,.139*h],[.27*h,.16*h,.093*h,.154*h]],16)
		for s in [-1.,1.]:
			var kick := .46 if style=="bob" else (.29 if style=="long" else .474)
			lock([Vector3(.205*s,.26,.035),Vector3(.312*s,.165,-.036),
				Vector3(.367*s,-.06,-.073),Vector3(.356*s,end*.73,-.09),
				Vector3(kick*s,end,-.12)],[.056,.094,.101,.102,.019])
			if not far:
				lock([Vector3(.30*s,.184,.156),Vector3(.361*s,-.046,.103),
					Vector3(.31*s,end*.7,.136),Vector3((kick-.05)*s,end-.034,.179)],
					[.05,.106,.121,.012],true,7)
	if style in ["lowbun","bun","ponytail"]:
		var height := -.069 if style=="lowbun" else .289
		paint("f5b553",ACCENT)
		oval(p+Vector3(0,height,.306)*h,Vector3(.156,.131,.094)*h)
		if style=="ponytail":
			lock([Vector3(0,.31,.327),Vector3(.024,.33,.479),Vector3(.056,.22,.525),
				Vector3(.075,-.086,.571),Vector3(.119,-.224,.618)],
				[.079,.114,.145,.11,.016],true,11)
		else:
			paint(WHITE,HAIR)
			oval(p+Vector3(0,height+.042,.392)*h,Vector3(.185,.165,.156)*h,12,7)
	if style=="cap":
		hat("cap")
	elif not close:
		var deep := style in ["swept","wavy","bob","long"]
		var fall := -.039 if deep else .10
		lock([Vector3(.188,.29,-.107),Vector3(.098,.31,-.218),Vector3(-.069,.251,-.292),
			Vector3(-.193,.186,-.275),Vector3(-.287,fall,-.203)],
			[.028,.081,.091,.070,.008],true,10)
		if not far:
			lock([Vector3(.086,.265,-.176),Vector3(.19,.251,-.218),
				Vector3(.275,.13,-.221),Vector3(.321,.044,-.16)],[.047,.071,.045,.009])
			if style=="swept" or style=="crop":
				lock([Vector3(.128,.249,.013),Vector3(.022,.378,-.038),
					Vector3(-.128,.401,-.109),Vector3(-.209,.413,-.057)],
					[.1,.087,.057,.005],true,8)

func hat(style: String):
	attach("head")
	var h := head_size
	var p := face_at
	var helmet := style=="helmet"
	var straw := style in ["garden","ranger","bucket"]
	var brim := .593 if style=="garden" else (.53 if straw else .423)
	var color: String = {"garden":"efbd67","ranger":"97704c","bucket":"c18c51","helmet":"465367",
		"headlamp":"492f36","bandana":"ac483b","visor":"f5ba52"}.get(style,"33596b")
	if style in ["bandana","headlamp","visor"]:
		paint(color,ACCENT)
		loft(p,[[.101*h,.406*h,.392*h],[.173*h,.411*h,.393*h],[.196*h,.397*h,.384*h]],18)
		if style=="headlamp":
			paint(INK)
			oval(p+Vector3(0,.157,-.384)*h,Vector3(.115,.082,.049)*h)
			paint("fff3aa")
			oval(p+Vector3(0,.16,-.423)*h,Vector3(.073,.058,.021)*h)
		if style!="visor": return
	else:
		paint(color,ACCENT)
		var top := .511 if helmet else (.537 if straw else .475)
		loft(p,[[.078*h,.375*h,.38*h],[.092*h,.446*h,.437*h],[.148*h,.45*h,.435*h],
			[.293*h,.436*h,.426*h],[(top-.054)*h,(.335 if straw else .286)*h,(.337 if straw else .282)*h],[top*h,.033*h,.033*h],[top*h,.001,.001]],20)
		paint("22384a" if helmet else ("77513a" if straw else "eab64c"))
		loft(p,[[.093*h,.454*h,.441*h],[.146*h,.453*h,.443*h]],20)
	if straw:
		paint(color)
		oval(p+Vector3.UP*.096*h,Vector3(brim,.036,brim)*h,20,4)
	elif not helmet:
		paint(color,ACCENT)
		oval(p+Vector3(0,.111,.374 if style=="backwards" else -.374)*h,Vector3(.352,.032,.239)*h,14,4)
		if style!="visor" and not far:
			paint(BRASS)
			oval(p+Vector3(0,.479,0)*h,Vector3(.038,.018,.038)*h)
	elif not far:
		paint("223446")
		for s in [-1.,1.]:
			oval(p+Vector3(.175*s,.409,-.163)*h,Vector3(.04,.021,.157)*h,9,4,Basis(Vector3.RIGHT,-.58)*Basis(Vector3.BACK,-s*.57))
			cord([p+Vector3(s*.376,.127,-.099)*h,p+Vector3(s*.348,-.136,-.056)*h,
				p+Vector3(s*.19,-.293,-.036)*h,p+Vector3(0,-.327,-.042)*h],.012*h)

func outfit(style: String):
	var coat := style in ["blazer","blazer_skirt","business","pantsuit","cardigan","vest_top","trolley"]
	var sport := style in ["runner","cycling","biketaxi"]
	var skirt := style in ["blazer_skirt","sundress"]
	var apron := style in ["barista","gardener"]
	var shorts := sport or (kid and style=="casual")
	var blouse := CANVAS if apron else ("fcd68e" if style=="vest_top" else "")
	var pants := "343447" if coat or sport else ("936849" if style=="gardener" else DENIM)
	var fabric: String = {"barista":"825238","biketaxi":"337c78","furman":"57417a",
		"gardener":"557049","trolley":"215842","uniform":"43675b"}.get(style,WHITE)
	var short_sleeve := style in ["casual","runner","cycling","biketaxi","uniform","barista","sundress"]
	var hip: Vector3 = xyz.hips
	var shoulder: Vector3 = xyz["upper_arm.L"]
	var collar: Vector3 = Vector3(0,shoulder.y,shoulder.z)
	for s in [-1.,1.]:
		var side := ".L" if s>0 else ".R"
		var shoulder_bone := "upper_arm"+side
		var sleeve_bone := "forearm"+side
		var upper: Vector3 = xyz[shoulder_bone]-Vector3(.046*s,.01,0)
		var elbow: Vector3 = xyz[sleeve_bone]
		var wrist: Vector3 = xyz["hand"+side]
		attach(shoulder_bone,sleeve_bone,elbow.y,.093)
		if short_sleeve:
			paint(WHITE,SKIN)
			sweep([upper.lerp(elbow,.4),elbow,wrist],[.074,.071,.052],10)
		var bottom := upper.lerp(elbow,.74) if short_sleeve else wrist
		var cuff := bottom.lerp(upper if short_sleeve else elbow,.16)
		var cuff_width := .093 if short_sleeve else .073
		if blouse.is_empty(): paint(fabric,CLOTH)
		else: paint(blouse)
		var line := [bottom,cuff]
		var width := [cuff_width*.87,cuff_width]
		if not short_sleeve:
			line.append(elbow)
			width.append(.091)
		line.append_array([upper.lerp(elbow,.37),upper,upper+Vector3.UP*.052,upper+Vector3.UP*.078])
		width.append_array([.094,.091,.066,.008])
		sweep(line,width,10,1.03)
		if not far:
			paint(CANVAS if sport or coat or short_sleeve else "ebbc83",ACCENT)
			sweep([bottom,cuff],[cuff_width+.002,cuff_width+.004],9)
			if style=="runner" or style=="cycling":
				paint(INK)
				cord([wrist,wrist.lerp(elbow,.18)],.063,8)
				paint("ffc75f")
				oval(wrist+Vector3(0,.033,-.056),Vector3(.034,.033,.015),7,4)
		leg(side,pants,shorts,fabric if skirt else "",sport,coat,apron)
	attach("hips")
	if skirt:
		var edge := [-.366,.312,.244]
		hanging = true
		paint(fabric,CLOTH)
		loft(hip,Skirt.rings([edge,[-.345,.323,.254],[-.16,.292,.214],
			[.035,.243,.179],[.115,.193,.137]],.12 if far else .05),16)
		if not far:
			paint(CANVAS,ACCENT)
			loft(hip,[[-.35,.326,.256],[-.329,.324,.255]],16)
			paint(fabric,CLOTH)
		shade = .75
		loft(hip,Skirt.lining(edge),16)
	else:
		paint(pants)
		oval(hip+Vector3.UP*.019, Vector3(.221,.156,.162),14,6)
	attach("spine","hips",hip.y+.164,.141)
	var large := style in ["hoodie","furman"]
	var tight := sport or style=="sundress"
	var hem := .222 if tight else (.261 if large else .245)
	var middle := .206 if tight else (.251 if large else .232)
	var depth := .155 if tight else (.198 if large else .184)
	var end := hip.y-collar.y+(.039 if tight else -.036)
	if apron: paint(blouse)
	else: paint(fabric,CLOTH)
	loft(collar,[[end,.143,.11,-collar.z],[end+.017,hem-.009,depth-.009,-collar.z],
		[end+.047,hem,depth,-collar.z],[-.274,middle,depth,-collar.z*.55],
		[-.134,.239,depth-.002,-collar.z*.24],[-.04,.244,.155],
		[.017,.22,.13],[.052,.162,.114],[.067,.074,.057]],16)
	if apron:
		paint(fabric,CLOTH)
		loft(collar,[[end-.113,.251,.19,-collar.z],[end-.092,.26,.2,-collar.z],
			[end+.034,.254,.2,-collar.z],[-.292,.241,.195,-collar.z*.55]],14)
		oval(collar+Vector3(0,-.215,-.156-collar.z*.52),Vector3(.169,.206,.045),12,6)
		for s in [-1.,1.]:
			cord([collar+Vector3(.112*s,-.156,-.173),collar+Vector3(.143*s,.035,-.108),
				collar+Vector3(.135*s,.066,.018),collar+Vector3(.135*s,.011,.144),
				collar+Vector3(.111*s,-.202,.185-collar.z*.47),hip+Vector3(.099*s,.154,.194)],.021)
		if not far:
			paint("edbd7e",ACCENT)
			oval(collar+Vector3(0,-.409,-.195-collar.z*.82),Vector3(.13,.083,.027))
			paint(BRASS)
			for s in [-1.,1.]:
				oval(collar+Vector3(s*.111,-.133,-.18),Vector3(.018,.019,.009),7,4)
	elif coat:
		paint(CANVAS if style!="business" else "4773bb")
		oval(collar+Vector3(0,-.106,-.145),Vector3(.123,.164,.055),13,6)
		for s in [-1.,1.]:
			paint(fabric,CLOTH)
			oval(collar+Vector3(s*.098,-.127,-.174),Vector3(.045,.174,.025),9,5,Basis(Vector3.BACK,-s*.46))
			if not far:
				paint("f7c681",ACCENT)
				oval(collar+Vector3(s*.138,-.09,-.189),Vector3(.014,.014,.009),7,4)
		if not far:
			paint(BRASS)
			for i in 3: oval(collar+Vector3(0,-.27-i*.071,-depth-collar.z*(.55+.19*i)),Vector3(.013,.013,.011),7,4)
	elif sport:
		paint(CANVAS,ACCENT)
		loft(collar,[[-.245,.223,.168,-collar.z*.51],[-.161,.241,.162,-collar.z*.31]],16)
		if not far:
			paint(INK)
			cord([collar+Vector3(0,-.155,-.166),collar+Vector3(0,-.29,-.171-collar.z*.65),
				collar+Vector3(0,end+.05,-.162-collar.z)],.005,4)
	elif large:
		paint(fabric,CLOTH)
		oval(collar+Vector3(0,-.027,.122),Vector3(.252,.159,.161),13,6)
		oval(collar+Vector3(0,-.355,-.18-collar.z*.65),Vector3(.161,.09,.041),11,5)
		if not far:
			paint(CANVAS)
			for s in [-1.,1.]:
				cord([collar+Vector3(s*.042,.009,-.144),collar+Vector3(s*.052,-.114,-.198),
					collar+Vector3(s*.043,-.225,-.208)],.008,5)
	else:
		paint(CANVAS if style!="uniform" else BRASS,ACCENT)
		loft(collar,[[.032,.193,.128],[.056,.163,.119],[.068,.119,.087]],14)
		if not far:
			if style in ["uniform","henley","gardener"]:
				for i in 3: oval(collar+Vector3(0,-.038-i*.043,-.155-i*.014),Vector3(.012,.012,.011),6,4)
			if not kid:
				var badge := collar+Vector3(.106,-.131,-.165)
				oval(badge,Vector3(.044,.039,.01),8,4)
				paint(BRASS)
				oval(badge+Vector3(0,0,-.011),Vector3(.024,.022,.005),7,4)
	paint("efe4c9" if not large else "dbb476",ACCENT)
	if not far and not skirt and not apron and not coat:
		loft(collar,[[end+.024,hem+.001,depth+.001,-collar.z],[end+.042,hem+.005,depth+.004,-collar.z]],16)

func leg(side: String,pants: String,shorts: bool,skirt: String,sport: bool,coat: bool,apron: bool):
	var thigh: Vector3 = xyz["thigh"+side]
	var knee: Vector3 = xyz["shin"+side]
	var at: Vector3 = xyz["foot"+side]
	var crotch := thigh-Vector3.RIGHT*signf(thigh.x)*.038
	var bare := shorts or skirt!=""
	attach("thigh"+side,"shin"+side,knee.y,.103)
	if bare:
		paint(WHITE,SKIN)
		var bend := knee.lerp(crotch,.17 if skirt else .49)
		sweep([at,knee.lerp(at,.46),knee,bend],[.066,.079,.086,.091 if skirt else .101],10)
		if skirt:
			# Slim and in the cloth of the dress from the hem up.
			var top := Vector3(thigh.x*.95,thigh.y-.105,thigh.z+.016)
			paint(skirt,CLOTH)
			sweep([bend,bend.lerp(top,.3),bend.lerp(top,.75),bend.lerp(top,.94),top],[.092,.087,.066,.04,.001],10)
		paint(CANVAS,ACCENT)
		sweep([at,knee.lerp(at,.64),knee.lerp(at,.617)],[.073,.084,.08],9)
	else:
		paint(pants)
		sweep([at,at.lerp(knee,.27),knee,knee.lerp(crotch,.4),crotch,crotch+Vector3.UP*.078],
			[.086,.094,.101,.114,.127,.108],11)
		if not far:
			paint("5e7488" if pants==DENIM else "554457")
			sweep([at.lerp(knee,.128),at.lerp(knee,.237)],[.098,.099],10)
	if shorts:
		paint(pants)
		var mid := knee.lerp(crotch,.26)
		sweep([mid,mid.lerp(crotch,.18),crotch,crotch+Vector3.UP*.062],[.116,.121,.127,.106],10)
		if not far:
			paint(CANVAS if sport else "708da5",ACCENT)
			sweep([mid,mid.lerp(crotch,.087)],[.119,.123],10)
	attach("foot"+side)
	var sole := Vector3(at.x,0,at.z)
	paint("f4ddb7" if not coat else INK)
	loft(sole,[[.003,.086,.164,-.065],[.013,.109,.186,-.063],[.044,.115,.194,-.06],[.059,.112,.186,-.06]],12)
	paint("a35038" if apron or kid else ("50373a" if coat else ("197173" if sport else "a84236")),ACCENT)
	loft(sole,[[.046,.113,.192,-.06],[.091,.112,.187,-.06],[.13,.1,.164,-.054],
		[.163,.092,.119,-.015],[.183,.077,.095],[.185,.039,.059]],12)
	if not far and not coat:
		paint(CANVAS)
		for i in 2:
			oval(sole+Vector3(0,.147-.01*i,-.141-.031*i),Vector3(.057,.011,.01),7,3)

# Small props are skinned with the outfit, including the straps on the back.
const TRIM := ["braces","rucksack","earbuds","satchel","vendor","shades","phones","safety",
	"lanyard","binoculars","paint","tools","tote","radio","dino","boots","net","skates","lures",
	"pearls","badge","cane","belt","camera","flowers","whistle","stripes"]

func trim(item: String):
	var shoulder: Vector3 = xyz["upper_arm.L"]
	var p := Vector3(0,shoulder.y,shoulder.z)
	var hip: Vector3 = xyz.hips
	attach("spine","hips",hip.y+.17,.13)
	match item:
		"braces","rucksack":
			for s in [-1.,1.]:
				paint(LEATHER)
				cord([hip+Vector3(.109*s,.005,-.172),p+Vector3(.131*s,-.218,-.164),
					p+Vector3(.146*s,-.055,-.137),p+Vector3(.159*s,.045,-.076),
					p+Vector3(.154*s,.057,.061),p+Vector3(.136*s,-.074,.147),
					hip+Vector3(s*.073,.003,.17)],.022 if item=="braces" else .029,7)
				if not far:
					paint(BRASS)
					oval(p+Vector3(.134*s,-.17,-.167),Vector3(.024,.014,.015),6,4)
			if item=="rucksack":
				paint("AE5037")
				var pack := p+Vector3(0,-.196,.227)
				loft(pack,[[-.247,.087,.045],[-.228,.195,.111],[-.156,.219,.117],
					[.139,.209,.101],[.208,.16,.091],[.234,.073,.044],[.242,.001,.001]],12)
				paint("E88940")
				oval(pack+Vector3(0,-.107,.112),Vector3(.175,.104,.058))
				paint(CANVAS)
				oval(pack+Vector3(0,.084,.103),Vector3(.053,.053,.012))
		"earbuds","pearls","shades":
			attach("head")
			if item=="shades":
				glasses(true)
				return
			for s in [-1.,1.]:
				paint(CANVAS)
				oval(face_at+Vector3(.378*s,-.109,-.038)*head_size,Vector3(.022,.024,.023))
				if item=="earbuds":
					cord([face_at+Vector3(.38*s,-.111,-.036)*head_size,
						face_at+Vector3(.38*s,-.174,-.036)*head_size],.009,5)
		"tote","satchel","camera":
			paint("734238")
			var tote := item=="tote"
			var bag := hip+Vector3(.245,-.062,-.127) if tote else hip+Vector3(.195,.016,-.167)
			cord([bag+Vector3(-.081,.012,0),p+Vector3(.197 if tote else .023,-.266,-.21),
				p+Vector3(.182 if tote else -.14,-.046,-.153),p+Vector3(.167 if tote else -.165,.048,-.059),
				p+Vector3(.171 if tote else -.162,.041,.116),p+Vector3(.16 if tote else -.015,-.179,.211),
				hip+Vector3(.23,-.019,.101),bag+Vector3(.072,.025,.044)],.023,6)
			paint("e6bc75" if tote else ("48505b" if item=="camera" else "af5635"))
			loft(bag,[[-.108,.042,.035],[-.099,.123,.063],[-.062,.14,.079],[.075,.14,.073],
				[.113,.108,.058],[.124,.004,.004]],12)
			if item=="camera":
				paint(INK)
				oval(bag+Vector3(0,0,-.081),Vector3(.075,.073,.059))
				paint("73999B")
				oval(bag+Vector3(0,0,-.134),Vector3(.049,.05,.014))
			else:
				paint(CANVAS if tote else "d78942")
				oval(bag+Vector3(0,.045,-.055),Vector3(.131,.078,.04))
				paint(BRASS)
				oval(bag+Vector3(0,.004,-.095),Vector3(.021,.021,.01),7,4)
		"badge","radio","lanyard","whistle","binoculars","phones":
			var lapel := item in ["badge","radio"]
			if not lapel:
				paint(INK if item in ["binoculars","phones"] else "f2b855")
				for s in [-1.,1.]:
					cord([p+Vector3(.108*s,.037,-.039),p+Vector3(.139*s,-.062,-.16),
						p+Vector3(.085*s,-.18,-.204),p+Vector3(0,-.242,-.216)],
						.016 if item=="phones" else .009,6)
			match item:
				"phones","binoculars":
					for s in [-1.,1.]:
						var at := p+Vector3(.058*s,-.218,-.215)
						paint(INK)
						if item=="phones": oval(at,Vector3(.052,.079,.041))
						else: loft(at,[[-.101,.004,.004],[-.094,.056,.058],
							[.046,.046,.046],[.084,.034,.039],[.084,.001,.001]],10)
						paint(BRASS)
						oval(at+Vector3(0,.012,-.045),Vector3(.029,.012,.013))
				"radio":
					paint(INK)
					var at := p+Vector3(-.126,-.174,-.158)
					oval(at,Vector3(.054,.078,.03))
					cord([at+Vector3(.018,.049,0),at+Vector3(.013,.137,-.012)],.008)
					paint("fa8951")
					oval(at+Vector3(.012,.029,-.03),Vector3(.013,.012,.009))
				"whistle":
					paint(BRASS)
					oval(p+Vector3(0,-.263,-.224),Vector3(.031,.042,.017))
				_:
					var at := p+Vector3(-.121,-.121,-.176) if lapel else p+Vector3(0,-.272,-.219)
					paint(BRASS)
					oval(at,Vector3(.066,.035,.012) if lapel else Vector3(.041,.059,.012))
					paint(CANVAS)
					oval(at+Vector3(0,-.005,-.007),Vector3(.057,.021,.013) if lapel else Vector3(.037,.046,.011))
		"paint","lures","stripes","safety","flowers":
			var at := p+Vector3(0,-.234,-.201)
			match item:
				"paint":
					for i in 9:
						paint(["D45135","FFE976","FDDFBB","69B6B1"][i%4])
						var radius := .011+.012*absf(sin(i))
						oval(at+Vector3(sin(i*13.4)*.118,sin(i*1.17)*.094,.009),
							Vector3(radius,radius*1.3,.02),6,3)
				"lures":
					for i in 3:
						paint(["D24739","EBBA48","fcdfab"][i])
						oval(at+Vector3(.081+.027*i,.053,.038),Vector3(.013,.046,.02),6,3)
				"flowers":
					for i in 5:
						paint(CANVAS)
						var a := TAU*i/5.
						oval(at+Vector3(.032*sin(a),.032*cos(a),-.005),Vector3(.023,.023,.008),7,4)
					paint(BRASS)
					oval(at+Vector3(0,0,-.008),Vector3(.022,.022,.012),8,4)
				"stripes":
					paint(CANVAS)
					for i in 4:
						var y := -.318+.063*i
						cord([p+Vector3(-.104,y,-.193),p+Vector3(0,y,-.203),p+Vector3(.104,y,-.193)],.011,5)
				"safety":
					paint("ffefac")
					for y in [-.39,-.319]:
						loft(p,[[y,.249,.201,-p.z],[y+.037,.249,.203,-p.z]],14)
		"vendor":
			var at := hip+Vector3(0,.17,-.306)
			paint(LEATHER)
			for s in [-1.,1.]:
				cord([p+Vector3(.156*s,.014,-.101),p+Vector3(.128*s,-.062,-.182),
					at+Vector3(.195*s,.009,-.052)],.011,5)
			paint("AD6143")
			loft(at,[[-.04,.206,.128],[-.023,.228,.143],[.024,.248,.152],[.03,.007,.008]],14)
			for i in 11:
				paint("eba957" if i%2 else "eec77c")
				oval(at+Vector3(.137*sin(i*11.5),.039,.092*cos(i*1.53)),Vector3(.031,.023,.036),6,3)
		"belt","tools":
			paint(LEATHER)
			loft(hip,[[.021,.259,.211],[.081,.257,.205]],16)
			paint(BRASS)
			oval(hip+Vector3(0,.051,-.203),Vector3(.049,.036,.016))
			paint("b8653b")
			oval(hip+Vector3(.186,-.009,-.16),Vector3(.101,.104,.044))
			if item=="tools":
				for i in 3:
					paint(["dbb44e","315d6f","b25c3e"][i])
					cord([hip+Vector3(.131+.046*i,.027,-.163),hip+Vector3(.103+.065*i,.168,-.161)],.018,6)
		"boots","skates":
			for s in [".L",".R"]:
				attach("foot"+s)
				var foot: Vector3 = xyz["foot"+s]
				if item=="boots":
					paint("edab33")
					loft(Vector3(foot.x,0,0),[[.007,.115,.207,-.057],[.038,.126,.213,-.057],[.098,.124,.207,-.057],[.147,.115,.185,-.053],
						[.19,.112,.132],[.31,.106,.114],[.315,.095,.096]],12)
					paint("ae542e")
					loft(Vector3(foot.x,0,0),[[.003,.12,.209,-.058],[.031,.128,.215,-.058]],12)
					loft(Vector3(foot.x,0,0),[[.29,.112,.117],[.325,.111,.116]],12)
				else:
					paint("252f40")
					attach("shin"+s)
					oval(xyz["shin"+s]+Vector3(0,0,-.078),Vector3(.097,.115,.047))
					attach("foot"+s)
					for i in 4:
						paint("eea045")
						oval(foot+Vector3(0,-.092,.074-.094*i),Vector3(.044,.042,.041),7,4)
		"cane","net":
			attach("hand.R")
			var hand: Vector3 = xyz["hand.R"]
			paint(LEATHER)
			if item=="cane":
				cord([hand+Vector3(0,0,.048),hand+Vector3(0,.01,-.09),
					hand+Vector3(0,-.039,-.119),hand+Vector3(0,-hand.y,-.219)],.021)
			else:
				cord([hand+Vector3(.021,-.25,.042),hand+Vector3(0,-.023,-.019),hand+Vector3(-.371,.621,-.162)],.022)
				var ring := hand+Vector3(-.431,.776,-.188)
				var wire := []
				for i in 17:
					wire.append(ring+Vector3(.175*cos(i*TAU/16.),.175*sin(i*TAU/16.),0))
				paint("f6b453")
				cord(wire,.014)
				paint(CANVAS)
				for i in 5:
					cord([wire[i*3],ring+Vector3(0,-.124,.153)],.006,4)
		"dino":
			var at := p+Vector3(0,-.196,-.191)
			paint("bdd86a")
			oval(at,Vector3(.079,.054,.013))
			oval(at+Vector3(.064,.055,.001),Vector3(.022,.066,.012))
			oval(at+Vector3(.083,.098,.008),Vector3(.043,.024,.016))
			for s in [-1.,1.]:
				oval(at+Vector3(.037*s,-.046,0),Vector3(.017,.037,.011))
			sweep([at+Vector3(-.041,.01,0),at+Vector3(-.089,.021,0),at+Vector3(-.123,.059,.01)],
				[.036,.017,.004],6,.28)

# Mary's parked city bike. The contact points of the original idle clip set
# the handlebars. The wheels are open hoops with crossing spokes, a cream
# sidewall, and a contrasting mudguard over the rear rack.
func wheel(at: Vector3, radius: float, thickness: float, steps: int, arc := TAU, offset := 0.):
	var sides := 4 if far else 7
	for i in steps+1:
		var a := arc*i/steps+offset
		var radial := Vector3(0,sin(a),cos(a))
		for j in sides:
			var theta := TAU*j/sides
			var normal := Vector3.RIGHT*sin(theta)+radial*cos(theta)
			point(at+radial*radius+normal*thickness,normal)
		if i>0: band(v.size()-sides*2,sides)

func bicycle() -> ArrayMesh:
	f = 1.
	attach("hips")
	var x := .51
	var rear := Vector3(x,.344,.404)
	var front := Vector3(x,.344,-.645)
	var crank := Vector3(x,.303,-.057)
	var seat := Vector3(x,.839,.071)
	var stem := Vector3(x,.802,-.504)
	var bars := Vector3(x,.976,-.453)
	var steps := 16 if far else 30
	for hub: Vector3 in [rear,front]:
		paint("2D2A33")
		wheel(hub,.313,.031,steps)
		paint(CANVAS)
		wheel(hub,.292,.024,steps)
		paint("70473B")
		oval(hub,Vector3(.072,.043,.043),8,4)
		if not far:
			paint("c1b29d")
			for i in 12:
				var a := TAU*i/12.
				cord([hub+Vector3(.038 if i%2==0 else -.038,0,0),hub+Vector3(0,.278*cos(a),.278*sin(a))],.0035,4)
		paint(PINE)
		wheel(hub,.368,.023,steps/3,PI*.67,.36 if hub==rear else 1.01)
	paint("248D80")
	for s in [-1.,1.]:
		cord([seat,rear+Vector3(s*.057,0,0),crank],.015)
		cord([stem,front+Vector3(s*.054,0,0)],.018)
	cord([seat,crank,stem],.029)
	cord([crank.lerp(seat,.44),crank.lerp(stem,.49),stem],.018)
	paint("dca54b")
	cord([stem,stem.lerp(bars,.59)],.024)
	cord([seat,seat.lerp(crank,.18)],.027)
	paint("c7b39b")
	cord([stem,bars],.019)
	cord([bars+Vector3(-.222,0,.066),bars+Vector3(-.145,.012,0),
		bars+Vector3(.15,.012,0),bars+Vector3(.224,0,.066)],.014)
	paint("653929")
	for s in [-1.,1.]:
		cord([bars+Vector3(.232*s,0,.085),bars+Vector3(.156*s,.012,.018)],.024)
	oval(seat+Vector3.UP*.013,Vector3(.098,.041,.151),10,5)
	paint(BRASS)
	oval(crank,Vector3(.064,.092,.092))
	oval(bars+Vector3(-.145,.03,.003),Vector3(.04,.032,.04))
	if not far:
		paint("39424A")
		for s in [-1.,1.]:
			cord([crank,crank+Vector3(.072*s,.12*s,.068*s),crank+Vector3(.145*s,.12*s,.068*s)],.015)
		cord([rear,Vector3(x,.738,.583),Vector3(x,.738,.199),rear],.011)
		paint("de5834")
		oval(Vector3(x,.708,.578),Vector3(.042,.027,.024),8,4)
	var box := Vector3(x,.871,-.682)
	paint("534542")
	for s in [-1.,1.]:
		cord([stem,box+Vector3(.081*s,.012,.069),
			box+Vector3(.091*s,-.089,.009),front+Vector3(.064*s,0,0)],.009,5)
	paint("B16A38")
	loft(box,[[-.103,.021,.02],[-.099,.138,.096],[.093,.211,.161],[.094,.194,.142],[.021,.166,.116],[.02,.002,.002]],14)
	paint("F4BC6A")
	loft(box,[[.069,.206,.16],[.091,.219,.167],[.102,.207,.156],[.102,.188,.133]],14)
	if not far:
		for j in 4:
			var width := .153+j*.013
			loft(box,[[-.074+.037*j,width,width*.735],[-.064+.037*j,width+.004,width*.735+.005]],14)
		for i in 7:
			var a := TAU*i/7.
			var leaf := box+Vector3(.123*sin(a),.087+.025*sin(a*3),.068*cos(a))
			paint("70A549")
			oval(leaf,Vector3(.038,.069,.032),7,4,Basis(Vector3.BACK,a*.83))
			paint(["F9E5B9","F59969","FFCC56"][i%3])
			oval(leaf+Vector3.UP*.066,Vector3(.045,.031,.043),7,4)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=v
	arr[Mesh.ARRAY_NORMAL]=n
	arr[Mesh.ARRAY_COLOR]=c
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_INDEX]=tri
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	return mesh

# Fitted to the two hands in idle_guitar. The soundbox is a single
# continuous waisted outline. Z points toward the performer's chest.
func guitar():
	attach("spine")
	var local := Basis(Vector3.BACK,2.57)
	var center := Vector3(0,1.043,-.185)
	var sections := 22 if far else 48
	var rims := [[.003,-.059,"D79247"],[.909,-.059,"F0AF59"],[.944,-.058,"C67931"],
		[.974,-.057,"F4CE84"],[1.,-.048,"733524"],[1.,.036,"673020"],[.962,.043,"DEAB68"],[.003,.043,"76392C"]]
	for j in rims.size():
		paint(rims[j][2])
		for i in sections:
			var a := TAU*i/sections
			var x := .267*cos(a)
			var waist := 1.-.427*exp(-pow((x-.025)/.069,2.))
			var contour := Vector3(x,.233*sin(a)*waist*(1.-x*.68),0)
			var loc: Vector3 = contour*rims[j][0]+Vector3.BACK*rims[j][1]
			var face_normal := Vector3.FORWARD if j<4 else Vector3.BACK
			if j in [4,5]: face_normal = contour.normalized()
			point(center+local*loc,local*face_normal)
		if j>0: band(v.size()-sections*2,sections)
	var hole := center+local*Vector3(.048,0,-.063)
	for row in [[.074,"7e402c"],[.067,"ffe3ad"],[.061,"392126"],[.049,"261821"]]:
		paint(row[1])
		oval(hole,Vector3(row[0],row[0],.004),16,4)
		hole.z-=.002
	paint("723929")
	sweep([center+local*Vector3(.171,0,-.017),center+local*Vector3(.843,0,-.021)],
		[.047,.034],9,.78)
	paint("3A2428")
	cord([center+local*Vector3(.172,0,-.047),center+local*Vector3(.735,0,-.047)],.036,7)
	oval(center+local*Vector3(-.148,0,-.065),Vector3(.023,.092,.013),8,5,local)
	paint("834335")
	oval(center+local*Vector3(.81,0,-.013),Vector3(.105,.065,.032),10,5,local)
	if not far:
		paint("e2bc81")
		for i in 11:
			var x := .263+.029*i+.0015*i*i
			cord([center+local*Vector3(x,-.032,-.079),center+local*Vector3(x,.032,-.079)],.003,4)
		for s in [-1.,1.]:
			for i in 3:
				oval(center+local*Vector3(.76+.043*i,.066*s,-.021),Vector3(.016,.018,.014),7,4)
		paint("f6d599")
		for j in 4:
			cord([center+local*Vector3(-.143,.014*(j-1.5),-.081),
				center+local*Vector3(.743,.009*(j-1.5),-.086)],.0016,4)
	paint("603E33")
	cord([center+local*Vector3(-.198,-.118,0),Vector3(.178,1.149,.136),
		Vector3(-.026,1.365,.166),Vector3(-.159,1.48,.013),
		Vector3(-.181,1.42,-.126),center+local*Vector3(.255,-.034,.026)],.018,6)
