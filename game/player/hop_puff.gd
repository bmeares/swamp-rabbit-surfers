extends RefCounted
# b40 FEEL: a soft one-shot puff, e.g. under the rider on every Swamp Rabbit ear hop (pale, a ring kicked outward and up)
# and a low tan dust ring on a hard landing. 8-12 unshaded billboard quads that live 0.6 s; one shared mesh + material.
static var _mesh: QuadMesh
static var _ramp: Gradient
static var _curve: Curve

static func _shared():
	if _mesh: return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _soft_dot()
	mat.disable_receive_shadows = true
	_mesh = QuadMesh.new()
	_mesh.size = Vector2(0.42, 0.42)
	_mesh.material = mat
	_ramp = Gradient.new()
	_ramp.set_color(0, Color(1, 1, 1, 0.6))
	_ramp.set_color(1, Color(1, 1, 1, 0.0))
	_curve = Curve.new()
	_curve.add_point(Vector2(0.0, 0.45))
	_curve.add_point(Vector2(0.35, 1.0))
	_curve.add_point(Vector2(1.0, 1.25))

static func _soft_dot() -> Texture2D:  # a 32 px round soft blob (no texture file)
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - d * d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

# strength 0..1 scales the count and spread; dust = the landing ring (tan, flatter)
static func spawn(near: Node3D, at: Vector3, strength := 1.0, dust := false):
	if near == null or not near.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_shared()
	# on the tree root, not beside the rider: main.players' children are all riders (interact/field.gd reads .mode from
	# each); a puff frees itself after 0.6 s
	var host: Node = near.get_tree().root
	var p := CPUParticles3D.new()
	p.top_level = true
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = int(lerpf(6.0, 12.0, clampf(strength, 0.0, 1.0)))
	p.lifetime = 0.6
	p.mesh = _mesh
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 0.28
	p.emission_ring_inner_radius = 0.15
	p.emission_ring_height = 0.05
	p.direction = Vector3(0, 0.25 if dust else 0.6, 0)
	p.spread = 85.0
	p.flatness = 0.6 if dust else 0.2
	p.initial_velocity_min = 1.0 * strength + 0.4
	p.initial_velocity_max = 2.0 * strength + 0.6
	p.gravity = Vector3(0, 0.4 if not dust else -0.6, 0)
	p.radial_accel_min = 4.0 * strength
	p.radial_accel_max = 7.0 * strength
	p.damping_min = 3.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.1
	p.scale_amount_curve = _curve
	p.color = Color("#E8D9BC") if dust else Color("#FFF8EC")
	p.color_ramp = _ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)
