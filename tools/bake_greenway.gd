extends "res://../tools/bake_meeting_places.gd"
## Rail panels and lamps on the trail below Church Street.
## The lamp mounts on the river side of the black timber rails.
## godot --headless --path game -s ../tools/bake_greenway.gd -- --write
func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	for item in ["greenway_rail","bank_rail","greenway_lamp","slow_zone"]:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		rng.seed = 48619
		call(item)
		surface.index()
		var mesh := surface.commit()
		mesh.surface_set_material(0,material)
		var tris := mesh.surface_get_array_index_len(0)/3
		print("GREENWAY ",item," faces=",tris," ",mesh.get_aabb())
		valid = valid and tris>0 and tris<1100
		if "--write" in OS.get_cmdline_user_args():
			valid = (ResourceSaver.save(mesh,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

const TAR := Color("302f2a")
const WOOD := Color("433d34")
const RIDGE := Color("725741")
const REFLECTOR := Color("f5d791")

# The bays are two metres between centres. Structure along +X with the
# fasteners and reflective tabs on the path side (+Z).
func greenway_rail():
	var root := -X*.993
	plank(root+U*.45,Vector3(.157,1.63,.153),TAR)
	plank(root+U*1.223,Vector3(.18,.11,.172),INK)
	plank(root+U*1.281,Vector3(.182,.023,.174),RIDGE)
	for i in 4:
		var at := U*(.235+.279*i)+Z*.101
		plank(at,Vector3(2.025,.163,.066),WOOD if i%2 else TAR)
		plank(at+U*.082,Vector3(2.025,.013,.071),RIDGE)
		disk(at+Z*.034-X*.966,.017,BRASS,5,Z)
	plank(U*1.191+Z*.098,Vector3(2.022,.062,.144),WOOD)
	plank(root+Vector3(.028,.928,.103),Vector3(.056,.063,.026),REFLECTOR,Basis.IDENTITY,.28)

# The south bank is a metre above the path under the traffic deck.
# Extend the joints into the fill so the reveal follows the surveyed grade.
func bank_rail():
	greenway_rail()
	plank(Vector3(0.,-.784,-.064),Vector3(2.004,1.54,.248),Color("5e544b"))
	const BLOCKS := [Color("ab927c"),Color("988570"),Color("917761"),Color("b29b87"),Color("9e856e")]
	for course in 5:
		var left := -1.
		while left<.998:
			var right := minf(1.,left+rng.randf_range(.412,.775))
			if right>.772: right=1.
			var shade : Color = BLOCKS[rng.randi_range(0,4)]
			var p := Vector3(.5*(left+right),-.23-.31*course,.023+rng.randf_range(-.012,.012))
			plank(p,Vector3(right-left-.019,.29,.169),shade)
			left = right
	plank(Vector3(0.,-.047,-.022),Vector3(2.013,.093,.312),Color("ab9882"))
	plank(Vector3(0.,.01,-.022),Vector3(2.012,.018,.312),Color("d3b89d"))

func greenway_lamp():
	var stem := Color("273234")
	taper(-U*.65,U*.17,.108,.104,8,stem)
	taper(U*.132,U*.219,.115,.091,8,STEEL_SHADE)
	pipe(U*.208,U*2.125,.055,stem,9)
	for h in [.24,1.156,1.99,2.106]:
		taper(U*h,U*(h+.045),.077,.077,8,BRASS)
	# Cast tulip collar and handle, four glass panels and a flared cap.
	taper(U*2.107,U*2.225,.071,.148,8,stem)
	taper(U*2.211,U*2.263,.16,.164,8,COPPER)
	taper(U*2.26,U*2.57,.125,.213,8,Color("ffdc8e"),.18,1.7)
	for i in 4:
		var radial := X.rotated(U,TAU*i/4.+.28)
		pipe(U*2.213+radial*.141,U*2.567+radial*.227,.022,stem)
	taper(U*2.556,U*2.605,.264,.269,8,stem)
	taper(U*2.602,U*2.718,.274,.081,8,STEEL_SHADE)
	taper(U*2.71,U*2.761,.071,.026,8,BRASS)

const STEEL_SHADE := Color("48544d")

func slow_zone():
	pipe(-U*.332,U*2.49,.047,IRON,8)
	for side: float in [-1.,1.]:
		var banner := U*2.143+Z*.058*side
		plank(banner,Vector3(.917,.772,.068),ENAMEL)
		plank(banner+Z*.036*side,Vector3(.866,.718,.025),IVY)
		plank(banner+Z*.056*side-U*.291,Vector3(.853,.126,.023),Color("abc343"))
		for i in 4:
			plank(banner+Z*.056*side+Vector3((i-1.5)*.176,.267,0),Vector3(.123,.036,.021),SUN,Basis(Z,-.37))
