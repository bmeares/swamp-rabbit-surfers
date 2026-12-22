extends "res://../tools/bake_meeting_places.gd"
## The finger post at the fork north of Unity Park, where the trail to the Swamp Rabbit Cafe leaves the one that runs back into
## the park (placed by world/mill_village.gd). Local +Z faces whoever comes up from the park, the boards point to local -X and
## read from both sides.
## godot --headless --path game -s ../tools/bake_cafe_sign.gd -- --write
const FONT = preload("res://ui/ui_fonts.gd")
const TIP := -1.12
const END := 1.
const HALF := .36
const HIGH := 1.6
const STONE := Color("8d8a80")

func _initialize():
	material.shader = load(DEST+"ironwork.gdshader")
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	cafe_sign()
	surface.index()
	var mesh := surface.commit()
	mesh.surface_set_material(0,material)
	var tris := mesh.surface_get_array_index_len(0)/3
	print("SIGN cafe_sign faces=",tris," ",mesh.get_aabb())
	valid = valid and tris<4000
	if valid and "--write" in OS.get_cmdline_user_args():
		valid = ResourceSaver.save(mesh,DEST+"cafe_sign.res",ResourceSaver.FLAG_COMPRESS)==OK
	quit(0 if valid else 1)

func cafe_sign():
	plank(U*.97,Vector3(.13,2.1,.13),CHERRY)
	plank(U*2.03,Vector3(.19,.05,.19),CEDAR)
	for s: float in [-1.,1.]: board(s)
	rabbit(U*2.055)
	for row in [[Vector3(.17,.02,.1),.15],[Vector3(-.15,.01,.13),.12],[Vector3(-.05,.02,-.17),.14]]:
		sphere(row[0],Vector3(row[1],row[1]*.72,row[1]*.9),STONE,7)

func board(s: float):
	var rim: Array[Vector3] = [Vector3(TIP,0.,0.),Vector3(TIP+.32,HALF,0.),Vector3(END,HALF,0.),Vector3(END,-HALF,0.),Vector3(TIP+.32,-HALF,0.)]
	var near := U*HIGH+Z*s*.066
	var face := U*HIGH+Z*s*.108
	tone(CEDAR,0.,.12)
	for i in 5:
		var a := rim[i]
		var b := rim[(i+1)%5]
		quad(near+a,near+b,face+b,face+a,Vector3(b.y-a.y,a.x-b.x,0.)*-1.)
		for z: Vector3 in [near,face]:
			for p: Vector3 in [Vector3.ZERO,a,b]: vertex(z+p,Z*(s if z==face else -s))
	for y: float in [-.12,.12]:
		plank(face+U*y+X*(END+TIP+.22)*.5,Vector3(END-TIP-.22,.012,.004),INK)
	# A painted line all round, and cream letters: they still read in the shade of the trees.
	for i in 5:
		var a := rim[i]*.9
		var b := rim[(i+1)%5]*.9
		if absf(a.x-b.x)<.01: rail(face+a,face+b,.016,.008,ASPEN)
		else: rail(face+a,face+b,.008,.016,ASPEN)
	letters("Swamp Rabbit",face+Vector3(.04,.125,s*.009),.228,s)
	letters("Cafe",face+Vector3(.04,-.145,s*.009),.228,s)

func letters(words: String,at: Vector3,em: float,s: float):
	var turn := Basis(U,0. if s>0. else PI).scaled(Vector3.ONE*em/SIZE)
	var face := FONT.heading()
	var from := face.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,SIZE).x*-.5
	tone(CREAM)
	for i in words.length():
		if words[i]==" ": continue
		var x := from+face.get_string_size(words.left(i),HORIZONTAL_ALIGNMENT_LEFT,-1,SIZE).x
		var cut := letter(words[i])
		for k: int in cut[Mesh.ARRAY_INDEX]: vertex(at+turn*(cut[Mesh.ARRAY_VERTEX][k]+X*x),Z*s)

# The engine cannot cut a letter whose outline crosses itself, and in this typeface some always do. Take the first of a few
# nearly equal roundings that works.
const SIZE := 64
func letter(ch: String) -> Array:
	for soft: int in [95,75,60,40,20,0]:
		for step: float in [5.,4.,3.,6.,7.]:
			var cut := TextMesh.new()
			cut.font = FONT.face(FONT.FRAUNCES,{"opsz":54,"wght":730,"SOFT":soft,"WONK":1})
			cut.font_size = SIZE
			cut.pixel_size = 1.
			cut.depth = 0.
			cut.curve_step = step
			cut.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			cut.text = ch
			var arrays := cut.get_mesh_arrays()
			if arrays[Mesh.ARRAY_INDEX] and arrays[Mesh.ARRAY_INDEX].size()>12: return arrays
	valid = false
	return []

func rabbit(at: Vector3):
	sphere(at+U*.1,Vector3(.115,.12,.09),ASPEN,9)
	for s: float in [-1.,1.]:
		for z: float in [-1.,1.]:
			sphere(at+Vector3(s*.05,.13,z*.077),Vector3.ONE*.014,INK,5)
		xf = Transform3D(Basis(Z,-s*.2),at+Vector3(s*.045,.17,0.))
		sphere(U*.15,Vector3(.04,.175,.032),ASPEN,7)
		for z: float in [-1.,1.]: sphere(U*.15+Z*z*.02,Vector3(.021,.13,.018),COPPER,6)
		xf = Transform3D.IDENTITY
	for z: float in [-1.,1.]: sphere(at+Vector3(0.,.085,z*.088),Vector3(.018,.013,.012),COPPER,5)
