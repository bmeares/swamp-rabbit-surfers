extends "res://../tools/bake_meeting_places.gd"
## godot --headless --path game -s ../tools/bake_logan_park.gd -- --write
## Local park coordinates shared with the ground, stairs, slide & swings.
const PLAN = preload("res://world/logan_park.gd")
const BLUE := Color("1879af")
const SKY := Color("48add1")
const NAVY := Color("184065")
const CLIP := Color("f88821")
const LIME := Color("bdd547")
const FERN := Color("729832")
const SAND := Color("efd095")
const CANVAS := Color("ffedbb")
const ROPE := Color("e9c38d")
const BARK := Color("9b663f")
const LIMESTONE := Color("c2a387")
const CHAIN := Color("56605e")
const GRANITE := Color("e2c8ad")
const FLAGSTONE := Color("cba387")
const AMBER := Color("ffbf13")
const METAL := Color("b6bdb2")
const COBBLES := [Color("a97d60"),Color("ad896a"),Color("bc9779"),Color("9e7d67"),Color("af8974")]

func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	for item in ["logan_park","logan_play","logan_swing"]:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf = Transform3D.IDENTITY
		rng.seed = 16522
		call(item)
		surface.index()
		var mesh := surface.commit()
		mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		print("LOGAN ",item," faces=",tris," ",mesh.get_aabb())
		valid = valid and tris>0 and tris<48000
		if "--write" in OS.get_cmdline_user_args():
			valid = (ResourceSaver.save(mesh,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

func logan_park():
	ground()
	wall(Vector3(-16.48,0.,-1.02),Vector3(-16.48,0.,12.29),4)
	wall(Vector3(-15.035,0.,13.71),Vector3(16.,0.,13.71),3)
	wall(Vector3(-16.48,0.,12.31),Vector3(-15.07,0.,13.72),4)
	line_of_leaves()
	pavilion()
	swing_frame()

func logan_play():
	xf.origin = PLAN.TOWER
	tower()
	wave()
	xf.origin = PLAN.GIRAFFE
	giraffe()
	xf.origin = PLAN.ROCKER
	spring()

# A rolled edge on curved panels, with a continuous normal around the bend.
func tube(path: PackedVector3Array, thickness: float, paint: Color, count := 6):
	var axis := path[0].direction_to(path[1])
	var u := axis.cross(U if absf(axis.y)<.94 else X).normalized()
	var prev := PackedVector3Array()
	tone(paint,0.,.43)
	for i in path.size():
		axis = path[maxi(i-1,0)].direction_to(path[mini(i+1,path.size()-1)])
		var v := axis.cross(u).normalized()
		u = v.cross(axis)
		var ring := PackedVector3Array()
		for j in count:
			var t := TAU*j/count
			ring.append(u*cos(t)+v*sin(t))
		if i:
			for j in count:
				vertex(path[i-1]+prev[j-1]*thickness,prev[j-1])
				vertex(path[i]+ring[j-1]*thickness,ring[j-1])
				vertex(path[i-1]+prev[j]*thickness,prev[j])
				vertex(path[i-1]+prev[j]*thickness,prev[j])
				vertex(path[i]+ring[j-1]*thickness,ring[j-1])
				vertex(path[i]+ring[j]*thickness,ring[j])
		prev = ring

func ground():
	# Walkway with radiused transitions into the play surface. The reveal
	# around the paving and the scored joints are part of the same draw.
	var clay := Color("ad7856")
	plank(Vector3(0.,-.044,6.68),Vector3(31.85,.142,13.36),clay)
	var center := Vector3(0.,.032,6.777)
	var signs := [Vector2(1.,1.),Vector2(-1.,1.),Vector2(-1.,-1.),Vector2(1.,-1.)]
	var edge := PackedVector3Array()
	for k in 4:
		var sign: Vector2 = signs[k]
		for j in 6:
			var a := (k+j/5.)*PI*.5
			edge.append(center+Vector3(11.91*sign.x+2.19*cos(a),0.,3.301*sign.y+2.19*sin(a)))
	for i in edge.size():
		var a := edge[i-1]
		var b := edge[i]
		tone(clay.lightened(rng.randf_range(.017,.067)))
		vertex(center,U)
		vertex(a,U)
		vertex(b,U)
		var outward := a.direction_to(b).cross(U)
		rail(a+outward*.083,b+outward*.083,.208,.073,CHERRY)
		rail(a+U*.034,b+U*.034,.055,.03,COPPER)
	# Finely split pine mulch with rings of wear under the chains.
	for i in 1050:
		var p := Vector3(rng.randf_range(-13.6,13.6),.035,rng.randf_range(1.25,12.99))
		var a := rng.randf()*TAU
		var v := Vector3(cos(a),0.,sin(a))*rng.randf_range(.035,.126)
		var c := v.cross(U)*.194
		tone([CHERRY,COPPER,ASPEN,FLAGSTONE,BARK,Color("ddb289")][i%6])
		quad(p-v-c,p+v-c,p+v+c,p-v+c,U)
	for i in 3:
		var p := PLAN.pivot(i)
		p.y = .038
		tone(Color("ad7151"))
		for j in 12:
			vertex(p,U)
			for k in [j,j+1]:
				vertex(p+Vector3(1.1*cos(k*TAU/12),0.,.6*sin(k*TAU/12)),U)
	for i in 16:
		var shade := GRANITE.darkened(rng.randf_range(.0,.058))
		plank(Vector3(i*2.018-15.135,.018,0.),Vector3(1.996,.078,1.808),shade)
	for side: float in [-1.,1.]:
		for j in 7:
			plank(Vector3(side*15.166,.016,1.814+j*1.799),Vector3(1.901,.076,1.78),GRANITE.darkened(rng.randf_range(.01,.061)))
		for j in 7:
			plank(Vector3(side*(1.014+j*2.03),.015,12.986),Vector3(2.015,.076,1.056),GRANITE.darkened(rng.randf_range(.0,.049)))
	# Pad extends flush to the promenade.
	plank(Vector3(PLAN.SHED.x,.011,-4.29),Vector3(6.898,.083,6.813),GRANITE)

func wall(a: Vector3,b: Vector3,courses: int):
	var length := a.distance_to(b)
	var dir := a.direction_to(b)
	var count := maxi(roundi(length/.776),2)
	for j in courses+1:
		var cap := j==courses
		var y := .229*j+(.029 if cap else .09)
		var t := .509 if cap else .452-j*.009
		var off := 0. if j%2==0 else .5
		for i in range(-1 if off else 0,count):
			var p := a+dir*maxf(0.,i+off)*length/count+U*y
			var q := a+dir*minf(count,i+1+off)*length/count+U*y
			var col: Color = LIMESTONE if cap else COBBLES[rng.randi_range(0,4)]
			rail(p+dir*.006,q-dir*.006,t,.107 if cap else .225,col)
			if cap:
				rail(p+dir*.014+U*.057,q-dir*.014+U*.057,t-.028,.018,GRANITE)

# Sprigs at the crown keep a soft outline against the masonry. Only the
# path-facing half of the hedge needs the individual paired leaves.
func leaves(at: Vector3,normal: Vector3,col: Color,r: float):
	var dir := normal.normalized()
	var along := dir.cross(U).normalized()
	var tip := at+dir*r
	var crown := at+dir*(.45*r)+U*(.19*r)
	for p: float in [-1.,1.]:
		tone(col.lightened(.061) if p>0 else col)
		var edge := crown+along*(r*p*.343)-U*.024
		for v in [at,crown,edge,edge,tip,crown]: vertex(v,U+along*p*.77)

func hedge(at: Vector3, radius: float, height: float, col: Color, toward: Vector3):
	sphere(at+U*height*.49,Vector3(radius,height*.662,radius),col.darkened(.16),9)
	for j in 5:
		var tilt := -1.58+j*.799
		var n := toward.rotated(U,tilt)
		var p := at+U*(height*(.716+.188*sin(j*1.678)))+n*radius*.39
		var c := col.lightened(rng.randf_range(.019,.103))
		var size := Vector3(.659*radius,.328*height,.633*radius)
		sphere(p,size,c,7)
		for k in 3:
			var dir := n.rotated(U,rng.randf_range(-1.41,1.41))
			leaves(p+(n*.554+U*.631)*size,dir+U*rng.randf_range(.31,1.4),c.lightened(.087),rng.randf_range(.156,.274))
		if j%2==1 and rng.randf()<.38:
			for k in 4:
				var a := n.rotated(U,k*.112-.227)
				petunia(p+(a*.954+U*.444)*size,.079,a,PETALS[(k/3+1)%5])

func line_of_leaves():
	for i in 29:
		var p := Vector3(-17.441,.016,-1.13+i*1.342) if i<11 else Vector3(-15.+(i-11)*1.781,.0,14.733)
		var r := rng.randf_range(.902,1.064)
		var h := rng.randf_range(1.26,2.29) if i>10 else rng.randf_range(1.64,2.471)
		hedge(p,r,h,[Color("477041"),Color("658442"),Color("517644"),Color("3c633d")][i%4],X if i<11 else -Z)
	# Junipers on the uphill boundary. Each crown branches from a single
	# bent leader into small tapered sprays with an irregular outline.
	for i in 7:
		var p := Vector3(-19.13,.2,-6.25+i*3.123)
		var h := rng.randf_range(4.381,6.377)
		pipe(p-1.456*U,p+U*h*.844,.148,CHERRY)
		var tint := Color("285b42").lightened(rng.randf_range(0.,.105))
		sphere(p+U*h*.537,Vector3(1.12,h*.557,1.12),tint.darkened(.088),10)
		for k in 32:
			var t := k/32.
			var a := k*2.399963+float(i)*.928
			var n := Vector3(cos(a),0.,sin(a))
			var r := (.966-.676*t*t)*rng.randf_range(.868,1.161)
			var at := p+U*h*(.204+.734*t)+n*r*.857
			var c := tint.lightened(.12*t+.067*sin(k*4.14))
			sphere(at,Vector3(.57*r,h*.163,.57*r),c,5)
			for j in 2:
				leaves(at+U*h*.026+n*.372*r,U+n.rotated(U,-.54+j*1.19),c.lightened(.068),.353*r)
	# Daisies and small pink blooms at the mouth of the walkway.
	for pos in [Vector3(-14.28,.006,-2.296),Vector3(-4.816,.0,-2.184)]:
		for k in 19:
			var v := X.rotated(U,2.4*k)
			var at: Vector3 = pos+v*(.244*sqrt(k))
			var tip := at+U*rng.randf_range(.284,.57)+v*.112
			sphere(at,Vector3(.267,.223,.272),LEAVES[k%3],6)
			pipe(at,tip,.009,FERN,4)
			petunia(tip,.125,v+U*.523,PETALS[(k/4+1)%5])
			leaves(tip-U*.168,v+U*.517,LEAVES[(k+1)%4],.205)

func pavilion():
	xf.origin = PLAN.SHED
	# Cedar frame, exposed rafters and a teal standing-seam hip roof.
	for x: float in [-1.,1.]:
		for z: float in [-1.,1.]:
			var p := Vector3(x*2.78,.055,z*2.78)
			plank(p+U*1.315,Vector3(.246,2.63,.246),CHERRY)
			plank(p+U*.167,Vector3(.318,.334,.318),CEDAR)
			for y in [.31,2.193,2.415]:
				plank(p+U*y,Vector3(.342,.068,.342),IVY)
				plank(p+U*(y+.039),Vector3(.344,.018,.344),BRASS)
			for dir in [X*x,Z*z]:
				rail(p+U*2.008,p-dir*.742+U*2.668,.11,.153,BARK)
			plank(p+U*2.548,Vector3(.373,.108,.373),BARK)
		rail(Vector3(-3.,2.715,2.78*x),Vector3(3.,2.715,2.78*x),.22,.224,BARK)
		rail(Vector3(2.78*x,2.715,-3.),Vector3(2.78*x,2.715,3.),.22,.224,BARK)
	for i in 4:
		var a := Vector3(-3.529,2.866,3.529).rotated(U,i*PI*.5)
		var b := a.rotated(U,PI*.5)
		var top := U*4.481
		var n := (a+b).normalized()*.416+U*.909
		rail(a-U*.078,b-U*.078,.124,.26,IVY)
		rail(a-U*.107,b-U*.107,.138,.036,SEA)
		rail(a-U*.177,b-U*.177,.139,.036,CREAM)
		rail(a-U*.188,top-U*.139,.149,.153,CHERRY)
		for k in 18:
			var c := a.lerp(b,k/18.)
			var d := a.lerp(b,(k+1)/18.)
			tone(Color("256559").lightened((k%3)*.016))
			vertex(c,n)
			vertex(top,n)
			vertex(d,n)
			pipe(c-U*.016,top,.024,SEA)
			if k%2==1: rail(c-U*.095,top-U*.125,.085,.08,CHERRY)
		pipe(a+U*.03,top+U*.03,.068,SEA)
	rise(Vector3.ZERO,[[4.374,.242],[4.51,.175,IVY],[4.575,.154,COPPER],[4.694,.055,BRASS]],8)
	sphere(U*4.706,Vector3.ONE*.084,SUN,8)
	# Frosted globe and the two green slatted tables.
	pipe(U*4.371,U*2.855,.023,IRON)
	taper(U*2.813,U*2.981,.286,.065,12,IVY)
	taper(U*2.761,U*2.847,.192,.19,10,CREAM,.4,1.)
	disk(U*2.761,.192,CANVAS,10,-U,1.)
	for z: float in PLAN.TABLES:
		var base := Z*z+U*.052
		for side: float in [-1.,1.]:
			var leg := base+X*.866*side
			rail(leg+Z*.738+U*.387,leg-Z*.738+U*.387,.111,.085,IVY)
			for s: float in [-1.,1.]:
				rail(leg+Z*.681*s,leg+Z*.224*s+U*.712,.102,.107,IVY)
				pipe(leg+Z*.476*s+U*.305,base+U*.682,.032,IRON)
			for j in 3:
				plank(base+Z*(.544+j*.117)*side+U*.467,Vector3(2.36,.076,.109),[SEA,IVY,SEA][j])
		for j in 6:
			plank(base+Z*(j-2.5)*.13+U*.742,Vector3(2.38,.081,.12),SEA if j%2 else Color("2a7967"))
			for side: float in [-1.,1.]:
				disk(base+X*.867*side+Z*(j-2.5)*.13+U*.783,.016,METAL,5)
	xf = Transform3D.IDENTITY

func swing_frame():
	xf.origin = PLAN.SWING
	var top := U*PLAN.PIVOT
	for s: float in [-1.,1.]:
		var p := Z*3.224*s
		for side: float in [-1.,1.]:
			var a := p+X*side*1.51
			pipe(a,p+top,.085,SUN,10)
			pipe(a,a.lerp(p+top,.125),.094,FERN,10)
			pipe(a.lerp(p+top,.126),a.lerp(p+top,.145),.102,CLIP,10)
			pipe(a.lerp(p+top,.91),p+top,.107,CLIP,10)
		pipe(p-X*.628+U*1.82,p+X*.628+U*1.82,.046,CLIP,8)
		pipe(p+top-Z*.158,p+top+Z*.158,.17,CLIP,12)
		sphere(p+top+Z*.266*s,Vector3.ONE*.124,AMBER,9)
	pipe(top-Z*3.475,top+Z*3.475,.109,SUN,14)
	for j in 3:
		for side: float in [-1.,1.]:
			var p := top+Z*((j-1)*2.17+.501*side)
			pipe(p-Z*.053,p+Z*.053,.127,BLUE,10)
			sphere(p-U*.105,Vector3.ONE*.052,CHAIN)
	xf = Transform3D.IDENTITY

# One instance per seat. Its origin is on the axle, so the chains, the
# sitter's hips and the seat keep the same spacing throughout the arc.
func logan_swing():
	var base := -U*PLAN.DROP
	for side: float in [-1.,1.]:
		var a := Z*.501*side-U*.101
		var b := base+Z*.425*side+U*.132
		pipe(a,b,.017,CHAIN)
		for i in 14:
			var p := a.lerp(b,(i+.5)/14.)
			taper(p+U*.023,p-U*.023,.033,.023,5,METAL)
		for x: float in [-1.,1.]:
			pipe(b,base+Z*.392*side+X*.19*x+U*.067,.021,SUN)
			sphere(base+Z*.392*side+X*.19*x+U*.067,Vector3.ONE*.039,CLIP)
		disk(b,.049,AMBER,8,X)
	for i in 10:
		var a := (i-5.)/5.
		var b := (i-4.)/5.
		var p := base+Z*.412*a+U*(.118*pow(a,4)-.028)
		var q := base+Z*.412*b+U*(.118*pow(b,4)-.028)
		rail(p,q,.461,.061,BLUE)
		for side: float in [-1.,1.]:
			pipe(p+X*side*.229,q+X*side*.229,.033,SKY)

func tower():
	var deck := U*PLAN.LEVEL
	for side: float in [-1.,1.]:
		for z: float in [-1.,1.]:
			var p := Vector3(side*1.05,0.,z*1.05)
			pipe(p,p+U*2.012,.094,BARK,12)
			pipe(p+U*1.944,p+U*3.901,.093,LIME,12)
			for h in [.18,.658,1.154,1.689,1.858,2.434,3.019,3.624]:
				pipe(p+U*h,p+U*(h+.078),.115,CLIP,12)
				pipe(p+U*(h+.006),p+U*(h+.019),.117,SUN,12)
			sphere(p+U*3.91,Vector3.ONE*.097,SUN,9)
		# Lower pair of ground posts and a sloping climbing net.
		var foot := Vector3(-3.417,0.,side*1.241)
		var peak := Vector3(-.176,5.111,side*1.118)
		pipe(foot,foot.lerp(peak,.688),.091,BARK,9)
		pipe(foot.lerp(peak,.688),peak,.092,LIME,9)
		for t in [.102,.248,.403,.56,.704,.841,.958]:
			pipe(foot.lerp(peak,t-.009),foot.lerp(peak,t+.009),.111,CLIP,10)
		pipe(peak,Vector3(1.924,1.784,side*1.07),.045,CANVAS,8)
		sphere(peak,Vector3.ONE*.113,SUN)
		for k in 5:
			var a := foot.lerp(peak,.08+.134*k)
			var b := Vector3(-1.05,.295+k*.596,1.05*side)
			var path := PackedVector3Array()
			for j in 5:
				var q := a.lerp(b,j*.25)-U*.187*sin(PI*j/4.)
				path.append(q)
				if j>0 and j<4:
					sphere(q,Vector3.ONE*.047,COPPER)
					if k>0: pipe(q,q-U*(.646-j*.018)-X*(4-j)*.109,.019,ROPE)
			tube(path,.019,ROPE)
		# Approaching from the side, the stairs have contrasting noses,
		# bright round handrails and sloping perforated blue cheeks.
		var p := Vector3(1.05,1.729,.68*side)
		var q := Vector3(4.09,-.032,.68*side)
		rail(p,q,.106,.19,NAVY)
		var path := PackedVector3Array([p+U*.021,p+U*1.084,p+U*1.184+X*.08,q+U*1.103-X*.087,q+U*.994,q+U*.025])
		tube(path,.051,CLIP,9)
		for i in range(1,13):
			var a := p.lerp(q,i/13.)
			pipe(a,a+U*(1.094-.074*i/13.),.024,BLUE)
		rail(p+U*.722,q+U*.632,.066,.143,BLUE)
		rail(p+U*.814,q+U*.725,.064,.048,SKY)
		# Vertical ribs accent the glazed blue panels under the eaves.
		for j in 4:
			var at := deck+Z*1.05*side
			var cx := -.83+.162*j
			for s: float in [-1.,1.]:
				var x := (absf(cx)+.131)*s
				if absf(x)<.566 and side<0: continue
				plank(at+X*x+U*.535,Vector3(.081,1.127,.06),NAVY)
				plank(at+X*x+U*1.049,Vector3(.157,.177,.092),CLIP)
		var a := Vector3(-1.056,2.895,side*1.068)
		var b := a+X*2.056
		if side>0:
			plank(deck+Z*1.056+U*.398,Vector3(1.99,.818,.085),BLUE)
			rail(a,b,.12,.218,CLIP)
			for k in 6:
				pipe(deck+Z*1.05+X*(k-2.5)*.17,deck+Z*1.05+X*(k-2.5)*.17+U*1.087,.039,NAVY)
		else:
			for s: float in [-1.,1.]:
				plank(deck-Z*1.05+U*.382+X*.804*s,Vector3(.528,.8,.088),NAVY)
				plank(deck-Z*1.05+U*1.036+X*.804*s,Vector3(.528,.169,.116),CLIP)
	# The blue arch in the playground photos wraps round the entry.
	var arch := PackedVector3Array()
	for s: float in [-1.,1.]:
		var at := deck-Z*1.057+X*.673*s
		if s<0: arch.append(at+U*.146)
		for j in 7:
			var t := (j if s<0 else 6-j)*PI/12.
			arch.append(at+U*(1.34+.23*sin(t))+X*s*(.23*cos(t)-.23))
		if s>0: arch.append(at+U*.146)
		pipe(at+U*.794,at+U*.827,.103,CLIP,9)
	tube(arch,.087,BLUE,10)
	# Fan of climbing ropes beneath the western poles.
	for i in 6:
		var z := (i-2.5)*.416
		var line := PackedVector3Array()
		for j in 6:
			var t := j/5.
			var p := Vector3(lerpf(-3.134,-1.03,t),lerpf(.19,PLAN.LEVEL,t)-.14*sin(t*PI),z*(1.-.076*t))
			line.append(p)
			if i:
				pipe(p,p-Z*.416*(1.-.076*t),.026,ROPE)
				sphere(p,Vector3.ONE*.044,CLIP)
		tube(line,.021,ROPE)
	for j in 10:
		var h := lerpf(PLAN.LEVEL,.031,(j+1)*.1)
		var p := Vector3(1.21+j*.305,h-.05,0.)
		plank(p,Vector3(.325,.1,1.327),NAVY)
		plank(p+X*.145,Vector3(.037,.105,1.33),SUN)
	plank(deck-U*.118,Vector3(2.17,.236,2.17),NAVY)
	plank(deck-U*.046,Vector3(2.222,.046,2.222),BLUE)
	for x: float in [-1.,1.]:
		var a := Vector3(x*1.357,3.677,-1.386)
		var b := a+Z*2.772
		var c := Vector3(-.176,5.111,1.386)
		var d := c-Z*2.772
		var n := (b-a).cross(d-a).normalized()*-x
		tone(LIME if x<0 else FERN)
		quad(a,b,c,d,n)
		for j in 7: pipe(a.lerp(b,j/6.),d.lerp(c,j/6.),.022,LIME)
		pipe(a,b,.063,FERN,8)
		pipe(a,d,.071,CANVAS,8)
		pipe(b,c,.071,CANVAS,8)
		pipe(d,c,.056,LIME,8)
	for s: float in [-1.,1.]:
		var at := Vector3(-.176,5.111,1.374*s)
		tone(LIME)
		for x: float in [-1.357,1.357, -.176]:
			vertex(Vector3(x,5.111 if x==-.176 else 3.677,1.374*s),Z*s)
		for i in 3:
			var p := at+Vector3(.046,-.549-i*.249,s*.022)
			pipe(p-X*(.19+i*.199),p+X*(.19+i*.199),.059,FERN,7)
			for side: float in [-1.,1.]: sphere(p+X*side*(.19+i*.199),Vector3.ONE*.062,FERN)

func wave():
	# Continuous sectional extrusion with a gently banked, rolled lip.
	var outline := [Vector2(-.615,.193),Vector2(-.558,.299),Vector2(-.489,.271),Vector2(-.448,.079),Vector2(-.35,.008),Vector2(0.,-.008),Vector2(.35,.008),Vector2(.448,.079),Vector2(.489,.271),Vector2(.558,.299),Vector2(.615,.193),Vector2(.603,-.03),Vector2(.4,-.108),Vector2(-.4,-.108),Vector2(-.603,-.03)]
	var prev := PackedVector3Array()
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for i in 37:
		var t := i/36.
		var p := PLAN.slide(t)
		var dir := PLAN.slide(t-.001).direction_to(PLAN.slide(t+.001))
		var side := dir.cross(U).normalized()
		var up := side.cross(dir).normalized()
		var ring := PackedVector3Array()
		var edge := 1.-.64*smoothstep(.64,.968,t)
		for coord: Vector2 in outline:
			ring.append(p+side*coord.x+up*coord.y*(edge if coord.y>0 else 1.))
		left.append(ring[1])
		right.append(ring[9])
		if i:
			for j in ring.size():
				var n := dir.cross(ring[j]-ring[j-1]).normalized()*-1
				tone(NAVY if j>=12 else (BLUE if j<4 or j>=8 else Color("269cce")),.0,.64)
				quad(prev[j-1],prev[j],ring[j],ring[j-1],n)
		if i==36:
			tone(BLUE)
			for j in ring.size():
				for q in [ring[j-1],ring[j],p-U*.018]: vertex(q,dir)
			for k in 2:
				pipe(p+X*(k-.5)*.774-U*.087,Vector3(p.x+(k-.5)*.774,.0,p.z),.073,CLIP)
		prev = ring
	for row in [left,right]:
		tube(row,.039,SKY,7)
		sphere(row[-1],Vector3.ONE*.041,SKY,7)

func giraffe():
	# The yellow height marker beside the path with its four little feet,
	# round ossicones, cinnamon spots and a tiny enamel smile.
	xf.basis = Basis(U,-.39)
	var face := Vector3(.0,1.84,-.298)
	var neck := Vector3(.0,.407,-.226)
	var paint := Color("ffcc1d")
	plank(U*.048,Vector3(.549,.075,1.088),LIMESTONE)
	plank(U*.086,Vector3(.304,.047,.944),CHAIN)
	taper(neck,face,.105,.077,10,paint)
	sphere(U*.419,Vector3(.128,.207,.445),paint,12)
	for i in 4:
		var foot := Vector3(0.,.103,-.306+i*.203)
		taper(foot,foot+U*.308,.071,.088,8,paint)
		pipe(foot,foot+U*.048,.08,BARK,8)
	sphere(face,Vector3(.154,.235,.211),paint,12)
	for sign: float in [-1.,1.]:
		var ear := face+Z*.241*sign+U*.05
		sphere(ear,Vector3(.068,.074,.101),paint,10)
		sphere(ear+X*.051,Vector3(.031,.041,.061),CLIP,9)
		pipe(face+Z*.07*sign,face+Z*.097*sign+U*.261,.027,paint)
		sphere(face+Z*.097*sign+U*.267,Vector3.ONE*.059,CLIP,10)
		for f: float in [-1.,1.]:
			sphere(face+X*.133*f+Z*.086*sign+U*.017,Vector3(.035,.044,.035),INK,9)
			sphere(face+X*.165*f+Z*(.086*sign-.009)+U*.029,Vector3.ONE*.011,CREAM)
	for f: float in [-1.,1.]:
		var nose := face+X*.123*f-U*.093
		sphere(nose,Vector3(.052,.09,.147),SAND,11)
		for side: float in [-1.,1.]:
			sphere(nose+X*.047*f+U*.024+Z*.048*side,Vector3.ONE*.013,BARK)
		smile(nose+X*.052*f-U*.016,.049)
		for i in 7:
			sphere(neck.lerp(face,(i+1)*.119)+Z*(.019 if i%2 else -.023)+X*f*(.088-i*.003),Vector3(.018,.051,.041),CLIP)
		for j in 4:
			sphere(Vector3(.106*f,.41+.039*(j%2),-.209+j*.135),Vector3(.029,.055,.052),CLIP,7)
	for i in 7:
		sphere(neck.lerp(face,(i+1)*.119)+Z*.102,Vector3(.037,.102,.049),Color("d06422"),8)
	tube(PackedVector3Array([Z*.321+U*.472,Z*.461+U*.416,Z*.501+U*.317]),.023,AMBER)
	sphere(Z*.501+U*.287,Vector3(.052,.084,.067),CHERRY)
	xf.basis = Basis.IDENTITY

func smile(p: Vector3,width: float):
	var line := PackedVector3Array()
	for j in 9: line.append(p+Z*width*(j-4.)*.25-U*.351*width*sin(PI*j/8.))
	tube(line,.0074,CHERRY,5)

func spring():
	rise(Vector3.ZERO,[[.033,.226],[.079,.22,FERN],[.095,.153,IVY]],12)
	var coil := PackedVector3Array()
	for i in 60:
		var t := i/59.
		var a := t*TAU*3.625
		coil.append(Vector3(.161*cos(a),.077+.411*t,.161*sin(a)))
	tube(coil,.046,CLIP,8)
	var seat := U*.576
	sphere(seat,Vector3(.839,.173,.581),BLUE,18)
	sphere(seat+U*.093,Vector3(.728,.087,.489),SKY,18)
	sphere(seat+U*.154,Vector3(.426,.034,.291),NAVY,16)
	for s: float in [-1.,1.]:
		var loop := PackedVector3Array()
		for j in 14:
			var a := j*PI/13.
			loop.append(seat+Vector3(.598*s,.067+.179*sin(a),cos(a)*.283))
		tube(loop,.056,CLIP,9)
		for end: float in [-1.,1.]:
			sphere(seat+Vector3(s*.597,.055,.288*end),Vector3(.111,.085,.095),BLUE,10)
