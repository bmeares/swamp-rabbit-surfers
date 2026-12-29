# The north end of town (December 2026 round): the small shops on the main street of Travelers Rest, where menu boards used to stand
# alone on a lawn, and the open views at Lake Placid on Paris Mountain. Models and places: assets-src/december24/north/.
extends RefCounted

const HOME := "res://assets/v3/north/"
const Plaza = preload("res://world/honor_plaza.gd")
const NEAR := 85.0
const FAR := 520.0

static var _shops: Array = JSON.parse_string(FileAccess.get_file_as_string(HOME + "north_shops.json")).shops

# A house and its front step: no tree, bush or prop there (world_builder's keep rings).
static func keep_rings() -> Array:
	return _shops.map(func(s: Dictionary): return PackedVector2Array(s.ring.map(func(p: Array): return Vector2(p[0], p[1]))))

# The shop stands in the front bay of a mapped building. Match its centre
# (Pink Mama's and Topsoil share an edge), then cut through to the street.
# Keep a side bay only if a full shop window and door fit beside the model.
static func frontage(pts: PackedVector2Array) -> PackedVector2Array:
	if Rect2(-3950, -13650, 400, 650).has_point(pts[0]):
		for s: Dictionary in _shops:
			var shop := Transform2D(-s.yaw, Vector2(s.x, s.z))
			if not Geometry2D.is_point_in_polygon(shop * Vector2(0, -s.deep * .5), pts):
				continue
			var bounds := Rect2()
			for p in shop.inverse() * pts:
				bounds = bounds.expand(p)
			var half_width: float = s.wide * .5 + .5
			var left := -half_width if bounds.position.x < -half_width - 5. else bounds.position.x - 1.
			var right := half_width if bounds.end.x > half_width + 5. else bounds.end.x + 1.
			var back: float = -s.deep - .65  # beyond the rear eave and keep ring
			var front := bounds.end.y + 1.
			return shop * PackedVector2Array([Vector2(left, back), Vector2(right, back),
				Vector2(right, front), Vector2(left, front)])
	return PackedVector2Array()

# Where to order: beside the shop's own door. The others keep the place of data/content/street_access.json, but for these few,
# which stood at a neighbor's window.
const BOARDS := {
	"belladinas": [141.05, -598.65, 2.777], "gauchinho_steakhouse": [133.3, -601.6, 2.777],
	"cantinflas": [172.5, -559.8, 2.783], "marble_slab_creamery": [258.0, -715.5, -.357], "lost_cajun": [260.55, -721.4, -.357],
}
static func boards() -> Dictionary:
	var out := BOARDS.duplicate()
	for s: Dictionary in _shops: out[s.id] = s.order
	return out

# Lake Placid: big trunks stood between the shore and the two places people come to look at the water from (the hammock, the
# errand's spot). Open around each, and a widening view to the lake; the trees beside it stay and frame it.
const VIEWS: Array[Vector2] = [Vector2(2890, -9202.8), Vector2(2944.9, -9192.5)]
static func open_view(p: Vector2) -> bool:
	if p.x < 2850.0 or p.x > 3000.0 or p.y < -9220.0 or p.y > -9120.0: return false
	for v in VIEWS:
		var d := p - v
		if d.length_squared() < 121.0 or (d.y > -2.0 and absf(d.x) < 9.0 + d.y * .8): return true
	return false

static func add(w: Node3D):
	for s: Dictionary in _shops:
		var shop: Node3D = load(HOME + s.model + ".glb").instantiate()
		shop.name = s.model
		var turn := Basis(Vector3.UP, float(s.yaw))
		var at := Vector3(s.x, 0, s.z)
		# The floor lies on the highest corner of the front, the walls go on into the ground.
		var floor_y := -INF
		for x: float in [-.5, 0.0, .5]:
			for z: float in [.6, -s.deep]:
				var q: Vector3 = at + turn * Vector3(x * float(s.wide), 0, z)
				floor_y = maxf(floor_y, w.terrain.height(q.x, q.z))
		at.y = floor_y + .03
		shop.transform = Transform3D(turn, at)
		for m: MeshInstance3D in shop.find_children("*", "MeshInstance3D", true, false):
			m.material_override = Plaza.paint()
			if m.name.ends_with("_far"):
				m.visibility_range_begin = NEAR
				m.visibility_range_end = FAR
			else:
				m.visibility_range_end = NEAR
		w.add_child(shop)
		if w.has_method("_track_site_meshes"):
			w._track_site_meshes(shop, HOME + s.model + ".glb")
		w._pool_mark(shop.transform * Vector3(0, 2.9, 1.0))
