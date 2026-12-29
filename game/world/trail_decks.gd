extends RefCounted
## Common geometry for the fitted trail bridges. The same deck quads
## drive the drawn surface, collision, foot height and ground clipping.

static func floor_y(records: Array, at: Vector2) -> float:
	var best := NAN
	for rec: Dictionary in records:
		if not rec.bounds.has_point(at):
			continue
		# Use the ride mesh diagonal. Projecting onto separate centrelines
		# leaves gaps along the outside of a curved landing.
		var high := Vector3(at.x, float(rec.ya) + 12.0, at.y)
		var low := high - Vector3.UP * 24.0
		for quad: Dictionary in rec.quads:
			if not quad.bounds.has_point(at):
				continue
			var v: PackedVector3Array = quad.points
			var hit = Geometry3D.segment_intersects_triangle(high, low, v[0], v[3], v[1])
			if hit == null:
				hit = Geometry3D.segment_intersects_triangle(high, low, v[0], v[2], v[3])
			if hit != null:
				best = hit.y if is_nan(best) else maxf(best, hit.y)
	return best


static func near(records: Array, a: Vector2, b: Vector2) -> bool:
	for rec: Dictionary in records:
		var c: Vector2 = rec.bounds.get_center()
		var radius := maxf(45., rec.bounds.size.length() * .5 + 6.)
		if Geometry2D.get_closest_point_to_segment(c, a, b).distance_squared_to(c) < radius * radius:
			return true
	return false


static func _beam(st: SurfaceTool, body: StaticBody3D, a: Vector3, b: Vector3, width: float, depth: float, solid := true) -> void:
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, depth, length)
	var direction := (b - a) / length
	var up := Vector3.FORWARD if absf(direction.y) > 0.95 else Vector3.UP
	var xf := Transform3D(Basis.looking_at(direction, up), (a + b) * 0.5)
	st.append_from(mesh, 0, xf)
	if solid and body != null:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = mesh.size
		shape.transform = xf
		body.add_child(shape)
