extends SceneTree
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Low")
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var p = host.me()
	p.set_physics_process(false)
	var entry = host.lifestyle.store_entry()
	p.position = host.ground(Vector2(entry.x,entry.z))+Vector3.UP
	for i in 100: await physics_frame
	var at: Vector3 = host.ground(Vector2(entry.x,entry.z))
	var space = p.get_world_3d().direct_space_state
	var hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.5,at-Vector3.UP*4))
	print("REEDY_SUPPORT ",at," ",hit)
	if hit.is_empty(): quit(1); return
	var capsule := CapsuleShape3D.new();capsule.radius=.35;capsule.height=1.8
	var query := PhysicsShapeQueryParameters3D.new();query.shape=capsule
	query.transform.origin=hit.position+Vector3.UP*1.0
	query.exclude=[p.get_rid()]
	var blocked = space.intersect_shape(query)
	print("REEDY_CLEARANCE ",blocked)
	p.position = hit.position
	var found = host.lifestyle.entry(p)
	print("REEDY_ENTRY ",found)
	if found.get("id","")!="rabbit_store" or not blocked.is_empty():quit(1);return
	host.lifestyle.use(p)
	print("REEDY_LOCATION PASS actual Washington entrance opens ",host.lifestyle.panel.name)
	quit()
