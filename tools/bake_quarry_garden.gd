extends "res://../tools/bake_greenville_walks.gd"
## Rock Quarry Garden. Uses the same 4 m grade as the rider. Water, stone,
## sand and the planted drifts are authored geometry with vertex pigments.
## godot --headless --path game -s ../tools/bake_quarry_garden.gd -- --write
const Q = preload("res://world/quarry_garden.gd")
const BASE := Vector2(Q.ORIGIN.x,Q.ORIGIN.z)
const GRANITE := [Color("837064"),Color("918273"),Color("766b64"),Color("927769"),
	Color("ac9680"),Color("6d625c"),Color("9f8d78"),Color("857368")]
const COURSES := [Color("a58568"),Color("bda580"),Color("80705f"),Color("98785e"),Color("bd9875"),Color("967e65")]
const MOSS := [Color("69823d"),Color("586f30"),Color("7b8c39"),Color("414f2d")]
const HONEY := Color("d9b68a")
const GROUT := Color("705748")
const TEA := Color("1e4c40")
const SEED := 348431
var collision := PackedVector3Array()
var ledge_start:=0
var ledge_end:=0

func generate():
	city=load("res://world/world_builder.gd").new()
	city.world_json=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	city.terrain=load("res://world/terrain.gd").new(true)
	city.prepare_ground_raster(false)
	px=city.terrain.px
	zero=city.terrain.origin
	site=Transform3D(Basis.IDENTITY,Q.ORIGIN)
	inv=site.affine_inverse()
	var outputs:={}
	for row in [["walk","walkway",8500],["stone","quarry_stone",33000],
			["water","quarry_water",5000],["borders","quarry_leaf",18000],
			["azaleas","quarry_leaf",25000],["meadow","quarry_leaf",25000]]:
		var part:String=row[0]
		surface=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		rng.seed=SEED
		xf=Transform3D.IDENTITY
		call("make_"+part)
		surface.index()
		var mesh:=surface.commit()
		var finish:=ShaderMaterial.new()
		finish.shader=load(DEST+row[1]+".gdshader")
		mesh.surface_set_material(0,finish)
		var faces:=mesh.surface_get_array_index_len(0)/3
		print("QUARRY ",part," ",faces," faces ",mesh.get_aabb())
		valid=valid and faces>0 and faces<=row[2]
		outputs[part]=mesh
	var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(collision)
	outputs.collision=shape
	print("QUARRY collision ",collision.size()/3," faces")
	if "--write" in OS.get_cmdline_user_args() and valid:
		for key in outputs:
			valid=ResourceSaver.save(outputs[key],Q.HOME+key+".res",ResourceSaver.FLAG_COMPRESS)==OK and valid
	city.terrain.free()
	city.free()
	quit(int(not valid))

func ground(q:Vector2,h:=0.)->Vector3:
	return grade(q-BASE,h)

func stone_point(x:float,y:float,z:float)->Vector3:
	return Vector3(x,y,z)-Q.ORIGIN

func pigment(palette:Array)->Color:
	return palette[rng.randi_range(0,palette.size()-1)]

func tri(a:Vector3,b:Vector3,c:Vector3,normal:Vector3,solid:=false):
	var n:=(c-a).cross(b-a)
	if n.length_squared()<.0000000001: return
	if n.dot(normal)<0.:
		var d:=b
		b=c
		c=d
		n=-n
	n=n.normalized()
	for p in [a,b,c]:
		vertex(p,n)
		if solid: collision.append(xf*p)

func facet(a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3,solid:=false):
	tri(a,b,c,n,solid)
	tri(a,c,d,n,solid)

func proxy(a:Vector3,b:Vector3,c:Vector3,d:Vector3,n:Vector3):
	for p in ([a,b,c,a,c,d] if (c-a).cross(b-a).dot(n)>0. else [a,c,b,a,d,c]):
		collision.append(xf*p)

# No second collider here. The gravel follows the terrain triangles and
# the player already offsets its wheels by Q.lift above that same floor.
func make_walk():
	for i in Q.TRAILS.size():
		var line:Array=Q.TRAILS[i][1]
		var hw:float=Q.TRAILS[i][0]*.5
		var h:=Q.WALK-.002+.0006*i
		var prev:=Vector2.ZERO
		var normal:=Vector2.ZERO
		for j in line.size():
			var p:=Q.xz(line[j])-BASE
			var before:=Q.xz(line[maxi(0,j-1)])-BASE
			var after:=Q.xz(line[mini(line.size()-1,j+1)])-BASE
			var fwd:=(p-before).normalized()+(after-p).normalized()
			var edge:=fwd.normalized().orthogonal()
			edge/=maxf(.81,absf(edge.dot((after-before).normalized().orthogonal())))
			if j>0:
				pad([prev-normal*hw,prev+normal*hw,p+edge*hw,p-edge*hw],Color("c69c70"),BALLAST,h)
				for k:float in [-1.,1.]:
					pad([prev+normal*hw*k,p+edge*hw*k,p+edge*(hw-.175)*k,prev+normal*(hw-.175)*k],
						Color("997962"),FLAG,h+.002,-prev.angle_to_point(p))
			prev=p
			normal=edge
	# Flush stones on the sitting bays, in the same grade triangles as
	# the gravel path, with a sun-warmed rim at the head of the walk.
	for row in Q.SEATS:
		var q:Vector2=row[0]-BASE
		var u:=Vector2.RIGHT.rotated(-row[1])
		tape(q-u*2.17,q+u*2.17,2.56,COBBLE,FLAG,Q.WALK+.009)
	var end:=Q.xz(Q.TRAILS[2][1][-1])-BASE
	oval(end,1.26,1.26,Color("997962"),FLAG,Q.WALK+.003,17)
	oval(end,1.085,1.085,Color("c69c70"),BALLAST,Q.WALK+.006,17)
	oval(Q.PHOTO-BASE,2.91,2.91,GROUT,FLAG,Q.WALK+.012,23)
	oval(Q.PHOTO-BASE,2.73,2.73,Color("c7a279"),FLAG,Q.WALK+.017,23)
	oval(Q.PHOTO-BASE,2.43,2.43,Color("d5b58e"),BALLAST,Q.WALK+.021,23)
	for p:Vector2 in [Q.LOWER_W,Q.LOWER_E,Q.UPPER_W,Q.UPPER_E]:
		oval(p-BASE,1.84,1.84,Color("b09a79"),FLAG,Q.WALK+.011,16)

# Three connected pours. Each row is X, Y, Z and half-width. The first
# bend runs shallow over the granite, then falls away from the rock face.
const POURS := [
	[Vector4(734.73,-12.45,250.43,1.51),Vector4(734.69,-12.46,251.06,1.4),
		Vector4(734.57,-12.81,251.67,1.29),Vector4(734.65,-14.07,252.24,1.13),
		Vector4(734.64,-14.29,252.52,1.4),Vector4(734.59,-14.48,253.02,1.36),
		Vector4(734.68,-14.97,253.45,1.14),Vector4(734.86,-16.53,253.99,1.15),
		Vector4(734.85,-17.09,254.39,1.54)],
	[Vector4(736.68,-12.45,250.47,.63),Vector4(736.71,-12.52,250.99,.57),
		Vector4(736.93,-12.78,251.4,.46),Vector4(737.14,-13.64,251.95,.49),
		Vector4(737.31,-13.89,252.5,.69),Vector4(737.34,-14.26,253.12,.54),
		Vector4(737.56,-15.39,253.82,.49),Vector4(737.51,-15.65,254.36,.71),
		Vector4(737.37,-16.11,254.79,.51),Vector4(737.22,-17.12,255.19,.77)],
	[Vector4(733.15,-12.5,250.91,.34),Vector4(732.91,-12.63,251.64,.29),
		Vector4(732.44,-13.25,252.08,.22),Vector4(732.41,-14.33,252.64,.24),
		Vector4(732.19,-14.74,253.4,.39),Vector4(732.33,-15.28,253.78,.26),
		Vector4(732.3,-16.2,254.38,.25),Vector4(732.54,-16.46,254.94,.42),
		Vector4(732.6,-17.08,255.39,.39)],
]

func reach(z:float)->Vector3:
	if z>=252. and z<253.69: return Vector3(734.53,-16.99,z)
	return Q.stream(z)

func half_channel(z:float)->float:
	if z<252.: return 1.86+.26*sin(z*.49)+.83*smoothstep(245.,251.,z)
	return 1.74+.156*sin(z*.54)+.133*sin(z*1.04)+3.06*(1.-smoothstep(257.,268.5,z))+.39*smoothstep(341.,357.,z)-.52*smoothstep(361.,368.,z)

func shore(z:float,side:float)->Vector3:
	var c:=reach(z)
	var irregular:=.19*sin(z*.74)+.078*cos(z*2.)
	var x:=c.x+side*half_channel(z)+irregular
	return stone_point(x,c.y,z)

func ribbon_row(row:Vector4,t:float,u:float)->Vector3:
	var x:=row.x+row.w*(u*2.-1.)
	var y:=row.y+.044*sin(5.2*x+t*4.)
	var z:=row.z+.126*sin(x*3.1+t*2.8)+.062*cos(x*8.+t*4.)
	return stone_point(x,y,z)

func make_water():
	tone(Color.WHITE)
	for bounds in [[223.44,250.99],[252.06,368.93]]:
		var n:=ceili((bounds[1]-bounds[0])/.72)
		for i in n:
			var a:=lerpf(bounds[0],bounds[1],float(i)/n)
			var b:=lerpf(bounds[0],bounds[1],float(i+1)/n)
			for uv:Vector2 in [Vector2(0,a),Vector2(1,a),Vector2(1,b),Vector2(0,a),Vector2(1,b),Vector2(0,b)]:
				surface.set_uv2(Vector2.ZERO)
				surface.set_uv(uv)
				vertex(shore(uv.y,uv.x*2.-1.),U)
	for rows in POURS:
		var strips:=ceili(rows[0].w*8.)
		for j in range(1,rows.size()):
			for i in strips:
				for f:Vector2 in [Vector2.ZERO,Vector2.DOWN,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.RIGHT]:
					var u:=(i+f.x)/strips
					var t:float=(j-1+f.y)/(rows.size()-1)
					var p:=ribbon_row(rows[j-1+int(f.y)],t,u)
					surface.set_uv(Vector2(u,t))
					surface.set_uv2(Vector2(1.,0.))
					vertex(p,(Z+U*(.28+1.6*(1.-smoothstep(.0,.25,t)))).normalized())
	# Low spray along the three splash lines. Animate in the material,
	# sharing a phase across the four corners of each drop.
	for i in 63:
		var x:=rng.randf_range(732.25,737.91)
		var p:=stone_point(x,-17.17,254.25+absf(x-734.85)*.31+rng.randf_range(-.11,.71))
		var s:=rng.randf_range(.015,.054)
		surface.set_uv(Vector2(rng.randf(),rng.randf()))
		surface.set_uv2(Vector2(2.,rng.randf_range(1.11,3.29)))
		quad(p-X*s,p+U*s*1.49,p+X*s,p-U*s,U+Z)
		quad(p-Z*s,p+U*s*1.49,p+Z*s,p-U*s,U+X)

# A broken polygon footprint, two independent fractures and a shallow
# bevel. Warm upper faces and a dark toe suggest layers rather than balls.
func boulder(p:Vector3,size:Vector3,angle:float,wet:float,solid:=false,steps:=6):
	var rock:=pigment(GRANITE)
	var foot:=PackedVector3Array()
	var edge:=PackedVector3Array()
	var cap:=PackedVector3Array()
	var phase:=rng.randf()*.43
	var rot:=Basis(U,angle)
	var slope:=rng.randf_range(-.22,.22)
	for j in steps:
		var t:=(j+phase+rng.randf_range(-.13,.13))*TAU/steps
		var v:=Vector3(cos(t),0.,sin(t))
		v*=rng.randf_range(.92,1.11)/maxf(.83,maxf(absf(v.x),absf(v.z)))
		var offset:=v.z*slope
		foot.append(p+rot*((v*rng.randf_range(.82,1.11)-U*1.04)*size))
		edge.append(p+rot*((v+U*(rng.randf_range(.36,.72)+offset))*size))
		cap.append(p+rot*((v*rng.randf_range(.66,.92)+U*(rng.randf_range(.82,1.)+offset))*size))
	for i in steps:
		var j:=(i+1)%steps
		var n:=edge[i].lerp(edge[j],.5)-p
		n.y=0.
		tone(rock.darkened(rng.randf_range(.074,.234)),wet,3.)
		facet(foot[i],foot[j],edge[j],edge[i],n,solid)
		tone(rock,wet*.74,3.)
		facet(edge[i],edge[j],cap[j],cap[i],n.normalized()+U,solid)
		tone(rock.lightened(.084),wet*.52,3.)
		tri(cap[i],cap[j],p+U*size.y,U,solid)

func cliff():
	# Quarry face, with the main slot left hollow below the overhang.
	# Split shelf blocks overlap beneath the three visible water sheets.
	for row in [
		[729.24,-14.76,251.48,1.83,2.62,1.76], [731.28,-14.39,250.88,1.58,1.99,1.17],
		[734.16,-14.83,250.14,2.51,2.11,1.23], [738.33,-14.72,250.59,2.26,2.26,1.33],
		[741.08,-14.72,251.35,2.01,2.45,1.89], [743.73,-14.21,253.01,2.24,1.95,2.18],
		[727.57,-13.35,252.63,1.21,.91,1.59], [729.71,-12.97,252.35,1.73,.64,1.11],
		[731.73,-13.15,251.41,1.42,.63,1.13], [733.56,-12.89,250.36,1.54,.39,.89],
		[735.91,-12.91,250.66,1.19,.42,.87], [737.82,-12.97,250.69,1.33,.48,1.04],
		[739.11,-12.83,251.81,1.34,.49,1.39], [741.13,-12.81,252.71,1.6,.51,1.37],
		[727.34,-14.66,254.39,1.47,.67,1.36], [729.71,-14.48,253.35,1.71,.74,1.01],
		[731.78,-14.27,252.23,1.13,.37,.85], [733.68,-14.91,251.82,1.39,.51,1.02],
		[735.46,-14.84,251.93,1.16,.39,.95], [736.21,-13.88,251.74,.58,.7,.57],
		[737.46,-14.6,251.95,1.13,.66,.72], [739.1,-14.34,253.06,1.14,.94,1.1],
		[741.46,-14.49,253.96,2.01,.74,1.43], [743.97,-15.37,255.33,2.17,.96,1.46],
		[727.0,-15.78,255.37,1.33,1.21,1.41], [729.22,-15.96,254.39,1.35,1.07,1.23],
		[730.92,-15.38,253.61,1.16,.57,.93], [732.56,-15.87,252.82,1.29,1.05,.87],
		[734.94,-16.,252.09,2.39,.95,1.05], [736.44,-15.69,253.62,.71,.77,.68],
		[738.37,-15.86,253.29,1.32,.72,1.14], [740.14,-15.71,254.93,1.55,.67,1.31],
		[742.48,-16.25,256.08,2.09,.67,1.46], [730.87,-16.69,255.23,1.27,.68,.96],
		[732.36,-16.83,254.04,1.21,.47,.93], [737.43,-16.78,253.87,.95,.59,1.02],
		[739.63,-16.84,256.27,1.43,.58,.86], [741.01,-16.74,257.91,1.28,.51,.92]]:
		var at:=stone_point(row[0],row[1],row[2])
		var size:=Vector3(row[3],row[4],row[5])
		var wet:=clampf(1.24-absf(row[0]-735.)*.19,.12,1.)
		boulder(at,size,rng.randf_range(-.31,.31),wet,true,7)
	for row in [
		[727.69,-16.47,255.51,1.4,.74,1.27], [729.75,-16.53,254.05,1.55,.93,1.29],
		[730.25,-16.39,254.09,1.34,1.09,1.24], [731.55,-15.78,253.78,.82,.71,.68],
		[732.41,-16.86,254.29,1.02,.38,.69], [729.19,-16.93,256.47,1.52,.44,1.19],
		[738.58,-16.91,254.44,1.4,.67,1.17], [739.67,-16.07,253.58,1.11,1.13,1.65],
		[741.28,-16.56,256.94,1.32,.75,1.29], [740.37,-14.47,253.14,1.36,.85,1.24]]:
		boulder(stone_point(row[0],row[1],row[2]),Vector3(row[3],row[4],row[5]),rng.randf()*.42,.75,true,6)

func banks():
	for side:float in [-1.,1.]:
		for bounds in [[223.44,250.99],[252.06,368.93]]:
			var rows:=ceili((bounds[1]-bounds[0])/.72)
			var prev:=PackedVector3Array()
			for j in rows+1:
				var z:=lerpf(bounds[0],bounds[1],float(j)/rows)
				var rim:=shore(z,side)
				var p:=Q.xz(rim)+BASE
				var outer:=ground(p+Vector2.RIGHT*side*1.51,-.055)
				var crest:=ground(p+Vector2.RIGHT*side*.38,.082)
				crest.y=maxf(rim.y+.087,crest.y)
				var cur:=PackedVector3Array([rim-X*side*.049-U*.05,crest,outer])
				if j>0:
					tone(Color("685a48"),.84,3.)
					facet(prev[0],prev[1],cur[1],cur[0],U)
					tone(Color("787640"),.25,3.)
					facet(prev[1],prev[2],cur[2],cur[1],U)
				prev=cur
		# Broken runs of stone edging give way to lower grassy inlets.
		var z:=226.38
		while z<368.:
			if z>248. and z<256.1: z=256.1
			var q:=shore(z,side)+X*side*rng.randf_range(-.1,.43)
			var r:=rng.randf_range(.29,.78)
			if (z>256. and z<264.5) or z>348.: r*=1.39
			var at:=Q.xz(q)+BASE
			var above:float=ground(at).y-q.y
			var h:=r*rng.randf_range(.42,.79)
			if z>256. and z<266. and side<0.: h*=.64
			if Q.lift(at)==0. and (z<358.7 or z>362.8):
				q.y+=maxf(.0,above*.53)
				h+=maxf(.0,above*.52)
				boulder(q,Vector3(r*.78,h,r),rng.randf_range(-.51,.51),.77,h>.52,5)
			z+=r*rng.randf_range(1.32,2.41)
	# Low boulders in the quiet pools. A bank-to-bank fan just below
	# the plunge turns the white water back down the narrow channel.
	for pos:Vector2 in [Vector2(731.3,257.37),Vector2(732.8,261.13),Vector2(733.48,262.94),
		Vector2(736.89,262.61),Vector2(738.15,262.45),Vector2(739.44,261.8),Vector2(734.4,279.4),
		Vector2(736.87,302.5),Vector2(736.07,330.4),Vector2(738.85,349.85),Vector2(736.73,353.42)]:
		var v:=stone_point(pos.x,reach(pos.y).y-.11,pos.y)
		var r:=rng.randf_range(.45,.89)
		boulder(v,Vector3(r,r*.55,r*.78),rng.randf()*PI,.97)

	# Outcrops sit under the ends of the masonry arch. Sink them into
	# both banks so there is no cut of bright lawn under the soffit.
	for row in [
		[735.94,357.93,1.07,.61,.73],[735.19,357.45,.71,.63,.69],
		[734.83,358.23,.98,.47,.85],[735.97,359.35,.72,.61,.66],
		[735.44,362.24,.85,.77,.74],[736.03,363.04,.97,.69,.91],
		[736.7,363.99,1.06,.69,.86],[737.19,365.09,.77,.48,.66],
		[742.09,357.34,.94,.62,.86],[741.18,356.94,.84,.51,.99],
		[741.41,355.84,.74,.56,.72],[742.46,361.95,.86,.67,1.12],
		[742.87,362.95,1.04,.65,.89],[743.19,363.99,.79,.58,.68],
		[743.56,365.11,.91,.64,.92],[744.05,366.21,.72,.51,.88]]:
		var q:=Vector2(row[0],row[1])
		var stone:=ground(q)
		stone.y=maxf(stone.y,reach(q.y).y-Q.ORIGIN.y-.084)
		boulder(stone,Vector3(row[2],row[3],row[4]),rng.randf_range(-.52,.52),.74,true,6)

func culvert():
	# The water disappears under Ridgeland. A shaded arch and two
	# buried wing walls end the channel before the intersection.
	xf=Transform3D(Basis(U,.354),stone_point(741.62,-19.16,367.56))
	tone(Color("1e3029"))
	facet(Vector3(-2.16,-.15,.48),Vector3(2.16,-.15,.48),Vector3(2.16,1.76,.48),Vector3(-2.16,1.76,.48),-Z)
	for i in 13:
		var t:=i*PI/13.
		var s:=(i+1)*PI/13.
		var a:=Vector3(cos(t)*1.72,sin(t)*1.41,0.)
		var b:=Vector3(cos(s)*1.72,sin(s)*1.41,0.)
		var c:=Vector3(cos(t)*2.09,sin(t)*1.8,0.)
		var d:=Vector3(cos(s)*2.09,sin(s)*1.8,0.)
		tone(pigment(COURSES),0.,4.)
		facet(a,b,d,c,-Z)
		tone(GROUT,0.,5.)
		facet(a,b,b+Z*.6,a+Z*.6,-U)
		tone(Color("90745d"),0.,5.)
		facet(c,d,Vector3(d.x,2.62,0.),Vector3(c.x,2.62,0.),-Z)
	for side in [-1.,1.]:
		plank(Vector3(side*2.48,.93,.31),Vector3(.991,3.36,.966),GROUT,Basis.IDENTITY,0.,5.)
	plank(Vector3(0.,2.62,.31),Vector3(6.05,.274,1.12),Color("a08a69"),Basis.IDENTITY,0.,4.)
	for side:float in [-1.,1.]:
		var x:=side*2.99
		var z:=0. if side<0. else .82
		proxy(Vector3(-2.99,-.47,z),Vector3(2.99,-.47,z),Vector3(2.99,2.76,z),Vector3(-2.99,2.76,z),Z*side)
		proxy(Vector3(x,-.47,0.),Vector3(x,-.47,.82),Vector3(x,2.76,.82),Vector3(x,2.76,0.),X*side)
	proxy(Vector3(-2.99,2.76,0.),Vector3(2.99,2.76,0.),Vector3(2.99,2.76,.82),Vector3(-2.99,2.76,.82),U)
	xf=Transform3D.IDENTITY

func arch(x:float,half:float,upstream:bool)->float:
	if upstream: return -.28+.26*(1.-pow(x/half,2.))
	return -3.07+3.07*sqrt(maxf(.0,1.-pow(x/3.76,2.)))

func bridge(row:Array,upstream:bool):
	var a:Vector2=row[0]
	var b:Vector2=row[1]
	var mid:=a.lerp(b,.5)
	var half:=a.distance_to(b)*.5
	var width:float=row[4]+.149
	xf=Transform3D(Basis(U,-a.angle_to_point(b)),stone_point(mid.x,row[2],mid.y))
	for i in Q.N:
		var t:=float(i)/Q.N
		var next:=float(i+1)/Q.N
		var l:=Vector3(half*(2.*t-1.),Q.bridge_y(row,t)-row[2],0.)
		var r:=Vector3(half*(2.*next-1.),Q.bridge_y(row,next)-row[2],0.)
		var edge:=Z*width
		# Travertine treads, with the same sixteen straight chords as
		# the height query. A shaded soffit turns through the lower arch.
		tone(Color("c8aa83") if i%3 else Color("bda282"),0.,4.)
		facet(l-edge,l+edge,r+edge,r-edge,U,true)
		var under_l:=Vector3(l.x,arch(l.x,half,upstream),0)
		var under_r:=Vector3(r.x,arch(r.x,half,upstream),0)
		tone(Color("5a514a"),0.,5.)
		facet(under_l-edge,under_l+edge,under_r+edge,under_r-edge,-U,true)
		for side:float in [-1.,1.]:
			var off:=edge*side
			tone(Color("9d836d"),0.,5.)
			facet(l+off,r+off,under_r+off,under_l+off,Z*side,true)
			var fence:=side*Z*(width-.11)
			var top:=.36 if upstream else .772
			var height:=1.06 if upstream else .89
			var inner:=(width-.331)*side*Z
			proxy(l+inner,r+inner,r+inner+U*height,l+inner+U*height,-Z*side)
			var outer:=(width+.12)*side*Z
			proxy(l+outer,r+outer,r+outer+U*height,l+outer+U*height,Z*side)
			proxy(l+inner+U*height,r+inner+U*height,r+outer+U*height,l+outer+U*height,U)
			var dir:=l.direction_to(r)
			var roll:=Basis(Z,atan2(dir.y,dir.x))
			var middle:=(l+r)*.5+fence
			var length:=l.distance_to(r)
			plank(middle+U*(top*.5-.033),Vector3(length+.019,top+.069,.415),
				Color("937461"),roll,0.,5.)
			plank(middle+U*top,Vector3(length-.012,.111,.481),pigment(COURSES).lightened(.15),roll,0.,4.)
			if upstream:
				rail(l+fence+U*1.047,r+fence+U*1.047,.058,.065,TEA)
				rail(l+fence+U*.58,r+fence+U*.58,.039,.04,IRON)
				for j in 3:
					var post_at:=l.lerp(r,float(j)/3.)+fence
					plank(post_at+U*.729,Vector3(.036,.65,.036),IRON)
				if i%2:
					var q:=l+fence+U*.817
					plank(q,Vector3(.126,.126,.052),BRASS,Basis(Z,PI/4.))
			else:
				for k in 3:
					var p:=middle+U*(.141+.223*k)
					plank(p,Vector3(length-.015,.205,.438),pigment(COURSES),roll,0.,4.)
	# Radial voussoirs around the arch, heavier at the crown.
	if not upstream:
		for side:float in [-1.,1.]:
			var face:=Z*side*(width+.017)
			for i in 17:
				var t:=(i+.024)*PI/17.
				var s:=(i+.976)*PI/17.
				var l:=Vector3(3.76*cos(t),3.07*(sin(t)-1.),0.)
				var r:=Vector3(3.76*cos(s),3.07*(sin(s)-1.),0.)
				var depth:=.521 if i==8 else .382
				var d:=Vector3(cos(t),sin(t),0.)*depth
				var e:=Vector3(cos(s),sin(s),0.)*depth
				tone(HONEY if i==8 else pigment(COURSES).lightened(.104),0.,4.)
				facet(face+l,face+l+d,face+r+e,face+r,Z*side)
	for side:float in [-1.,1.]:
		for j in (5 if upstream else 2):
			var t:=float(j)/(4 if upstream else 1)
			var p:=Vector3(half*(2.*t-1.),Q.bridge_y(row,t)-row[2],side*(width-.11))
			if upstream and j in [1,2,3]:
				plank(p+U*.74,Vector3(.105,.742,.105),TEA)
				plank(p+U*1.13,Vector3(.143,.077,.143),BRASS)
				continue
			plank(p+U*.427,Vector3(.568,1.278,.566),Color("a68d70"),Basis.IDENTITY,.0,5.)
			plank(p+U*1.073,Vector3(.631,.154,.618),HONEY,Basis.IDENTITY,.0,4.)
			plank(p+U*1.161,Vector3(.524,.047,.511),GROUT)
			plank(p+U*1.194,Vector3(.477,.066,.467),TEA)
			plank(p+U*1.23,Vector3(.403,.031,.401),COPPER)
			# The terminal sits beyond the chord. Block the outer corners
			# without narrowing the clear opening down the centre.
			var s:=Vector3(.28,0,.28*side)
			proxy(p-s,p-s+X*.56,p-s+X*.56+U*1.23,p-s+U*1.23,-Z*side)
			var outer:=p+Z*.28*side
			proxy(outer-X*.28,outer+X*.28,outer+X*.28+U*1.23,outer-X*.28+U*1.23,Z*side)
			var peak:=p+U*1.23
			proxy(peak-s,peak-s+X*.56,peak+s,peak+s-X*.56,U)
			for end:float in [-1.,1.]:
				var e:=p+X*.28*end
				proxy(e-Z*.28,e+Z*.28,e+Z*.28+U*1.23,e-Z*.28+U*1.23,X*end)
	xf=Transform3D.IDENTITY

func signboard():
	xf=Transform3D(Basis(U,Q.SIGN_YAW),ground(Q.SIGN))
	for side:float in [-1.,1.]:
		var p:=X*side*1.718
		plank(p+U*.63,Vector3(.478,2.144,.476),Color("9a7e64"),Basis.IDENTITY,0.,5.)
		plank(p+U*1.69,Vector3(.545,.144,.548),HONEY)
		plank(p+U*1.784,Vector3(.461,.057,.461),TEA)
		plank(p+U*1.823,Vector3(.373,.041,.373),COPPER)
	plank(U*1.258,Vector3(3.041,1.097,.185),CEDAR)
	plank(U*1.26+Z*.078,Vector3(2.993,1.02,.069),BRASS)
	plank(U*1.26+Z*.09,Vector3(2.934,.961,.075),TEA)
	for side:float in [-1.,1.]:
		plank(Vector3(.748*side,1.584,.132),Vector3(1.041,.015,.012),BRASS)
		plank(Vector3(1.117*side,.963,.132),Vector3(.263,.014,.012),BRASS)
	for i in 4:
		var v:=X.rotated(Z,i*PI/2.+PI*.25)
		sphere(U*1.578+Z*.143+v*.066,Vector3(.049,.049,.014),CREAM,6)
	disk(U*1.578+Z*.167,.029,SUN,7,Z)
	for s in [-1.,1.]:
		var v:Vector3=Z*s*.204
		proxy(v-X*1.93-U*.42,v+X*1.93-U*.42,v+X*1.93+U*1.823,v-X*1.93+U*1.823,Z*s)
		var edge:Vector3=X*s*1.93
		proxy(edge-Z*.204-U*.42,edge+Z*.204-U*.42,edge+Z*.204+U*1.823,edge-Z*.204+U*1.823,X*s)
	xf=Transform3D.IDENTITY

func picnic():
	xf=Transform3D(Basis(U,.32),ground(Q.PICNIC,.024))
	tone(Color("bc3632"),0.,6.)
	for j in 12:
		for i in 12:
			var pts:=[]
			for uv:Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
				var x:=float(i-6)+uv.x
				var z:=float(j-6)+uv.y
				pts.append(Vector3(x*.225+.017*sin(z),.013+.012*sin(x*2.71+z*.39),z*.166+.017*sin(x)))
			facet(pts[0],pts[1],pts[2],pts[3],U)
	for side:float in [-1.,1.]:
		for i in 27:
			var p:=Vector3(1.348*side,.007,-.984+i*.076)
			plank(p,Vector3(.14,.011,.048),CREAM if i%3 else RED,Basis(U,sin(i)*.16))
	# Woven hamper with an arched handle, linen, apples, a flask and
	# an open book at one corner. Keep the rest of the blanket clear.
	var basket:=Vector3(.792,0.,-.422)
	for i in 8:
		var w:=.533+i*.012
		var p:=basket+U*(.062+i*.044)
		plank(p,Vector3(w,.047,w*.64),ASPEN if i%2 else COPPER)
	for side:float in [-1.,1.]:
		for j in 6:
			var p:=basket+X*(.094*j-.235)+Z*side*.191
			plank(p+U*.215,Vector3(.017,.352,.027),BRASS,Basis(X,.104*side))
	for j in 10:
		var t:=j*PI/10.
		var s:=(j+1)*PI/10.
		pipe(basket+Vector3(cos(t)*.29,.38+sin(t)*.32,0.),
			basket+Vector3(cos(s)*.29,.38+sin(s)*.32,0.),.019,CHERRY,5)
	plank(basket+Vector3(-.106,.392,.04),Vector3(.327,.057,.36),CREAM)
	for j in 4:
		var q:=basket+Vector3(.081+.121*(j%2),.411+.017*sin(j),-.094+.168*floori(j*.5))
		sphere(q,Vector3(.08,.075,.08),RED if j%2 else Color("f2aa39"),7)
		pipe(q+U*.061,q+U*.109+X*.014,.006,CEDAR,4)
	var flask:=Vector3(.952,.0,.089)
	rise(flask,[[.018,.089],[.067,.087,IRON],[.318,.087,SEA],[.36,.06,IVY],[.428,.061,BRASS]],10)
	disk(flask+U*.428,.061,BRASS,10)
	for i in 2:
		var cup:=Vector3(.523+.151*i,0.,.113+.099*i)
		rise(cup,[[.022,.057],[.123,.064,CREAM],[.135,.066,SEA]],9)
		disk(cup+U*.13,.058,CEDAR,9)
	var book:=Vector3(-.794,.058,.376)
	plank(book,Vector3(.487,.042,.307),TEA)
	for side:float in [-1.,1.]:
		plank(book+X*.119*side+U*.031,Vector3(.226,.034,.286),CREAM,Basis(Z,.061*side))
		for n in 6:
			plank(book+Vector3(.119*side,.05,.026*n-.093),Vector3(.155,.004,.008),COBBLE,Basis(Z,.061*side))
	plank(book+Z*.15+U*.041,Vector3(.019,.004,.207),RED)
	xf=Transform3D.IDENTITY

func make_stone():
	ledge_start=collision.size()
	cliff()
	ledge_end=collision.size()
	banks()
	culvert()
	for i in Q.BRIDGES.size(): bridge(Q.BRIDGES[i],i==0)
	signboard()
	picnic()
	orchard()

# Flowering dogwoods, an eastern redbud and banks of azaleas. A large
# leaf mass and flecks of blossom stay visible down the path. The folded
# petals, fern pinnae and soft stems are confined to the two near meshes.
const FOLIAGE := [Color("316039"),Color("54793c"),Color("687f2f"),Color("345d39"),
	Color("4d863a"),Color("699542"),Color("356f51")]
const BLOOM := [
	[Color("cd2950"),Color("f65b71"),Color("fa858a")],
	[Color("dd4c72"),Color("fa96ae"),Color("ffb0aa")],
	[Color("f7e2b8"),Color("fff8db"),Color("fcfbe6")],
	[Color("f6a122"),Color("f7bd31"),Color("ffe681")],
	[Color("6556b0"),Color("9683db"),Color("baa8ee")],
	[Color("d8432d"),Color("f06339"),Color("ff9364")],
]
var limbs:=[]
var buds:=[]
var patches:=[]

func topsoil(q:Vector2)->Vector3:
	var p:=ground(q)
	# Root the plant on the actual stone below it, even on an overhang.
	for j in range(ledge_start,ledge_end,3):
		var a:=collision[j]
		var b:=collision[j+1]
		var c:=collision[j+2]
		var u:=Q.xz(b-a)
		var v:=Q.xz(c-a)
		var e:=Q.xz(p-a)
		var det:=u.cross(v)
		if absf(det)<.00001: continue
		var s:=e.cross(v)/det
		var t:=u.cross(e)/det
		if s>=0. and t>=0. and s+t<=1.:
			p.y=maxf(p.y,a.y+(b.y-a.y)*s+(c.y-a.y)*t)
	return p

func orchard():
	for tree:Vector4 in Q.SAPLINGS:
		var p:=ground(Vector2(tree.x,tree.y))
		var h:=tree.z
		var k:=int(tree.w)
		var bark:=Color("61422e")
		var fork:=p+Vector3(.07,h*.27,-.13)
		taper(p-U*.43,fork,.187,.134,7,bark)
		for side:float in [-1.,1.]:
			var offset:=X*side*.163
			proxy(p+offset-Z*.16,p+offset+Z*.16,fork+offset+Z*.16,fork+offset-Z*.16,X*side)
			offset=Z*side*.16
			proxy(p+offset-X*.16,p+offset+X*.16,fork+offset+X*.16,fork+offset-X*.16,Z*side)
		for i in 6:
			var d:=X.rotated(U,2.4*i+rng.randf_range(-.38,.38))
			var y:=h*(.63+i*.049+rng.randf_range(-.047,.063))
			var arm:=fork+d*h*rng.randf_range(.115,.18)+U*(y*.28)
			var crown:=p+d*h*(.405-.043*i)+U*y
			taper(fork-U*.15,arm,.106,.072,5,bark)
			taper(arm,crown,.075,.037,5,bark)
			limbs.append([crown,h*.238,k])
			var bud:=arm+d.rotated(U,.835)*h*.243+U*h*.16
			taper(arm,bud,.063,.026,5,bark)
			limbs.append([bud,h*.148,k])

# Radial normals give the clusters a sunlit crown, continuous across
# facets. Only the silhouettes need geometry at the far viewing distance.
func cloud(p:Vector3,size:Vector3,paint:Color,steps:=6,scheme:=-1):
	var corners:=PackedVector3Array()
	var lower:=PackedVector3Array()
	var turn:=rng.randf()*PI
	for j in steps:
		var angle:=j*TAU/steps+turn+rng.randf_range(-.14,.14)
		var v:=X.rotated(U,angle)*rng.randf_range(.93,1.14)
		corners.append(p+(v+U*rng.randf_range(.135,.4))*size)
		lower.append(p+(v.rotated(U,1.67/steps)*.711-U*.663)*size)
	for i in steps:
		var j:=(i+1)%steps
		var a:=corners[i]
		var b:=corners[j]
		for pos:Vector3 in [lower[i],a,b,lower[i],b,lower[j],a,p+U*size.y,b]:
			var unit:=(pos-p)/size
			var sun:=clampf(.5+unit.y*.59,0.,1.)
			tone(paint.darkened(.21).lerp(paint.lightened(.146),sun),.074*sun,2.+scheme)
			vertex(pos,(unit+U*.21).normalized())
	tone(paint.darkened(.25),0.,1.)
	for i in range(2,steps): tri(lower[0],lower[i-1],lower[i],-U)

func fleuret(p:Vector3,r:float,tint:Color,n:Vector3,detail:bool):
	var normal:=n.normalized()
	var side:=normal.cross(X if absf(normal.x)<.93 else Z).normalized()
	var base:=p-normal*.14*r
	var k:=5 if detail else 4
	for i in k:
		var d:=side.rotated(normal,TAU*i/k)
		var span:=normal.cross(d)*r*.49
		var edge:=base+d*r*.74+normal*.124*r
		tone(tint,.18)
		tri(base,edge+span,edge-span,normal)
		if detail:
			tone(tint.lightened(.096),.18)
			tri(edge+span,base+d*r+normal*.258*r,edge-span,normal)
	if detail:
		tone(SUN,.178)
		var radius:=side*r*.3
		tri(p+radius,p+radius.rotated(normal,TAU/3.),p+radius.rotated(normal,2.*TAU/3.),normal)

func tuft(p:Vector3,r:float,scheme:int,tree:=false):
	var h:=r*(.61 if tree else rng.randf_range(.488,.819))
	var paint:=pigment(FOLIAGE)
	if tree:
		paint=paint.lerp(Color("91aa50"),.28)
	var top:=p+U*h*.41
	cloud(top,Vector3(r,h,r*.881),paint,6)
	for i in (4 if tree else 3):
		var offset:=X.rotated(U,i*2.16+sin(p.x+p.z))*r*.665
		var centre:=top+offset+U*h*rng.randf_range(-.07,.41)
		var size:=Vector3(.528*r,h*.627,.566*r)
		var shade:=paint.lightened(.035*i)
		if tree and i%3==0: shade=shade.lerp(BLOOM[scheme][1],.41 if scheme==1 else .23)
		cloud(centre,size,shade,4,scheme)
		if scheme<0: continue
		var n:=(offset.normalized()+U*.88).normalized()
		var at:=centre+n*size*.947
		var radius:=clampf(r*.195,.104,.252)
		buds.append([at,n,radius,scheme])
		fleuret(at,radius,pigment(BLOOM[scheme]),n,false)
		if r>.75:
			var head:=centre+U*size.y*.975
			fleuret(head,radius*.96,pigment(BLOOM[scheme]),U,false)
			buds.append([head,U,radius*.76,scheme])
	if not tree: patches.append([p,r,scheme])

func make_borders():
	for row in limbs: tuft(row[0],row[1],row[2],true)
	for slot:Vector4 in [
		Vector4(726.42,253.38,1.16,0),Vector4(727.22,252.29,1.31,2),Vector4(728.78,252.28,1.08,0),
		Vector4(729.82,252.6,.82,1),Vector4(731.18,252.15,.78,-1),Vector4(732.,251.63,.64,2),
		Vector4(727.1,254.92,.94,1),Vector4(728.75,254.35,.76,4),Vector4(729.65,254.58,.66,3),
		Vector4(731.05,254.31,.48,0),Vector4(728.04,256.45,.65,2),Vector4(729.8,256.44,.74,0),
		Vector4(731.29,255.86,.41,-1),Vector4(738.58,251.28,.56,2),Vector4(739.49,252.27,.88,1),
		Vector4(740.86,252.6,.91,1),Vector4(742.64,252.68,1.29,0),Vector4(744.23,253.42,.98,2),
		Vector4(746.01,254.57,1.66,2),Vector4(745.54,255.86,1.13,0),Vector4(743.21,255.47,1.17,5),
		Vector4(742.46,256.42,1.01,0),Vector4(740.09,254.89,.69,-1),Vector4(741.1,257.39,.72,3),
		Vector4(739.14,254.71,.49,4),Vector4(740.23,256.25,.57,0),Vector4(742.39,258.56,1.36,1)]:
		tuft(topsoil(Vector2(slot.x,slot.y))-U*.13*slot.z,slot.z,int(slot.w))
	# Larger island beds around the paths. Leave the sightline from the
	# photo turn and two bays of the lawn clear for visitors.
	for slot:Vector4 in [
		Vector4(725.95,258.16,1.21,0),Vector4(726.76,259.13,.92,1),Vector4(726.1,260.74,.93,0),
		Vector4(726.38,262.,.68,2),Vector4(724.04,258.,1.03,-1),Vector4(724.61,260.,.8,4),
		Vector4(725.36,264.64,.83,1),Vector4(724.93,265.97,.75,1),Vector4(725.44,267.02,.63,2),
		Vector4(730.99,259.69,.55,3),Vector4(731.29,261.05,.72,4),Vector4(731.13,262.52,.52,0),
		Vector4(732.02,263.7,.64,3),Vector4(732.56,266.75,.61,1),Vector4(731.95,268.82,.91,0),
		Vector4(731.96,270.21,.54,0),Vector4(730.2,273.67,.71,2),Vector4(728.75,273.85,.81,4),
		Vector4(742.44,260.6,1.36,0),Vector4(741.94,262.73,1.41,1),Vector4(740.68,264.72,1.13,2),
		Vector4(744.86,264.09,1.52,-1),Vector4(743.17,266.62,1.08,5),Vector4(740.51,267.56,.98,5),
		Vector4(742.58,268.57,1.52,1),Vector4(743.53,270.81,1.32,0),Vector4(742.13,271.44,1.08,2),
		Vector4(749.77,254.27,1.14,2),Vector4(747.08,248.23,1.05,1),Vector4(746.31,257.92,1.47,4),
		Vector4(727.41,246.32,1.05,2),Vector4(728.9,246.57,.83,1),Vector4(730.12,246.1,.81,0),
		Vector4(740.84,245.39,1.12,0),Vector4(740.26,243.69,.91,2),
		Vector4(718.27,318.7,.74,3),Vector4(717.51,317.7,.61,2),
		Vector4(719.51,327.,.96,2),Vector4(720.67,328.05,.65,3),Vector4(721.21,326.69,.61,2),
		Vector4(721.86,331.37,1.01,1),Vector4(723.17,332.31,1.11,0),Vector4(724.87,332.34,.89,2),
		Vector4(718.58,308.46,1.05,1),Vector4(720.17,307.65,1.26,2),Vector4(722.25,307.31,1.18,0),
		Vector4(724.21,307.86,1.41,0),Vector4(726.33,308.34,.92,2),
		Vector4(714.34,348.38,1.18,0),Vector4(715.8,348.24,.95,2),Vector4(717.45,350.41,.91,0),
		Vector4(716.68,352.33,.61,1),Vector4(718.22,351.96,.74,3),
		Vector4(729.64,350.98,.71,0),Vector4(728.81,349.77,.79,1),
		Vector4(732.59,355.77,1.12,5),Vector4(733.44,357.03,1.15,3),Vector4(734.67,358.12,.72,2),
		Vector4(730.96,358.68,1.02,1),Vector4(732.24,359.9,.9,0),
		Vector4(738.66,368.12,.92,0),Vector4(737.13,367.87,1.14,1),Vector4(735.91,367.54,.83,3),
		Vector4(743.47,353.07,1.07,1),Vector4(742.87,354.16,.88,0),Vector4(744.29,354.88,.67,2),
		Vector4(748.36,360.61,1.18,0),Vector4(746.65,362.4,1.04,2),Vector4(746.6,364.21,1.36,4)]:
		tuft(ground(Vector2(slot.x,slot.y),-.086*slot.z),slot.z,int(slot.w))
	for side:float in [-1.,1.]:
		var z:=224.6
		while z<351.:
			if z>=243. and z<274.: z=274.4
			var q:=Q.xz(shore(z,side))+BASE+Vector2.RIGHT*side*rng.randf_range(.79,1.47)
			var r:=rng.randf_range(.56,1.07)
			if not Q._lane(q,r*.87) and Q.lift(q)==0.:
				var palette:Array=[0,1,2,-1,-1,4,2,3]
				tuft(ground(q,-.06),r,palette[rng.randi()%palette.size()])
			z+=rng.randf_range(2.39,5.71)

func blade(base:Vector3,reach:Vector3,width:float,tint:Color):
	var n:=reach.normalized().cross(U)
	if n.length()<.03: return
	var flank:=n.normalized()*width
	var ridge:=base+reach*.55+U*width
	var bent:=base+reach-U*width*.41
	tone(tint,.32)
	tri(base,ridge-flank,bent,U)
	tone(tint.lightened(.108),.32)
	tri(base,bent,ridge+flank,U)

func fern(p:Vector3,r:float):
	for j in 6:
		var dir:=X.rotated(U,1.26*j+sin(p.z))
		var off:=dir.cross(U)
		var apex:=p+r*(dir*.71+U*rng.randf_range(.52,1.14))
		for i in 5:
			var h:=float(i)*.2
			var a:=p.lerp(apex,h)+U*(.86*r*h*(1.-h))
			var b:=p.lerp(apex,h+.2)+U*(.86*r*(h+.2)*(.8-h))
			tone(Color("78a540") if j%2 else Color("618d36"),h*.36)
			tri(a-off*r*.019,b,a+off*r*.019,U)
			if i==0: continue
			for side:float in [-1.,1.]:
				var tip:=a+off*side*r*(.212-.134*h)+dir*r*.09+U*r*.046
				tri(a,b,tip,U)

func flags(p:Vector3,r:float,scheme:int):
	for i in 7:
		var offset:=X.rotated(U,i*2.4+r)*r*rng.randf_range(.28,.59)
		blade(p,offset+U*r*rng.randf_range(.52,1.29),r*.105,pigment(FOLIAGE))
	for i in 3:
		var d:=X.rotated(U,TAU*i/3.+r)
		var head:=p+U*r*rng.randf_range(.91,1.43)+d*(.34*r)
		tone(Color("548731"),.31)
		tri(p-X*.012,p+X*.012,head,Z)
		fleuret(head,r*.201,pigment(BLOOM[scheme]),d+U*.71,true)

func blossoms(north:bool):
	for row in buds:
		var p:Vector3=row[0]
		if north!=(p.z<0.): continue
		var n:Vector3=row[1]
		var radius:float=row[2]
		var tangent:=n.cross(Z).normalized()
		var variant:int=row[3]
		var count:=2 if p.y>3. or radius<.126 else 3
		for j in count:
			var d:=tangent.rotated(n,TAU*j/count+p.x)
			fleuret(p+d*radius*.695+n*.014,radius*.611,pigment(BLOOM[variant]),n+d*.144,true)
		blade(p-n*.071,tangent*radius*1.53+n*.05,radius*.37,pigment(FOLIAGE))
	for row in patches:
		var p:Vector3=row[0]
		if north!=(p.z<0.): continue
		var r:float=row[1]
		for j in 3:
			var d:=Z.rotated(U,j*TAU/3.+p.x)
			var base:=p+U*r*.2+d*r*.79
			for k in 4:
				blade(base,d.rotated(U,k*.89-1.54)*(.54*r)+U*r*rng.randf_range(.25,.84),.086*r,pigment(FOLIAGE))
	# Small repeated groups follow the wet margins, rather than dotting
	# the whole lawn. The yellow and violet flags stand above the leaves.
	for side:float in [-1.,1.]:
		var z:=225.49 if north else 295.51
		while z<(295. if north else 366.):
			if z>247. and z<257.: z=257.
			var bank:=shore(z,side)
			var q:=Q.xz(bank)+BASE+Vector2.RIGHT*side*rng.randf_range(.29,.68)
			var p:=ground(q)
			p.y=maxf(p.y,bank.y+.047)
			if (z<356.9 or z>363.84) and not Q._lane(q,.45):
				var r:=rng.randf_range(.34,.64)
				if rng.randf()<.45:
					fern(p,r*1.4)
				else:
					flags(p,r,[2,3,4][rng.randi()%3])
			z+=rng.randf_range(1.43,2.59)
	if not north: return
	# The foliage hanging over the old cuts breaks up the horizontal
	# shelves. Graduated leaf sizes let each strand finish in a point.
	for v:Vector2 in [Vector2(727.6,253.34),Vector2(728.74,253.17),Vector2(730.06,253.15),
		Vector2(731.19,252.32),Vector2(739.04,252.62),Vector2(740.48,253.59),
		Vector2(740.89,254.28),Vector2(742.17,253.76),Vector2(742.17,256.73)]:
		var root_pos:=topsoil(v)
		for j in 4:
			var a:=root_pos+X*(j-1.5)*.19
			var size:=rng.randi_range(5,11)
			for k in size:
				var q:=a-U*k*.108+Z*(.171+.079*k)+X*.086*sin(k*1.15)
				var d:float=1.-float(k)/size
				var dir:=Vector3((.06+.14*d)*(-1. if k%2 else 1.),-.133,.016)
				blade(q,dir,.076*d+.027,pigment(FOLIAGE))

func make_azaleas():
	blossoms(true)

func make_meadow():
	blossoms(false)
