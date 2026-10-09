extends Node
# GodotPhysics evaluates NaN heightmap neighbours even when the contacted cell
# is finite. Replace only this rider's near-hole queries with the same finite
# triangles; authored gorge colliders and the heightmap's actual holes remain.
const CELL := 8.0
var body: StaticBody3D
var shape: ConcavePolygonShape3D
var _key := []
var _data: Object
var _revision := 0
var _player: CharacterBody3D
var builds := 0

func _changed(_area = null):
	_revision += 1
	_key.clear()
	if is_instance_valid(_player) and _player.get("_hole_memo") is Dictionary: _player._hole_memo.clear()

func watch(data: Object, p: CharacterBody3D):
	_player = p
	_bind(data)

func _bind(data: Object):
	if data == _data: return
	if is_instance_valid(_data):
		for sig in ["height_maps_changed", "control_maps_changed", "maps_edited"]:
			if _data.has_signal(sig) and _data.is_connected(sig, _changed): _data.disconnect(sig, _changed)
	_data = data
	if data == null:
		_changed()
		return
	for sig in ["height_maps_changed", "control_maps_changed", "maps_edited"]:
		if data.has_signal(sig): data.connect(sig, _changed)
	_changed()

func clear():
	if is_instance_valid(body): body.free()
	body = null
	shape = null
	_key.clear()

func reset():
	clear()
	_bind(null)
	_player = null

func update(terrain: Object, p: CharacterBody3D, rid: RID, dt: float) -> bool:
	watch(terrain.t3d.data, p)
	var px: float = terrain.px
	var cell := Vector2i(floori(p.global_position.x / CELL), floori(p.global_position.z / CELL))
	# Include the capsule, the curb probes, and the entire next swept movement.
	var pad_cells := 1 + ceili(Vector2(p.velocity.x, p.velocity.z).length() * dt / px)
	var rect := Rect2(Vector2(cell) * CELL, Vector2.ONE * CELL).grow(pad_cells * px)
	var body_xf: Transform3D = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
	var snapshots := []
	var fingerprints := []
	var collision = terrain.t3d.get_collision()
	var extent: float = collision.get_shape_size() * 0.5
	for i in PhysicsServer3D.body_get_shape_count(rid):
		var local_xf := PhysicsServer3D.body_get_shape_transform(rid, i)
		# Unconfigured Terrain3D slots have an identity transform (spacing 1).
		# Configured native tiles have their actual vertex spacing and rotation.
		if not is_equal_approx(local_xf.basis.x.length(), px): continue
		var xf := body_xf * local_xf
		var local_rect := _local_rect(rect, xf)
		if not local_rect.intersects(Rect2(Vector2.ONE * -extent, Vector2.ONE * extent * 2), true): continue
		var native_shape := PhysicsServer3D.body_get_shape(rid, i)
		var native_data = PhysicsServer3D.shape_get_data(native_shape)
		if native_data is Dictionary and native_data.has("heights"):
			snapshots.append([native_data, xf])
			fingerprints.append([native_shape, local_xf, native_data.width, native_data.depth, hash(native_data.heights)])
	# Map signals may precede native collision updates. Observe the actual local
	# height samples too, so a delayed tile update cannot leave stale support.
	var key := [rid, cell, pad_cells, body_xf, px, _revision, fingerprints]
	if key == _key and is_instance_valid(body): return true
	var faces := PackedVector3Array()
	for snapshot in snapshots:
		faces.append_array(finite_faces(snapshot[0], snapshot[1], rect, _data))
	if faces.is_empty():
		clear()
		return false
	if body == null:
		body = StaticBody3D.new()
		body.name = "FiniteTerrainCollision"
		body.top_level = true
		body.collision_mask = 0
		shape = ConcavePolygonShape3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		add_child(body)
	body.collision_layer = PhysicsServer3D.body_get_collision_layer(rid)
	# World-space faces and a top-level identity body also support translated /
	# rotated native tiles without moving the ground along with the rider.
	body.global_transform = Transform3D.IDENTITY
	shape.set_faces(faces)
	_key = key
	builds += 1
	return true

static func _local_rect(rect: Rect2, xf: Transform3D) -> Rect2:
	var inverse := xf.affine_inverse()
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for x in [rect.position.x, rect.end.x]:
		for z in [rect.position.y, rect.end.y]:
			var q: Vector3 = inverse * Vector3(x, xf.origin.y, z)
			lo = lo.min(Vector2(q.x, q.z))
			hi = hi.max(Vector2(q.x, q.z))
	return Rect2(lo, hi - lo)

static func finite_faces(data: Dictionary, xf: Transform3D, rect: Rect2, control: Object = null) -> PackedVector3Array:
	var width := int(data.width)
	var depth := int(data.depth)
	var heights: PackedFloat32Array = data.heights
	var half := Vector2(width - 1, depth - 1) * 0.5
	var local := _local_rect(rect, xf)
	var first := Vector2i(floori(local.position.x + half.x), floori(local.position.y + half.y)).max(Vector2i.ZERO)
	var last := Vector2i(ceili(local.end.x + half.x), ceili(local.end.y + half.y)).min(Vector2i(width - 1, depth - 1))
	var faces := PackedVector3Array()
	for z in range(first.y, last.y):
		for x in range(first.x, last.x):
			var corners := []
			for ij in [Vector2i(x, z), Vector2i(x + 1, z), Vector2i(x, z + 1), Vector2i(x + 1, z + 1)]:
				var h := heights[ij.y * width + ij.x]
				var vertex: Vector3 = xf * Vector3(ij.x - half.x, h if is_finite(h) else 0.0, ij.y - half.y)
				var valid: bool = is_finite(h) and (control == null or not control.get_control_hole(vertex))
				corners.append([vertex, valid])
			# Native HeightMapShape splits along NE-SW. Terrain3D rotates its
			# shape -90 degrees, giving the world raster's NW-SE diagonal.
			for tri in [[0, 1, 2], [1, 3, 2]]:
				if corners[tri[0]][1] and corners[tri[1]][1] and corners[tri[2]][1]:
					for v in tri: faces.append(corners[v][0])
	return faces
