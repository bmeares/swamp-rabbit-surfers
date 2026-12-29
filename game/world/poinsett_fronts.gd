extends RefCounted
## 104 S Main, looking in from South Main Street. Based on the Greenville
## public art survey (Il Porcellino, Interval: Mountain) and the measured
## main_st_block courtyard. Local origin is the NW inside corner.
const ENTRY := 12.36
const LIMESTONE := Color("e9dfcd")
const GRANITE := Color("262731")
const REVEAL := Color("141c26")
const SILVER := Color("d2dbe2")
const PEWTER := Color("7d8b98")
const WHITE := Color("f9f4e5")
# court_square.gdshader finish numbers
const STONE := 3
const SHOP := 5
const LAMP := 7
const METAL := 8
const FLUTES := 9
const GLASS := 13

static func build(root: Node3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Each wall's +X runs left to right as seen from the plaza. The two
	# returns splay by ~13 cm along their length in the surveyed shell.
	var west := Wall.new(surface, Vector3(0,0,ENTRY), Vector3.FORWARD)
	west.bays(-9.70,-4.12,[-6.36],2.24,7.62)
	west.bays(4.12,12.36,[5.94,9.92],2.18,7.62)
	west.block(-4.12,4.12,8.26,9.24,.08,.31,LIMESTONE,STONE)
	west.crown(-9.70,12.36)
	_entrance(west)

	var north := Wall.new(surface, Vector3.ZERO, Vector3(1,0,-.0076))
	north.bays(0,16.56,[2.63,7.28,11.93],2.34,7.62)
	north.crown(0,16.56)

	var south := Wall.new(surface, Vector3(16.74,0,22.196), Vector3(-1,0,-.0079))
	# Lower restaurant wing along the umbrella terrace.
	south.bays(0,16.74,[2.96,8.37,13.78],4.24,5.34,true)
	south.block(0,16.74,6.70,6.80,.08,.36,PEWTER)
	south.block(0,16.74,6.80,7.14,.08,.41,LIMESTONE,STONE)

	surface.index()
	var front := MeshInstance3D.new()
	front.name = "PoinsettCourtyardFronts"
	front.mesh = surface.commit()
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://world/court_square.gdshader")
	front.material_override = finish
	front.visibility_range_end = 220
	root.add_child(front)

# Build all three elevations in the same opaque surface. Dimensions are
# left/right, bottom/top and depth from the surveyed wall into the court.
class Wall:
	var st: SurfaceTool
	var frame: Transform3D

	func _init(surface: SurfaceTool, origin: Vector3, along: Vector3) -> void:
		st = surface
		var right := along.normalized()
		frame = Transform3D(Basis(right,Vector3.UP,right.cross(Vector3.UP)),origin)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, finish := 0, seed := 0.0) -> void:
		st.set_normal(frame.basis * (b-a).cross(c-a).normalized())
		st.set_color(tint)
		st.set_uv2(Vector2(finish/16.0,seed))
		var points := [frame*a,frame*b,frame*c,frame*d]
		const UVS := [Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]
		for i in [0,2,1,0,3,2]:
			st.set_uv(UVS[i])
			st.add_vertex(points[i])

	func panel(a: float, b: float, y: float, h: float, z: float, tint: Color, finish := 0, seed := 0.0) -> void:
		quad(Vector3(a,y,z),Vector3(b,y,z),Vector3(b,h,z),Vector3(a,h,z),tint,finish,seed)

	# Omit hidden backs. Side faces are the cut stone or metal reveals.
	func block(a: float, b: float, y: float, h: float, back: float, z: float, tint: Color, finish := 0) -> void:
		panel(a,b,y,h,z,tint,finish)
		var side := tint.darkened(.17)
		quad(Vector3(a,y,back),Vector3(a,y,z),Vector3(a,h,z),Vector3(a,h,back),side)
		quad(Vector3(b,y,z),Vector3(b,y,back),Vector3(b,h,back),Vector3(b,h,z),side)
		quad(Vector3(a,h,z),Vector3(b,h,z),Vector3(b,h,back),Vector3(a,h,back),tint)
		quad(Vector3(a,y,back),Vector3(b,y,back),Vector3(b,y,z),Vector3(a,y,z),tint.darkened(.33))

	func glazing(a: float, b: float, y: float, h: float, cols: int, rows: int, seed: float, terrace := false) -> void:
		var step := (b-a)/cols
		var bottom := y
		if terrace:
			bottom = lerpf(y,h,2.0/rows)
			panel(a,b,y,bottom,.129,Color("445769"),SHOP,.59)
		for i in cols:
			var left := a+i*step
			panel(left,left+step,bottom,h,.129,REVEAL,GLASS,seed+.055*(i%2))
		for i in cols+1:
			var x := a+i*step
			block(x-.031,x+.031,y,h,.13,.176,SILVER,METAL)
		for i in range(1,rows):
			var crossbar := lerpf(y,h,float(i)/rows)
			panel(a,b,crossbar-.027,crossbar+.027,.157,SILVER,METAL)

	func bays(left: float, right: float, centers: Array, width: float, top: float, terrace := false) -> void:
		var sill := .39 if terrace else .95
		var head := 6.70 if terrace else 9.24
		block(left,right,-.2,sill-.09,.06,.33,GRANITE,STONE)
		block(left,right,sill-.09,sill,.06,.37,Color("383940"),METAL)
		block(left,right,top,head,.06,.31,LIMESTONE,STONE)
		var start := left
		for center: float in centers:
			var a := center-width*.5
			var b := center+width*.5
			block(start,a,sill,top,.06,.31,LIMESTONE,STONE)
			glazing(a+.045,b-.045,sill,top-.09,4 if terrace else 2,3 if terrace else 5,.61 if terrace else .39,terrace)
			panel(a,a+.045,sill,top,.16,REVEAL)
			panel(b-.045,b,sill,top,.16,REVEAL)
			panel(a,b,top-.09,top,.129,REVEAL)
			start = b
		block(start,right,sill,top,.06,.31,LIMESTONE,STONE)

	func crown(left: float, right: float) -> void:
		block(left,right,9.24,9.31,.06,.344,PEWTER)
		block(left,right,9.31,9.65,.06,.39,LIMESTONE)
		block(left,right,9.65,10.22,.06,.34,LIMESTONE)
		var count := roundi((right-left)/.33)
		for i in count:
			var x := lerpf(left,right,(i+.5)/count)
			panel(x-.024,x+.024,9.65,10.22,.36,Color("c4bbaa"))
		block(left,right,10.22,10.4,.06,.44,WHITE)

static func _entrance(w: Wall) -> void:
	# Five tall lights over three glazed doors. The black granite surround
	# steps inward twice between its projecting face and the aluminum frame.
	w.glazing(-2.55,2.55,3.06,7.45,5,3,.644)
	w.block(-4.12,4.12,7.45,8.26,.09,.372,GRANITE,STONE)
	w.block(-3.65,3.65,8.26,8.47,.31,.372,GRANITE,STONE)
	w.block(-.58,.58,7.45,8.58,.31,.412,GRANITE,STONE)
	for s: float in [-1.0,1.0]:
		var x := 3.57*s
		w.block(x-.55,x+.55,-.15,7.45,.07,.372,GRANITE,STONE)
		w.block(2.885*s-.135,2.885*s+.135,-.15,7.45,.08,.31,REVEAL)
		w.block(2.65*s-.1,2.65*s+.1,-.15,7.45,.08,.236,GRANITE,STONE)
		_sconce(w,3.635*s)
		_side_door(w,2.04*s,s)
		_pier(w,1.17*s)
	# Glass leaves, kick plates and push bars on a flush threshold.
	for s: float in [-1.0,1.0]:
		var x := .405*s
		w.panel(x-.405,x+.405,0,2.39,.136,REVEAL,GLASS,.68+.015*s)
		w.panel(x-.405,x+.405,.035,.29,.163,SILVER,METAL)
		w.panel(x-.405,x+.405,.64,.77,.163,SILVER,METAL)
		w.block(x-.393,x+.393,1.05,1.087,.136,.238,PEWTER,METAL)
	w.block(-.033,.033,0,2.39,.135,.194,SILVER,METAL)
	w.block(-.81,.81,2.39,3.06,.10,.265,PEWTER,METAL)
	w.block(-.768,.768,2.455,2.992,.26,.291,WHITE)
	_lettering(w,"104 SOUTH MAIN STREET",2.643,1.41,.124)
	_lettering(w,"TD Bank",2.856,.463,.108)

static func _side_door(w: Wall, x: float, side: float) -> void:
	w.panel(x-.51,x+.51,0,2.42,.134,REVEAL,GLASS,.33)
	for edge: float in [-.46,.46]:
		w.block(x+edge-.05,x+edge+.05,0,2.42,.126,.216,SILVER,METAL)
	w.panel(x-.41,x+.41,0,.28,.20,SILVER,METAL)
	w.panel(x-.41,x+.41,.74,.86,.20,SILVER,METAL)
	w.panel(x-.41,x+.41,2.23,2.42,.20,SILVER,METAL)
	for y: float in [.9,1.0,1.1]:
		w.block(x-.443,x+.443,y,y+.025,.215,.25,SILVER,METAL)
	var handle := x-.334*side
	w.block(handle-.019,handle+.019,.21,1.17,.244,.283,SILVER,METAL)
	w.block(x-.51,x+.51,2.42,3.06,.11,.224,SILVER,METAL)
	for i in 3:
		var a := x-.465+.31*i
		w.panel(a,a+.31,2.49,2.99,.241,Color("b8bfc2"),FLUTES,1.)

static func _pier(w: Wall, x: float) -> void:
	w.block(x-.36,x+.36,0,3.06,.08,.219,SILVER,METAL)
	for i in 3:
		var r := .304-.058*i
		w.block(x-r,x+r,.21,2.76+.135*i,.216+i*.023,.244+i*.023,SILVER,METAL)
	w.block(x-.051,x+.051,2.69,3.34,.286,.331,WHITE,METAL)
	# The two small plaques have a silver fan in a vertical cartouche.
	w.block(x-.132,x+.132,1.16,1.82,.29,.322,PEWTER,METAL)
	for i in 5:
		var t := (i-2)*.045
		var foot := x+t*.22
		w.quad(Vector3(foot-.004,1.26,.337),Vector3(foot+.004,1.26,.337),
			Vector3(x+t+.012,1.69-absf(t),.337),Vector3(x+t-.012,1.69-absf(t),.337),WHITE)
	for y: float in [1.21,1.74]:
		w.panel(x-.108,x+.108,y,y+.025,.34,SILVER)

static func _sconce(w: Wall, x: float) -> void:
	# Half-round frosted glass with two metal bands at each end.
	const Y := [2.36,2.40,2.42,2.45,3.10,3.13,3.15,3.19]
	w.block(x-.135,x+.135,2.36,3.19,.37,.397,REVEAL)
	for i in 8:
		var a := PI*i/8.0
		var b := PI*(i+1)/8.0
		var left := Vector3(x-.135*cos(a),0,.403+.135*sin(a))
		var right := Vector3(x-.135*cos(b),0,.403+.135*sin(b))
		# The end caps meet the face of the backplate.
		var lo := Vector3.UP*2.36
		var hi := Vector3.UP*3.19
		var back_left := Vector3(left.x,0,.397)
		var back_right := Vector3(right.x,0,.397)
		w.quad(back_left+lo,back_right+lo,right+lo,left+lo,PEWTER,METAL)
		w.quad(left+hi,right+hi,back_right+hi,back_left+hi,PEWTER,METAL)
		for j in 7:
			var low: Vector3 = Vector3.UP*Y[j]
			var high: Vector3 = Vector3.UP*Y[j+1]
			var lit := j%2 == 1
			w.quad(left+low,right+low,right+high,left+high,WHITE if lit else PEWTER,LAMP if lit else METAL)

static func _lettering(w: Wall, words: String, y: float, width: float, height: float) -> void:
	# Use the engine's built-in outline font. At this size a coarse curve
	# step suffices. Fold the flat letters into the opaque wall draw.
	var letters := TextMesh.new()
	letters.text = words
	letters.font_size = 64
	letters.curve_step = 4.0
	letters.depth = 0
	var bounds := letters.get_aabb()
	var center := bounds.get_center()
	w.st.set_normal(w.frame.basis.z)
	w.st.set_color(REVEAL)
	w.st.set_uv(Vector2.ZERO)
	w.st.set_uv2(Vector2.ZERO)
	for point: Vector3 in letters.get_faces():
		var p := point-center
		w.st.add_vertex(w.frame * Vector3(p.x*width/bounds.size.x,y+p.y*height/bounds.size.y,.313))
