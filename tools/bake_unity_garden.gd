extends "res://../tools/bake_welborn.gd"
## The paths follow the circular plaza in the SC orthophoto, connected
## to the trail and existing footways. The playable chimes are an original
## interpretation of the outdoor instruments in the Donovan play area.
## godot --headless --path game -s ../tools/bake_unity_garden.gd -- --write
const GARDEN = preload("res://world/music_garden.gd")
const ROSE := Color("b9795c")
const SAND := Color("dfc49c")
const PAVING := Color("e7d3ae")
const SHELL := Color("fff0c8")
const TRIM := Color("714530")
const LAGOON := Color("357b74")
const SHALE := Color("386365")
var city
var save := false

func _initialize():
	bake.call_deferred()

func bake():
	save = "--write" in OS.get_cmdline_user_args()
	rng.seed=8074
	sound()
	city = load("res://world/world_builder.gd").new()
	city.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	city.terrain = load("res://world/terrain.gd").new(true)
	city.prepare_ground_raster(false)
	for item in ["farr_key","farr_frame","unity_shade","unity_walk","unity_pavilion","unity_climber","unity_bands","unity_spout"]:
		material = ShaderMaterial.new()
		var shader := "commons" if item in ["unity_walk","unity_pavilion"] else "ironwork"
		if item in ["farr_key","unity_spout"]: shader = item
		material.shader = load(DEST+shader+".gdshader")
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		call(item)
		surface.index()
		var baked := surface.commit()
		baked.surface_set_material(0,material)
		var triangles := baked.surface_get_array_index_len(0)/3
		print("UNITY GARDEN ",item," ",triangles," faces ",baked.get_aabb())
		if save: valid = ResourceSaver.save(baked,DEST+item+".res",ResourceSaver.FLAG_COMPRESS)==OK and valid
	city.terrain.free()
	city.free()
	quit(0 if valid else 1)

func sound():
	# A short wood strike and two slightly detuned resonances of a bell,
	# with a soft tail. D4 is the lowest chime. No runtime synthesis.
	const HZ := 32000
	var bytes := PackedByteArray()
	bytes.resize(int(HZ*1.52)*2)
	var peak:=0.
	for i in bytes.size()/2:
		var t := float(i)/HZ
		var phase := TAU*293.6648*t
		var wave := (.59*sin(phase)+.24*sin(phase*1.0028))*exp(-3.55*t)
		wave += .17*sin(phase*2.012)*exp(-6.85*t)
		wave += .14*sin(phase*3.94)*exp(-9.6*t)+.08*sin(phase*5.38)*exp(-19.*t)
		wave += rng.randf_range(-.18,.18)*exp(-172.*t)
		wave *= .72*smoothstep(0.,.005,t)*(1.-smoothstep(1.28,1.51,t))
		peak=maxf(peak,absf(wave))
		bytes.encode_s16(i*2,roundi(wave*32767.))
	var bell:=AudioStreamWAV.new()
	bell.format=AudioStreamWAV.FORMAT_16_BITS
	bell.mix_rate=HZ
	bell.data=bytes
	print("UNITY GARDEN mallet peak ",peak)
	valid=peak<.85 and peak>.4
	if save: valid=ResourceSaver.save(bell,DEST+"farr_bell.res",ResourceSaver.FLAG_COMPRESS)==OK and valid

func farr_key():
	# UV is a mask. The instance supplies the pigment, keeping the milk
	# glass inlays and the warm metal rim the same on each pitch.
	plank(U*.033,Vector3(1.765,.066,2.84),Color.WHITE,Basis.IDENTITY,0.,.03)
	plank(U*.059,Vector3(1.669,.044,2.74),Color.WHITE,Basis.IDENTITY,0.,1.)
	for z in [-1.,1.]:
		for i in 3:
			plank(Vector3(i*.27-.27,.083,z*1.18),Vector3(.17,.005,.052),Color.WHITE,Basis.IDENTITY,0.,.03)
	for j in 3:
		var p := Vector3((j-1)*.321,0,-2.1)
		var bottom := .55+.129*j
		taper(p+U*bottom,p+U*2.04,.124,.124,14,Color.WHITE,1.,1.)
		for y in [bottom+.057,1.92]:
			taper(p+U*y,p+U*(y+.042),.131,.131,14,Color.WHITE,0.,1.)

func farr_frame():
	# A continuous cedar rack with brass collars and small copper roofs.
	for i in 9:
		var p:=Vector3((i-4)*GARDEN.STEP,0,-2.1)
		plank(p+U*1.165,Vector3(.151,2.4,.15),CHERRY)
		plank(p+U*.179,Vector3(.175,.36,.174),STEEL)
		plank(p+U*2.303,Vector3(.224,.124,.225),COPPER)
		plank(p+U*.38,Vector3(.176,.08,.175),BRASS)
		for z in [-1,1]:
			plank(p+Vector3(0,2.451,.145*z),Vector3(.286,.062,.36),LAGOON,Basis(X,.41*z))
	for side in [-1,1]:
		plank(Vector3(0,2.238,-2.1+side*.095),Vector3(14.75,.204,.061),OAK)
		plank(Vector3(0,2.167,-2.1+side*.107),Vector3(14.75,.047,.072),TRIM)
	for i in 8:
		var p:=Vector3(GARDEN.center(i),0,-2.1)
		for j in 3:
			var stem := p + X*((j-1)*.321)
			pipe(stem+U*1.98,stem+U*2.31,.017,STEEL)
		disk(p+U*2.25+Z*.13,.043,BRASS,9,Z)
	# Low pentatonic drums on the opposite verge. Leave the lane clear.
	for side in [-1,1]:
		for i in 3:
			var p:=Vector3(5.7*side+i*.68*side,0,2.32+sin(i*2.)*.25)
			var h:=.644+i*.161
			taper(p,p+U*h,.226,.273,14,GARDEN.COLORS[i*2])
			taper(p+U*(h-.06),p+U*h,.29,.29,14,STEEL)
			disk(p+U*h,.29,SHELL,14)
			for j in 6:
				var d:=Vector3(cos(j*PI/3.),0,sin(j*PI/3.))
				pipe(p+d*.216,p+U*h+d*.28,.019,CREAM)
	# A painted, two-sided direction board.
	for x in [-1.52,1.52]:
		plank(Vector3(x,.762,2.75),Vector3(.105,1.53,.105),TRIM)
		plank(Vector3(x,1.545,2.75),Vector3(.19,.096,.18),BRASS)
	plank(Vector3(0,1.095,2.75),Vector3(3.25,.866,.115),SHALE)
	for y in [.669,1.513]:
		plank(Vector3(0,y,2.75),Vector3(3.28,.075,.14),OAK)

func unity_shade():
	# Amber fabric dips between the corner ribs of the square sun shades.
	rise(Vector3.ZERO,[[0.,.205],[.12,.205,STEEL],[.21,.117,BRASS],[3.2,.086,STEEL],[3.94,.088,STEEL]],12)
	for i in 4:
		var dir := X.rotated(U,i*PI*.5)
		var span := dir.rotated(U,PI*.5)
		var prev := PackedVector3Array()
		for j in 13:
			var v := (j-6.)/6.
			var edge := dir*(2.73-.285*(1.-v*v)) + span*(2.73*v)
			var col := PackedVector3Array()
			for k in 5:
				var t := k*.25
				var height := 3.915 - 1.12*pow(t,.74) - .066*v*v*t
				var p := edge*t + U*height
				col.append(p)
				if k==0: continue
				if j==0 or j==6 or j==12:
					pipe(p-U*.045,col[k-1]-U*.045,.034,STEEL)
				if j==0: continue
				tone(Color("eda960") if (i%2==0) else Color("f8c778"))
				var normal := (col[k]-col[k-1]).cross(prev[k]-col[k]).normalized()
				quad(prev[k-1],prev[k],col[k],col[k-1],normal if normal.y>=0. else -normal)
			if j>0:
				tone(RED)
				quad(prev[4],col[4],col[4]-U*.061,prev[4]-U*.061,dir)
			prev=col
		pipe(U*2.446,U*3.197+dir*1.12,.036,STEEL,6)
		pipe(U*2.757,U*3.176+dir*1.33+span*1.53,.031,STEEL,6)
	disk(U*3.94,.088,STEEL,14)

func walk_at(q: Vector2, lift: float) -> Vector3:
	var y: float = city.terrain.height(q.x,q.y)
	return Vector3(q.x-GARDEN.PLAZA.x,y-GARDEN.BASE+lift,q.y-GARDEN.PLAZA.y)

func ribbon(center_line: PackedVector2Array, width: float, offset: float, trim := true, blue := false):
	var count:=center_line.size()
	var prev := PackedVector3Array()
	var closed := center_line[0].is_equal_approx(center_line[count-1])
	var edge := minf(.22,.13*width)
	for i in count:
		var before:=center_line[i-1] if i else center_line[count-2 if closed else 0]
		var after:=center_line[i+1] if i+1<count else center_line[1 if closed else count-1]
		var normal: Vector2=(after-before).normalized().orthogonal()
		var col:=PackedVector3Array()
		for j in 5:
			var d:float=[-.5*width,-.5*width+edge,0.,.5*width-edge,.5*width][j]
			col.append(walk_at(center_line[i]+normal*d,offset))
			if j==0 or i==0: continue
			if blue:
				tone(Color("4aa4bb") if j in [1,4] else Color("247ea3"))
			else:
				tone(ROSE if trim and (j==1 or j==4) else PAVING,0.,6.)
			var n:Vector3=(col[j]-col[j-1]).cross(prev[j]-col[j]).normalized()
			quad(prev[j-1],prev[j],col[j],col[j-1],n if n.y>0 else -n)
		prev=col

func stroll(pts: Array, width: float, lift: float, blue := false):
	var path:=Curve2D.new()
	path.bake_interval=.85
	for i in pts.size():
		var p:Vector2=pts[i]
		var dir:Vector2=pts[mini(pts.size()-1,i+1)]-pts[maxi(0,i-1)]
		var prev:float=p.distance_to(pts[maxi(i-1,0)])*.32
		var next:float=p.distance_to(pts[mini(i+1,pts.size()-1)])*.32
		path.add_point(p,-dir.normalized()*prev,dir.normalized()*next)
	ribbon(path.get_baked_points(),width,lift,true,blue)

func ring(at: Vector2, radius: float, width: float, y: float, trim := false):
	var path:=PackedVector2Array()
	for i in 121: path.append(at+Vector2.from_angle(i*TAU/120.)*radius)
	ribbon(path,width,y,trim)

func unity_walk():
	var o:=GARDEN.PLAZA
	ring(o,13.92,6.05,.045)
	ring(o,19.54,4.66,.081,true)
	stroll([Vector2(-993.7,-675.),Vector2(-991.,-692.),Vector2(-987.,-706.),Vector2(-979.,-723.8)],5.8,.063)
	stroll([Vector2(-956.7,-736.),Vector2(-945.2,-732.8),Vector2(-947.2,-739.7),Vector2(-942.35,-747.63),Vector2(-941.8,-748.5)],4.3,.093)
	stroll([Vector2(-945.2,-732.8),Vector2(-941.7,-726.),Vector2(-940.7,-721.)],3.7,.072)
	stroll([Vector2(-1001.,-756.7),Vector2(-996.,-755.),Vector2(-991.,-754.)],4.8,.061)
	stroll([Vector2(-978.8,-763.3),Vector2(-972.6,-771.),Vector2(-973.25,-777.36)],4.3,.06)
	stroll([GARDEN.lane(-10.),GARDEN.lane(-7.05)],3.18,.056)
	stroll([GARDEN.lane(7.05),GARDEN.lane(12.)],3.18,.061)
	stroll([GARDEN.lane(-10.),Vector2(-986.1,-784.),Vector2(-979.9,-782.5),Vector2(-973.25,-777.36),Vector2(-967.,-772.)],3.45,.063)
	stroll([GARDEN.lane(-7.3),GARDEN.lane(7.3)],5.4,.046)
	stroll([GARDEN.lane(-9.,-.95),GARDEN.lane(-8.69,-3.73),GARDEN.lane(-5.7,-6.83),
		GARDEN.lane(-2.75,-6.5),GARDEN.lane(-1.,-6.),GARDEN.lane(1.,-6.),
		GARDEN.lane(4.,-7.),GARDEN.lane(6.52,-6.3),GARDEN.lane(8.6,-3.68)],2.62,.086,true)
	stroll([Vector2(-967.23,-772.16),Vector2(-959.,-773.1),Vector2(-948.,-780.8),Vector2(-932.,-779.9),Vector2(-928.45,-770.77),Vector2(-929.,-769.9)],3.98,.087)
	stroll([Vector2(-940.,-731.),Vector2(-919.,-734.),Vector2(-908.,-750.),Vector2(-917.,-776.)],3.6,.069)

func arc(r0: float, r1: float, y: float, colors: Array, count: int):
	for i in count:
		var a := Vector3(cos(i*TAU/count),0,sin(i*TAU/count))
		var b := Vector3(cos((i+1)*TAU/count),0,sin((i+1)*TAU/count))
		tone(colors[i%colors.size()])
		quad(a*r0+U*y,a*r1+U*y,b*r1+U*y,b*r0+U*y,U)

func unity_bands():
	# Directional banding like the ripples of a stone tossed in the Reedy.
	for row in [[.31,.47],[2.11,2.25],[3.44,3.57],[4.42,4.63],[6.69,6.83],[7.06,7.14],[9.31,9.58],[10.57,10.98]]:
		arc(row[0],row[1],.113,[SHELL,LAGOON,SEA,SHALE],96)

func unity_spout():
	# A small stream and 3 staggered droplets. The shader runs all 42
	# outlets from one clock. UV.x separates droplets from the jet.
	for j in 8:
		var a := Vector3(cos(j*TAU/8.),0,sin(j*TAU/8.))
		var b := Vector3(cos((j+1)*TAU/8.),0,sin((j+1)*TAU/8.))
		for k in 6:
			var lo := k/6.
			var hi := (k+1)/6.
			tone(Color("73dedd") if j%3 else Color("befff4"))
			var width := lerpf(.057,.022,lo)
			var tip := lerpf(.057,.022,hi)
			quad(a*width+U*lo,a*tip+U*hi,b*tip+U*hi,b*width+U*lo,a)
	for i in 3:
		var phase := (i+1)*TAU/3.
		var p := Vector3(cos(phase)*.061,1.,sin(phase)*.061)
		taper(p-U*.069,p,.001,.043,5,SHELL,0.,float(i+1))
		taper(p,p+U*.044,.043,.001,5,SHELL,0.,float(i+1))

# A low split roof, fascia, cedar lining, louvered clerestory, service
# screens and a trail-facing porch. The planter troughs flank the entrance.
func unity_pavilion():
	plank(Vector3(0.,1.52,-3.865),Vector3(15.58,3.48,7.73),Color("c0875e"),Basis.IDENTITY,0.,4.)
	plank(Vector3(-1.235,1.416,-10.53),Vector3(13.11,3.23,5.7),Color("958e7b"),Basis.IDENTITY,0.,3.)
	plank(Vector3(0.,.204,-3.865),Vector3(15.68,.57,7.805),Color("655447"),Basis.IDENTITY,0.,3.)
	plank(Vector3(-1.235,3.13,-10.68),Vector3(13.73,.208,6.03),ZINC)
	plank(Vector3(-1.235,3.256,-10.68),Vector3(13.47,.075,5.92),Color("a4b0a7"),Basis.IDENTITY,0.,5.)
	plank(Vector3(0.,3.319,-3.064),Vector3(16.284,.161,9.66),CEDAR)
	plank(Vector3(0.,3.50,-3.08),Vector3(16.49,.274,9.84),STEEL)
	plank(Vector3(0.,3.654,-3.08),Vector3(16.38,.035,9.68),Color("a5b4b2"),Basis.IDENTITY,0.,5.)
	plank(Vector3(0.,3.57,1.847),Vector3(16.46,.037,.017),INLAY)
	plank(Vector3(0.,.005,.924),Vector3(16.21,.141,1.99),SLAB,Basis.IDENTITY,0.,6.)
	for i in 34:
		plank(Vector3((i-16.5)*.477,3.181,.86),Vector3(.088,.124,1.84),OAK)
	for i in 7:
		var p:=Vector3((i-3)*2.158,3.083,1.2)
		taper(p,p+U*.11,.159,.17,12,INK)
		disk(p-U*.005,.139,LIGHTS,12,-U,1.8)
	plank(Vector3(0.,2.982,.012),Vector3(14.34,.383,.096),GLASS,Basis.IDENTITY,.14,.63)
	for i in 23:
		plank(Vector3((i-11)*.637,2.982,.079),Vector3(.043,.388,.059),INK)
	for side in [-1.,1.]:
		var post := Vector3(7.26*side,0,1.25)
		plank(post+U*1.64,Vector3(.186,3.24,.186),INK)
		plank(post+U*.23,Vector3(.267,.385,.267),ZINC)
		rail(post+U*2.4,post+U*3.21-X*side*.85,.133,.137,STEEL)
		plank(Vector3(side*7.752,1.535,-3.87),Vector3(.142,2.2,7.74),Color("ca9a68"),Basis.IDENTITY,0.,4.)
		for row in 16:
			plank(Vector3(side*7.864,1.585,-7.589+row*.489),Vector3(.111,3.13,.061),CHERRY)
		for x in [2.83,7.26]:
			plank(Vector3(side*x,1.628,.052),Vector3(.143,3.23,.144),SHADOW)
		var doorway := Vector3(5.282*side,0.,.06)
		plank(doorway+U*1.194,Vector3(1.523,2.38,.093),SHADOW)
		plank(doorway+Vector3(0,1.207,.057),Vector3(1.314,2.205,.06),SHALE)
		for j in 5:
			plank(doorway+Vector3(0.,.259+j*.083,.096),Vector3(.987,.026,.019),STEEL)
		plank(doorway+Vector3(.413,1.161,.152),Vector3(.056,.553,.054),SHELL)
		plank(doorway+U*2.596,Vector3(1.944,.423,.129),IVY)
		wall_lamp(Vector3(3.887*side,1.954,.081))
		for z in [-2.1,-9.45]:
			var vent:=Vector3(3.*side,3.27 if z<-7. else 3.66,z)
			taper(vent,vent+U*.24,.227,.188,12,ZINC)
			taper(vent+U*.24,vent+U*.32,.264,.261,12,STEEL)
			disk(vent+U*.32,.261,ZINC,12)
	plank(Vector3(0.,1.84,.086),Vector3(4.31,1.319,.14),IVY)
	for side in [-1.,1.]:
		plank(Vector3(0.,1.84+.601*side,.164),Vector3(4.198,.023,.014),ASPEN)
		plank(Vector3(side*2.089,1.84,.164),Vector3(.023,1.224,.014),ASPEN)

# The low green climbing arches sit on a winding blue strip beside the
# instruments in the playground. Leave a full ride-through opening.
func unity_climber():
	var tube := Color("426d3c")
	var spring := Color("99bf3a")
	for side in [-1.,1.]:
		var point := Vector3.ZERO
		for i in 23:
			var a:=PI*i/22.
			var next := Vector3(.873*side,3.21*sin(a),1.778*cos(a))
			if i>0:
				pipe(point,next,.061,tube,8)
			if i%2==1:
				sphere(next,Vector3.ONE*.087,spring,4)
				if side<0. and i in [1,3,5,7,9,11,13,15,17,19,21]:
					pipe(next,next+X*1.746,.038,IVY,7)
			point=next
		for x in [-.873,.873]:
			var shoe:=Vector3(x,0.,side*1.778)
			rise(shoe,[[0.,.18],[.135,.18,STEEL],[.22,.114,spring]],8)
		# Flower wheels on the outer faces leave clear sightlines.
		var hub := Vector3(0.,1.237,side*1.739)
		for i in 5:
			var dir:=X.rotated(Z,TAU*i/5.)
			sphere(hub+dir*.269,Vector3(.178,.187,.079),spring,5)
		pipe(hub,hub+Z*side*.123,.146,STEEL,12)
		disk(hub+Z*side*.127,.123,SUN,12,Z*side)
		var cat := Vector3(3.235,0.,2.085*side)
		# Small spinner discs either side of the blue track.
		if side<0.: cat.z-=1.3
		rise(cat,[[.015,.174],[.212,.159,STEEL],[.326,.417,LAGOON],[.46,.45,spring],[.515,.399,IVY]],14)
		disk(cat+U*.516,.398,IVY,14)
		for i in 7:
			var end:=cat+U*.524+X.rotated(U,TAU*i/7.)*.308
			pipe(cat+U*.524,end,.018,spring,5)
