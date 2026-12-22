extends "res://../tools/bake_meeting_places.gd"
## Grade-locked paving, paint and flower borders at landmark entrances.
## godot --headless --path game -s ../tools/bake_civic_paths.gd -- --write
const TOWER = preload("res://world/tower_drive.gd")
const LIMESTONE := Color("d7b98d")
const AGGREGATE := Color("dbccad")
const NIGHT_BLUE := Color("264454")
const ASPHALT := Color("777774")
const BUTTER := Color("f8ca64")
const PADS := ["tower_ground"]
const ITEMS := ["tower_border","civic_flag","civic_beds"]

func _initialize():
	material.shader=load(DEST+"ironwork.gdshader")
	var pavement:=ShaderMaterial.new()
	pavement.shader=load(DEST+"mill_paving.gdshader")
	for item in PADS+ITEMS:
		surface=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		xf=Transform3D.IDENTITY
		rng.seed=2475
		call(item)
		surface.index()
		var mesh:=surface.commit()
		mesh.surface_set_material(0,pavement if item in PADS else material)
		var tris:=mesh.get_faces().size()/3
		print("CIVIC ",item," faces=",tris," ",mesh.get_aabb())
		valid=valid and tris>0 and tris<29000
		if "--write" in OS.get_cmdline_user_args():
			valid=(ResourceSaver.save(mesh,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

func patch(x:float,z:float,w:float,d:float,h:float,tint:Color,kind:=0):
	var a:=Vector3(x,h,z)
	tone(tint,kind)
	quad(a,a+X*w,a+X*w+Z*d,a+Z*d,U)

func band(a:Vector3,b:Vector3,w:float,tint:Color):
	var right:=(b-a).normalized().cross(U)*w*.5
	tone(tint)
	quad(a-right,b-right,b+right,a+right,U)

func compass(p:Vector3,r:float,ink:Color,light:Color):
	disk(p,r,ink,48)
	disk(p+U*.005,r*.935,light,48)
	disk(p+U*.009,r*.852,ink,48)
	for j in 8:
		var dir:=X.rotated(U,j*PI/4.)
		var side:=dir.cross(U)*r*.142
		var tip:=p+dir*r*(.77 if j%2==0 else .482)
		tone(light)
		for v in [p,tip,p+dir*.207*r+side]: vertex(v+U*.014,U)
		tone(BUTTER)
		for v in [p,p+dir*.207*r-side,tip]: vertex(v+U*.014,U)
	disk(p+U*.018,r*.098,light,12)

func tower_ground():
	patch(-35.,-18.,70.,31.,.072,ASPHALT,1)
	patch(-48.,9.,100.,55.,.098,Color("676c71"),1)
	patch(-4.16,-18.,8.32,5.12,.135,AGGREGATE,5)
	for i in range(-2,3): patch(i*1.6-.036,-18.,.072,5.,.138,LIMESTONE)
	for i in range(1,4): patch(-4.16,-18.+1.25*i,8.32,.042,.14,LIMESTONE)
	patch(-35.,-12.85,70.,3.75,.112,AGGREGATE,5)
	for side:float in [-1.,1.]:
		patch(4.09*side-.07,-18.,.14,5.,.148,COPPER)
		patch(3.2*side-.061,-18.,.122,5.,.142,NIGHT_BLUE)
		patch(26.63*side-7.58,-12.11,15.16,.113,.118,LIMESTONE)
		for bay in 9:
			patch((7.08+TOWER.BAY*bay)*side-.05,-17.96,.103,4.9,.079,CREAM)
		for j in 4:
			var p:=Vector3(side*(4.55+j*.48),.079,-17.3)
			band(p,p+Vector3(.635*side,0.,.642),.116,CREAM)
	# Cross the lobby threshold over an inlaid compass rose.
	compass(Vector3(0.,.143,-15.5),1.923,NIGHT_BLUE,CREAM)
	# Edge stripe, service road and a dashed path from the student door.
	for j in 2: patch(-46.,16.+j*.43,95.,.182,.106,BUTTER)
	for i in range(-14,15):
		patch(i*3.24,21.3,1.672,.12,.107,CREAM)
	for stand in [-36.,-12.,12.,36.]:
		patch(stand-6.5,32.7,13.,.23,.114,BUTTER)
		patch(stand-.117,32.7,.234,22.48,.108,BUTTER)
		for j in 3:
			patch(stand-.68,38.45+j*.97,1.36,.181,.115,CREAM)
	patch(-48.,55.18,100.,.218,.117,BUTTER)
	for i in 22:
		patch(19.5,12.7+i*.71,2.22,.345,.122,CREAM)

func bed(a:Vector3,b:Vector3,r:float,count:int):
	var dir:=a.direction_to(b)
	var side:=dir.cross(U)*r
	rail(a+U*.054,b+U*.054,2.0*r,.13,Color("7f5c41"))
	for s:float in [-1.,1.]:
		rail(a+side*s+U*.08,b+side*s+U*.08,.107,.26,LIMESTONE)
	for end in [a,b]: rail(end-side+U*.08,end+side+U*.08,.13,.26,LIMESTONE)
	for i in count:
		var p:=a.lerp(b,(i+.5)/count)+U*r*.405+side*rng.randf_range(-.21,.21)
		var size:=rng.randf_range(.808,1.104)*r
		sphere(p,Vector3(size,size*.962,size),LEAVES[i%3],6)
		for j in 7:
			var leaf:=X.rotated(U,j*TAU/7.+i)
			var bend:=p+leaf*size*.556
			var tip:=bend+U*size*rng.randf_range(.692,1.21)+leaf*.128
			var width:=leaf.cross(U)*.138
			tone(LEAVES[1+(i*2+j)%3])
			quad(bend-width,tip+leaf*.169,tip+width,bend+width,leaf+U)
			if (i+2*j)%4>0: continue
			var tint:Color=[Color("ffa848"),CREAM,Color("e65332")][(i/3)%3]
			petunia(tip+U*.048,rng.randf_range(.116,.176),leaf+U*.58,tint)
			sphere(tip+U*.074,Vector3(.043,.05,.044),GOLD,4)

func tower_border():
	for side:float in [-1.,1.]:
		bed(Vector3(4.37*side,.072,-17.82),Vector3(4.37*side,.072,-13.48),.46,7)
		bed(Vector3(32.89*side,.072,-17.63),Vector3(32.89*side,.072,-13.1),.716,6)
		bed(Vector3(19.94*side,.092,-9.51),Vector3(33.44*side,.092,-9.51),.741,15)
		# Poured curbs and brass corner lamps on the pedestrian approach.
		plank(Vector3(side*4.124,.104,-15.5),Vector3(.096,.085,5.),LIMESTONE)
		for z in [-13.55,-17.51]:
			var a:=Vector3(side*3.725,.12,z)
			rise(a,[[0.,.155],[.08,.155,NIGHT_BLUE],[.13,.094,NIGHT_BLUE],[.642,.094,NIGHT_BLUE],
				[.67,.111,BRASS],[.79,.108,CREAM],[.83,.129,BRASS],[.87,.01,NIGHT_BLUE]],9)
			taper(a+U*.668,a+U*.796,.118,.118,10,CREAM,.4,1.76)
		for bay in 8:
			var p:=Vector3((8.55+TOWER.BAY*bay)*side,.135,-13.52)
			plank(p,Vector3(1.536,.12,.191),LIMESTONE)
			for i:float in [-.5,.5]: plank(p+X*i,Vector3(.185,.125,.203),BUTTER)

# Local Z always spans one step, with the top of the walking surface
# at the origin. Slightly inset stone joints are below the brick lip.
func civic_flag():
	plank(-U*.083,Vector3(2.624,.163,.997),Color("d9c4a4"))
	for side:float in [-1.,1.]:
		plank(Vector3(1.269*side,-.062,0.),Vector3(.073,.149,.995),Color("fae3b8"))
		for i in 3:
			var base:=Vector3(1.403*side,-.082,-.333+i*.333)
			plank(base,Vector3(.192,.196,.319),Color("a56245").lightened(i*.091))

# A short pair of boxwood beds either side of the parish path.
func civic_beds():
	for side:float in [-1.,1.]:
		bed(Vector3(2.321*side,.06,-.227),Vector3(2.321*side,.06,-2.608),.50,4)
		var at:=Vector3(2.316*side,0.,-2.311)
		rise(at,[[-.11,.131],[.245,.131,IRON],[.31,.084,IRON],[.91,.084,ENAMEL],
			[.939,.164,BRASS],[.985,.17,BRASS],[1.224,.17,CREAM],[1.258,.197,IRON],[1.367,.026,IRON]],8)
		taper(at+U*.99,at+U*1.222,.172,.172,8,CREAM,.32,.86)
		for i in 4:
			var n:=X.rotated(U,i*PI*.5)*.17
			pipe(at+n+U*.981,at+n+U*1.245,.014,INK,5)
