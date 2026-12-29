# Original procedural street furniture, based on ONE/Civitas and Scout's references.
# No photographs are packaged. All elevations use the registered pedestrian surface.
extends RefCounted
static func build(world: Node3D):
	var root := Node3D.new()
	root.name = "Downtown_plaza_landmarks"
	world.add_child(root)
	preload("res://world/one_city_plaza.gd").build(world,root)
	preload("res://world/poinsett_spring.gd").build(world,root)
	# 2 N Main: Scout's is a small walk-up service window, not a freestanding
	# doughnut truck. Model: assets-src/december24/north/shops.py.
	var scout:=Node3D.new()
	scout.name="Scouts_Doughnuts_service_window"
	var sp:=Vector2(181.55,-605.37)
	scout.position=Vector3(sp.x,world.ground_y(sp,false,false),sp.y)
	scout.rotation.y=-.36
	root.add_child(scout)
	var window: Node3D=load("res://assets/v3/north/scouts_window.glb").instantiate()
	for m: MeshInstance3D in window.find_children("*","MeshInstance3D",true,false):
		m.material_override=preload("res://world/honor_plaza.gd").paint()
		m.visibility_range_end=150
	scout.add_child(window)
