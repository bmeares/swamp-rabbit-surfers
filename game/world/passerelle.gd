extends RefCounted
## Passerelle Bistro at the west end of Liberty Bridge. The frame origin
## is the middle of the south wall, on the finished patio. The public
## walk enters on the west and leaves to the south beside the benches.
const MESH := "res://world/market/passerelle"
const FLOOR := 6.09
const BASE := Vector3(-49.4, FLOOR, 57.6)
const PATIO := Rect2(-59.4, 57.6, 21., 7.2)
const LOOKOUT := Rect2(-43., 53.4, 4.6, 4.2)
const DOOR := Vector3(-53.4, FLOOR, 59.15)
const CHANGE := 104.
const MARGIN := 4.

# Table centres, then hip anchors. The chair facing the table from its
# east side looks down -X. The benches face out toward the bridge.
const BISTRO := "Passerelle Bistro"
const TABLES := [
	Vector3(-.58, 0., 1.72), Vector3(3.57, 0., 1.72),
	Vector3(.04, 0., 5.26), Vector3(4.54, 0., 5.26),
	Vector3(8.84, 0., -1.82), Vector3(8.84, 0., 1.64), Vector3(8.84, 0., 5.18)
]
const BENCHES := [Vector3(.04, 0., 6.7), Vector3(4.54, 0., 6.7)]
const EAST := BASE + Vector3(.856, .523, 0.)
const WEST := BASE + Vector3(-.856, .523, 0.)
const LEFT := BASE + Vector3(-.475, .556, .041)
const RIGHT := BASE + Vector3(.475, .556, .041)
const SEATS := [
	[TABLES[0]+EAST, PI/2., BISTRO], [TABLES[0]+WEST, -PI/2., BISTRO],
	[TABLES[1]+EAST, PI/2., BISTRO], [TABLES[1]+WEST, -PI/2., BISTRO],
	[TABLES[2]+EAST, PI/2., BISTRO], [TABLES[2]+WEST, -PI/2., BISTRO],
	[TABLES[3]+EAST, PI/2., BISTRO], [TABLES[3]+WEST, -PI/2., BISTRO],
	[TABLES[4]+EAST, PI/2., BISTRO], [TABLES[4]+WEST, -PI/2., BISTRO],
	[TABLES[5]+EAST, PI/2., BISTRO], [TABLES[5]+WEST, -PI/2., BISTRO],
	[TABLES[6]+EAST, PI/2., BISTRO], [TABLES[6]+WEST, -PI/2., BISTRO],
	[BENCHES[0]+LEFT, PI, BISTRO], [BENCHES[0]+RIGHT, PI, BISTRO],
	[BENCHES[1]+LEFT, PI, BISTRO], [BENCHES[1]+RIGHT, PI, BISTRO]
]

static func clear(point: Vector2, margin := 0.) -> bool:
	if point.x < -59.4-margin or point.x > -38.4+margin or point.y > 64.8+margin or point.y < 37.-margin:
		return false
	# The service wall follows the older brick building on a diagonal.
	# Keep the trees off both the overhanging sail and the terrace edges.
	return PATIO.grow(margin).has_point(point) or LOOKOUT.grow(margin).has_point(point) or (
		point.x >= -58.5-margin and point.x <= -38.8+margin and
		point.y >= 37. + maxf(point.x+53., 0.)*.66 - 1.2*margin
	)

# Keep earth below the tiled terrace, including its west entrance.
# Only lower samples. The eastern retaining wall overlooks a steep bank.
static func grade(terrain: Node) -> void:
	var image: Image = terrain.img
	if not image: return
	var origin: Vector2 = terrain.origin
	var step: float = terrain.px
	var pad := PATIO.merge(LOOKOUT)
	var margin := step + 5.
	var start := Vector2i(((pad.position-Vector2.ONE*margin-origin)/step).floor())
	var end := Vector2i(((pad.end+Vector2.ONE*margin-origin)/step).ceil())
	for j in range(maxi(start.y,0), mini(end.y+1,image.get_height())):
		for i in range(maxi(start.x,0), mini(end.x+1,image.get_width())):
			var p := origin + Vector2(i,j)*step
			var delta := p - p.clamp(pad.position,pad.end)
			var weight := 1. - smoothstep(step,margin,maxf(absf(delta.x),absf(delta.y)))
			var h := image.get_pixel(i,j).r
			if h > FLOOR-.075 and weight > 0.:
				image.set_pixel(i,j,Color(lerpf(h,FLOOR-.075,weight),0.,0.))

static func install(district: Node3D) -> void:
	var bistro := Node3D.new()
	bistro.name = "PasserelleBistro"
	bistro.position = BASE
	for distant: bool in [false, true]:
		var view := MeshInstance3D.new()
		view.name = "BistroFar" if distant else "Bistro"
		view.mesh = load(MESH + ("_far.res" if distant else ".res"))
		view.visibility_range_begin = CHANGE if distant else 0.
		view.visibility_range_begin_margin = MARGIN if distant else 0.
		view.visibility_range_end = 358. if distant else CHANGE
		view.visibility_range_end_margin = MARGIN
		bistro.add_child(view)
	var body := StaticBody3D.new()
	body.name = "BistroAndTerrace"
	var shape := CollisionShape3D.new()
	shape.shape = load(MESH + "_solid.res")
	body.add_child(shape)
	bistro.add_child(body)
	district.add_child(bistro)
	district.collision_count += 1
