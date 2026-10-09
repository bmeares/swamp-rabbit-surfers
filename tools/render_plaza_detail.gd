extends SceneTree
class GroundWorld extends Node3D:
	func ground_y(_p: Vector2, _under:=false, _lift:=false) -> float: return 18.0
func _initialize(): call_deferred("run")
func run():
	root.size=Vector2i(1280,800)
	var world:=GroundWorld.new()
	root.add_child(world)
	load("res://world/downtown_plaza_details.gd").build(world)
	var environment:=WorldEnvironment.new()
	environment.environment=Environment.new()
	environment.environment.background_mode=Environment.BG_COLOR
	environment.environment.background_color=Color("91b3cd")
	environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color=Color.WHITE
	environment.environment.ambient_light_energy=.7
	root.add_child(environment)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-55,-35,0)
	root.add_child(sun)
	var floor:=MeshInstance3D.new()
	var mesh:=PlaneMesh.new()
	mesh.size=Vector2(130,200)
	floor.mesh=mesh
	floor.position=Vector3(175,18,-690)
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color("a5a6a2")
	floor.material_override=m
	root.add_child(floor)
	var camera:=Camera3D.new()
	camera.position=Vector3(125,34,-685)
	root.add_child(camera)
	camera.look_at(Vector3(152,21,-721))
	camera.make_current()
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../build/landmark-review/plaza-isolated.png")
	print("PASS: isolated plaza render")
	quit()
