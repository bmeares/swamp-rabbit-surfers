extends Node3D
## Frontages and little places to stop along the ride. Grounded once, independent
## of resident schedules. Each mesh is an offline bake from bake_meeting_places.
const Fonts = preload("res://ui/ui_fonts.gd")
const U := Vector3.UP
const VALET = preload("res://world/market/valet.res")
const LINKY = preload("res://world/linky_stone.gd")
const GARDEN = preload("res://world/music_garden.gd")
const WELBORN = preload("res://world/welborn.gd")
const RACK = preload("res://world/market/delivery_cycle.res")
const OVEN = preload("res://world/market/pizzeria.res")
const TOWN = preload("res://world/town_flowers.gd")	# the lamp with its basket, the planter
const ONE = preload("res://world/one_city_plaza.gd")
const EMPTY_TABLE = preload("res://world/market/one_table.res")
const BISTRO = preload("res://world/market/one_bistro.res")
const SHADE = preload("res://world/market/shade.res")
const BENCH = preload("res://world/market/reading_bench.res")
const BORDER = preload("res://world/market/plaza_tree.res")
const Canopy = preload("res://world/canopy.gd")
const MYRTLE = preload("res://assets/v2/foliage/canopy/crepe_myrtle_limbed_medium.glb")
const MAPLE = preload("res://assets/v2/foliage/canopy/red_maple_limbed_medium.glb")
const DOGWOOD = preload("res://assets/v2/foliage/canopy/dogwood_limbed_medium.glb")
var city
var seats: Array = []
var stand: Node3D	# Mary's wheel stands: content/valet/ parks real bikes in them
var logan := preload("res://world/logan_swings.gd").new()

func _ready():
	name = "MeetingPlaces"
	city = get_parent().main
	_riverwalk()
	_washington()
	_park()
	_plaza()
	preload("res://world/camperdown_plaza.gd").add_seats(seats)
	preload("res://world/poinsett_plaza.gd").add_seats(seats)
	preload("res://world/court_terrace.gd").new().build(self)
	_reading()
	_concert_terrace()
	preload("res://world/civic_walks.gd").build(self)
	preload("res://world/mill_visit.gd").build(self)
	_commons()
	_play_garden()
	_linky_stone()
	add_child(logan)
	logan.install(seats)
	preload("res://world/church_trail.gd").build(self)
	preload("res://world/hampton_yard.gd").build(self)

# The entire garden is beneath South Academy or down at river level.
# Take every marker height from the ground, never the traffic deck.
func _garden_point(q: Vector2) -> Vector3:
	var terrain = city.get_node("World").terrain
	return Vector3(q.x,terrain.height(q.x,q.y),q.y)

func _linky_stone():
	var garden := Node3D.new()
	garden.name = "LinkyStonePark"
	add_child(garden)
	for section in ["garden_entrance","garden_borders","viaduct_beds","river_meadow"]:
		var mesh := MeshInstance3D.new()
		mesh.name = section
		mesh.mesh = load("res://world/market/"+section+".res")
		mesh.position = LINKY.BASE
		mesh.visibility_range_end = 128. if section=="garden_borders" else 181.
		mesh.visibility_range_end_margin = 6.
		if section in ["viaduct_beds","river_meadow"]:
			mesh.visibility_range_end = 98.
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		garden.add_child(mesh)
	var gate := Node3D.new()
	gate.position = _garden_point(LINKY.GATE)
	gate.rotation.y = LINKY.YAW
	garden.add_child(gate)
	_letter(gate,"Linky Stone Park",Vector3(0.,1.341,.143),.236,true)
	_letter(gate,"CHILDREN’S GARDEN",Vector3(0.,1.106,.143),.129)
	var arbor := Node3D.new()
	arbor.position = _garden_point(LINKY.ARCH)+Vector3.UP*LINKY.ARCH_LIFT
	arbor.rotation.y = LINKY.ARCH_YAW
	garden.add_child(arbor)
	for side in [-1.,1.]:
		for i in 3: _solid(arbor,Vector3(1.98*side,.65,(i-1)*2.47),Vector3(.74,4.16,.74))
		_solid(arbor,Vector3(side*4.56,.047,2.48),Vector3(4.5,2.86,.138))
	_solid(arbor,Vector3(0.,2.793,0.),Vector3(4.323,.32,5.964))
	var house := Node3D.new()
	house.name = "GingerbreadHouse"
	house.position = _garden_point(LINKY.COTTAGE)
	house.rotation.y = LINKY.COTTAGE_YAW
	garden.add_child(house)
	_solid(house,Vector3(0,.87,0),Vector3(3.12,3.1,3.32))
	_solid(house,Vector3(0,2.57,0),Vector3(1.76,.6,3.37))
	for pair in LINKY.RAILS:
		var left := _garden_point(pair[0])
		var right := _garden_point(pair[1])
		var rail := Node3D.new()
		garden.add_child(rail)
		rail.position = (left+right)*.5
		rail.basis = Basis.looking_at(right-left)
		_solid(rail,Vector3.UP*.424,Vector3(.181,1.23,left.distance_to(right)))
	_bench("Linky Stone Park",LINKY.READING,2.94)
	for i in LINKY.SHRUBS.size():
		var row: Array = LINKY.SHRUBS[i]
		var tree := [DOGWOOD,MAPLE,MYRTLE][i%3] as PackedScene
		var border := _grove(row[0],tree,i*2.1,row[1])
		border.position = _garden_point(row[0])

func _play_garden():
	var music := GARDEN.new()
	music.main = city
	add_child(music)
	var frame := _at("Farr",load(GARDEN.HOME+"farr_frame.res"),GARDEN.CENTER,-GARDEN.ANGLE,false,132.)
	_solid(frame,Vector3(0,1.12,-2.1),Vector3(14.44,2.24,.38))
	_solid(frame,Vector3(0,.76,2.75),Vector3(3.27,1.54,.17))
	for side in [-1.,1.]:
		_solid(frame,Vector3(6.37*side,.412,2.42),Vector3(1.87,.82,.62))
		var board := Node3D.new()
		board.rotation.y = PI if side<0 else 0.
		board.position = Vector3(0,1.1,2.75)
		frame.add_child(board)
		_letter(board,"Farr Music Garden",Vector3(0,.113,.062),.261,true)
		_letter(board,"Ride the colors to play",Vector3(0,-.177,.062),.162)
	var arch := _at("PlayArch",load(GARDEN.HOME+"unity_climber.res"),GARDEN.lane(0.,-6.),-GARDEN.ANGLE,false,120.)
	for side in [-1.,1.]:
		_solid(arch,Vector3(0.,.995,1.697*side),Vector3(1.863,1.99,.23))
		_solid(arch,Vector3(3.235,.252,2.085 if side>0 else -3.385),Vector3(.746,.504,.746))
	_solid(arch,Vector3(0.,2.99,0),Vector3(1.879,.332,2.29))
	var walk := _at("WaterPlaza",load(GARDEN.HOME+"unity_walk.res"),GARDEN.PLAZA,0.,false,264.)
	walk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var inlay := _at("WaterBands",load(GARDEN.HOME+"unity_bands.res"),GARDEN.PLAZA,0.,false,96.)
	inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Between the plaza entrances, clear of the rectangular landmark
	# footprint used by map travel even beyond the circular splash pad.
	for deg in [-176.,-79.,-47.,18.,51.,136.]:
		var dir := Vector2.from_angle(deg_to_rad(deg))
		var shade := _at("Sail",load(GARDEN.HOME+"unity_shade.res"),GARDEN.PLAZA+dir*15.45,-dir.angle(),false,154.)
		_solid(shade,Vector3.UP*1.5,Vector3(.27,3.,.27))
		for side in [-1.,1.]:
			var q: Vector2 = GARDEN.PLAZA+dir*15.34+dir.orthogonal()*1.69*side
			_bench("Greenville Water Splash Pad",q,atan2(-dir.x,-dir.y))
	for p in [Vector2(-980.5,-760.9),Vector2(-989.03,-737.46),Vector2(-971.8,-729.5),Vector2(-962.6,-750.)]:
		_at("PlazaPlanting",TOWN.PLANTER,p,-(p-GARDEN.PLAZA).angle()-PI*.5,false,83.)
	# Small trees frame each turn while leaving the center of the plaza,
	# both play gates and both directions of the chime lane open.
	_grove(Vector2(-997.47,-764.33),DOGWOOD,.43,5.4)
	_grove(Vector2(-996.87,-772.13),MYRTLE,.71,6.16)
	_grove(Vector2(-966.92,-767.1),DOGWOOD,1.64,6.26)
	_grove(Vector2(-981.6,-789.53),MAPLE,.26,8.8)
	_grove(Vector2(-951.39,-736.66),MYRTLE,-.65,6.74)
	_grove(Vector2(-935.16,-742.03),DOGWOOD,1.193,5.8)
	_grove(Vector2(-984.63,-722.25),MYRTLE,.87,6.61)
	_grove(Vector2(-967.8,-720.97),MAPLE,-.41,8.6)
	for u in [-1.,1.]:
		var flanks:Vector2=Vector2(-971.53,-780.165)+Vector2(.776,.631)*7.14*u+Vector2(-.631,.776)*.784
		_at("PorchFlowers",TOWN.PLANTER,flanks, WELBORN.GARDEN_BEARING,false,85.)

func _commons():
	var yaw := -WELBORN.ALONG.angle()
	for x in WELBORN.TABLES + WELBORN.BAYS:
		var deck := 7.48 if x < 0 else 7.91
		var z := 3.27 if x < 0 else 3.32
		# Pick the open end of each bench so nobody sits in the umbrella.
		for side in [-1,1]:
			var seat := Vector3(x+.59*side,deck+.469,z+side*.68)
			seats.append([WELBORN.BASE + WELBORN.AXES * seat,yaw if side>0 else yaw+PI,"The Commons"])
	for station in [Vector2(77.6,6.1), Vector2(84.3,6.03), Vector2(87.5,5.9), Vector2(101.7,6.12), Vector2(105.4,6.18)]:
		var cycle := _at("WelbornRacks",RACK,WELBORN.to_map(station.x,station.y),yaw-.23,false,48.)
		cycle.position.y+=.077
		_solid(cycle,Vector3(0,.489,0),Vector3(1.81,.978,.38))
	for pair in [Vector2(-19.7,6.27),Vector2(-4.,6.34),Vector2(17.,6.),Vector2(36.,6.),Vector2(57.,6.11),Vector2(74.,4.81),Vector2(108.29,5.2)]:
		var tub := _at("PorchGarden",TOWN.PLANTER,WELBORN.to_map(pair.x,pair.y),yaw,false,42.)
		tub.scale = Vector3.ONE*.734
		tub.position.y+=.047
		_solid(tub,Vector3(0,.386,0),Vector3(2.06,.79,1.18))

func _at(title: String, model: Mesh, xz: Vector2, yaw: float, under := false, reach := 80.) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = title
	item.mesh = model
	item.position = city.ground(xz,under)
	item.rotation.y = yaw
	item.visibility_range_end = reach
	item.visibility_range_end_margin = 4.
	add_child(item)
	return item

func _solid(item: Node3D, at: Vector3, size: Vector3):
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collision.shape = box
	body.position = at
	item.add_child(body)
	body.add_child(collision)

func _letter(item: Node3D, copy: String, p: Vector3, em: float, title := false):
	var sign := Label3D.new()
	sign.text = copy
	sign.font = Fonts.heading() if title else Fonts.bold()
	sign.pixel_size = em/84.
	sign.font_size = 84
	sign.modulate = Color("ffeece") if title else Color("ffd789")
	sign.position = p
	sign.double_sided = false
	sign.outline_size = 0
	sign.visibility_range_end = 46.
	item.add_child(sign)

func _riverwalk():
	# D03, south Main Street bridge. Follow the riverwalk bearing. The
	# roadway overhead and the trail itself are kept clear in both directions.
	var mary := Vector2(-40.,-25.4)
	var toward := Vector2(.707107,-.707107)
	var along := Vector2(toward.y,-toward.x)
	var yaw := atan2(toward.x,toward.y)
	var row := mary-toward*2.86
	var sign := _at("BikeValet",VALET,row-along*.74,yaw,true)
	_solid(sign,Vector3(0,1.236,.07),Vector3(2.35,2.578,.26))
	_solid(sign,Vector3(0,.457,.37),Vector3(1.27,.963,.58))
	_letter(sign,"Bike Valet",Vector3(0,1.986,.064),.389,true)
	_letter(sign,"BIKE WALK GREENVILLE",Vector3(0,1.584,.064),.152)
	var lanterns := []
	for i in [-1,1]:
		var lamp := _at("RiverwalkLantern"+str(i),TOWN.LANTERN,mary+along*(5.8*i)-toward*1.076,yaw,true)
		lamp.scale = Vector3.ONE*.676
		_solid(lamp,Vector3(0,1.24,0),Vector3(.193,2.68,.193))
		lanterns.append(lamp)
	stand = preload("res://world/valet_stand.gd").new()
	stand.build(self,sign,lanterns)

func _washington():
	# The normal and contact plane are from the Washington Street frontage
	# of the mapped downtown hull, 2.23 m behind Mike. Keep the sidewalk open.
	var shop := _at("Belladinas",OVEN,Vector2(138.205,-597.914),2.77731,false,122.)
	shop.position.y = city.ground(Vector2(139.,-600.)).y-.043
	_letter(shop,"Belladina’s",Vector3(0,3.914,.225),.477,true)
	_letter(shop,"P I Z Z E R I A",Vector3(0,3.162,.228),.241)
	_letter(shop,"OPEN",Vector3(-.432,1.591,.33),.15)
	for side in [-1,1]:
		_solid(shop,Vector3(side*2.522,.44,.495),Vector3(2.303,.895,.395))
	_solid(shop,Vector3(0,1.95,.15),Vector3(8.74,4.3,.5))      # the front itself: the camera stays out of the window

func _park():
	# Leave the lawn and story gathering circle in front of the lodge open.
	for i in [-1,1]:
		var bed := _at("RiversidePlanter"+str(i),TOWN.PLANTER,Vector2(119.87+i*5.92,95.386),PI-.024)
		_solid(bed,Vector3(0,.348,0),Vector3(2.02,.72,1.1))


func _seat(item: MeshInstance3D, p: Vector3, yaw: float, title: String):
	seats.append([item.transform*p,item.rotation.y+yaw,title])

func _bench(title: String, at: Vector2, yaw: float):
	var bench := _at("Bench",BENCH,at,yaw)
	_solid(bench,Vector3(0,.485,-.27),Vector3(1.87,1.,.145))
	for side in [-1.,1.]:
		_seat(bench,Vector3(side*.476,.563,.054),PI,title)
		_solid(bench,Vector3(side*1.523,.343,0),Vector3(.64,.686,.64))

func _concert_terrace():
	if not city.lmx.has("peace_center"): return
	var stage: Transform3D = city.lmx.peace_center
	# Each of four long seats has two clear bays divided by an armrest.
	for p in [Vector3(-19,1.195,-24), Vector3(19,2.645,-24),
			Vector3(-19,1.258,-31), Vector3(19,2.841,-31)]:
		var yaw := stage.basis.get_euler().y + (PI if p.z < -27. else 0.)
		for side: float in [-1.05,1.05]:
			seats.append([stage*(p+Vector3.RIGHT*side),yaw,"Peace Center"])

func _reading():
	preload("res://world/falls_cottage.gd").seating(self)
	seats.append_array(preload("res://world/passerelle.gd").SEATS)
	preload("res://world/quarry_garden.gd").seating(self)
	preload("res://world/heritage_green.gd").install(self)
	_bench("Unity Park", Vector2(-1223.23,-799.632),2.274)

func _grove(at: Vector2, kind: PackedScene, yaw: float, height: float) -> MeshInstance3D:
	var border := _at("PlazaGarden",BORDER,at,yaw,false,125.)
	_solid(border,Vector3(0,.142,0),Vector3(2.74,.31,2.74))
	_solid(border,Vector3(0,1.88,0),Vector3(.376,3.75,.376))
	_tree(border,kind,height)
	return border

func _tree(border: Node3D, kind: PackedScene, height: float):
	var tree := kind.instantiate() as Node3D
	var paint := Canopy.material(kind.resource_path,Canopy.season)
	var h := Canopy.limbed_height(kind.resource_path.get_file().get_basename())
	tree.scale *= height/maxf(1.,h)
	tree.position.y = .20
	for part in tree.find_children("*","MeshInstance3D",true,false):
		part.material_override = paint
		part.visibility_range_end = 167.
	border.add_child(tree)

func _plaza():
	# The eastern end is the entrance from Main. Keep the line down the
	# middle of the plaza clear on the way to Tina and Methodical.
	var yaw := -ONE.EAST.angle()
	var roof := _at("OneCityPlaza",SHADE,ONE.point(ONE.SHADE_U,ONE.SHADE_V),yaw,false,185.)
	for x: float in ONE.MASTS:
		for side: float in [-1.,1.]:
			var pos := Vector3(x,2.5+x*ONE.GRADE,ONE.sweep(x)+side*ONE.MAST_HALF)
			_solid(roof,pos,Vector3(.22,5.55,.22))
	for k in 3:
		var label := Label3D.new()
		label.font = Fonts.bold()
		label.text = ["ONE","CITY","PLAZA"][k]
		label.font_size = 78
		label.modulate = Color("28272a")
		label.outline_size = 0
		label.double_sided = false
		label.pixel_size = .0056 if k==0 else .00164
		label.position = Vector3(ONE.TOTEM.x+.14,[3.35,2.75,2.59][k],ONE.sweep(ONE.MASTS[-1])+ONE.TOTEM.y)
		label.rotation.y = PI/2.
		if k==0: label.rotate_object_local(Vector3.BACK,-PI/2.)
		label.visibility_range_end = 64.
		roof.add_child(label)
	for i in ONE.TABLES.size():
		var uv: Vector2 = ONE.TABLES[i]
		var mesh: Mesh = BISTRO if i in [0,2,4,6,9,12] else EMPTY_TABLE
		var angle := yaw+sin(i*1.75)*.43
		var table := _at("CoffeeTable"+str(i),mesh,ONE.point(uv.x,uv.y),angle,false,92.)
		_solid(table,Vector3(0,.342,0),Vector3(.47,.734,.47))
		_seat(table,Vector3(0,.513,.837),0.,ONE.TITLE)
		_seat(table,Vector3(0,.513,-.837),PI,ONE.TITLE)
	for uv: Vector2 in ONE.BENCHES:
		_bench(ONE.TITLE,ONE.point(uv.x,uv.y),yaw)
	_grove(ONE.point(-9.,9.5),DOGWOOD,-.741,7.2)
	_grove(ONE.point(-6.,-8.3),MAPLE,1.69,9.4)
	_grove(ONE.point(2.2,6.4),MYRTLE,.168,7.95)
	var trees := ONE.trees()
	for i in trees.size():
		var uv := trees[i]
		var base := Node3D.new()
		base.position = city.ground(ONE.point(uv.x,uv.y))
		base.rotation.y = i*2.33
		add_child(base)
		_tree(base,MAPLE,8.82+.64*sin(i*4.2))
	# Carved letters follow the curve of the low, round seat facing Main.
	var center: Vector3 = city.ground(ONE.point(ONE.LAWN.x,ONE.LAWN.y))
	var title := "ONE CITY PLAZA"
	for i in title.length():
		if title[i]==" ": continue
		var letter := Label3D.new()
		letter.font = Fonts.bold()
		letter.text = title[i]
		letter.font_size = 72
		letter.pixel_size = .0032
		letter.outline_size = 0
		letter.modulate = Color("38302a")
		letter.double_sided = false
		var angle := (i-(title.length()-1)*.5)*.042
		letter.rotation.y = yaw+PI/2.+angle
		letter.position = center+letter.basis.z*(ONE.LAWN_RADIUS-.042)+U*.218
		letter.visibility_range_end = 40.
		add_child(letter)
