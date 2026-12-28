extends RefCounted
## WebGL can draw stale instance data in the middle of a Party arena.
## Keep the same particle simulation and reuse a mesh node per live particle.

var _parent: Node3D
var _shape: Mesh
var _base: StandardMaterial3D
var _nodes: Array[MeshInstance3D] = []
var visible_instance_count := 0:
	set(count):
		for i in range(count, visible_instance_count):
			_nodes[i].hide()
		visible_instance_count = count


func _init(parent: Node3D, shape: Mesh, surface: StandardMaterial3D):
	_parent = parent
	_shape = shape
	_base = surface


func set_instance_transform(index: int, pose: Transform3D):
	# fx.gd packs live instances consecutively from zero each frame.
	if index == _nodes.size():
		var node := MeshInstance3D.new()
		var surface := _base.duplicate() as StandardMaterial3D
		surface.vertex_color_use_as_albedo = false
		node.mesh = _shape
		node.material_override = surface
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_parent.add_child(node)
		_nodes.append(node)
	var particle := _nodes[index]
	particle.transform = pose
	if not particle.visible: particle.show()


func set_instance_color(index: int, color: Color):
	var surface := _nodes[index].material_override as StandardMaterial3D
	if surface.albedo_color != color:
		surface.albedo_color = color
