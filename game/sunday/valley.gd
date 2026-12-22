extends "res://sunday/workshop.gd"
## Distances along the ride are measured on a single baked curve. Dressing,
## meetings, bike and navigation sample the same curve, including on bends.
const PAPER = "fff0c9"
const SLATE = "2a4b54"
const WOOD = "995737"
# Finishes that light up in the evening (paint.gdshader): a lamp glows in its own color, a pane turns warm.
const LAMP = .75
const PANE = .65
const LEAF = ["417445","79a743","377152","83a338","a6b448","619445","e5a448"]
const BLOOM = ["fff5d7","ffbc28","ff6654","f89db3"]
var road := Curve3D.new()
var river := Curve3D.new()
var rng := RandomNumberGenerator.new()
var data: Dictionary
var span: float
var length: float
var stops := []
var trees: Array[Vector3] = []
var terrace: Node3D          # the café's tables (terrace.gd)
var lamps: Array[Vector3] = []

func point(pair: Array) -> Vector3:
	return Vector3(pair[0],0,pair[1])

func place(key: String) -> Vector3:
	return point(data.places[key] if data.places.has(key) else data.landmarks[key])

func _curve(c: Curve3D, points: Array):
	c.bake_interval = .22
	for i in points.size():
		var p: Vector3 = points[i]
		var a: Vector3 = points[maxi(i-1,0)]
		var b: Vector3 = points[mini(i+1,points.size()-1)]
		var tangent := a.direction_to(b)*minf(3.8,minf(p.distance_to(a),p.distance_to(b))*.32)
		c.add_point(p,-tangent,tangent)

func plot():
	data = JSON.parse_string(FileAccess.get_file_as_string("res://sunday/greenville.json"))
	_curve(river,data.river.map(point))
	var path := [place("shanna_library"),Vector3(4,0,-120),Vector3(22,0,-101),place("hyatt_regency"),
		Vector3(24,0,-71),Vector3(18,0,-59),place("main_street"),Vector3(11,0,-36),Vector3(8,0,-22),
		Vector3(7,0,-11),Vector3(9,0,-3),Vector3(10,0,4),Vector3(7,0,7.6),Vector3(0,0,9.56),Vector3(-7,0,7.6),
		Vector3(-8,0,4),Vector3(-6,0,-3),Vector3(-11,0,-12),Vector3(-15,0,-21),Vector3(-19,0,-28)]
	# Bias the parallel sections away from the stream to fit the flared shoulders.
	for pair in data.trail:
		var p := point(pair)
		if p.z < -225: break
		var q := river.get_closest_point(p)
		if p.z < -107: p.x = minf(p.x,q.x-5)
		elif p.x > -138: p = q + Vector3(-.47,0,.88)*maxf(5.1,p.distance_to(q))
		if p.distance_to(path.back()) > 3.7: path.append(p)
	path.append(place("swamp_rabbit_cafe")+X*-2)
	_curve(road,path)
	length = road.get_baked_length()
	span = road.get_closest_offset(place("liberty_bridge"))
	stops = preload("res://sunday/neighbors.gd").stops()
	for stop in stops:
		stop.d = road.get_closest_offset(place(stop.place))
		stop.person = data.people[stop.id]
		stop.card = data.lore.filter(func(c): return c.id == stop.lore)[0]
	stops.sort_custom(func(a,b): return a.d < b.d)

func at(d: float, lane := 0.0) -> Vector3:
	return road.sample_baked(d,true)+side(d)*lane

func direction(d: float, reach := .65) -> Vector3:
	return road.sample_baked(d-reach).direction_to(road.sample_baked(d+reach))

func side(d: float) -> Vector3:
	return direction(d).cross(UP)

func build():
	rng.seed = 864
	var hall: Dictionary = stops.filter(func(stop): return stop.id=="shannon_lavrine")[0]
	finish_type = .1
	box(Vector3(-80,-.26,-100),Vector3(460,.4,510),"9ab962")
	finish_type = 1.0
	# Flat ribbons follow the survey lines. Their heights separate water, path,
	# shoulder and boardwalk without piling overlapping coplanar meshes.
	_ribbon(river,2.68,-.047,"82b891")
	_ribbon(river,2.43,-.027,"52bfba")
	_ribbon(road,2.22,-.013,"cc9d65")
	_ribbon(road,2.09,.001,"efce8d")
	_ribbon(road,1.88,.008,"f6d69a")
	for i in int(river.get_baked_length()*2):
		var p := river.sample_baked(i*.5)
		var q := river.sample_baked(i*.5+.2)
		var v := p.direction_to(q).cross(UP)
		var s := -1 if i%2 else 1
		puff(p+v*rng.randf_range(-1.85,1.85),Vector3(rng.randf_range(.09,.4),.012,.046),"a3ebd9",Basis(UP,rng.randf_range(-.2,.2)))
		var bank := p+v*s*2.35
		if _clear(bank,2.6):
			puff(bank,Vector3(.43,rng.randf_range(.12,.42),.42),["7e9184","96a094","a6aa86"][i%3])
			if i%3 == 0: _shrub(bank+v*s*.35,.46)
	_bridge()
	_falls()
	_main_street()
	for i in int(length):
		var d := float(i)
		var town := d < span-21
		var on_span := absf(d-span)<8
		if not on_span:
			for s in [-1,1]:
				var p := at(d,s*2.5)
				for j in 4:
					var fleck := at(d+rng.randf(),rng.randf_range(.4,2.08)*s)
					puff(fleck,Vector3(.058,.009,.028),["dca773","ffedb9"][j%2])
				if i%13==2 and _clear(p,2.2):
					_lamp(p+side(d)*s*.56 if town else p)
				if i%8==0 and not town and _clear(p,2.23):
					_shrub(p,.54)
				if i%3==0 and not town and _clear(p,2.2):
					_flowers(p,rng.randf_range(.19,.42))
				if i%5==1:
					var root := at(d,s*(3.59 if town else rng.randf_range(4.2,5.9)))
					if _clear(root,3.35) and (not town or i%10==1) and root.distance_to(Vector3(1,0,3))>4.3: _tree(root,rng.randf_range(.94,1.14),rng.randi_range(0,5),town)
				if town and i%8==0:
					var site := at(d,s*8.9)
					if _clear(site,5.65) and site.distance_to(river.get_closest_point(site))>5.9:
						origin = Transform3D(Basis.looking_at(side(d)*s,UP),site)
						if absf(d-hall.d)<5 and s==hall.side:
							var dice := rng.state      # the rest of the road keeps its trees where they are
							_city_hall()
							rng.state = dice
						else: _house(i+int(s),true)
						origin = Transform3D.IDENTITY
		if i%2==0:
			for s in [-1,1]:
				var p := at(d,s*rng.randf_range(8.0,32.0))
				if _clear(p,6.0):
					if town and p.z < 2.0 and i%4==0 and p.distance_to(river.get_closest_point(p)) > 7 and p.distance_to(road.get_closest_point(p))>11:
						var h := rng.randf_range(7,21)
						box(p+UP*(h*.5-.2),Vector3(7,h,6),["d8a574","e99b76","f7c285","b4b6a5"][i%7%4])
						box(p+UP*h,Vector3(7.26,.48,6.2),PAPER)
						for level in int(h/2.7):
							for edge in [-1,1]:
								var center := p+UP*(1.34+level*2.7)
								box(center+X*edge*3.51,Vector3(.07,1.42,5.2),"577682")
								box(center+Z*edge*3.02,Vector3(6.2,1.42,.07),"52707b")
								for j in [-1,0,1]:
									box(center+X*edge*3.56+Z*j*1.32,Vector3(.108,1.46,.1),PAPER)
									box(center+Z*edge*3.06+X*j*1.63,Vector3(.15,1.46,.092),PAPER)
					else: _tree(p,rng.randf_range(.8,1.45),rng.randi_range(0,5))
	for stop in stops:
		var sign_side: int = stop.side
		var root := at(stop.d,sign_side*2.48)
		origin = Transform3D(Basis.looking_at(side(stop.d)*sign_side,UP),root)
		if stop.id in ["ty_houck","shanna_raines","main_st_mike","mary_mcgowan"]:
			_stand(stop.person.outfit_colour)
		origin = Transform3D.IDENTITY
		var person := preload("res://sunday/neighbors.gd").new()
		add_child(person)
		person.position = root
		person.rotation.y = atan2(-side(stop.d).x*sign_side,-side(stop.d).z*sign_side)
		person.make(stop.person)
		stop.root = root
		stop.actor = person
	_landmarks()
	finish()
	_lamplight()
	terrace = preload("res://sunday/terrace.gd").new()
	add_child(terrace)
	terrace.transform = Transform3D(Basis.looking_at(direction(length),UP),at(length))
	terrace.lay(false)

func _clear(p: Vector3, radius: float) -> bool:
	if p.distance_to(road.get_closest_point(p)) < radius: return false
	if p.distance_to(river.get_closest_point(p)) < 2.18: return false
	for stop in stops:
		if p.distance_to(at(stop.d,stop.side*2.48)) < 2.0: return false
	return true

func _ribbon(curve: Curve3D, width: float, y: float, paint: String, start := 0.0, end := -1.0):
	if end < 0: end = curve.get_baked_length()
	var count := ceili((end-start)/.26)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count+1:
		var d := start+i*(end-start)/count
		var tangent := curve.sample_baked(d-.48).direction_to(curve.sample_baked(d+.48))
		var center := curve.sample_baked(d)+UP*y
		for s in [-1,1]:
			surface.set_uv(Vector2((s+1)*.5, d))
			surface.set_normal(UP)
			surface.add_vertex(center+s*width*tangent.cross(UP))
		if i>0:
			for index in [0,2,1,1,2,3]: surface.add_index(2*i-2+index)
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(paint)
	if curve == river:
		var water := ShaderMaterial.new()
		water.shader = preload("res://sunday/water.gdshader")
		surface.set_material(water)
	else: surface.set_material(m)
	var path := MeshInstance3D.new()
	path.mesh = surface.commit()
	add_child(path)

func _lamp(p: Vector3):
	rod(p,p+UP*2.64,.057,SLATE)
	rod(p,p+UP*.34,.12,SLATE)
	finish_type = LAMP
	box(p+UP*2.64,Vector3(.24,.36,.24),"ffdc84")
	finish_type = 1.0
	lamps.append(p)
	rod(p+UP*2.82,p+UP*3.03,.264,SLATE,true)
	rod(p+UP*2.43,p+UP*2.5,.18,SLATE)
	ball(p+UP*3.04,Vector3.ONE*.068,"e2ae4a")

func _flowers(p: Vector3, h: float):
	for i in 7:
		var root := p+Vector3(rng.randf_range(-.34,.34),0,rng.randf_range(-.45,.45))
		var tip := root+Vector3(rng.randf_range(-.13,.13),rng.randf_range(.12,h),0)
		rod(root-UP*.07,tip,.016,"518045")
		puff(root+UP*.06,Vector3(.083,.18,.074),"70a036",Basis(Z,rng.randf_range(-1,1)))
		puff(tip,Vector3(.088,.065,.088),BLOOM[i%4])
		puff(tip+UP*.056,Vector3(.042,.021,.042),"ed9b26")

func _shrub(p: Vector3,r: float):
	puff(p,Vector3(1.4,.59,1)*r,"437c50")
	for i in 5:
		var q := p+Vector3(cos(i*1.3)*.64,.41,sin(i*1.3)*.42)*r
		puff(q,Vector3(.74,.64,.69)*r,["75aa3b","52994c","9abc45"][i%3])

func _tree(p: Vector3,s: float,index: int,street := false):
	for other in trees:
		if p.distance_squared_to(other)<6: return
	trees.append(p)
	var color := Color(LEAF[index])
	var bark := Color("58433b").lightened(rng.randf_range(0,.08))
	var high := 3.18 if street else 2.25
	var fork := p+Vector3(rng.randf_range(-.26,.26),high*s,rng.randf_range(-.25,.25))
	rod(p-UP*.11,fork,.174*s,bark)
	rod(p-UP*.11,fork.lerp(p,.3),.248*s,bark,true)
	if street:
		box(p+UP*.068,Vector3(1.43,.04,1.43),SLATE)
		for j in 24:
			var v := X.rotated(UP,TAU*j/24)
			beam(p+UP*.09+v*.24,p+UP*.09+v*.69,.045,.012,"172f32")
	else:
		for i in 4:
			var v := Vector3(cos(i*1.6),0,sin(i*1.6))
			rod(p+UP*.26*s,p+v*.48*s-UP*.13,.124*s,bark,true)
	var rot := rng.randf()*TAU
	for i in 6:
		var v := X.rotated(UP,i*2.4+rot)
		var spread := rng.randf_range(1.62,2.88) if street else rng.randf_range(1.16,2.24)
		var mid := fork+(UP*(.66+i*.21)+v*spread*.42)*s
		var tip := fork+(UP*(1.12+i*.5)+v*spread)*s
		rod(fork-UP*.24,mid,(.125-i*.009)*s,bark)
		rod(mid,tip,.089*s,bark,true)
		for j in [-1,1]:
			var end: Vector3 = tip+v.cross(UP)*j*.69*s+UP*rng.randf_range(.13,.8)*s
			rod(mid.lerp(tip,.31),end,.052*s,bark,true)
			var tint := color.lightened(.021*i).darkened(rng.randf_range(0,.16))
			var size := Vector3(1.47,.78,1.21)*s*rng.randf_range(.79,1.21)
			part("leaves",end,size,tint,Basis(UP,i+j))
			part("leaves",end.lerp(fork,.21)+UP*.46,size,tint,Basis(UP,rot-j))
			finish_type = .5
			puff(end+UP*.15,size*.54,tint.darkened(.18))
			finish_type = 1.0

func _bridge():
	var white := "e1ebde"
	_ribbon(road,2.22,.065,"b6bab4",span-6.75,span+6.75)
	for i in range(-25,25):
		var d := span+i*.27
		beam(at(d)+UP*.031,at(d+.275)+UP*.031,4.4,.049,"bbc0be")
		finish_type = 1.0

		for s in [-1,1]:
			var a := at(d,s*2.13)
			var b := at(d+.27,s*2.13)
			if i%2==0: rod(a,a+UP*.87,.029,white)
			for h in [.14,.26,.38,.5,.62,.74,.87]: rod(a+UP*h,b+UP*h,.028 if h>.8 else .007,white)
		var a := at(d,2.26)+UP*(1.68+pow(i*.047,2)*3.46)
		var b := at(d+.27,2.26)+UP*(1.68+pow((i+1)*.047,2)*3.46)
		rod(a,b,.032,white)
		if i%3==0: rod(at(d,2.24),a,.018,white)
	for s in [-1,1]:
		var base := at(span+s*6.75,2.26)
		var tip := base+UP*6.37-Z*.6
		rod(base,tip,.132,white)
		rod(tip,at(span+s*8.94,2.86),.043,white)
		ball(tip,Vector3.ONE*.15,"f3bb56")

func _falls():
	# Three stepped ledges of weathered gneiss with separate, curving sheets.
	for level in 3:
		var base := Vector3(-.92,.42*(2-level),1.22+level*1.04)
		for i in 11:
			var p := base+X*i*.57+Z*(.45*sin(i*.96)+rng.randf_range(-.19,.19))
			var h := rng.randf_range(.49,.72)
			var stone := Color(["71685b","887b66","68706a"][i%3])
			for j in 3:
				var size := Vector3(.7-j*.055,.21,.76-j*.07)
				puff(p+UP*(h-.41+j*.16),size,stone.lightened(j*.076),Basis(UP,i))
			if i in [0,10] or (i+level*2)%5==0:
				puff(p+UP*(h+.045),Vector3(.54,.19,.57),"766447")
				continue
			var sheet := SurfaceTool.new()
			sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
			for k in 13:
				var u := k/12.0
				for side_x in [-1,1]:
					sheet.set_normal(Vector3(0,u,1).normalized())
					sheet.set_uv(Vector2(side_x,u))
					sheet.add_vertex(p+Vector3(side_x*(.28+.085*u),h+.18-.88*u*u,.05+1.03*u))
				if k:
					for ix in [0,1,2,1,3,2]: sheet.add_index(2*k-2+ix)
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://sunday/water.gdshader")
			mat.set_shader_parameter("cascade",true)
			sheet.set_material(mat)
			var item := MeshInstance3D.new()
			item.mesh = sheet.commit()
			add_child(item)
			for j in 7:
				var foam := p+Vector3(rng.randf_range(-.34,.34),maxf(.02,h-.71),rng.randf_range(.94,1.16))
				puff(foam,Vector3(.24,.127,.23)*rng.randf_range(.45,1.31),["effff5","beeee6","8ae0d8"][j%3])

func _house(index: int, town: bool):
	var paint: String = ["c56749","dd8e65","d69978","edb57a","a96b4e"][posmod(index,5)]
	var trim: String = ["28695f","df5939","3c7892"][posmod(index,3)]
	var floors := 2+posmod(index,3) if town else 1
	var h := floors*2.76
	box(UP*(h*.5-.1),Vector3(6.9,h,5.1),paint)
	for k in floors:
		box(UP*(k+1)*2.76,Vector3(7.18,.19,5.42),PAPER)
		for i in [-1,0,1]:
			var p := Vector3(i*2.11,1.31+k*2.76,2.6)
			box(p,Vector3(1.6,2.08,.14),PAPER)
			box(p+Z*.085,Vector3(1.37,1.91,.13),SLATE)
			# Downstairs a lamp is on all day; upstairs somebody is home here and there after dark.
			finish_type = LAMP if k==0 else (PANE if posmod(index*3+k*5+i*7,4)<2 else 1.0)
			box(p+Z*.16,Vector3(1.21,1.72,.03),"609899" if k else "ffcf77")
			finish_type = 1.0
			box(p+Z*.22,Vector3(.074,1.88,.068),SLATE)
			box(p+Z*.22+UP*.27,Vector3(1.36,.074,.068),SLATE)
			box(p+Z*.22-UP*1.02,Vector3(1.75,.16,.38),PAPER)
			if k>0:
				box(p+Z*.39-UP*.83,Vector3(1.44,.24,.31),WOOD)
				for j in 6:
					puff(p+Z*.39-UP*.63+X*(j*.23-.6),Vector3(.21,.17,.17),"72903f")
					puff(p+Z*.48-UP*.52+X*(j*.23-.6),Vector3.ONE*.092,BLOOM[j%4])
	for edge in [-1,1]:
		for k in floors:
			for j in range(-1,2):
				var center := Vector3(edge*3.46,1.35+2.76*k,j*1.57)
				box(center,Vector3(.132,1.946,1.18),PAPER)
				box(center+X*.08*edge,Vector3(.097,1.76,.963),"56787c")
				box(center+X*.14*edge,Vector3(.072,1.76,.058),PAPER)
				box(center+X*.14*edge+UP*.29,Vector3(.072,.072,.994),PAPER)
	for i in 17:
		var p := Vector3((i-8)*.4,2.31,3.09)
		var stripe: String = trim if i%2==0 else PAPER
		box(p,Vector3(.401,.105,1.26),stripe,Basis(X,.34))
		ball(p+Z*.58-UP*.23,Vector3(.202,.159,.075),stripe)

# 206 S Main: the banded brick wing, the pale and taller lift slab beside it, and the canopy over the door. Fewer floors than
# the real one, like everything along this road.
func _city_hall():
	var brick := "a4553d"
	var pale := "d9bd9c"
	var copper := "c78a60"
	var floors := 5
	var h := 3.1+floors*2.02
	box(Vector3(-.82,h*.5-.1,0),Vector3(6.5,h,5.3),brick)
	box(Vector3(3.13,h*.5+.42,-.35),Vector3(1.5,h+1.04,4.7),pale)
	box(Vector3(3.13,h+.98,-.35),Vector3(1.66,.16,4.86),"8b6a4f")
	box(Vector3(-.82,h-.08,0),Vector3(6.72,.3,5.52),copper)
	for i in 4:
		box(Vector3(3.13,2.1+i*2.6,2.03),Vector3(.34,1.5,.06),SLATE)
	for k in floors:
		var y := 3.32+k*2.02
		box(Vector3(-.82,y-.12,2.7),Vector3(6.34,.13,.2),copper)
		box(Vector3(-.82,y+1.24,2.68),Vector3(6.34,.1,.16),"8b6a4f")
		for i in 6:
			finish_type = PANE if posmod(i*5+k*3,4)<2 else 1.0
			box(Vector3(-3.52+i*1.08,y+.56,2.66),Vector3(.93,1.2,.1),"4f7180")
			finish_type = 1.0
			box(Vector3(-2.98+i*1.08,y+.56,2.7),Vector3(.1,1.3,.13),"b8634a")
	# Glass doors under the canopy; its lettering is what one reads from the saddle.
	for i in 6:
		finish_type = LAMP if i in [2,3] else PANE
		box(Vector3(-3.52+i*1.08,1.1,2.66),Vector3(.95,2.1,.1),"f2c57a" if i in [2,3] else "6d9b98")
		finish_type = 1.0
		box(Vector3(-2.98+i*1.08,1.1,2.71),Vector3(.09,2.2,.12),SLATE)
	box(Vector3(-.82,2.62,2.68),Vector3(6.4,.7,.1),pale)
	box(Vector3(-.82,2.21,3.2),Vector3(4.5,.12,1.25),pale)
	box(Vector3(-.82,2.38,3.79),Vector3(4.5,.46,.09),SLATE)
	for x in [-2.9,1.26]: rod(Vector3(x,0,3.66),Vector3(x,2.2,3.66),.07,copper)
	rod(Vector3(1.62,h-1.36,2.66),Vector3(1.62,h-1.36,2.78),.52,"294335")
	part("ring",Vector3(1.62,h-1.36,2.79),Vector3.ONE*.49,"e2ae4a",Basis(X,PI/2))
	for s in [-1,1]:
		var p := Vector3(-.82+s*2.75,0,3.55)
		box(p+UP*.2,Vector3(.9,.4,.62),"c8b8a0")
		_flowers(p+UP*.4,.4)
	var letters := Label3D.new()
	letters.text = "CITY HALL"
	letters.font = preload("res://ui/fonts/sourcesans3/SourceSans3.ttf")
	letters.font_size = 64
	letters.pixel_size = .0058
	letters.modulate = Color(PAPER)
	letters.outline_size = 6           # the face is a light one: its own color around it makes it readable from the saddle
	letters.outline_modulate = Color(PAPER)
	letters.transform = origin*Transform3D(Basis.IDENTITY,Vector3(-.82,2.38,3.85))
	add_child(letters)

# After dark: a warm pool under every lamp. One batch, drawn only in the evening (ride.gd _light).
var lamplight: MultiMeshInstance3D
func _lamplight():
	var pool := PlaneMesh.new()
	pool.size = Vector2(5.4,5.4)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://sunday/lamplight.gdshader")
	pool.material = mat
	var batch := MultiMesh.new()
	batch.mesh = pool
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.instance_count = lamps.size()
	for i in lamps.size(): batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,lamps[i]+UP*.1))
	lamplight = MultiMeshInstance3D.new()
	lamplight.multimesh = batch
	lamplight.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamplight.visible = false
	add_child(lamplight)

func _stand(paint: String):
	for x in [-1,1]: rod(Vector3(x*1.14,0,-.55),Vector3(x*1.14,2.75,-.55),.058,WOOD)
	box(Vector3(0,.39,-.88),Vector3(2.37,.89,.54),WOOD)
	for i in 11:
		var c := paint if i%2==0 else PAPER
		box(Vector3((i-5)*.25,2.58,-.24),Vector3(.251,.14,1.76),c,Basis(X,.24))
		ball(Vector3((i-5)*.25,2.32,.6),Vector3(.13,.14,.065),c)
		puff(Vector3((i-5)*.2,.92,-.7),Vector3.ONE*.146,BLOOM[i%3])

func _landmarks():
	var tower := place("unity_park_observation_tower")
	for i in 48:
		var a := i*TAU/48
		var v := Vector3(cos(a),0,sin(a))
		rod(tower+v*1.86,tower+v.rotated(UP,.82)*1.64+UP*9,.077,"bd713d")
		if i%6==0: rod(tower+v*1.7,tower+v*1.7+UP*9,.16,SLATE)
	rod(tower+UP*8.3,tower+UP*9,2.04,SLATE)
	rod(tower+UP*9,tower+UP*9.1,2.11,PAPER)
	# Beyond the rail, enclose the bends and give the river a wooded horizon.
	for i in 53:
		var p := Vector3(-34+(i%18)*3.14,0,15.4+floorf(i/18.)*5.32+sin(i*2.4)*1.97)
		if _clear(p,4.2):
			_tree(p,rng.randf_range(.84,1.51),i%6)
			_shrub(p,1.48)
	for i in 16:
		var p := Vector3(-12.8+sin(i),0,2+i*1.12)
		if _clear(p,3.2):
			_shrub(p,1.1)
			_flowers(p+X*1.1,.68)
	for i in 7:
		var p := Vector3(-9.6+sin(i*1.6),0,10+i*.94)
		if _clear(p,3.2): _tree(p,1.15,i%6)
	_end_stop(false)
	_end_stop(true)

func _end_stop(cafe: bool):
	var d := length if cafe else 0.
	var forward := direction(d)*(1. if cafe else -1.)
	var endpoint := at(d)
	var frame := Basis.looking_at(forward,UP)
	for i in 27:
		var at_edge := endpoint+frame*Vector3((i%14-7)*3.54,0,-13-i%5*2.5)
		if _clear(at_edge,4.5): _tree(at_edge,1.1+.42*sin(i*2.3),i%6)
	origin = Transform3D(frame,endpoint)
	# Set the doors beyond the chase camera's reach when starting a return trip.
	box(Vector3(0,-.051,-3.81),Vector3(14.93,.11,8.4),"cea374" if cafe else "c4b6a2")
	var height := 3.58 if cafe else 6.84
	var finish_color := "a65739" if cafe else "d6a576"
	box(Vector3(0,height*.5,-10),Vector3(14,height,5),finish_color)
	box(Vector3(0,height,-10),Vector3(14.53,.25,5.36),SLATE if cafe else PAPER)
	for i in range(-4,5):
		var p := Vector3(i*1.47,1.36,-7.41)
		box(p,Vector3(1.41,2.51,.14),PAPER)
		box(p+Z*.09,Vector3(1.22,2.34,.1),SLATE)
		finish_type = PANE if i else LAMP
		box(p+Z*.16,Vector3(1.106,2.1,.06),"6d9b98" if i else "e9b361")
		finish_type = 1.0
		box(p+Z*.22,Vector3(.06,2.25,.07),SLATE)
		box(p+Z*.22+UP*.51,Vector3(1.17,.085,.07),SLATE)
		if not cafe:
			var roof := p+UP*3.99
			box(roof,Vector3(1.24,1.79,.18),PAPER)
			box(roof+Z*.13,Vector3(1.02,1.62,.13),"43818a")
			box(roof+Z*.21,Vector3(.073,1.62,.078),SLATE)
	for s in [-1,1]:
		for i in 4:
			var p := Vector3(s*(3.33+i*.91),0,-6.13)
			box(p+UP*.205,Vector3(.88,.42,.72),WOOD)
			_flowers(p+UP*.39,.56)
		if not cafe:
			for i in 3:
				var p := Vector3(s*(1.82+i*.89),0,-6.36)
				rod(p,p+UP*3.8,.206,PAPER)
				for y in [.03,3.48]: box(p+UP*y,Vector3(.58,.34,.58),PAPER)
			box(Vector3(0,3.77,-6.87),Vector3(9.41,.23,2.4),PAPER)
	var plaque := Vector3(0,3.05 if cafe else 3.46,-6.94 if cafe else -5.57)
	box(plaque,Vector3(6.76,.727,.2),Color("245443"))
	var sign_label := Label3D.new()
	sign_label.text = "SWAMP RABBIT CAFE & GROCERY" if cafe else "HUGHES MAIN LIBRARY"
	sign_label.font = preload("res://ui/fonts/sourcesans3/SourceSans3.ttf")
	sign_label.font_size = 64
	sign_label.pixel_size = .006
	sign_label.modulate = Color(PAPER)
	sign_label.outline_size = 0
	sign_label.transform = origin*Transform3D(Basis.IDENTITY,plaque+Z*.116)
	add_child(sign_label)
	origin = Transform3D.IDENTITY

func _main_street():
	# Based on the Main Street festival and Coffee Street photographs. Sidewalk
	# panels run parallel to each block. Keep trees outside the riding lane.
	_ribbon(road,2.65,.031,"767d7a",0,span-21)
	for i in range(0,int(span)-21):
		var d := float(i)
		for s in [-1,1]:
			beam(at(d,.084*s)+UP*.033,at(d+1.015,.084*s)+UP*.033,.054,.007,"f8c13e")
			beam(at(d,4.22*s)+UP*.016,at(d+.991,4.22*s)+UP*.016,3.12,.086,"c7bb9f")
			beam(at(d,2.69*s)+UP*.049,at(d+1.01,2.69*s)+UP*.049,.16,.087,"e7d9bd")
			if i%14==0:
				var pot := at(d,s*3.21)
				if _clear(pot,2.8):
					box(pot+UP*.31,Vector3(.69,.56,.69),SLATE)
					_flowers(pot+UP*.61,.39)
	for label in [["E. Coffee St",88.0],["McBee Ave",113.0]]:
		var d: float = label[1]
		origin = Transform3D(Basis.looking_at(direction(d),UP),at(d))
		for s in [-1,1]:
			var base: Vector3 = X*s*2.92
			rod(base,base+UP*4.18,.068,SLATE)
			box(base*.635+UP*3.91,Vector3(2.22,.54,.14),"20343b")
			for j in 3:
				var lamp: Vector3 = base*.352+UP*3.92+X*s*j*.213
				rod(lamp-Z*.135,lamp+Z*.135,.098,"182d36")
				for f in [-1,1]:
					ball(lamp+Z*.14*f,Vector3(.075,.075,.015),["69ffac","916c36","843c36"][j])
			var nameplate := Label3D.new()
			nameplate.text = label[0]
			nameplate.font = preload("res://ui/fonts/sourcesans3/SourceSans3.ttf")
			nameplate.modulate = Color("ffdd94")
			nameplate.font_size = 52
			nameplate.pixel_size = .005
			nameplate.outline_size = 0
			nameplate.transform = origin*Transform3D(Basis(UP,PI if s==-1 else 0),base*.788+UP*3.91+Z*.078*s)
			add_child(nameplate)
		for i in 9:
			box(Vector3((i-4)*.56,.042,1),Vector3(.29,.009,1.19),"e5dcc1")
		origin = Transform3D.IDENTITY
	# Broad cream mullions, stepped roof and blue glass of Falls Tower.
	var tower := Vector3(17,0,-8)
	for level in 3:
		var w := 10.0-level*1.28
		var y := level*5.9
		box(tower+UP*(y+2.93),Vector3(w,6,7),"37616b")
		for i in 4:
			box(tower+UP*(y+1.48*i),Vector3(w+.18,.14,7.23),"799b9c")
		for s in [-1,1]:
			for j in 7:
				box(tower+Vector3(w*(j/6.0-.5),y+2.95,3.58*s),Vector3(.193,5.98,.29),PAPER)
			for j in 5:
				box(tower+Vector3((w*.5+.08)*s,y+2.95,1.72*(j-2)),Vector3(.28,5.98,.2),PAPER)
		box(tower+UP*(y+5.89),Vector3(w+.61,.39,7.61),PAPER)
