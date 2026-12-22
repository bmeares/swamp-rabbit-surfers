extends RefCounted
## Folded dogwood leaves, four-bract flowers and riverside meadow clumps.
## Shared between the permanent Falls planting and the photographed foreground.
const U := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const LEAF := ["456f36","597d32","75a23b","92aa3e","547c2d","608e32"]
const GREEN := ["236044","456432","699046","457737","315d3c"]
const FLOWERS := ["f7866d","ffd247","ffedd3","ffbec0","fff5d4"]
var rng := RandomNumberGenerator.new()
var surface := SurfaceTool.new()
var count := 0
var detail := true

func _init(seed_number: int = 864, close := true):
	rng.seed = seed_number
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	detail = close

func finish() -> ArrayMesh:
	surface.index()
	var mesh := surface.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = .88
	m.metallic_specular = .14
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = Color("484323")
	mesh.surface_set_material(0,m)
	return mesh

func vert(p: Vector3, n: Vector3, c: Color):
	surface.set_normal(n)
	surface.set_color(c)
	surface.add_vertex(p)

func tri(a:Vector3,b:Vector3,c:Vector3,n:Vector3,paint:Color):
	vert(a,n,paint)
	if (b-a).cross(c-a).dot(n)>0.:
		vert(c,n,paint)
		vert(b,n,paint)
	else:
		vert(b,n,paint)
		vert(c,n,paint)
	count+=1

func stalk(a:Vector3,b:Vector3,r:float,last:float,tint: Color, sides:=5):
	var along := a.direction_to(b)
	var across := along.cross(U if absf(along.y)<.9 else Z).normalized()
	var paint := tint.srgb_to_linear()
	for i in sides:
		var n := across.rotated(along,i*TAU/sides)
		var m := across.rotated(along,(i+1)*TAU/sides)
		var normal := (m+n).normalized()
		tri(a+n*r,b+n*last,a+m*r,normal,paint)
		if last>0.:
			tri(a+m*r,b+n*last,b+m*last,normal,paint)

func blade(p:Vector3,delta:Vector3,w:float,up:Vector3,tint:Color):
	var wing := up.cross(delta).normalized()
	var normal := delta.cross(wing).normalized()
	var mid := p+delta*.53
	var ridge := mid+normal*w*.38
	var col := tint.srgb_to_linear()
	var high := col*1.2
	for side in [-1.,1.]:
		var q: Vector3 = mid+wing*w*side
		var n: Vector3 = (normal+wing*(.32*side)).normalized()
		if detail:
			var shoulder: Vector3 = p+delta*.26+wing*w*.80*side-normal*w*.06
			tri(p,shoulder,ridge,n,col*.8)
			tri(shoulder,q,ridge,n,col)
			tri(ridge,q,p+delta,n,high)
		else:
			tri(p,q,p+delta,n,col)

func blossom(p: Vector3,r: float,n:Vector3,tint: Color,petals:=4):
	var cross := n.cross(X if absf(n.x)<.9 else U).normalized()
	var shift := rng.randf_range(0.,TAU)
	var color := tint.srgb_to_linear()
	var y := Color("ffad25").srgb_to_linear()
	for i in petals:
		var v := cross.rotated(n,shift+i*TAU/petals)
		var w := n.cross(v)*r*(.475 if petals==4 else .33)
		var end := p+v*r
		var left := p+v*r*.59+w+n*r*.13
		var right := p+v*r*.59-w+n*r*.13
		var h := (n-v*.22).normalized()
		tri(p,left,right,h,color*.86)
		if detail:
			var edge := end+n*r*.19
			var lip := end-v*r*.103+n*r*.07
			tri(left,edge+w*.56,lip,h,color)
			tri(left,lip,right,h,color)
			tri(right,lip,edge-w*.56,h,color)
		else: tri(left,end,right,h,color)
		var a := p+(n+v)*r*.2
		var b := p+(n+v.rotated(n,TAU/petals))*r*.2
		tri(a,b,p+n*r*.38,(n+v*.6).normalized(),y if i%2 else Color("ffdf54").srgb_to_linear())

func dogwood(a: Vector3,b: Vector3,r:float,levels:int):
	var branch := b-a
	var dir := branch.normalized()
	var elbow := a+branch*.44+Vector3(0,rng.randf_range(-.03,.04),.04)
	var bark:=Color("673727") if levels>0 else Color("804e27")
	stalk(a,elbow,r,r*.86,bark)
	stalk(elbow,b,r*.86,r*.49,bark)
	if levels==0:
		var span := clampf(branch.length(),.103,.22)
		var c := rng.randi_range(0,5)
		for j in 8:
			var d := dir.rotated(Z,rng.randf_range(.32,1.73)*(-1 if j%2 else 1))
			d.y-=.44
			d.z+=rng.randf_range(-.32,.47)
			var root := elbow.lerp(b,float(j)/7.)
			blade(root,d.normalized()*span*rng.randf_range(.6,1.1),span*.265,
				(Z+U*rng.randf_range(-.3,1.1)).normalized(),Color(LEAF[(c+j/2)%6]))
		if rng.randf()<.56:
			var n := (Z*.8+U*rng.randf_range(-.76,.9)+X*rng.randf_range(-.67,.9)).normalized()
			blossom(b+Z*.08,span*.386,n,Color("fff4cd") if c>0 else Color("ffc3a0"))
		return
	var fork := dir.rotated(Z,rng.randf_range(-.48,.48))
	for i in 3:
		var grow := (fork.rotated(Z,(i-1)*rng.randf_range(.49,1.02))+Z*rng.randf_range(-.43,.43)).normalized()
		var start := b if i==1 else elbow.lerp(b,rng.randf_range(.07,.94))
		var end := start+grow*branch.length()*rng.randf_range(.48,.74)
		dogwood(start,end,r*.60,levels-1)

func meadow(a: Vector3, radius: float, n: int, flowers: int, pick: int):
	for i in n:
		var delta := Vector3(cos(i*2.4),0,sin(i*2.4))
		var root := a+delta*radius*rng.randf_range(.0,.84)-U*.043
		var color := Color(GREEN[(i+pick)%GREEN.size()])
		var h := radius*rng.randf_range(.53,1.12)
		for j in (8 if detail else 4):
			var ray := delta.rotated(U,j*2.4)
			var up := U*rng.randf_range(.33,.91)
			var size := h*rng.randf_range(.6,1.2)
			blade(root,(ray*.34+up)*size,size*.127,U,color.lightened(j*.017))
		if i>=flowers: continue
		var tip := root+(U+delta*.14)*h*1.09
		if detail:
			stalk(root,tip,.008,.004,color,4)
			blade(root.lerp(tip,.52),delta*h*.34+U*.08,h*.083,U,color)
		var face := (U*.8+Vector3(delta.x*.62,0,.62)).normalized()
		blossom(tip,clampf(h*.193,.036,.16),face,Color(FLOWERS[pick%FLOWERS.size()]),6 if detail else 4)
