extends RefCounted
# Five small hearts that rise from somebody's head and fade: a present they love. One mesh, one material, gone after two seconds.
const HEARTS = preload("res://content/hearts.gd")
static var _mesh: ArrayMesh

static func _heart() -> ArrayMesh:
	if _mesh: return _mesh
	var flat := HEARTS.outline(Vector2.ZERO, 0.085)
	var points := PackedVector3Array()
	for i in Geometry2D.triangulate_polygon(flat): points.append(Vector3(flat[i].x, -flat[i].y, 0.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _mesh

static func rise(who: Node3D, head: Vector3, camera: Camera3D):
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(HEARTS.FULL, 0.0)
	var side := who.global_basis.inverse() * camera.global_basis.x
	var all := Node3D.new()
	who.add_child(all)
	all.position = head
	var tween := all.create_tween().set_parallel(true)
	for i in 5:
		var h := MeshInstance3D.new()
		h.mesh = _heart()
		h.material_override = look
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		all.add_child(h)
		var x := (i - 2) * 0.125
		h.position = side * x + Vector3.UP * (0.12 + 0.03 * (i % 2))
		h.global_basis = camera.global_basis * Basis(Vector3.BACK, (2 - i) * 0.14)
		h.scale = Vector3.ONE * (0.75 + 0.3 * ((i * 2) % 3))
		tween.tween_property(h, "position", h.position + side * x * 0.7 + Vector3.UP * (0.34 + 0.07 * ((i * 3) % 4)), 1.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE).set_delay(i * 0.07)
	tween.tween_property(look, "albedo_color:a", 0.95, 0.16)
	tween.chain().tween_property(look, "albedo_color:a", 0.0, 0.6)
	tween.chain().tween_callback(all.queue_free)
