extends RefCounted
## Court Plaza between South Main and the east parking court. Court axes are
## along the two city buildings, relative to the McBee bronze on the art walk.
const RED := preload("res://world/market/market_shade.res")
const CHARCOAL := preload("res://world/market/charcoal_shade.res")
const IRON := preload("res://world/market/court_iron.res")
const URN := preload("res://world/market/court_urn.res")
const TABLE := preload("res://world/market/terrace_table.res")
const SIGN := preload("res://world/market/lunch_sign.res")
const MCBEE := Vector2(138.17,-365.98)
const EAST := Vector2(.9366,.3503)
const SOUTH := Vector2(-.3503,.9366)
const YAW := -.3579
const COUNTERS := {
	"trattoria_giorgio":[Vector2(133.33,-385.54),-1.91,"Pasta"],
	"crust_craft":[Vector2(136.29,-369.93),YAW-.34,"Pizza"]
}
const PLACES := [
	# x, z, chair rotation, shade colour. Two pairs of diners sit
	# outside the rail under the street trees, as in B04.
	[8.62,-.93,.05,0], [13.33,-.69,.26,1],
	[8.76,3.62,-.037,1], [13.04,3.77,-.21,0],
	[8.86,8.43,.146,0], [13.15,8.62,.813,1],
	[8.88,13.69,-.294,1], [13.13,13.51,-.14,0],
	[-.76,6.924,.173,-1], [-6.93,-1.47,.032,-1],
	[.28,12.51,1.193,-1], [-6.25,13.38,.579,-1],
]
var groups := {}
var collision := StaticBody3D.new()
var shapes := {}
var host: Node

static func court(x: float, z: float) -> Vector2:
	return MCBEE + EAST*x + SOUTH*z

func build(places: Node):
	host = places
	collision.name = "CourtTerrace"
	places.add_child(collision)
	for piece in PLACES:
		var orientation: float = YAW+piece[2]
		var table := _model(TABLE,court(piece[0],piece[1]),orientation)
		_block(table,Vector3(0,.345,0),Vector3(.87,.85,.81))
		for s: float in [-1.,1.]:
			var y := orientation if s>0. else orientation+PI
			var p := table*Vector3(.072*s,.541,.89*s)
			places.seats.append([p,y,"Court Square"])
			_block(table,Vector3(.072*s,.46,1.133*s),Vector3(.511,1.07,.129))
		if piece[3]>=0:
			_model(RED if piece[3]==0 else CHARCOAL,court(piece[0],piece[1]),orientation)
			_block(table,Vector3.UP*1.417,Vector3(.092,2.981,.092))
	# Short rail segments leave two entrances. Low pots mark the ends
	# without cutting the path between Main Street and the parking court.
	for z in [-2.6,-.6,1.4,5.8,7.8,9.8,14.3]:
		var bay := _model(IRON,court(6.28,z),YAW-PI*.5)
		_block(bay,Vector3.UP*.377,Vector3(2.,1.09,.093))
	for z in [-2.71,.04,2.04,4.924,7.56,10.07,13.46,15.21]:
		_plant(court(5.574,z),z)
	for x in [7.4,10.7,14.33]: _plant(court(x,15.61),x)
	# Framing the foot of the old courthouse and the street clock.
	for q in [Vector2(92.48,-361.53),Vector2(88.35,-346.51),Vector2(92.03,-339.12),
			Vector2(115.93,-348.37),Vector2(122.62,-356.03),Vector2(130.74,-374.76)]:
		_plant(q,q.x)
	for id in COUNTERS:
		var info: Array = COUNTERS[id]
		var item := places._at("LunchBoard",SIGN,info[0],info[1],false,46.) as MeshInstance3D
		places._solid(item,Vector3.UP*.56,Vector3(.82,1.2,.487))
		var face := Node3D.new()
		face.position = Vector3(0,.59,.208)
		face.rotation.x = -.222
		item.add_child(face)
		places._letter(face,info[2],Vector3(0,.338,.01),.154,true)
		places._letter(face,"MENU",Vector3(0,.069,.01),.123)
	_batch(TABLE,"SidewalkTables",60.)
	_batch(RED,"RedParasol",112.)
	_batch(CHARCOAL,"CharcoalParasol",112.)
	_batch(IRON,"CafeRailings",63.)
	_batch(URN,"PlazaFlowers",60.)

func _plant(q: Vector2, yaw: float):
	_block(_model(URN,q,yaw),Vector3.UP*.319,Vector3(.56,.748,.56))

func _model(mesh: Mesh, q: Vector2, yaw: float) -> Transform3D:
	var frame := Transform3D(Basis(Vector3.UP,yaw),host.city.ground(q))
	groups.get_or_add(mesh,[]).append(frame)
	return frame

func _block(frame: Transform3D, origin: Vector3, size: Vector3):
	if not shapes.has(size):
		var box := BoxShape3D.new()
		box.size = size
		shapes[size] = box
	var block := CollisionShape3D.new()
	block.shape = shapes[size]
	block.transform = frame.translated_local(origin)
	collision.add_child(block)

func _batch(model: Mesh, title: String, reach: float):
	var items: Array = groups[model]
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = model
	batch.instance_count = items.size()
	for i in items.size(): batch.set_instance_transform(i,items[i])
	var mesh := MultiMeshInstance3D.new()
	mesh.multimesh = batch
	mesh.name = title
	mesh.visibility_range_end = reach
	mesh.visibility_range_end_margin = 4.
	collision.add_child(mesh)
