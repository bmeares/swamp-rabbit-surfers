# Far crowd LOD meshes (instanced beyond the character pool), built once at load: a walking person, a rider on a bicycle and a
# dog. Regions, limb pivots and the sway are described in crowd_lod.gdshader. Models face -Z, feet at y = 0.
extends RefCounted

const SHADER = preload("res://crowd/crowd_lod.gdshader")

# limb: 0 rigid, +-1 legs, +-2 arms (swing sign); pv = pivot (y, z) of the swing
static func _v(st: SurfaceTool, p: Vector3, n: Vector3, region: float, limb: float, pv: Vector2):
	st.set_normal(n)
	st.set_uv(Vector2(region, pv.y))
	st.set_uv2(Vector2(limb, pv.x))
	st.add_vertex(p)

# Godot's front face is clockwise: orient every triangle outward from `ctr` (the primitive's middle), normal outward.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, region: float, limb: float, pv: Vector2, ctr: Vector3):
	var n := (b - a).cross(c - a).normalized()
	if n.dot((a + b + c) / 3.0 - ctr) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	# (a, b, c) is now counter-clockwise seen from outside: emit clockwise
	_v(st, a, n, region, limb, pv)
	_v(st, c, n, region, limb, pv)
	_v(st, b, n, region, limb, pv)

# Tapered n-gon prism from a to b (radii ra at a, rb at b, x stretch sx for flattened torsos).
static func seg(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, region: float, limb := 0.0, pv := Vector2.ZERO, sx := 1.0):
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.RIGHT if absf(ax.dot(Vector3.RIGHT)) < 0.9 else Vector3.UP).normalized()
	var w := ax.cross(u).normalized()
	var mid := (a + b) * 0.5
	var ring_a := []
	var ring_b := []
	for k in sides:
		var t := TAU * (k + 0.5) / sides
		var d := u * cos(t) + w * sin(t)
		d = d.x * Vector3.RIGHT * sx + (d - Vector3.RIGHT * d.x) if sx != 1.0 else d
		ring_a.append(a + d * ra)
		ring_b.append(b + d * rb)
	for k in sides:
		var k2 := (k + 1) % sides
		_tri(st, ring_a[k], ring_b[k], ring_b[k2], region, limb, pv, mid)
		_tri(st, ring_a[k], ring_b[k2], ring_a[k2], region, limb, pv, mid)
		_tri(st, a, ring_a[k2], ring_a[k], region, limb, pv, mid)
		_tri(st, b, ring_b[k], ring_b[k2], region, limb, pv, mid)

static func box(st: SurfaceTool, c: Vector3, s: Vector3, region: float, limb := 0.0, pv := Vector2.ZERO, top_scale := 1.0):
	var h := s * 0.5
	var p: Array[Vector3] = []
	for i in 8:
		var sc := top_scale if (i & 2) else 1.0
		p.append(c + Vector3(h.x * (1 if i & 1 else -1) * sc, h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1) * sc))
	for f in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]:
		_tri(st, p[f[0]], p[f[1]], p[f[2]], region, limb, pv, c)
		_tri(st, p[f[0]], p[f[2]], p[f[3]], region, limb, pv, c)

static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.index()
	return st.commit()

# Smooth closed rings with a separate dye per band. A change in silhouette
# is much more noticeable at 64 m than surface detail.
static func puff(st: SurfaceTool, at: Vector3, radius: Vector3, region: float, sides: int,
		limb := 0., pivot := Vector2.ZERO, cap := -1., lean := 0.):
	var steps := 5 if cap>=0. else 3
	for j in steps:
		var a := PI*(float(j)/steps-.5)
		var b := PI*(float(j+1)/steps-.5)
		var dye := cap if cap>=0. and j>=3 else region
		for i in sides:
			var x := TAU*i/sides
			var y := TAU*(i+1)/sides
			var ns := [Vector3(sin(x)*cos(a),sin(a),cos(x)*cos(a)),
				Vector3(sin(x)*cos(b),sin(b),cos(x)*cos(b)),
				Vector3(sin(y)*cos(a),sin(a),cos(y)*cos(a)),
				Vector3(sin(y)*cos(b),sin(b),cos(y)*cos(b))]
			var corners := [2,1,3] if j==0 else ([0,1,2] if j==steps-1 else [0,1,2,2,1,3])
			for k in corners:
				var d: Vector3 = ns[k]
				var pos := at + radius*d
				pos.z += d.y*lean
				if cap>=0. and j>=3:
					pos.x *= 1.065
					pos.z += d.z*.016
				_v(st,pos,(d/radius).normalized(),dye,limb,pivot)

static func person() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [1.,-1.]:
		var leg := Vector2(.925,0.)
		var arm := Vector2(1.373,0.)
		seg(st,Vector3(.112*s,.991,0),Vector3(.137*s,.092,0),.119,.082,5,1.,s,leg)
		puff(st,Vector3(.137*s,.081,-.057),Vector3(.122,.081,.205),4.,5,s,leg)
		seg(st,Vector3(.204*s,1.422,0),Vector3(.284*s,1.137,0),.101,.083,5,0.,-2.*s,arm)
		seg(st,Vector3(.284*s,1.153,0),Vector3(.314*s,.812,-.033),.073,.062,4,2.,-2.*s,arm)
	puff(st,Vector3(0,1.21,0),Vector3(.295,.327,.221),0.,7,0.,Vector2.ZERO,0.)
	puff(st,Vector3(0,1.653,-.008),Vector3(.28,.302,.274),2.,8,0.,Vector2.ZERO,3.)
	puff(st,Vector3(0,1.665,.141),Vector3(.29,.208,.152),3.,6)
	return _finish(st)

static func tire(st: SurfaceTool, center: Vector3):
	# A hollow rim. The previous solid wheel hid the frame and path.
	for i in 10:
		var a := TAU*i/10.
		var b := TAU*(i+1)/10.
		for side: float in [-1.,1.]:
			var x := Vector3.RIGHT*.021*side
			var u := Vector3(0,sin(a),cos(a))
			var v := Vector3(0,sin(b),cos(b))
			var outer := [center+x+u*.35,center+x+v*.35]
			var inner := [center+x+u*.274,center+x+v*.274]
			_tri(st,inner[0],outer[0],outer[1],5.,0.,Vector2.ZERO,center)
			_tri(st,inner[0],outer[1],inner[1],5.,0.,Vector2.ZERO,center)

static func rider() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hips := Vector2(1.,.0)
	for s: float in [1.,-1.]:
		var x := .112*s
		seg(st,Vector3(x,1.,0),Vector3(x,.71,-.309),.104,.076,4,1.,s,hips)
		seg(st,Vector3(x,.71,-.309),Vector3(x,.352,-.144),.078,.06,4,2.,s,hips)
		puff(st,Vector3(x,.335,-.186),Vector3(.109,.081,.177),4.,4,s,hips)
		seg(st,Vector3(.197*s,1.378,-.249),Vector3(.22*s,1.038,-.572),.079,.051,4,0.)
	puff(st,Vector3(0,1.184,-.124),Vector3(.274,.336,.217),0.,6,0.,Vector2.ZERO,0.,-.157)
	puff(st,Vector3(0,1.614,-.324),Vector3(.257,.289,.266),2.,7,0.,Vector2.ZERO,5.,-.049)
	var back := Vector3(0,.351,.452)
	var front := Vector3(0,.351,-.692)
	var stem := Vector3(0,.921,-.563)
	var seat := Vector3(0,.918,.01)
	var crank := Vector3(0,.319,-.105)
	tire(st,back)
	tire(st,front)
	for tube in [[back,crank],[back,seat],[crank,seat],[crank,stem],[seat,stem],[stem,front]]:
		seg(st,tube[0],tube[1],.032,.026,3,6.)
	box(st,Vector3(0,1.024,-.572),Vector3(.496,.036,.05),5.)
	return _finish(st)

static func dog() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [1.,-1.]:
		for z: float in [-.2,.219]:
			var swing := s * (1. if z<0. else -1.)
			seg(st, Vector3(.078*s,.39,z),Vector3(.081*s,.015,z),.062,.042,3,0.,swing,Vector2(.34,z))
		puff(st,Vector3(.135*s,.583,-.31),Vector3(.065,.137,.063),4.,4)
	puff(st,Vector3(0,.389,.013),Vector3(.159,.188,.413),0.,6)
	puff(st,Vector3(0,.563,-.312),Vector3(.176,.168,.187),0.,6)
	puff(st,Vector3(0,.529,-.45),Vector3(.116,.084,.114),2.,4)
	puff(st,Vector3(0,.551,-.54),Vector3(.049,.044,.052),5.,4)
	seg(st,Vector3(0,.42,.262),Vector3(0,.663,.461),.063,.023,4,0.)
	return _finish(st)

static func material(leg: float, arm: float, rate: float, fixed_rate := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("leg_amp", leg)
	m.set_shader_parameter("arm_amp", arm)
	m.set_shader_parameter("rate", rate)
	m.set_shader_parameter("fixed_rate", fixed_rate)
	return m

# {mesh, material} per far kind
static func kinds() -> Dictionary:
	return {"walk": [person(), material(0.65, 0.55, 4.6)], "bike": [rider(), material(0.5, 0.0, 1.0, 9.0)], "dog": [dog(), material(0.6, 0.0, 6.0)]}
