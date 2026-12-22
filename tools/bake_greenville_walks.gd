extends "res://../tools/bake_civic_paths.gd"
## Grade-following approaches drawn from the street and footway survey,
## checked against the 2025 Greenville County orthophotos. No image data
## is baked in. Regenerate after changing a pad elevation or heading.
## godot --headless --path game -s ../tools/bake_greenville_walks.gd -- --write
const PEACH := Color("c67854")
const BLUSH := Color("d9916c")
const SAND := Color("ebc799")
const BUFF := Color("d4b992")
const PAVER := Color("b86045")
const COBBLE := Color("baa98b")
const BORDER_STONE := Color("80655a")
const FLAG := 2
const BRICKS := 1
const PLAIN := 0
const SLAB := 3
const BALLAST := 5
const CIVIC = preload("res://world/civic_walks.gd")
const PROJECTS := CIVIC.STOPS
var site := Transform3D.IDENTITY
var inv := Transform3D.IDENTITY
var city: Node
var facades := {}
var paving := ShaderMaterial.new()
var px := 4.
var zero := Vector2.ZERO

func _initialize():
	generate.call_deferred()

func generate():
	city = load("res://world/world_builder.gd").new()
	city.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	city.terrain = load("res://world/terrain.gd").new(true)
	city.prepare_ground_raster(false)
	px = city.terrain.px
	zero = city.terrain.origin
	for spot in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		if spot.id in PROJECTS.values():
			facades[spot.id] = city._lm_xf(spot)
	paving.shader=load(DEST+"walkway.gdshader")
	material.shader=load(DEST+"ironwork.gdshader")
	for key in PROJECTS:
		site = facades[PROJECTS[key]]
		inv = site.affine_inverse()
		print("SITE ",key," ",site)
		for suffix in ["_walk","_beds"]:
			var id:String=key+suffix
			if not has_method(id): continue
			var ground:bool=suffix=="_walk"
			surface=SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			xf=Transform3D.IDENTITY
			rng.seed=318175
			call(id)
			surface.index()
			var mesh:=surface.commit()
			mesh.surface_set_material(0,paving if ground else material)
			var tris:=mesh.surface_get_array_index_len(0)/3
			print("APPROACH ",id," ",tris," faces ",mesh.get_aabb())
			valid=valid and tris>0 and tris<34000
			if "--write" in OS.get_cmdline_user_args() and valid:
				valid=ResourceSaver.save(mesh,DEST+id+".res",ResourceSaver.FLAG_COMPRESS)==OK
	city.terrain.free()
	city.free()
	quit(0 if valid else 1)

func plan(p:Vector2)->Vector2:
	var v:=site*Vector3(p.x,0.,p.y)
	return Vector2(v.x,v.z)

func grade(p:Vector2,above:=0.)->Vector3:
	var pos:=plan(p)
	return Vector3(p.x,city.terrain.height(pos.x,pos.y)+above-site.origin.y,p.y)

# Split convex faces at the elevation raster's east, south and NW–SE
# boundaries. Narrow trim and big swathes of paving then share the exact
# ground triangles, even on the side of a hill. All clipping is offline.
func bisect(faces:Array,axis:Vector2)->Array:
	var out:=[]
	for face in faces:
		var lo:=INF
		var hi:=-INF
		for p:Vector2 in face:
			var a:=p.dot(axis)
			lo=minf(a,lo)
			hi=maxf(a,hi)
		var rest:PackedVector2Array=face
		for j in range(floori(lo+.00004)+1,ceili(hi-.00004)):
			var lower:=PackedVector2Array()
			var upper:=PackedVector2Array()
			var v:=rest[-1]
			var dv:=v.dot(axis)-j
			for q in rest:
				var dq:=q.dot(axis)-j
				if (dv>0. and dq<0.) or (dv<0. and dq>0.):
					var crossing:=v.lerp(q,dv/(dv-dq))
					lower.append(crossing)
					upper.append(crossing)
				if dq<=0.: lower.append(q)
				if dq>=0.: upper.append(q)
				v=q
				dv=dq
			if lower.size()>=3: out.append(lower)
			rest=upper
			if rest.size()<3: break
		if rest.size()>=3: out.append(rest)
	return out

func pad(vertices:Array,col:Color,kind:=FLAG,above:=.114,angle:=0.):
	var shape:=PackedVector2Array()
	for v:Vector2 in vertices: shape.append((plan(v)-zero)/px)
	var cuts:=[shape]
	for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2(1.,-1.)]:
		cuts=bisect(cuts,axis)
	tone(col)
	surface.set_uv2(Vector2(kind,0.))
	for part: PackedVector2Array in cuts:
		var pts:=PackedVector3Array()
		for g in part:
			var q:=zero+g*px
			pts.append(inv*Vector3(q.x,city.terrain.height(q.x,q.y)+above,q.y))
		var a:=pts[0]
		for k in range(2,pts.size()):
			var b:=pts[k-1]
			var c:=pts[k]
			var n:=(c-a).cross(b-a)
			if absf(n.y)<.000001: continue
			if n.y<0.:
				n=-n
				b=pts[k]
				c=pts[k-1]
			for v in [a,b,c]:
				surface.set_uv(Vector2(v.x,v.z).rotated(angle))
				vertex(v,n)

func rect(x0:float,z0:float,x1:float,z1:float,col:Color,kind:=FLAG,h:=.114):
	pad([Vector2(x0,z0),Vector2(x1,z0),Vector2(x1,z1),Vector2(x0,z1)],col,kind,h)

func tape(a:Vector2,b:Vector2,width:float,col:Color,kind:=FLAG,h:=.114):
	if a.is_equal_approx(b):return
	var offset:=a.direction_to(b).orthogonal()*width*.5
	pad([a-offset,a+offset,b+offset,b-offset],col,kind,h,-a.angle_to_point(b))

func oval(at:Vector2,rx:float,rz:float,col:Color,kind:=FLAG,h:=.114,n:=32):
	var curve:=[]
	for k in n: curve.append(at+Vector2(rx,rz)*Vector2.from_angle(k*TAU/n))
	pad(curve,col,kind,h)

# Seven steps terminate in a short flared landing. Down the centre the
# concrete joints run to Belmont Avenue between matching evergreen beds.
func lanneau_walk():
	pad([Vector2(-2.767,-9.799),Vector2(2.767,-9.799),Vector2(1.523,-13.11),Vector2(-1.523,-13.11)],BUFF,SLAB,.096)
	rect(-1.523,-13.11,1.523,-31.22,BUFF,SLAB,.096)
	for z:float in [-12.01,-15.92,-21.29,-27.44]:
		rect(-1.341,z-.059,1.341,z+.059,BORDER_STONE,PLAIN,.115)
	for side:float in [-1.,1.]:
		tape(Vector2(2.603*side,-9.813),Vector2(1.439*side,-13.131),.17,PAVER,BRICKS,.12)
		rect(1.351*side,-13.112,1.521*side,-31.21,PAVER,BRICKS,.12)
		rect(1.52*side,-25.91,3.646*side,-28.06,Color("785135"),BALLAST,.084)

func lantern_post(a:Vector3):
	rise(a,[[-.24,.222],[.138,.222,BORDER_STONE],[.2,.165,IRON],[.32,.109,IRON],[.97,.092,ENAMEL],
		[1.02,.139,BRASS],[1.102,.217,IRON],[1.461,.243,CREAM],[1.49,.297,ENAMEL],
		[1.565,.298,ENAMEL],[1.732,.082,IRON],[1.813,.04,BRASS]],8)
	taper(a+U*1.111,a+U*1.46,.221,.25,8,CREAM,.28,1.48)
	for k in 4:
		var v:=X.rotated(U,k*TAU/4.)
		pipe(a+v*.219+U*1.075,a+v*.246+U*1.492,.022,IRON,5)

func lanneau_beds():
	for side:float in [-1.,1.]:
		for k in 2:
			var z:float=-22.4-k*2.86
			bed(grade(Vector2(2.34*side,z)),grade(Vector2(2.34*side,z-2.72)),.689,5)
		lantern_post(grade(Vector2(1.983*side,-28.64)))
		bed(grade(Vector2(3.2*side,-10.03)),grade(Vector2(6.15*side,-10.03)),.425,6)

# The tree court frames the three portals. Scale the short pavement in
# the aerial to the space between the authored brick edge and the parking
# cutout. A separate pair of sloped paths lead to the ticket windows.
func sirrine_walk():
	rect(-20.26,-87.99,20.26,-92.6,PEACH,BRICKS,.084)
	rect(-10.36,-92.6,10.36,-97.,PEACH,BRICKS,.084)
	rect(-6.2,-97.,6.2,-121.382,BUFF,SLAB,.123)
	rect(-22.,-118.91,-6.2,-121.389,BUFF,SLAB,.123)
	rect(6.2,-118.91,22.,-121.389,BUFF,SLAB,.123)
	for side:float in [-1.,1.]:
		# The ticket-house spur flares out from the central aisle.
		pad([Vector2(10.36*side,-92.6),Vector2(20.26*side,-92.6),Vector2(15.14*side,-97.),Vector2(10.36*side,-97.)],PEACH,BRICKS,.084)
		pad([Vector2(10.36*side,-97.),Vector2(15.14*side,-97.),Vector2(6.2*side,-105.81),Vector2(6.2*side,-101.056)],SAND,FLAG,.089)
		tape(Vector2(6.01*side,-97.),Vector2(6.01*side,-121.21),.353,PAVER,BRICKS,.139)
		tape(Vector2(5.65*side,-97.),Vector2(5.65*side,-121.21),.358,SAND,PLAIN,.139)
		tape(Vector2(6.13*side,-105.83),Vector2(15.137*side,-96.99),.221,PAVER,BRICKS,.135)
		tape(Vector2(10.173*side,-96.98),Vector2(15.12*side,-96.98),.24,SAND,PLAIN,.109)
		tape(Vector2(15.117*side,-96.98),Vector2(20.17*side,-92.62),.23,SAND,PLAIN,.109)
		tape(Vector2(20.17*side,-92.62),Vector2(20.17*side,-88.),.21,SAND,PLAIN,.109)
		tape(Vector2(1.968*side,-97.),Vector2(1.968*side,-88.),.149,SAND,PLAIN,.105)
	for z:float in [-98.,-103.,-115.,-120.56]:
		rect(-5.54,z-.14,5.54,z+.14,PAVER,BRICKS,.143)
	# A circular brick inlay with a curved football seam in pale stone.
	var c:=Vector2(0,-109.)
	oval(c,4.33,4.33,PAVER,BRICKS,.148,56)
	oval(c,4.025,4.025,CREAM,PLAIN,.164,56)
	oval(c,3.8,3.8,Color("426852"),FLAG,.178,56)
	for side:float in [-1.,1.]:
		var last:=Vector2(-3.155,-109.)
		for k in range(1,21):
			var p:=c+Vector2(-3.155+k*.3155,side*1.718*sin(k*PI/20.))
			tape(last,p,.17,CREAM,PLAIN,.193)
			last=p
	tape(c-Vector2(.998,0.),c+Vector2(.998,0.),.112,SAND,PLAIN,.194)
	for k in range(-2,3): rect(k*.408-.063,-109.35,k*.408+.063,-108.65,CREAM,PLAIN,.206)

func sirrine_beds():
	for side:float in [-1.,1.]:
		for z:float in [-99.14,-107.54,-117.88]:
			lantern_post(grade(Vector2(6.623*side,z)))
		for base:float in [-94.42,-98.48,-102.54]:
			var x:=21.566+(base+92.3)*.897
			bed(grade(Vector2(x*side,base)),grade(Vector2((x-3.36)*side,base-3.751)),.64,6)
		bed(grade(Vector2(7.028*side,-111.76)),grade(Vector2(7.028*side,-117.04)),.639,7)
		for i in [1,2,3]:
			var x:float=i*1.78*side
			var at:=grade(Vector2(x,-120.93),.127)
			rise(at,[[0.,.151],[.118,.162,IRON],[.181,.116,IRON],[.669,.116,IVY],[.789,.126,BRASS],[.825,.133,IRON],[.899,.017,IRON]],9)

# Main Street runs diagonally across the block. Keep the outer edge
# beneath the sidewalk and leave the granite band at the hotel exposed.
func noma_walk():
	var court:=PackedVector2Array(CIVIC.NOMA_COURT)
	var ids:=Geometry2D.triangulate_polygon(court)
	for i in range(0,ids.size(),3):
		pad([court[ids[i]],court[ids[i+1]],court[ids[i+2]]],Color("d5ba98"),FLAG,.122,.166)
	for i in range(6):
		var a:=court[i]
		var b:=court[i+1]
		var inset:=a.direction_to(b).orthogonal()*-.412
		tape(a+inset,b+inset,.772,PAVER,BRICKS,.14)
		tape(a+inset*2.,b+inset*2.,.138,CREAM,PLAIN,.148)
	for row in [[-17.,-45.94],[-4.,-73.18],[.18,-78.35],[19.,-59.34],[27.,-52.05]]:
		var a:=Vector2(row[0],-30.48)
		var b:=Vector2(row[0],row[1])
		tape(a,b,.615,Color("a78167"),BRICKS,.144)
		tape(a+Vector2(.324,0.),b+Vector2(.324,0.),.099,CREAM,PLAIN,.155)
	for row in [[-20.56,34.92,-34.36],[-19.9,34.45,-43.48],[-10.98,25.2,-53.31],[-6.48,15.56,-63.1]]:
		rect(row[0],row[2]-.225,row[1],row[2]+.225,Color("ad8062"),BRICKS,.151)
		rect(row[0],row[2]+.225,row[1],row[2]+.356,SAND,PLAIN,.157)
	# Dots on the crossings of the banding. Leave a broad aisle clear
	# for the stage and a second, year-round through line to the doors.
	for x:float in [-4.,.18,19.,27.]:
		for z:float in [-34.36,-43.48,-53.31,-63.1]:
			if z< -76.+x: continue
			oval(Vector2(x,z),.492,.492,BORDER_STONE,PLAIN,.168,12)
			oval(Vector2(x,z),.368,.368,Color("edc177"),PLAIN,.173,12)
	var plaza:=Vector2(5.69,-58.76)
	for item in [[4.273,PAVER,BRICKS,.162],[3.981,CREAM,PLAIN,.176],[3.793,COBBLE,FLAG,.187]]:
		oval(plaza,item[0],item[0],item[1],item[2],item[3],48)
	for i in 8:
		var ray:=Vector2.from_angle(i*PI*.25-.25)
		var end:=3.46 if i%2==0 else 1.888
		var line:=plaza+ray*.556
		pad([plaza,plaza+ray*end,line+ray.orthogonal()*.558],Color("60816f"),PLAIN,.192)
		pad([plaza,plaza+ray*end,line-ray.orthogonal()*.558],Color("386050"),PLAIN,.192)
	oval(plaza,.368,.368,SAND,PLAIN,.202,16)

# A twin banner, copper ring and shallow saucer lantern like the square
# in the festival photos. The flag silhouette bows toward Main Street.
func festival_lamp(at:Vector3,angle:float):
	xf=Transform3D(Basis(U,angle),at)
	rise(Vector3.ZERO,[[-.21,.281],[.312,.275,IRON],[.405,.18,IRON],[.592,.126,ENAMEL],
		[5.533,.089,IRON],[5.62,.117,BRASS],[5.65,.193,INK],[5.724,.362,IRON],
		[6.192,.481,CREAM],[6.249,.567,ENAMEL],[6.336,.573,ENAMEL],[6.425,.139,IRON],[6.479,.026,BRASS]],12)
	taper(U*5.737,U*6.191,.381,.501,12,CREAM,.4,1.71)
	for k in 8:
		var v:=X.rotated(U,k*TAU/8.)
		pipe(v*.362+U*5.708,v*.531+U*6.226,.029,IRON)
	for h:float in [2.945,5.309]:
		pipe(-X*1.51+U*h,X*1.51+U*h,.041,IRON)
		for sign:float in [-1.,1.]: sphere(X*sign*1.514+U*h,Vector3.ONE*.078,BRASS,5)
	for side:float in [-1.,1.]:
		var color:=Color("629650") if side>0. else Color("226860")
		for k in 9:
			var top:=Vector3(.22*side,5.30-k*.26,.116*sin(PI*k/9.))
			var lower:=Vector3(.22*side,5.30-(k+1)*.26,.116*sin(PI*(k+1)/9.))
			var span:=Vector3(1.106*side,0.,0.)
			tone(color if k>0 and k<8 else BUTTER)
			quad(top,top+span,lower+span,lower,Z)
		# A dogwood flower and two leaves printed on the pennant.
		var c:=Vector3(.773*side,4.314,.134)
		for k in 4:
			var d:=U.rotated(Z,PI*k/2.+.317)
			disk(c+d*.193,.187,CREAM,12,Z)
		disk(c+Z*.004,.11,SUN,10,Z)
		for d:float in [-1.,1.]:
			var o:=c-U*.689
			tone(Color("abd467"))
			quad(o,o+Vector3(d*.114,.201,0.),o+Vector3(d*.387,.242,0.),o+Vector3(d*.224,.014,0.),Z)
	xf=Transform3D.IDENTITY

func noma_beds():
	for q in [Vector2(-5.97,-56.4),Vector2(22.11,-49.3),Vector2(-7.93,-34.8),Vector2(28.6,-36.7)]:
		festival_lamp(grade(q,.126),.33 if q.y< -47 else -.18)
	for q:Vector2 in [Vector2(-19.81,-37.1),Vector2(33.13,-36.3),Vector2(-8.42,-50.41)]:
		bed(grade(q+Vector2(0.,3.),.12),grade(q-Vector2(0.,3.),.12),.727,8)
	for i in 4:
		var p:=Vector2(.71+i*4.384,-75.89+i*4.472)
		var at:=grade(p,.13)
		rise(at,[[-.148,.396],[.177,.397,BORDER_STONE],[.183,.413,BUFF],[.693,.413,COBBLE],[.723,.346,AGGREGATE]],10)
