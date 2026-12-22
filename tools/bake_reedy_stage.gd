extends "res://../tools/bake_meeting_places.gd"
## Lower Amphitheater, western bank, Falls Park. One indexed opaque surface,
## with an independent simple step collider, oriented toward the grass.
## godot --headless --path game -s ../tools/bake_reedy_stage.gd -- --write
const SITE = preload("res://world/reedy_stage.gd")
const SLATE := [Color("b6aa92"), Color("c6bca5"), Color("c6b59b"), Color("c9c0ab"), Color("b6ad9c")]
const ROCK := [Color("897662"), Color("856b54"), Color("856f60"), Color("93785f"), Color("89776a")]
const MARL := Color("6b594a")
const LICHEN := Color("98a948")
const IVORY := Color("f8dfb3")
const TURF := Color("688556")
const STEP := SITE.RISER
const EDGE := SITE.RIM
const TICK := TAU/SITE.STEPS
var faces := PackedVector3Array()

func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	batch(SITE.FLOOR, 28000, build_circle)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	print("STAGE shell ",faces.size()/3," triangles")
	valid = valid and faces.size()==SITE.STEPS*33
	if "--write" in OS.get_cmdline_user_args():
		valid = ResourceSaver.save(shape,DEST+SITE.FLOOR+"_collision.res",ResourceSaver.FLAG_COMPRESS)==OK and valid
	quit(int(not valid))

func batch(label:String,budget:int,make:Callable):
	xf=Transform3D.IDENTITY
	surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	rng.seed=29179
	make.call()
	surface.index()
	var mesh:=surface.commit()
	mesh.surface_set_material(0,material)
	var n:=mesh.surface_get_array_index_len(0)/3
	valid=valid and n>0 and n<=budget
	print("STAGE ",label," ",n," triangles ",mesh.get_aabb())
	if "--write" in OS.get_cmdline_user_args():
		valid = ResourceSaver.save(mesh,DEST+label+".res",ResourceSaver.FLAG_COMPRESS)==OK and valid

func pt(angle:float,r:float,h:float)->Vector3:
	return Vector3(cos(angle)*r,h,sin(angle)*r)

func arc(a:float,b:float,ri:float,ro:float,h:float,col:Color,shine:=0.):
	tone(col,0.,shine)
	quad(pt(a,ri,h),pt(a,ro,h),pt(b,ro,h),pt(b,ri,h),U)

func fascia(a:float,b:float,r:float,start:float,end:float,col:Color):
	tone(col)
	quad(pt(a,r,start),pt(b,r,start),pt(b,r,end),pt(a,r,end),pt(.5*(a+b),1.,0.))

func shell(ri:float,ro:float,y:float,drop:float):
	for i in SITE.STEPS:
		var a:=i*TICK
		var b:=a+TICK
		var l:=pt(a,ri,y)
		var r:=pt(b,ri,y)
		var u:=pt(a,ro,y)
		var v:=pt(b,ro,y)
		faces.append_array(PackedVector3Array([l,u,v]))
		if ri>0.: faces.append_array(PackedVector3Array([l,v,r]))
		faces.append_array(PackedVector3Array([u-U*drop,v-U*drop,v,u-U*drop,v,u]))

# A bevel on the sun-facing outer edge and a thin mortar bed. The landing
# slabs share boundaries, so a wheel never snags an individual flagstone.
func stone(a:float,b:float,ri:float,ro:float,y:float,h:float,tint:Color):
	var mid:=(b+a)*.5
	var n:=pt(mid,1.,0.)
	var bevel:=minf(h*.28,.017)
	a+=.007/ro; b-=.007/ro
	arc(a,b,ri,ro-bevel,y,tint)
	tone(tint.lightened(.145))
	quad(pt(a,ro-bevel,y),pt(a,ro,y-bevel),pt(b,ro,y-bevel),pt(b,ro-bevel,y),(n+U).normalized())
	fascia(a,b,ro,y-h,y-bevel,tint.darkened(.24))
	tone(tint.darkened(.35))
	for end in [a,b]:
		var s:=pt(end,ri,y-h)
		var t:=pt(end,ro,y-h)
		quad(s,t,t+U*(h-bevel),s+U*h,pt(end+PI*.5,1.,0.)*(1. if end==b else -1.))

func build_circle():
	shell(0.,SITE.SECOND,STEP*2.,STEP)
	shell(SITE.SECOND,SITE.FIRST,STEP,STEP)
	shell(SITE.FIRST,EDGE,0.,.19)
	for i in SITE.STEPS:
		var a:=i*TICK
		var b:=a+TICK
		# Fine, flush rings in the turf pick up the sun without extra texture.
		tone(TURF)
		vertex(U*(STEP*2.),U)
		vertex(pt(a,2.81,STEP*2.),U)
		vertex(pt(b,2.81,STEP*2.),U)
		for j in 6:
			arc(a,b,2.81+j*.765,2.81+(j+1)*.765,STEP*2.,TURF.lightened(.034 if j%2 else 0.))
		arc(a,b,7.4,7.485,STEP*2.,Color("42614b"))
		# Two historic stone lips and the surrounding civic walk.
		fascia(a,b,SITE.SECOND-.017,STEP-.015,STEP*2.-.017,MARL)
		fascia(a,b,SITE.FIRST-.017,-.015,STEP-.018,MARL)
		arc(a,b,7.485,EDGE,-.018,MARL)
		arc(a,b,7.485,SITE.FIRST-.017,STEP-.018,MARL)
		arc(a,b,7.476,SITE.SECOND-.017,STEP*2.-.018,MARL)
		stone(a,b,7.475,SITE.SECOND,STEP*2.,STEP,SLATE[rng.randi_range(0,4)])
		stone(a+.5*TICK,b+.5*TICK,SITE.SECOND-.012,SITE.FIRST,STEP,STEP,SLATE[rng.randi_range(0,4)])
		arc(a,b,SITE.FIRST-.012,8.48,.001,Color("836850"))
		arc(a,b,8.48,8.54,.003,SLATE[1])
		arc(a,b,8.54,11.21,-.001,Color("9e9382"))
		for j in 4:
			var x:=8.54+j*.665
			var offset:=TICK*.5 if j%2 else 0.
			var color:=Color("cec5b1").darkened(rng.randf_range(.0,.068))
			arc(a+offset+.00066,b+offset-.00066,x+.009,x+.655,.003,color)
		arc(a,b,11.2,11.254,.004,Color("8c7660"))
		stone(a,b,11.252,EDGE,.009,.148,SLATE[rng.randi_range(0,4)])
		fascia(a,b,EDGE-.017,-.95,-.031,ROCK[i%5])
		# Set a few little brass starbursts flush with the four main steps.
		if i%12==0:
			var at:=pt(a,8.827,.006)
			xf=Transform3D(Basis(U,-a),at)
			for ray in 8:
				var axis:=Basis(U,ray*PI/4.)
				var radius:=.202 if ray%2==0 else .103
				tone(Color("947549"),0.,.44)
				vertex(Vector3.ZERO,U)
				vertex(axis*(X*.052-Z*.042),U)
				vertex(axis*X*radius,U)
				tone(GOLD,0.,.62)
				vertex(Vector3.ZERO,U)
				vertex(axis*X*radius,U)
				vertex(axis*(X*.052+Z*.042),U)
			disk(U*.002,.048,IVORY,10)
			xf=Transform3D.IDENTITY
	# Two small stepped limestone beds set into the grassy wings. South
	# and east remain accessible on foot and by bike during a performance.
	for flank:float in [-1.,1.]:
		for i in 13:
			var a:=PI*1.50+flank*(.33+TICK*i)
			var b:=a+absf(TICK)
			for j in 2:
				stone(a,b,11.496,12.18,.17*j+.143,.172,ROCK[rng.randi_range(0,4)])
			stone(a,b,11.47,12.21,.39,.083,SLATE[i%5])
			for j in 2:
				var tip:=pt(lerpf(a,b,.24+.51*j),11.84,.38)
				sphere(tip,Vector3(.294,.22,.294),LEAVES[rng.randi_range(0,2)],6)
				for k in 4:
					var p:=tip+Vector3(rng.randf_range(-.19,.19),rng.randf_range(.14,.248),rng.randf_range(-.17,.17))
					sphere(p,Vector3(.076,.057,.076),[IVORY,Color("ffa78c"),Color("f37a6f")][i%3],4)
