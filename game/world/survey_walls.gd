extends StaticBody3D

# The downtown far proxy has no physics while the near models load one
# building per frame. Even loaded, their simplified hulls can cut corners
# through the detailed facade. Use the original surveyed rings at street
# level independently of the visual queue. For the December models, use only spans
# verified against the authored street faces. Leave overhangs and alleys clear.
const WALL_RANGE := 80.0
const SURVEY_SKIRT := 3.0  # assets-src/downtown/build_downtown.py, skirt_tris

# These outlines span a pedestrian way or sidewalk where the detailed
# model has no street-level wall. Keep its own hull at those sites.
const WALK_THROUGHS := [
	"dt_m0558_m0015", "dt_m0211_m0055", "dt_p0067_p0546",
	"dt_p0153_m0178", "dt_p0303_m0527", "dt_p0378_m0151",
]

const STOREFRONTS := "res://data/storefront_walls.json"
var storefronts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(STOREFRONTS))
var active := {}  # dt_polys index -> CollisionShape3D

func sync_focus(world, focus: Array):
	var wanted := {}
	for f: Vector3 in focus:
		var p := Vector2(f.x, f.z)
		var lo: Vector2i = world._tkey(p - Vector2.ONE * WALL_RANGE, world.DT_CELL)
		var hi: Vector2i = world._tkey(p + Vector2.ONE * WALL_RANGE, world.DT_CELL)
		for x in range(lo.x, hi.x + 1):
			for z in range(lo.y, hi.y + 1):
				for i in world.dt_grid.get(Vector2i(x, z), []):
					if wanted.has(i): continue
					var r: Rect2 = world.dt_polys[i][1]
					if p.distance_squared_to(p.clamp(r.position, r.end)) <= WALL_RANGE * WALL_RANGE:
						wanted[i] = true
	for i in wanted:
		if active.has(i): continue
		var e: Array = world.dt_polys[i]
		var b: Dictionary = world.dt_list[e[2]]
		if b.kind != "building" or world.dt_skip.has(b.slug) or b.slug in WALK_THROUGHS: continue
		if world.dt_hero_skins.has(b.slug): continue
		if world._area(e[0]) < 1.0: continue
		var shape := _survey_shape(e[0], b, world.dt_whole.has(b.slug) or storefronts.has(b.slug))
		if shape == null: continue
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.disabled = world.district_hidden("buildings", Vector2(b.position[0], b.position[2]))
		add_child(cs)
		active[i] = cs
	for i in active.keys():
		if wanted.has(i): continue
		active[i].free()
		active.erase(i)

func _survey_shape(ring: PackedVector2Array, b: Dictionary, measured: bool) -> ConcavePolygonShape3D:
	if ring.size() < 3: return null
	var faces := PackedVector3Array()
	if measured:
		# tools/bake_storefront_walls.gd measures the primary surveyed ring.
		var base = b.footprint[0]
		var p0: Vector2 = base[0] if base is PackedVector2Array else Vector2(base[0][0], base[0][1])
		if ring.size() != base.size() or not ring[0].is_equal_approx(p0): return null
		for span in storefronts.get(b.slug, []):
			var i := int(span[0])
			var a := ring[i-1]
			var c := ring[i]
			_strip(faces, a.lerp(c, float(span[1])/span[3]), a.lerp(c, float(span[2])/span[3]), span[4]-.3, span[5]+2.5)
	else:
		var bottom := float(b.position[1]) - SURVEY_SKIRT
		var top := minf(b.position[1] + b.height_m, b.grade_y + 3.0)
		for i in ring.size():
			_strip(faces, ring[i-1], ring[i], bottom, top)
	if faces.is_empty(): return null
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return shape

func _strip(faces: PackedVector3Array, a: Vector2, c: Vector2, bottom: float, top: float):
	if a.distance_squared_to(c) < .0001 or top <= bottom: return
	var a0 := Vector3(a.x, bottom, a.y)
	var a1 := Vector3(a.x, top, a.y)
	var c0 := Vector3(c.x, bottom, c.y)
	var c1 := Vector3(c.x, top, c.y)
	faces.append_array(PackedVector3Array([a0,c0,c1, a0,c1,a1]))

func update_district(world):
	for i in active:
		var b: Dictionary = world.dt_list[world.dt_polys[i][2]]
		active[i].disabled = world.district_hidden("buildings", Vector2(b.position[0], b.position[2]))
