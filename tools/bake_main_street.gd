extends SceneTree
## Main Street cast lamp, hanging baskets, cast stone planter and two simplified
## silhouettes. The mesh origins and size agree with the city prop inventory.
## godot --headless --path game -s ../tools/bake_main_street.gd -- --write
const DEST := "res://world/market/"
const IRON := Color("29362f")
const ENAMEL := Color("35483f")
const BRASS := Color("bf8740")
const GOLD := Color("f5c372")
const LEAVES := [Color("315337"),Color("597b32"),Color("75903b"),Color("a2b646")]
const PETALS := [Color("ffbc40"),Color("ed5a42"),Color("fff0cb"),Color("ec7558"),Color("f09984")]
var surface := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
var material := ShaderMaterial.new()
var far := false
var valid := true

func _initialize():
	material.shader = load(DEST + "ironwork.gdshader")
	for item in ["lantern","planter"]:
		for low in [false,true]:
			far = low
			rng.seed = 89123
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			if item == "lantern":
				lamp()
			else:
				planter()
			surface.index()
			var mesh := surface.commit()
			var paint := material
			if item == "lantern":  # its basket makes room for the lens
				paint = ShaderMaterial.new()
				paint.shader = load(DEST + "lantern.gdshader")
			mesh.surface_set_material(0,paint)
			var id: String = item + ("_far" if low else "")
			var tris := mesh.surface_get_array_index_len(0)/3
			print("STREET ",id," triangles=",tris," ",mesh.get_aabb())
			valid = valid and tris < (540 if low else 2800)
			if "--write" in OS.get_cmdline_user_args():
				valid = (ResourceSaver.save(mesh, DEST+id+".res",ResourceSaver.FLAG_COMPRESS)==OK) and valid
	quit(0 if valid else 1)

func tone(tint: Color, glow := 0., polish := 0.):
	surface.set_color(tint.srgb_to_linear())
	surface.set_uv(Vector2(glow,polish))

func vertex(p: Vector3,n: Vector3):
	surface.set_normal(n.normalized())
	surface.add_vertex(p)

func quad(a: Vector3, b: Vector3,c: Vector3,d: Vector3,n: Vector3):
	for p in [a,b,c,a,c,d]: vertex(p,n)

func taper(a: Vector3, b: Vector3, r: float, out: float, sides: int, tint: Color, sheen := .0, light := .0):
	tone(tint,light,sheen)
	var axis := (b-a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x)<.9 else Vector3.FORWARD).normalized()
	var v := axis.cross(u)
	var slope := (r-out)*axis/maxf(.001,a.distance_to(b))
	var p := u
	for i in range(1,sides+1):
		var q := cos(TAU*i/sides)*u + sin(TAU*i/sides)*v
		vertex(a+r*p,p+slope)
		vertex(b+out*p,p+slope)
		vertex(a+r*q,q+slope)
		vertex(a+r*q,q+slope)
		vertex(b+out*p,p+slope)
		vertex(b+out*q,q+slope)
		p=q

func rise(at: Vector3, rings: Array, n: int, paint: float = .61):
	var a: Array=rings[0]
	for i in range(1,rings.size()):
		var b: Array = rings[i]
		taper(at+Vector3.UP*a[0],at+Vector3.UP*b[0],a[1],b[1],n,b[2],paint)
		a=b

func sphere(at: Vector3,size: Vector3,col: Color,n:=6):
	tone(col)
	var u := Vector3.RIGHT
	var height := Vector3.UP * .42
	for i in range(1,n+1):
		var v := Vector3(cos(TAU*i/n),0,sin(TAU*i/n))
		var a := u*.912
		var b := v*.912
		if not far:
			for d in [a+height,a-height,b-height,a+height,b-height,b+height]:
				vertex(at+d*size,d)
		for cap in [Vector3.UP,Vector3.DOWN]:
			var rise: Vector3 = cap*.42 if not far else Vector3.ZERO
			vertex(at+(a+rise)*size,a+rise)
			vertex(at+(b+rise)*size,b+rise)
			vertex(at+cap*size,cap)
		u=v

func petunia(at: Vector3,r:float,dir:Vector3,col:Color):
	var n := (dir + Vector3.UP*.54).normalized()
	var a := n.cross(Vector3.UP).normalized()
	var b := n.cross(a)
	var c := at+n*r*.13
	tone(col)
	var u := at+a*r*.61
	for i in range(1,21):
		var t := TAU*i/20.
		var radial := cos(t)*a+sin(t)*b
		var span := .64 if i%4==0 else (.87 if i%2 else .98)
		var tip := at+radial*r*span+n*r*(span-.64)*.48
		vertex(at-n*.1*r,n)
		vertex(u,n+radial*.15)
		vertex(tip,n+radial*.15)
		u=tip
	tone(GOLD)
	for i in 5:
		vertex(c,n)
		for j in [i,i+1]:
			vertex(c+(cos(TAU*j/5)*a+sin(TAU*j/5)*b)*r*.27,n)

func spray(c: Vector3, radius: float, drop: float, variant: int):
	sphere(c,Vector3(radius*1.12,.22,radius),LEAVES[(variant+1)%3],7)
	var count := 6 if far else 10
	for i in count:
		var angle := TAU*i/count + .49*variant
		var dir := Vector3(cos(angle),0,sin(angle))
		var r := radius*rng.randf_range(.71,1.08)
		var t := c+dir*r + Vector3.UP*rng.randf_range(-.061,.067)
		var mid := c+dir*r*.61+Vector3.UP*.147
		var col: Color = PETALS[(i+variant*2)%PETALS.size()]
		if far:
			sphere(t+Vector3.UP*.121,Vector3(.139,.106,.15),col,4)
			continue
		sphere(t,Vector3(.153,.123,.137),LEAVES[(i+variant)%4],5)
		sphere(mid,Vector3(.163,.126,.151),LEAVES[(i+1)%4],4)
		if i%2==0:
			var end := t+dir*.09-Vector3.UP*drop*rng.randf_range(.48,1.)
			taper(t,end,.024,.012,3,LEAVES[0])
			var axis := dir.cross(Vector3.UP)
			for j in 5:
				var e := t.lerp(end,(j+1)*.18)
				var side := (1.-2.*float(j%2))*axis
				tone(LEAVES[(j+i)%3+1])
				quad(e,e+side*.052+Vector3.UP*.024,e+side*.123-Vector3.UP*.038+dir*.046,e-Vector3.UP*.064,dir+Vector3.UP*.21)
		petunia(t+dir*.12+Vector3.UP*.087,rng.randf_range(.071,.124),dir,col)
		if i%2: petunia(mid+Vector3.UP*.115,.094,dir+Vector3.UP*1.2,PETALS[(i+2)%5])

func lamp():
	var base := Vector3.ZERO
	if far:
		rise(base,[[0.,.205],[.48,.102,IRON],[4.48,.07,IRON],[4.57,.195,ENAMEL]],6)
	else:
		rise(base,[[0.,.235],[.06,.232,IRON],[.077,.193,ENAMEL],[.12,.183,BRASS],
			[.44,.143,IRON],[.48,.171,BRASS],[.56,.151,ENAMEL],[.67,.092,IRON],
			[3.33,.068,IRON],[3.38,.096,BRASS],[3.48,.096,IRON],[3.52,.068,BRASS],
			[4.27,.064,IRON],[4.32,.085,BRASS],[4.42,.091,IRON],[4.59,.252,ENAMEL],
			[4.62,.245,BRASS]],10)
		# A cast scrolled corbel, the brass mounting stud and fluted base.
		for j in 8:
			var dir := Vector3(cos(j*TAU/8),0,sin(j*TAU/8))
			taper(dir*.179+Vector3.UP*.132,dir*.141+Vector3.UP*.439,.017,.013,4,ENAMEL)
		var a := Vector3(.07,3.06,0.)
		for j in range(1,8):
			var angle := j*PI*.5/7
			var b := Vector3(.436-.37*cos(angle),3.06+.37*sin(angle),0)
			taper(a,b,.018,.018,4,ENAMEL)
			a=b
		sphere(Vector3(.791,3.438,0.),Vector3(.057,.055,.054),BRASS)
	taper(Vector3.UP*4.598,Vector3.UP*5.157,.19,.279,6,Color("ffda8b"),.64,.89)
	rise(base,[[5.146,.285],[5.19,.351,IRON],[5.28,.24,ENAMEL],[5.45,.092,IRON],[5.52,.017,BRASS]],6 if far else 10)
	for i in 6:
		var dir := Vector3(sin(TAU*i/6),0,cos(TAU*i/6))
		taper(Vector3.UP*4.59+dir*.194,Vector3.UP*5.16+dir*.286,.022,.024,4,IRON)
	if not far:
		sphere(Vector3.UP*5.504,Vector3(.069,.088,.069),GOLD,8)
		rise(base,[[5.135,.289],[5.166,.315,BRASS]],6)
	var basket := Vector3(.70,0,0)
	taper(Vector3.UP*3.43,Vector3(.79,3.43,0.),.033,.029,5,IRON)
	for i in 3:
		var dir := Vector3(sin(TAU*i/3),0,cos(TAU*i/3))
		taper(basket+Vector3.UP*3.425,basket+dir*.348+Vector3.UP*2.725,.012,.015,3,IRON)
	rise(basket,[[2.401,.019],[2.475,.233,Color("5a3622")],[2.735,.366,Color("995133")],[2.79,.382,BRASS]],6 if far else 10,.18)
	spray(basket+Vector3.UP*2.831,.366,.51,3)

func planter():
	# Low cast-stone planter with a recessed plinth. Flower heads soften
	# the corners while staying inside the original walking clearance.
	var box:=BoxMesh.new()
	var arr := box.get_mesh_arrays()
	for layer in [[.119,1.92,.238,1.02,"896650"],[.413,2.01,.47,1.12,"bc9973"],
			[.642,2.046,.058,1.174,"93674a"],[.711,2.17,.087,1.282,"e5cba4"],
			[.752,1.94,.037,1.09,"5d4937"]]:
		tone(Color(layer[4]))
		for i in arr[Mesh.ARRAY_INDEX]:
			var p:Vector3=arr[Mesh.ARRAY_VERTEX][i]*Vector3(layer[1],layer[2],layer[3])
			vertex(p+Vector3.UP*layer[0],arr[Mesh.ARRAY_NORMAL][i])
	for i in 3:
		var at := Vector3((i-1)*.627,.856+.045*(i%2),.03)
		spray(at,.423,.352,i)
		if not far:
			for j in 8:
				var t := j*TAU/8.
				var d := Vector3(sin(t),0,cos(t))
				var l := d.cross(Vector3.UP)
				var tip := at+d*.42+Vector3.UP*rng.randf_range(.27,.46)
				tone(LEAVES[j%3+1])
				var bend := (at+tip)*.5+Vector3.UP*.126
				quad(at,bend+l*.077,tip,bend-l*.077,d+Vector3.UP*.5)
