extends RefCounted
## Read the actual arms meeting at a junction. One shared texture and one
## two-sided street furniture batch per occupied tile, without label nodes.
const INDEX := "res://assets/v3/town/street_names.json"
const TEXTURE := "res://assets/v3/town/street_names.png"
const HEIGHT := 0.265
static var _rows: Dictionary = {}
static var _pieces := []
static var _height := 0
static var _atlas_size := Vector2.ZERO
static var _material: StandardMaterial3D

static func _load_index():
	if _height != 0: return
	_height = -1
	if FileAccess.file_exists(INDEX):
		var index = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
		if index is Dictionary and index.get("rows") is Dictionary and index.get("height", 0) > 0:
			# Atlas coordinates are in source pixels. Imported dimensions can
			# differ when a device or the project limits texture resolution.
			var sheet: Array = index.get("atlas_size", [])
			if sheet.size() != 2 or sheet[0] <= 0 or sheet[1] <= 0: return
			_atlas_size = Vector2(sheet[0], sheet[1])
			_pieces = index.pieces
			_rows = index.rows
			_height = int(index.height)

static func label(road: String) -> String:
	_load_index()
	return _rows[road][0] if _rows.has(road) else road

# Prefer the named arm on the driver's right. At a T (Coffee at Main),
# both approaches need the same cross street. Ignore divided continuations.
static func crossing(arm: Array, approaches: Array, ways: Array) -> Array:
	var along: Vector2 = arm[3]
	var own: String = ways[arm[0]][6]
	var best := []
	var score := -INF
	for other in approaches:
		var road: String = ways[other[0]][6]
		if road == "" or road == own:
			continue
		var side: float = along.orthogonal().dot(other[3])
		if absf(side) < 0.48:
			continue
		var rank := absf(side) + (1.0 if side > 0.0 else 0.0)
		if rank > score:
			score = rank
			best = [road, other[3]]
	return best

static func _face(st: SurfaceTool, at: Vector3, along: Vector3, road: String, height: float):
	var row: Array = _rows[road]
	var width := clampf(HEIGHT * float(row[2]) / _height, .92, 2.15) * (height / HEIGHT)
	var step: float = width / row[2]
	for side: float in [-1.0, 1.0]:
		var normal := along.cross(Vector3.UP) * side
		st.set_normal(normal)
		var origin := at + normal * .009
		var u := -width * .5
		# Reverse the tangent for the back. Text reads left to right on both faces.
		for id in row[1]:
			var piece: Array = _pieces[int(id)]
			var uv := Vector2(piece[0], piece[1])
			var size := Vector2(piece[2], _height)
			var run := size.x * step
			for t: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
				st.set_uv((uv + t * size) / _atlas_size)
				st.add_vertex(origin + along * ((u + t.x * run) * side) + Vector3.UP * ((.5 - t.y) * height))
			u += run

static func batch(rows: Array, distance: float, height := HEIGHT) -> MeshInstance3D:
	_load_index()
	if _rows.is_empty() or not ResourceLoader.exists(TEXTURE): return null
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_texture = load(TEXTURE)
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_material.roughness = 0.55
	if not _material.albedo_texture: return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(_material)
	var count := 0
	for spec: Array in rows:
		if not _rows.has(spec[1]) or (spec.size() > 3 and not _rows.has(spec[3])): continue
		count += 1
		var at: Vector3 = spec[0]
		for i in range(1, spec.size(), 2):
			var axis: Vector2 = spec[i + 1]
			_face(st, at, Vector3(axis.x, 0.0, axis.y), spec[i], height)
			at.y += height
	if count == 0: return null
	var batch_node := MeshInstance3D.new()
	batch_node.name = "street_names"
	batch_node.mesh = st.commit()
	batch_node.visibility_range_end = distance
	batch_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return batch_node
