extends SceneTree
class GroundWorld extends Node3D:
	func ground_y(_p: Vector2, _under:=false, _lift:=false) -> float: return 18.0
func _initialize(): call_deferred("run")
func run():
	root.size=Vector2i(1280,800)
	var author=load("res://world/world_builder.gd").new()
	var catalog=JSON.parse_string(FileAccess.get_file_as_string("res://assets/v2/downtown/downtown_catalog.json"))
	var b: Dictionary={}
	for record in catalog.buildings:
		if record.slug == "dt_p0088_m0416": b=record
	var heroes=JSON.parse_string(FileAccess.get_file_as_string("res://data/v3_hero_facades.json"))
	author.dt_hero_skins={}
	for hero in heroes.entries: author.dt_hero_skins.get_or_add(hero.massing_slug,[]).append(hero)
	var model=load(b.path).instantiate()
	model.position=Vector3(b.position[0],b.position[1],b.position[2])
	root.add_child(model)
	author._dt_meshes(model,b.slug,0,1500)
	author._dt_hero_add(b,model,true)
	for label in model.find_children("*","Label3D",true,false): print("LABEL ",label.text," world ",label.global_position)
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
	var camera:=Camera3D.new()
	camera.position=Vector3(145,90,-350)
	root.add_child(camera)
	camera.look_at(Vector3(78,55,-395))
	camera.make_current()
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../build/landmark-review/hotel-isolated.png")
	author.free()
	print("PASS: isolated hotel host render")
	quit()
