extends RefCounted
# SubViewportContainer sizes are canvas units. Cancel canvas/UI stretch on
# the container so its child viewport allocates the actual displayed pixels.
static func fit(box: SubViewportContainer, rect: Rect2):
	var transform := box.get_viewport().get_final_transform()
	var parent := box.get_parent() as CanvasItem
	if parent: transform *= parent.get_global_transform_with_canvas()
	var pixels := Vector2(transform.x.length(), transform.y.length()).max(Vector2(0.01,0.01))
	var start := (transform * rect.position).round()
	var end := (transform * rect.end).round()
	var position := transform.affine_inverse() * start
	var size := (end-start).max(Vector2.ONE)
	var scale := Vector2.ONE / pixels
	if box.scale != scale: box.scale=scale
	if box.position != position: box.position=position
	if box.size != size: box.size=size

static func cinematic_scale(viewport: Viewport) -> float:
	var main := viewport.get_node_or_null("/root/Main")
	var environment: Node=main.get("env") if main else null
	return 1.0 if environment and environment.get("render_resolution")=="Auto" else viewport.scaling_3d_scale

# Camera projection is in its viewport's pixels; overlays use canvas units.
static func project(camera: Camera3D, at: Vector3, area: Rect2) -> Vector2:
	var pixels:=camera.get_viewport().get_visible_rect().size.max(Vector2.ONE)
	return area.position+camera.unproject_position(at)*area.size/pixels
