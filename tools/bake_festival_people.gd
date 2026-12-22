extends "res://../tools/bake_meeting_places.gd"
## One-surface spectators, ballplayers and musicians. Tailored to match
## the everyday character kit. All pose geometry is prepared offline.
## godot --headless --path game -s ../tools/bake_festival_people.gd -- --write
const DIR := "res://events/live/"
const FACE := Color("452719")
const LID := Color("351f1e")
const BERRY := Color("ac433d")
const INDIGO := Color("2b3a58")
const SET := [Color("df5b39"),Color("5086a3"),Color("fdba38"),Color("81a53c"),Color("fff1cf"),Color("9e6697")]
const TONES := [Color("eab185"),Color("a96843"),Color("d99964"),Color("f4bd93"),Color("83462f"),Color("f9cb9e")]
const HAIR := [Color("492a26"),Color("241d1d"),Color("76412d"),Color("6e3022"),Color("342424"),Color("a66639")]
const SKIN := Color("fffffe")
const LOCK := Color("fffffd")
const TOP := Color("fffffc")
const FIELD := Color("12644f")
const PIPING := Color("c84038")
const IVORY := Color("fff2da")
var skin:Color
var hair:Color
var shirt:Color
var pose:=0
var ball:=false
var sits:=false
var young:=false
var batch:=false
var guest:=false
var eyes:=0.
var special:=0

func _initialize():
	call_deferred("bake")

func bake():
	for item in ["visitor","crowd_seat","person","kid","seated","drive","singer"]:
		var count:int={"person":6,"kid":2,"seated":6,"drive":10,"singer":3}.get(item,1)
		for k in count:
			far=item in ["visitor","crowd_seat"]
			ball=item=="drive"
			batch=far
			guest=item in ["seated","person","kid"]
			sits=item in ["crowd_seat","seated"]
			young=item=="kid"
			pose=k
			var tone_index:int=[2,0,1,4,3,0,5,1,4,2][k] if ball else k
			skin=SKIN if batch else TONES[tone_index]
			hair=LOCK if batch else HAIR[tone_index]
			shirt=TOP if batch else (IVORY if ball else SET[k])
			if item=="singer": shirt=[Color("c35435"),Color("477f78"),Color("d8923b")][k]
			xf=Transform3D.IDENTITY
			if young: xf.basis=Basis.IDENTITY.scaled(Vector3(.785,.698,.785))
			surface=SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			special=0
			if item=="singer": musician()
			elif ball: uniformed()
			else: bystander()
			surface.index()
			var mesh:=surface.commit()
			var mat:=ShaderMaterial.new()
			mat.shader=load(DIR+"company.gdshader")
			mat.set_shader_parameter("motion",1.29 if item=="singer" else (.256 if ball else .57))
			mat.set_shader_parameter("batched_palette",batch)
			mat.set_shader_parameter("seated",1. if sits else 0.)
			mesh.surface_set_material(0,mat)
			var id:String=item+("_"+str(k) if count>1 else "")
			var tris:=mesh.surface_get_array_index_len(0)/3
			print("COMPANY ",id," tris=",tris," ",mesh.get_aabb())
			valid = valid and tris>0 and tris<(940 if far else 11500)
			if "--write" in OS.get_cmdline_user_args():
				valid=ResourceSaver.save(mesh,DIR+id+".res",ResourceSaver.FLAG_COMPRESS)==OK and valid
	quit(0 if valid else 1)

func tone(tint:Color,glow:=0.,polish:=0.):
	var channel:=special
	if guest and special==0:
		if tint==shirt: channel=8
		elif tint==shirt.darkened(.24) or tint==shirt.darkened(.197) or tint==shirt.darkened(.196): channel=11
	if tint==TOP: channel=1 if channel==0 else channel
	if tint==SKIN: channel=2
	if tint==LOCK: channel=3
	var c:=Color.WHITE if tint in [TOP,SKIN,LOCK] else tint.srgb_to_linear()
	surface.set_color(Color.WHITE)
	surface.set_uv(Vector2(channel,c.b))
	surface.set_uv2(Vector2(c.r,c.g))

# A smooth elliptical lathe with individually chosen rings at the heel,
# jaw, cuffs and folds. The last two columns can shift the centre in Z, X.
func sweep(base:Vector3,profile:Array,col:Color,n:=12,rot:=Basis.IDENTITY):
	var rows:=[]
	var normals:=[]
	for j in profile.size():
		var row:=[]
		var ns:=[]
		var p:Array=profile[j]
		var below:Array=profile[maxi(j-1,0)]
		var above:Array=profile[mini(j+1,profile.size()-1)]
		var up:float=above[0]-below[0]
		for i in n:
			var a:float=i*TAU/n
			var u:=sin(a)
			var v:=-cos(a)
			var d:=Vector3(p[1]*u,p[0],p[2]*v)
			if p.size()>3: d.z+=p[3]
			if p.size()>4: d.x+=p[4]
			row.append(base+rot*d)
			var slope:float=(above[1]-below[1])*u*u+(above[2]-below[2])*v*v
			var normal:=Vector3(up*u,-slope,up*v)
			if normal.is_zero_approx(): normal=Vector3(0,1 if j else -1,0)
			ns.append(rot*normal.normalized())
		rows.append(row)
		normals.append(ns)
	tone(col)
	for j in range(1,rows.size()):
		for i in n:
			var b:=(i+1)%n
			if profile[j-1][1]>.0001:
				vertex(rows[j-1][i],normals[j-1][i])
				vertex(rows[j-1][b],normals[j-1][b])
				vertex(rows[j][i],normals[j][i])
			if profile[j][1]>.0001:
				vertex(rows[j-1][b],normals[j-1][b])
				vertex(rows[j][b],normals[j][b])
				vertex(rows[j][i],normals[j][i])

func egg(at:Vector3,r:Vector3,col:Color,n:=10,bands:=6,rot:=Basis.IDENTITY):
	var profile:=[]
	for k in range(bands+1):
		var a:=PI*(k/float(bands)-.5)
		profile.append([r.y*sin(a),r.x*cos(a),r.z*cos(a)])
	sweep(at,profile,col,n,rot)

func sleeve(a:Vector3,b:Vector3,r:float,r2:float,col:Color,n:=8):
	var axis:=a.direction_to(b)
	var right:=axis.cross(Z if absf(axis.z)<.95 else X).normalized()
	var frame:=Basis(right,axis,right.cross(axis))
	var span:=a.distance_to(b)
	if far:
		sweep(a,[[0.,r,r],[span,r2,r2]],col,5,frame)
	else:
		sweep(a,[[-r*.75,0.,0.],[-r*.49,r*.885,r*.885],[0.,r,r],[span*.66,r*.33+r2*.67,r*.33+r2*.67],
			[span,r2,r2],[span+.018,r2*.72,r2*.72],[span+.022,0.,0.]],col,n,frame)

func line(points:Array,width:float,color:Color,n:=5):
	for i in range(1,points.size()): pipe(points[i-1],points[i],width,color,n)

func vertex(v: Vector3,n: Vector3):
	# Encode distance from the eyelid. Preserve the curvature of the
	# skull and keep the catchlights and the lashes on the same surface.
	if special==10: surface.set_color(Color(1,1,1,.5+4.*(v.y-eyes)))
	super.vertex(v,n)

func features(c:Vector3):
	# Warm cheeks and a tiny continuous painted smile, no open mouth.
	for s:float in [-1.,1.]:
		var eye:=c+Vector3(.114*s,-.003,-.264)
		var rot:=Basis(U,-s*.354)
		if far:
			egg(eye,Vector3(.034,.053,.013),LID,5,3,rot)
			continue
		eyes=eye.y
		special=10
		egg(eye,Vector3(.036,.058,.018),LID,10,6,rot)
		egg(eye+Vector3(.004*s,-.011,-.006),Vector3(.031,.041,.016),Color("663627"),10,4,rot)
		egg(eye+Vector3(.001*s,.009,-.012),Vector3(.026,.037,.011),Color("33201e"),10,4,rot)
		egg(eye+Vector3(-.009,.026,-.023),Vector3.ONE*.0103,IVORY,8,4)
		egg(eye+Vector3(.016,-.021,-.017),Vector3.ONE*.006,Color("ffb96c"),6,4)
		special=0
		var brow:=Color("583423") if hair.r>.35 else FACE
		line([c+Vector3(.063*s,.09,-.281),c+Vector3(.104*s,.105,-.272),
			c+Vector3(.134*s,.103,-.257),c+Vector3(.163*s,.092,-.239)],.0093,brow)
		if pose%2==1:
			special=10
			pipe(eye+Vector3(.015*s,.036,.005),eye+Vector3(.054*s,.05,.016),.0068,LID,5)
		special=0
		var blush:=skin.lerp(Color("e55b51"),.415)
		egg(c+Vector3(.172*s,-.077,-.213),Vector3(.049,.022,.011),blush,9,4,Basis(U,-s*.66))
	if far:
		line([c+Vector3(-.058,-.112,-.264),c+Vector3(0.,-.133,-.263),
			c+Vector3(.058,-.112,-.264)],.0096,FACE,4)
		for s:float in [-1.,1.]:
			egg(c+Vector3(.128*s,.014,-.278),Vector3.ONE*.011,IVORY,5,3)
		return
	var lip:=[]
	for k in range(-4,5):
		var x:=k/4.
		lip.append(c+Vector3(.055*x,-.124+.020*x*x,-.251-.002*x*x))
	line(lip,.0076,Color("75362a"),6)
	egg(c+Vector3(0.,-.055,-.28),Vector3(.017,.013,.014),skin.darkened(.038),8,4)

func head(center:Vector3,cap:=false):
	var c:=center
	if far:
		sweep(c,[[-.291,0.,0.],[-.204,.242,.224],[-.036,.326,.285],[.169,.313,.265],[.312,0.,0.]],skin,9)
	else:
		sweep(c,[[-.296,0.,0.],[-.269,.118,.113],[-.235,.185,.167],[-.175,.246,.222],
			[-.126,.282,.248],[-.075,.307,.268],[0.,.318,.284],[.092,.319,.281],[.173,.306,.27],
			[.246,.262,.234],[.309,.193,.167],[.357,0.,0.]],skin,25)
		for s:float in [-1.,1.]:
			egg(c+Vector3(.314*s,-.039,-.026),Vector3(.05,.068,.044),skin,9,5)
			egg(c+Vector3(.329*s,-.045,-.06),Vector3(.019,.034,.011),skin.darkened(.147),7,4)
			if pose%2==1 and not ball:
				egg(c+Vector3(.332*s,-.106,-.045),Vector3.ONE*.019,GOLD,7,4)
	features(c)
	# Swept cap following the hairline. A longer rear section wraps the neck.
	var n:=9 if far else 26
	var bands:=3 if far else 11
	var rings:=[]
	for j in range(bands+1):
		var row:=[]
		for k in n:
			var a:=k*TAU/n
			var fringe:=.154+.038*sin(a*3.+pose)
			var angle:=lerpf(.321+fringe*.41,-.826,smoothstep(.414,2.1,minf(a,TAU-a)))
			var phi:=lerpf(angle,PI*.5,j/float(bands))
			row.append(Vector3(sin(a)*cos(phi),sin(phi),-cos(a)*cos(phi)))
		rings.append(row)
	tone(hair)
	var size:=Vector3(.353,.397,.343)
	for j in bands:
		for k in n:
			var b:=(k+1)%n
			for q in [rings[j][k],rings[j][b],rings[j+1][k],rings[j+1][k],rings[j][b],rings[j+1][b]]:
				vertex(c+q*size+Z*.014,q)
	if cap:
		if far: special=6
		hat(c,INDIGO if ball and pose==9 else FIELD)
		special=0
		if far:
			special=7
			egg(c+Vector3(.071,.201,-.191),Vector3(.239,.13,.138),Color("693a2b"),8,4,Basis(Z,-.237))
			egg(c+Vector3(.102,.274,.202),Vector3(.167,.179,.159),Color("703925"),7,4)
			special=0
		return
	if far:return
	# Distinguish the audience by silhouette as well as the palette.
	match pose%6:
		0:
			for i in 4:
				var x:=i*.109-.176
				egg(c+Vector3(x,.234+.029*cos(i),-.203+.56*x*x),Vector3(.099,.136,.105),hair.lightened(.009*i),10,5,Basis(Z,.61))
		1:
			egg(c+Vector3(0,.315,.246),Vector3(.189,.195,.177),hair,12,7)
			egg(c+Vector3(0,.221,.208),Vector3(.194,.058,.184),GOLD,10,5)
			egg(c+Vector3(-.125,.21,-.18),Vector3(.244,.117,.15),hair,14,6,Basis(Z,.46))
		2:
			hat(c,Color("974535"))
		3:
			egg(c+Vector3(0,-.067,.155),Vector3(.348,.372,.214),hair,14,8)
			for s:float in [-1.,1.]:
				egg(c+Vector3(s*.288,-.072,.064),Vector3(.086,.276,.131),hair,10,6,Basis(Z,-s*.128))
				egg(c+Vector3(s*.191,.224,-.156),Vector3(.119,.189,.122),hair,12,6,Basis(Z,s*.746))
		4:
			for j in 17:
				var a:=j*TAU/17.
				egg(c+Vector3(sin(a)*.293,.12+cos(a)*.104,-cos(a)*.265),Vector3.ONE*(.094+.021*sin(a*5.)),hair.lightened(.005*(j%4)),8,5)
		5:
			for s:float in [-1.,1.]:
				egg(c+Vector3(s*.288,.239,.122),Vector3(.129,.128,.154),hair,10,6)
				egg(c+Vector3(s*.243,.201,.114),Vector3(.109,.084,.143),BERRY,10,5)
			egg(c+Vector3(.08,.24,-.203),Vector3(.233,.109,.123),hair,12,6,Basis(Z,-.211))

func hat(c:Vector3,col:Color):
	var profile:=[ [.101,.362,.356],[.17,.362,.351],[.293,.312,.302],[.378,.216,.196],[.409,.105,.114],[.423,0.,0.] ]
	sweep(c,profile,col,8 if far else 18)
	egg(c+Vector3(0,.093,-.31),Vector3(.307,.032,.218),PIPING if ball else col,8 if far else 16,3 if far else 5,Basis(X,-.088))
	if far:
		# A tiny cream patch keeps the embroidered mark legible in the stands.
		egg(c+Vector3(0,.235,-.341),Vector3(.074,.07,.019),IVORY,6,3)
		return
	sweep(c,[[.102,.364,.359],[.12,.365,.359]],col.darkened(.32),18)
	egg(c+Vector3(0,.422,0.),Vector3(.032,.021,.032),PIPING if ball else IVORY,8,4)
	# Stitched initial on the two front gores, curved to the crown.
	for a in [-.86,.86,-1.91,1.91]:
		var pts:=[]
		for r in profile:
			pts.append(c+Vector3(sin(a)*r[1],r[0],-cos(a)*r[2]))
		line(pts,.004,col.lightened(.15))
	var monogram:=[]
	for x:Vector2 in [Vector2(.055,.039),Vector2(.027,.059),Vector2(-.034,.054),
			Vector2(-.052,.028),Vector2(-.052,-.031),Vector2(-.034,-.056),Vector2(.033,-.056),
			Vector2(.052,-.04),Vector2(.052,.0),Vector2(.008,.0)]:
		monogram.append(c+Vector3(-x.x,.228+x.y,-.335+x.y*.384))
	if pose==9 and ball: monogram=[c+Vector3(-.062,.294,-.311),c+Vector3(0.,.167,-.36),c+Vector3(.062,.294,-.311)]
	line(monogram,.0108,IVORY,6)

func upper(hip:Vector3):
	var o:=hip
	if far:
		sweep(o,[[0.,.223,.188],[.23,.25,.19],[.452,.27,.158],[.517,.092,.104]],shirt,7)
		return
	sweep(o,[[-.025,.187,.149],[.025,.243,.192],[.111,.245,.187],[.263,.23,.169],[.37,.25,.175],
		[.434,.254,.155],[.483,.204,.149],[.515,.121,.132],[.517,.092,.105]],shirt,14)
	sleeve(o+U*.478,o+U*.612,.097,.092,skin,9)
	sweep(o,[[.478,.15,.168],[.516,.126,.146],[.533,.112,.119]],FIELD if ball else shirt.darkened(.196),14)
	if not ball:
		sweep(o,[[.022,.248,.196],[.046,.25,.196]],shirt.darkened(.197),14)
		if pose%3==0:
			for i in 3:egg(o+Vector3(0,.422-i*.074,-.177),Vector3.ONE*.014,IVORY,6,4)
		elif pose%3==1:
			for s in [-1,1]:
				line([o+Vector3(s*.092,.48,-.119),o+Vector3(s*.087,.351,-.185),o+Vector3(s*.091,.307,-.184)],.01,CREAM)
		else:
			sweep(o,[[.183,.247,.191],[.268,.242,.182]],IVORY,14)

func arm(shoulder:Vector3,elbow:Vector3,palm:Vector3,s:float,role:=0):
	sleeve(shoulder,elbow,.096,.075,shirt,10)
	var d:=shoulder.direction_to(elbow)
	if not far:
		var trim:=FIELD if ball else shirt.darkened(.24)
		sleeve(elbow-d*.103,elbow-d*.037,.095,.093,trim,10)
	special=role
	sleeve(elbow,palm,.075,.061,skin)
	egg(palm,Vector3(.081,.09,.076),skin,5 if far else 9,3 if far else 5)
	if not far:
		egg(palm+Vector3(-s*.045,.015,-.042),Vector3(.048,.047,.042),skin,7,4)
	special=0

func shoe(ground:Vector3,tint:Color):
	if far:
		egg(ground+Vector3(0,.073,-.048),Vector3(.111,.083,.165),tint,6,3)
		return
	sweep(ground,[[0.,0.,0.],[.008,.099,.163,-.049],[.043,.107,.178,-.053],
		[.058,.103,.173,-.054]],IVORY,11)
	sweep(ground,[[.044,.106,.176,-.054],[.091,.106,.169,-.05],[.117,.098,.151,-.036],
		[.151,.094,.111,-.012],[.167,.076,.091],[.17,0.,0.]],tint,11)
	for k in 3:
		var p:=ground+Vector3(0,.153-.009*k,-.105-.021*k)
		pipe(p-X*.054,p+X*.054,.0072,IVORY,5)

func bystander():
	var trousers:Color=[INDIGO,CEDAR,Color("334851"),INDIGO,Color("bd8058"),Color("4b4b7f")][pose]
	var base:=Vector3(0,.792,0.) if not sits else Vector3(0,.131,-.029)
	var tilt:=Vector3.ZERO if sits else Vector3(0.,.011*sin(pose),.017*sin(pose))
	upper(base)
	for s:float in [-1.,1.]:
		var start:=base+Vector3(.117*s,.027,.008)
		var knee:=start+Vector3(.013*s,-.354,.0) if not sits else start+Vector3(.017*s,.008,-.387)
		var foot:=Vector3(s*.136,0.,.046*s*sin(1.42*pose)) if not sits else Vector3(.134*s,-.34,-.373)
		sleeve(start,knee,.119,.101,trousers)
		sleeve(knee,foot+U*.104,.105,.085,trousers)
		shoe(foot,FIELD if sits else BERRY)
		var shoulder:=base+Vector3(.214*s,.399,.0)
		var elbow:=base+Vector3(.296*s,.174,-.014)
		var hand:=base+Vector3(.289*s,-.056,-.09)
		if sits:
			hand=base+Vector3(.168*s,.193,-.288)
		elif (pose==0 and s>0.) or pose==5:
			elbow=base+Vector3(s*.356,.296,-.12)
			hand=base+Vector3(s*.477,.503,-.201)
		elif pose in [1,3]:
			elbow=base+Vector3(.292*s,.202,-.063)
			hand=base+Vector3(.112*s,.338,-.287)
		elif pose==2:
			hand=base+Vector3(.203*s,.062,-.208)
		arm(shoulder,elbow,hand,s)
	head(base+Vector3(0.,.788,-.028)+tilt,sits and (far or pose==0))

func jersey(base:Vector3,num:int):
	# Raised piping, shirt placket, one stitched letter over the heart.
	var pin:=[]
	for d in [[.057,-.191],[.134,-.191],[.25,-.176],[.398,-.177],[.456,-.162]]:
		pin.append(base+Vector3(0.,d[0],d[1]))
		egg(pin[-1]-Z*.004,Vector3.ONE*.012,CREAM,6,4)
	line(pin,.0088,PIPING)
	var mark:=[]
	for t in [Vector2(.047,.041),Vector2(.021,.061),Vector2(-.031,.06),Vector2(-.055,.028),
			Vector2(-.05,-.026),Vector2(-.022,-.055),Vector2(.031,-.049),Vector2(.051,-.031),
			Vector2(.05,.008),Vector2(.013,.008)]:
		mark.append(base+Vector3(.105-t.x,.344+t.y,-.164-t.x*.354))
	if pose==9: mark=[base+Vector3(.055,.403,-.176),base+Vector3(.105,.285,-.174),base+Vector3(.155,.403,-.151)]
	line(mark,.012,FIELD)
	sweep(base,[[.009,.253,.194],[.057,.254,.193]],FIELD,15)
	plank(base+Vector3(0,.036,-.196),Vector3(.082,.056,.015),GOLD)
	# Upright digits following the curve of the back.
	var glyphs:=["abcdef","bc","abged","abgcd","fgbc","afgcd","afgecd","abc","abcdefg","abcdfg"]
	for j in 2:
		var digit:int=num/10 if j==0 else num%10
		var segs:String=glyphs[digit]
		for k in 7:
			if not "abcdefg"[k] in segs: continue
			var c:Vector2=[Vector2(0,1),Vector2(1,.5),Vector2(1,-.5),Vector2(0,-1),Vector2(-1,-.5),Vector2(-1,.5),Vector2.ZERO][k]
			var d:=Vector2(.045,0.) if k in [0,3,6] else Vector2(0.,.064)
			c=c*Vector2(.042,.113)+Vector2((j-.5)*.148,.277)
			var left:=c-d
			var right:=c+d
			pipe(base+Vector3(left.x,left.y,.19-left.x*left.x*1.53),base+Vector3(right.x,right.y,.19-right.x*right.x*1.53),.0157,FIELD,6)

func mitt(at:Vector3):
	var tan:=Color("ac622e")
	egg(at,Vector3(.136,.123,.089),CEDAR,12,6)
	for k in 5:
		var p:=Vector3(.045*k-.09,.034-.029*absf(k-2),-.046)
		var v:=Vector3(.057*k-.114,.19-.014*absf(k-2),-.09)
		sleeve(at+p,at+v,.039,.038,tan)
		pipe(at+v-U*.03-X*.032-Z*.041,at+v-U*.03+X*.032-Z*.041,.008,CEDAR,5)
	sleeve(at+Vector3(-.094,-.019,0.),at+Vector3(-.153,.057,-.147),.056,.053,tan)
	egg(at+Vector3(0,.011,-.082),Vector3(.106,.086,.032),CHERRY,9,5)
	for i in 4:
		pipe(at+Vector3(-.055+.032*i,-.07,-.091),at+Vector3(-.045+.032*i,-.039,-.102),.007,CREAM,5)

func uniformed():
	var catcher:=pose==1
	var batter:=pose==9
	var base:=Vector3(0.,.448 if catcher else (.802 if pose==0 else .754),0.)
	if batter: shirt=Color("80a5b1")
	upper(base)
	jersey(base,[14,38,11,28,17,33,62,20,43,41][pose])
	for s:float in [-1.,1.]:
		var hip:=base+Vector3(s*.107,.03,.027)
		var knee:=Vector3(.18*s,.428,-.409 if catcher else -.044)
		var foot:=Vector3(s*(.193 if pose==0 else .252),0.,-.101 if catcher else .043*s)
		sleeve(hip,knee,.124,.107,IVORY,10)
		var d:=knee.direction_to(foot)
		var hem:=knee+d*.091
		sleeve(knee,foot+U*.093,.096,.076,FIELD,10)
		sleeve(knee-d*.046,hem,.113,.105,IVORY,10)
		sleeve(hem+d*.015,hem+d*.046,.097,.096,PIPING,9)
		pipe(hip+X*.116*s,knee+X*.101*s,.009,FIELD,6)
		shoe(foot,INDIGO)
		var shoulder:=base+Vector3(.21*s,.401,0.)
		var elbow:=base+Vector3(.314*s,.159,-.112)
		var palm:=base+Vector3(.182*s,.146,-.321)
		if pose==0:
			elbow=base+Vector3(.33*s,.251,-.126)
			palm=base+Vector3(.072*s,.359,-.329)
		elif batter:
			elbow=base+Vector3(.353*s,.29,-.092)
			palm=base+Vector3(.188-.04*s,.451+.049*s,-.325)
		elif catcher:
			palm=base+Vector3(.097*s,.222,-.468)
			egg(knee-Z*.047,Vector3(.134,.122,.12),FIELD)
		elif pose%2:
			palm+=U*.11+Z*.052
		arm(shoulder,elbow,palm,s)
		if s>0. and not batter: mitt(palm-Z*.04)
		if s<0. and pose==0: egg(palm-Z*.063,Vector3.ONE*.057,IVORY,10,7)
	var skull:=base+Vector3(0.,.79,-.025)
	head(skull,true)
	if catcher:
		for h in [-.132,-.084,.077]:
			line([skull+Vector3(-.303,h,-.087),skull+Vector3(-.148,h,-.326),skull+Vector3(.148,h,-.326),skull+Vector3(.303,h,-.087)],.011,INDIGO)
		for s in [-1.,1.]:
			pipe(skull+Vector3(.149*s,-.18,-.324),skull+Vector3(.149*s,.077,-.324),.011,INDIGO)
		egg(base+Vector3(0.,.257,-.16),Vector3(.219,.24,.091),PIPING,12,7)
	if batter:
		var grip:=base+Vector3(.184,.43,-.323)
		var direction:=Vector3(.677,.73,.124).normalized()
		taper(grip-direction*.149,grip+direction*.356,.023,.03,10,INDIGO)
		taper(grip+direction*.355,grip+direction*.804,.03,.048,10,ASPEN)
		egg(grip+direction*.804,Vector3.ONE*.047,ASPEN)
		egg(grip-direction*.145,Vector3.ONE*.037,CEDAR)

func musician():
	var base:=Vector3(0.,.799,0.)
	upper(base)
	for s:float in [-1.,1.]:
		var hip:=base+Vector3(s*.111,.024,.009)
		var foot:=Vector3(s*.148,0.,.047*s)
		sleeve(hip,foot+U*.122,.121,.083,INDIGO,10)
		shoe(foot,CHERRY)
		var shoulder:=base+Vector3(.215*s,.404,0.)
		var elbow:=base+Vector3(.319*s,.216,-.091)
		var hand:=base+Vector3(.204*s,.197,-.332)
		if pose==1:
			hand=base+Vector3(.077*s+.058,.297+.075*s,-.361)
		elif pose==2:
			hand=base+Vector3(.465,.287,-.263) if s>0 else base+Vector3(-.162,.138,-.429)
			if s>0.:elbow+=X*.123
		arm(shoulder,elbow,hand,s,4 if pose==0 else (9 if pose==2 and s<0. else 0))
	head(base+Vector3(0.,.782,-.071))
