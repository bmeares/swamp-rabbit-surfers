extends RefCounted
## Recessed court at 104 South Main, between the bank and the hotel.
## Metres from the northwest inside corner of dt_p0088_m0416. The long
## pedestrian axis runs east toward Main. See the public photo field guide.
const GEO = preload("res://world/civic_mesh.gd")
const CANOPY = preload("res://world/canopy.gd")
const TREE = preload("res://assets/v2/foliage/canopy/willow_oak_limbed_young_lod1.glb")
const TABLE = preload("res://world/market/one_table.res")
const SHADE = preload("res://world/market/charcoal_shade.res")
const BRONZE = preload("res://assets/v3/poinsett_boar/porcellino.glb")
const DISTANT = preload("res://assets/v3/poinsett_boar/porcellino_far.glb")
const TITLE := "Poinsett Plaza"
const ORIGIN := Vector2(107.55,-438.22)
const EAST := Vector2(.9329523,.36)
const SOUTH := Vector2(-.36,.9329523)
const FLOOR := 17.304
const AREA := Rect2(99.,-439.,26.,29.)
const APRON := Rect2(-.12,-.2,17.8,22.5)
const FRAME := Transform3D(Basis(Vector3(EAST.x,0,EAST.y),Vector3.UP,Vector3(SOUTH.x,0,SOUTH.y)),Vector3(ORIGIN.x,FLOOR,ORIGIN.y))
const BOAR := Vector3(15.323,0,8.043) # 118.95, -425.20
const CAP := .72
const SNOUT := BOAR + Vector3(.82,CAP+.77,.14)
const UP := Vector3.UP
const IRON := Color(.145,.155,.155)
const GOLD := Color(.94,.74,.38)
const LIMESTONE := Color(.835,.801,.705)
const TREES := [Vector2(5.54,10.05),Vector2(10.27,10.10),Vector2(14.79,10.13),
	Vector2(6.45,14.63),Vector2(11.37,14.61)]
const TABLES := [Vector2(3.32,9.96),Vector2(3.71,14.74),Vector2(8.87,14.8),
	Vector2(5.71,18.36),Vector2(10.81,18.36),Vector2(14.06,18.36)]

static func paved(p: Vector2) -> bool:
	var d := p-ORIGIN
	return APRON.has_point(Vector2(EAST.dot(d),SOUTH.dot(d)))

static func build(parent: Node3D):
	var root := Node3D.new()
	root.name = "PoinsettPlaza"
	root.transform = FRAME
	parent.add_child(root)
	preload("res://world/poinsett_fronts.gd").build(root)
	var body := StaticBody3D.new()
	body.name = "Courtyard"
	root.add_child(body)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var room := APRON.get_center()
	# The 4 m elevation samples dip inside the U by 1.2 m. Carry Main
	# Street's level back to the doors. Keep a skirt above the lowered bank.
	var slab := Vector3(room.x,-.78,room.y)
	var size := Vector3(APRON.size.x,1.56,APRON.size.y)
	GEO.box(stone,slab,size,Color(.69,.68,.65,.08))
	GEO.block(body,slab,size,Vector3.RIGHT)
	var flowers := SurfaceTool.new()
	flowers.begin(Mesh.PRIMITIVE_TRIANGLES)
	_planting(stone,flowers,body)
	_boar(root,stone,body)
	_furniture(root,stone,body)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/poinsett_plaza.gdshader")
	stone.index()
	GEO.emit(root,stone,"Granite_and_sculpture",mat,186.)
	flowers.index()
	GEO.emit(root,flowers,"Pansies",mat,62.).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# A beveled rectangle, with a narrow fillet around the limestone coping.
# The long dimension runs down the length of the reclining animal.
static func _rim(st: SurfaceTool, lo: float, hi: float, start: float, finish: float, tint: Color, lid := false):
	var pts := [Vector3(.994,0,-.562),Vector3(.994,0,.562),Vector3(.798,0,.765),Vector3(-.798,0,.765),
		Vector3(-.994,0,.562),Vector3(-.994,0,-.562),Vector3(-.798,0,-.765),Vector3(.798,0,-.765)]
	for i in pts.size():
		var a: Vector3 = pts[i-1]
		var b: Vector3 = pts[i]
		var c := BOAR + UP*hi
		GEO.quad(st, BOAR+a*start+UP*lo, c+a*finish, c+b*finish, BOAR+b*start+UP*lo, tint)
		if lid:
			st.set_color(tint)
			st.set_normal(UP)
			for p in [c,c+a*finish,c+b*finish]: st.add_vertex(p)

static func _boar(root: Node3D, st: SurfaceTool, body: StaticBody3D):
	_rim(st,0.,.094,1.015,1.015,LIMESTONE.darkened(.10))
	_rim(st,.094,.116,1.015,1.,LIMESTONE)
	_rim(st,.116,.608,1.,1.,LIMESTONE)
	_rim(st,.608,.626,.995,.995,Color(.41,.35,.27))
	_rim(st,.626,.659,1.014,1.05,Color(.72,.62,.49))
	_rim(st,.659,.69,1.05,1.05,Color(.8,.73,.62))
	_rim(st,.69,CAP,1.05,1.02,Color(.84,.76,.66),true)
	GEO.block(body,BOAR+UP*.38,Vector3(1.99,.76,1.53),Vector3.RIGHT)
	GEO.block(body,BOAR+Vector3(.38,1.09,0),Vector3(.78,.73,.67),Vector3.RIGHT)
	for model: PackedScene in [BRONZE,DISTANT]:
		var statue: Node3D = model.instantiate()
		var near := model == BRONZE
		statue.name = "Il_Porcellino" if near else "Distant_bronze"
		statue.position = BOAR+UP*CAP
		statue.rotation.y = -PI*.5
		for m: MeshInstance3D in statue.find_children("*","MeshInstance3D",true,false):
			m.visibility_range_begin = 0. if near else 42.
			m.visibility_range_end = 42. if near else 148.
		root.add_child(statue)
	# A dark dedication plate set into a fine brass frame.
	var plaque := BOAR+Vector3(1.,.36,0)
	GEO.box(st,plaque,Vector3(.018,.446,.379),GOLD)
	GEO.box(st,plaque+Vector3.RIGHT*.009,Vector3(.009,.424,.362),Color(.064,.073,.088))
	for i in [-1.,1.]:
		for j in [-1.,1.]:
			GEO.box(st,plaque+Vector3(.016,.196*i,.166*j),Vector3(.006,.012,.012),GOLD)
	_inscription(root,plaque+Vector3(.017,.085,0),"Il Porcellino",.039)
	_inscription(root,plaque+Vector3(.017,-.025,0),"25 OCTOBER 2011\nGREENVILLE, SC",.015)
	GEO.box(st,plaque+Vector3(.016,.032,0),Vector3(.004,.004,.225),GOLD)
	for side in [-1.,1.]:
		GEO.beam(st,plaque+Vector3(.017,.136,0),plaque+Vector3(.017,.163,.021*side),.007,GOLD)
	GEO.beam(st,plaque+Vector3(.017,.125,0),plaque+Vector3(.017,.18,0),.008,GOLD)
	# Spout and recessed bronze grate on the cast base, just under the mouth.
	var grate := BOAR+Vector3(.776,CAP+.105,.13)
	GEO.disk(st,grate,.089,-.014,0.,Color(.05,.103,.096),IRON,14)
	for i in range(-3,4):
		GEO.box(st,grate+Vector3(.022*i,.003,0),Vector3(.008,.006,.163-.009*i*i),Color(.31,.31,.18))
	GEO.disk(st,grate,.007,.005,.566,Color(.52,.73,.77,.35),Color(.52,.73,.77,.35),6)

static func _inscription(root: Node3D, at: Vector3, words: String, em: float):
	var label := Label3D.new()
	label.name = "Dedication"
	label.text = words
	label.font_size = 60
	label.pixel_size = em/60.
	label.position = at
	label.rotation.y = PI*.5
	label.modulate = Color("ffe8ad")
	label.outline_size = 0
	label.double_sided = false
	label.shaded = true
	label.visibility_range_end = 13.
	root.add_child(label)

# The front of the granite bed follows a 13.4 m arc from the west doors
# to the return at the bank. The clipped hedges sit along the rear wall.
const ARC := Vector3(4.044,0.,-4.38)
const RADIUS := 13.4

static func _edge(x: float) -> Vector3:
	return Vector3(x,0.,ARC.z+sqrt(RADIUS*RADIUS-(x-ARC.x)*(x-ARC.x)))

# Overlapping low mounds keep the pansies rooted in the soil. Five
# triangular petals join at a darker centre on each crown.
static func _mound(st: SurfaceTool, c: Vector3, radius: float, height: float, foliage: Color, tint: Color):
	var crown := c+UP*height
	var ring := 7
	var a := Vector3.RIGHT
	for i in ring:
		var b := Vector3.RIGHT.rotated(UP,TAU*(i+1)/ring)
		GEO.quad(st,c+a*radius,c+b*radius,crown+b*radius*.55,crown+a*radius*.55,foliage)
		st.set_normal(UP)
		st.set_color(foliage.lightened(.037))
		for vertex in [crown,crown+b*radius*.55,crown+a*radius*.55]: st.add_vertex(vertex)
		a=b
	if tint.a == 0.: return
	for j in 3:
		var turn := c.x*19.+c.z*7.+TAU*j/3.
		var middle := crown + Vector3.RIGHT.rotated(UP,turn)*radius*.25 + UP*.003
		var petal := Vector3.RIGHT.rotated(UP,turn)*(.072+.015*sin(turn))
		for i in 5:
			var next := petal.rotated(UP,TAU/5.)
			var rise := UP*(.027+.013*cos(i*2.3+turn))
			st.set_normal(UP)
			st.set_color(tint.darkened(.28))
			st.add_vertex(middle)
			st.set_color(tint)
			st.add_vertex(middle+next+rise)
			st.add_vertex(middle+petal+rise)
			petal=next

static func _planting(st: SurfaceTool, flowers: SurfaceTool, body: StaticBody3D):
	var stone := Color(.125,.128,.135)
	var cap := Color(.185,.189,.193)
	var hull := PackedVector3Array()
	var a := _edge(.22)
	for i in 33:
		var b := _edge(.22 + 16.18*i/32.)
		var front := b+UP*.42
		var wall := Vector3(b.x,.42,.12)
		hull.append_array(PackedVector3Array([b,front,wall,wall-UP*.42]))
		if i:
			var c := a + UP*.42
			var inside_a := c-(a-ARC).normalized()*.32
			var inside_b := front-(b-ARC).normalized()*.32
			GEO.quad(st,a,b,front,c,stone)
			GEO.quad(st,c,front,inside_b,inside_a,cap)
			GEO.quad(st,inside_a,inside_b,wall,Vector3(a.x,.42,.12),Color(.194,.24,.121,.9))
			# Joint in the polished coping, returning just under the lip.
			if i%3 == 0:
				GEO.beam(st,front+UP*.001,inside_b+UP*.001,.009,Color(.076,.069,.078))
		a=b
	var convex := ConvexPolygonShape3D.new()
	convex.points = hull
	var cs := CollisionShape3D.new()
	cs.shape = convex
	body.add_child(cs)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20111025
	# Clipped boxwood, planted more closely than the trees in the square.
	for i in 31:
		var x := .98+.485*i
		var green := Color(.115,.254,.067,.90).lightened(rng.randf()*.084)
		_mound(st,Vector3(x,.399,1.07),.639,rng.randf_range(.735,.874),green,Color.TRANSPARENT)
		_mound(st,Vector3(x+.13,.45,1.35),.438,rng.randf_range(.45,.65),green,Color.TRANSPARENT)
	# Gold, violet and cream drifts follow the outside arc. The colour
	# changes across the bed in swaths rather than per individual flower.
	for ix in 42:
		var x := .83+ix*.353
		for iz in 21:
			var z := 1.78+iz*.33
			var c := Vector3(x+rng.randf_range(-.079,.079),.393,z+rng.randf_range(-.09,.09))
			if c.distance_squared_to(ARC) > 12.84*12.84: continue
			var t := sin(z*.97+x*.65)+.47*cos(z*2.81-x*.63)
			var col := Color(.98,.742,.063) if t<.42 else (Color(.98,.949,.82) if t<.96 else Color(.615,.417,.853))
			var leaves := Color(.15,.295,.083,.9).lightened(rng.randf()*.052)
			_mound(flowers,c,rng.randf_range(.245,.31),rng.randf_range(.139,.242),leaves,col)
	# The pair of folded, silvery planes rises above the flowers on the west.
	var base := Vector3(4.255,.40,4.918) # 109.75, -432.10
	for side: float in [-1.,1.]:
		var foot := base + Vector3(.23*side,0.,.44*side)
		var across := Vector3(-.37,0.,.15)
		var apex := foot+Vector3(-.15,4.66+.21*side,-.28*side)
		var top := Vector3(-.17,.21*side,.29)
		var fold := Vector3(.24,0.,.275)*side
		var silver := Color(.684,.703,.712,.51)
		GEO.quad(st,foot-across,foot+fold,apex+fold*.51,apex-top,silver)
		GEO.quad(st,foot+fold,foot+across,apex+top,apex+fold*.51,Color(.86,.871,.88,.51))
		GEO.quad(st,foot+across,foot-across,apex-top,apex+top,Color(.55,.57,.62,.51))
		GEO.quad(st,apex-top,apex+fold*.51,apex+top,apex,silver)

static func _tables() -> Array[Transform3D]:
	var tables: Array[Transform3D] = []
	for i in TABLES.size():
		var p: Vector2 = TABLES[i]
		tables.append(Transform3D(Basis(UP,PI*.5+sin(i*4.9)*.15),Vector3(p.x,0.,p.y)))
	return tables

static func add_seats(seats: Array):
	for table in _tables():
		var at := FRAME*table
		for sign_z: float in [-1.,1.]:
			seats.append([at*Vector3(0,.513,.837*sign_z),at.basis.get_euler().y+(PI if sign_z<0. else 0.),TITLE])

static func _furniture(root: Node3D, st: SurfaceTool, body: StaticBody3D):
	var trees: Array[Transform3D] = []
	for i in TREES.size():
		var p: Vector2 = TREES[i]
		var c := Vector3(p.x,0.,p.y)
		GEO.quad(st,c+Vector3(-.75,.008,-.75),c+Vector3(-.75,.008,.75),
			c+Vector3(.75,.008,.75),c+Vector3(.75,.008,-.75),Color(.11,.119,.116,.22),
			[Vector2.ZERO,Vector2.DOWN,Vector2.ONE,Vector2.RIGHT])
		for j in [-1.,1.]:
			for k in [-1.,1.]:
				var lamp := c+Vector3(.608*j,0.,.608*k)
				GEO.disk(st,lamp,.071,.01,.022,Color(.54,.54,.52),IRON,10)
				GEO.disk(st,lamp,.044,.022,.024,Color(.95,.76,.42,.72),IRON,10)
		GEO.round_body(body,c,.137,2.85)
		var spread := .947+.07*cos(i*2.8)
		trees.append(Transform3D(Basis(UP,2.399*i).scaled(Vector3(spread,.982+.106*sin(i*2.),spread)),c-UP*.017))
	var sapling := TREE.instantiate()
	var tree: MeshInstance3D = sapling.find_children("*","MeshInstance3D",true,false)[0]
	var grove := GEO.batch(root,"Courtyard_elms",tree.mesh,trees,145.)
	grove.material_override = CANOPY.lacebark(TREE.resource_path)
	sapling.free()
	var tables := _tables()
	var chairs := GEO.batch(root,"Lattice_tables",TABLE,tables,74.)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("253330")
	paint.roughness = .55
	chairs.material_override = paint
	for table in tables:
		GEO.round_body(body,table.origin,.272,.739)
	var shades: Array[Transform3D] = []
	for i in range(3,6):
		var table := tables[i]
		shades.append(Transform3D(table.basis.scaled(Vector3(.818,.976,.818)),table.origin))
	GEO.batch(root,"Maestro_umbrellas",SHADE,shades,113.)
	_blade(root,st)

static func _blade(root: Node3D, st: SurfaceTool):
	# Blade sign above the corner at the entrance from South Main.
	var centre := Vector3(16.27,4.36,21.17)
	for y in [-.56,.56]:
		GEO.beam(st,centre+Vector3(0,y,-.53),centre+Vector3(0,y,.95),.047,IRON)
	GEO.box(st,centre,Vector3(.089,1.32,1.095),IRON)
	for side: float in [-1.,1.]:
		var lettering := Label3D.new()
		lettering.name = "Maestro"
		lettering.font = preload("res://ui/fonts/fraunces/Fraunces.ttf")
		lettering.text = "Maestro"
		lettering.font_size = 88
		lettering.pixel_size = .00256
		lettering.position = centre+Vector3.RIGHT*.047*side
		lettering.rotation.y = PI*.5*side
		lettering.rotate_object_local(Vector3.BACK,PI*.5)
		lettering.outline_size = 0
		lettering.modulate = Color("f5cd88")
		lettering.double_sided = false
		lettering.shaded = true
		lettering.visibility_range_end = 38.
		root.add_child(lettering)

# Greenville's good-luck custom. Keep it local, free and repeatable.
# Approach from in front of the plinth, never through it from the garden.
static func can_reach(player: Node3D) -> bool:
	var d := player.global_position - FRAME*SNOUT
	if d.length_squared() > 6.25 or absf(d.y+SNOUT.y) > .8: return false
	var p := Vector2(d.x,d.z)
	return p.length_squared() < 2.25 and p.dot(EAST) > .08 and not player.get("parked") and absf(player.speed) <= 3.5

static func rub(world: Node3D):
	var statue := world.get_node_or_null("PoinsettPlaza/Il_Porcellino")
	if not statue or statue.has_node("Good_luck"): return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Four-point glints rise from the casting and fade out by shrinking.
	for i in 5:
		var c := Vector3((i-2.)*.115,sin(2.5*i)*.072,0.)
		var h := .064 if i%2==0 else .108
		for sx: float in [-1.,1.]:
			for sy: float in [-1.,1.]:
				GEO.quad(st,c,c+Vector3(.76*sx,0,0)*h,c+Vector3(.18*sx,.23*sy,0)*h,c+Vector3(0,sy,0)*h,GOLD)
	var mat := GEO.material()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var glints := GEO.emit(statue,st,"Good_luck",mat,24.)
	glints.position = Vector3(.14,.88,-.91)
	glints.scale = Vector3.ONE*.1
	var flash := glints.create_tween()
	flash.tween_property(glints,"position:y",1.41,.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	flash.parallel().tween_property(glints,"scale",Vector3.ONE,.24)
	flash.parallel().tween_property(glints,"scale",Vector3.ONE*.01,.55).set_delay(.35)
	flash.tween_callback(glints.queue_free)
