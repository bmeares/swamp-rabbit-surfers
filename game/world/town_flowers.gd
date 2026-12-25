# The lamps with their flower baskets, the planters on the sidewalk and the shrubs on the river bank, each one mesh that is drawn by
# the hundred. Models: assets-src/december24/town. Lamp and planter are painted by the shaders of world/market/; whoever plants the
# shrub brings its own paint.
extends RefCounted

const HOME := "res://assets/v3/town/%s.glb"
static var LANTERN: Mesh = _take("lantern", preload("res://world/market/lantern.gdshader"))
static var PLANTER: Mesh = _take("planter", preload("res://world/market/ironwork.gdshader"))
static var SHRUB: Mesh = _take("bank_shrub", null)

static func _take(id: String, shader: Shader) -> Mesh:
	var scene: Node = load(HOME % id).instantiate()
	var mesh: Mesh = scene.find_children("*", "MeshInstance3D", true, false)[0].mesh
	scene.free()
	var paint: ShaderMaterial = null
	if shader:
		paint = ShaderMaterial.new()
		paint.shader = shader
	mesh.surface_set_material(0, paint)
	return mesh
