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

static func person(skating := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [1.,-1.]:
		var leg := Vector2(.925,0.)
		var arm := Vector2(1.373,0.)
		seg(st,Vector3(.112*s,.991,0),Vector3(.137*s,.092,0),.119,.082,5,1.,s,leg)
		puff(st,Vector3(.137*s,.081,-.057),Vector3(.122,.081,.205),4.,5,s,leg)
		seg(st,Vector3(.204*s,1.422,0),Vector3(.284*s,1.137,0),.101,.083,5,0.,-2.*s,arm)
		seg(st,Vector3(.284*s,1.153,0),Vector3(.314*s,.812,-.033),.073,.062,4,0. if skating else 2.,-2.*s,arm)
		if skating:
			puff(st,Vector3(.314*s,.822,-.033),Vector3(.09,.11,.09),5.,6,-2.*s,arm)
			seg(st,Vector3(.137*s,.018,-.22),Vector3(.137*s,.018,.09),.024,.024,5,5.,s,leg)
	if skating:
		puff(st,Vector3(0,1.855,0),Vector3(.304,.2,.31),0.,10)
		puff(st,Vector3(0,2.05,0),Vector3.ONE*.075,10.,6)
		puff(st,Vector3(0,1.429,0),Vector3(.263,.088,.25),10.,9)
	puff(st,Vector3(0,1.21,0),Vector3(.295,.327,.221),0.,7,0.,Vector2.ZERO,0.)
	puff(st,Vector3(0,1.653,-.008),Vector3(.28,.302,.274),2.,8,0.,Vector2.ZERO,3.)
	puff(st,Vector3(0,1.665,.141),Vector3(.29,.208,.152),3.,6)
	return _finish(st)

# A tube without its ends, which nobody sees from 64 m.
static func pipe(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, region: float,
		limb := 0.0, pv := Vector2.ZERO):
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.RIGHT if absf(ax.x) < 0.9 else Vector3.UP).normalized()
	var w := ax.cross(u)
	var mid := (a + b) * 0.5
	for k in sides:
		var d := u * cos(TAU * (k + 0.5) / sides) + w * sin(TAU * (k + 0.5) / sides)
		var e := u * cos(TAU * (k + 1.5) / sides) + w * sin(TAU * (k + 1.5) / sides)
		_tri(st, a + d * ra, b + d * rb, b + e * rb, region, limb, pv, mid)
		_tri(st, a + d * ra, b + e * rb, a + e * ra, region, limb, pv, mid)

# A mudguard in the frame's enamel, a small roof over the wheel. `middle`: how far its middle leans back (+) or forward.
static func fender(st: SurfaceTool, hub: Vector3, middle: float):
	for i in 4:
		var a := middle + (i / 4. - .5) * 2.1
		var b := middle + ((i + 1) / 4. - .5) * 2.1
		var u := Vector3(0, cos(a), sin(a))
		var v := Vector3(0, cos(b), sin(b))
		for side: float in [-.052, .052]:
			var x := Vector3.RIGHT * side
			_tri(st, hub + u*.412, hub + v*.412, hub + x + v*.352, 6., 0., Vector2.ZERO, hub)
			_tri(st, hub + u*.412, hub + x + v*.352, hub + x + u*.352, 6., 0., Vector2.ZERO, hub)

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
			var inner := [center+x+u*.298,center+x+v*.298]
			_tri(st,inner[0],outer[0],outer[1],5.,0.,Vector2.ZERO,center)
			_tri(st,inner[0],outer[1],inner[1],5.,0.,Vector2.ZERO,center)

# The touring bike of tools/sunday_rider.gd in its few lines: mudguards, a sprung saddle, the basket with its flowers.
# Hubs, saddle, bars and the rider's seat stand where they stand up close, so nothing jumps at the change.
static func rider() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hips := Vector2(1.,.16)
	for s: float in [1.,-1.]:
		var x := .125*s
		pipe(st,Vector3(x,1.01,.15),Vector3(x,.79,-.2),.112,.084,4,1.,s,hips)
		pipe(st,Vector3(x,.82,-.2),Vector3(x,.33,-.03),.084,.06,4,2.,s,hips)
		puff(st,Vector3(x,.3,-.08),Vector3(.1,.078,.17),4.,4,s,hips)
		pipe(st,Vector3(.215*s,1.39,-.04),Vector3(.262*s,1.13,-.43),.082,.054,4,0.)
	puff(st,Vector3(0,1.2,.06),Vector3(.275,.34,.215),0.,6,0.,Vector2.ZERO,0.,-.15)
	puff(st,Vector3(0,1.69,-.13),Vector3(.27,.3,.275),2.,7,0.,Vector2.ZERO,7.,-.03)
	var back := Vector3(0,.35,.68)
	var front := Vector3(0,.35,-.67)
	var stem := Vector3(0,.858,-.44)
	var seat := Vector3(0,.854,.16)
	var crank := Vector3(0,.36,-.02)
	tire(st,back)
	tire(st,front)
	fender(st,back,.36)
	fender(st,front,-.38)
	for tube in [[back,crank],[back,seat],[crank,seat],[crank,stem-Vector3(0,.1,0)],[seat-Vector3(0,.12,0),stem],[stem+Vector3(0,.09,0),front]]:
		pipe(st,tube[0],tube[1],.036,.032,3,6.)
	pipe(st,Vector3(-.27,1.12,-.46),Vector3(.27,1.12,-.46),.03,.03,3,9.)
	seg(st,Vector3(0,.915,.33),Vector3(0,.915,-.01),.13,.05,3,9.)
	var basket := Vector3(0,.9,-.68)
	for i in 6:
		var a := Vector3(sin(TAU*i/6.),0,cos(TAU*i/6.)*.74)
		var b := Vector3(sin(TAU*(i+1)/6.),0,cos(TAU*(i+1)/6.)*.74)
		var low := Vector3(0,.79,-.68)
		var rim := Vector3(0,1.02,-.68)
		_tri(st,low+a*.19,rim+a*.24,rim+b*.24,8.,0.,Vector2.ZERO,basket)
		_tri(st,low+a*.19,rim+b*.24,low+b*.19,8.,0.,Vector2.ZERO,basket)
		_tri(st,rim+a*.22,rim+b*.22,rim+Vector3(0,.13,0),10.+i%3,0.,Vector2.ZERO,basket)
	return _finish(st)

# The hound of assets-src/wildlife/dogs.py in its few lines, for all six breeds (breeds.gd): the shader gives each one its colors,
# takes away the pair of ears it does not have, and shortens the corgi. Regions 13 back, 14 sides, 15 belly, 16 face, 17 ears,
# 18 legs. UV.y of what is not a leg: 1 hanging ear, 2 upright ear, 3 tail.
static func dog() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [1.,-1.]:
		for leg: Array in [[.292,-.108,-.105,s],[.286,.12,.14,-s]]:
			pipe(st,Vector3(.056*s,leg[0],leg[1]),Vector3(.06*s,0,leg[2]),.05,.031,3,18.,leg[3],Vector2(leg[0],leg[1]))
		_leaf(st,Vector3(.062*s,.52,-.196),Vector3(.112*s,.345,-.222),Vector3(0,0,.044),Vector3(.016*s,.004,0),17.,1.)
		_leaf(st,Vector3(.066*s,.51,-.19),Vector3(.09*s,.655,-.186),Vector3(.036,0,0),Vector3(0,0,.014),17.,2.)
	_hull(st,[[.262,-.212,.03,.045],[.285,-.17,.07,.088],[.262,-.02,.088,.094],[.272,.12,.077,.08],[.285,.205,.03,.04]],6)
	_hull(st,[[.35,-.10,.06,.06],[.45,-.125,.088,.086],[.468,-.21,.104,.094],[.455,-.272,.08,.074],[.436,-.292,.047,.038],[.436,-.36,.03,.024]],6,true)
	pipe(st,Vector3(0,.3,.178),Vector3(0,.5,.262),.026,.014,3,13.,0.,Vector2(0,3.))
	return _finish(st)

# Rings along Z: [height, z, half width, half height] each, closed at both ends. The color goes by where a corner looks: back,
# side or belly; a head has its face in front of the eyes, and a dark nose.
static func _hull(st: SurfaceTool, rings: Array, sides: int, head := false):
	var last := rings.size()-1
	for i in sides:
		for j in last: _quad(st,_on(rings,j,i,sides,head),_on(rings,j+1,i,sides,head),_on(rings,j,i+1,sides,head),_on(rings,j+1,i+1,sides,head),head)
		if i>=sides-2: continue
		for j: int in [0,last]:
			var ends := [_on(rings,j,0,sides,head),_on(rings,j,i+1,sides,head),_on(rings,j,i+2,sides,head)]
			if (j==0)==head: ends.reverse()
			for c: Array in ends: _v(st,c[0],Vector3(0,0,-1. if (j==0)!=head else 1.),5. if head and j==last else c[2],0.,Vector2.ZERO)

static func _quad(st: SurfaceTool, a: Array, b: Array, c: Array, d: Array, turned: bool):
	for k: Array in ([a,c,b,b,c,d] if turned else [a,b,c,c,b,d]): _v(st,k[0],k[1],k[2],0.,Vector2.ZERO)

static func _on(rings: Array, j: int, i: int, sides: int, head: bool) -> Array:
	var a := TAU*(i+.5)/sides
	var r: Array = rings[j]
	var n := Vector3(cos(a)/r[2],sin(a)/r[3],0.).normalized()
	var dye := 16. if head and (j>=4 or j==3 and n.y<.3) else 13. if n.y>.8 else 15. if n.y<-.3 and not head else 14.
	return [Vector3(cos(a)*r[2],r[0]+sin(a)*r[3],r[1]),n,dye]

# A flat ear with an edge: root, tip, half its width, half its thickness.
static func _leaf(st: SurfaceTool, root: Vector3, tip: Vector3, wide: Vector3, thick: Vector3, region: float, part: float):
	var mid := root.lerp(tip,.45)
	for side: float in [1.,-1.]:
		for edge: float in [1.,-1.]:
			_tri(st,root,mid+wide*edge,mid+thick*side,region,0.,Vector2(0,part),mid)
			_tri(st,tip,mid+wide*edge,mid+thick*side,region,0.,Vector2(0,part),mid)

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
	return {"walk": [person(), material(0.65, 0.55, 4.6)], "bike": [rider(), material(0.5, 0.0, 1.0, 9.0)], "dog": [dog(), material(0.5, 0.0, 12.0)]}
