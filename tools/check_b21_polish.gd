extends SceneTree
var failures := 0
func check(value: bool, label: String):
	print("B21 ","PASS " if value else "FAIL ",label)
	if not value: failures += 1
func _initialize(): call_deferred("run")
func run():
	root.size = Vector2i(1280,800)
	load("res://world/env.gd").save_quality("Low")
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.save.free_play = false
	var p = host.me()
	p.set_physics_process(false)
	host.content.set_physics_process(false)
	var life = host.lifestyle
	var units = load("res://ui/units.gd")
	check(units.distance(30)=="98 ft" and units.distance(1609.344)=="1.0 mi","feet and miles conversion")
	life.shop()
	life.panel.category = "Accessories"
	life.panel.refresh()
	var helmets := 0
	for i in life.panel.items.size():
		if life.panel.items[i].kind != "helmet_colour":continue
		life.panel.index=i
		life.panel.refresh()
		var visible_helmets: Array = life.panel.model.find_children("RidingHelmet","MeshInstance3D",true,false).filter(func(m):return m.is_visible_in_tree())
		check(visible_helmets.size()==1,"one visible LOD0 helmet: "+life.panel.items[i].name)
		if not visible_helmets.is_empty():
			var colour: Color = visible_helmets[0].material_override.get_shader_parameter("outfit_tint")
			check(colour.is_equal_approx(Color(host.PLAYER.HELMET_COLOURS[life.panel.items[i].value])),"helmet matches selected color")
		helmets += 1
	check(helmets>0,"helmet products exercised")
	life.close_panel()
	await process_frame
	for id in ["shannon_lavrine","steve_eager","knox_white","tima_belge","mary_mcgowan"]:
		var n = host.content.npc(id)
		var body = host.content.npc_body(n)
		var variants := [body]
		if body.has_meta("lod1"): variants.append(body.get_meta("lod1"))
		for model in variants:
			var hair: Node = model.find_child("hair_"+n.hair,true,false)
			check(hair != null and hair.visible,id+" requested hair")
			check(is_equal_approx(model.scale.y, float(n.get("body_scale",[1,1,1])[1])),id+" body proportions")
			var mat: ShaderMaterial = hair.material_override
			check(mat.get_shader_parameter("skin_tint").is_equal_approx(Color(n.skin_colour)) and mat.get_shader_parameter("hair_tint").is_equal_approx(Color(n.hair_colour)),id+" explicit skin/hair in both LODs")
			model.free()
	var lore = root.get_node("Events").lore
	lore.card.show()
	lore.prompt.text="F: read about Liberty Bridge"
	life.guide.target=host.me().global_position  # b32: Story lore cards yield at the objective (and to other prompts); quiet moments may show them
	lore._process(0)
	check(not lore.card.visible and lore.prompt.text.is_empty(),"lore cards and prompts suppressed during Story")
	var guide = life.guide
	for i in 300:
		if guide.road.ready: break
		guide.road.update(Vector2(36,-210),Vector2(-321,905),.1)
		await process_frame
	for goal in [Vector2(-321,905),Vector2(694.1,729.6),Vector2(134,-483),Vector2(-641.4,213.3)]:
		guide.road.destination=Vector2.INF
		guide.road.update(Vector2(36,-210),goal,2)
		check(guide.road.path.size()>2,"connected road route to "+str(goal))
		print("B21 ROUTE ",goal," nodes=",guide.road.path.size()," remaining=",guide.road.remaining," ",guide.road.instruction)
		check(guide.road.remaining>=Vector2(36,-210).distance_to(goal),"route distance follows roads")
	var before: Transform3D = p.global_transform
	var fixture_camera := Camera3D.new()
	host.add_child(fixture_camera)
	fixture_camera.make_current()
	var old_camera = root.get_camera_3d()
	var was_parked: bool = p.parked
	life.director.enqueue("Room to Grow","A step-free entrance helps every family.")
	life.director._process(.1)
	check(life.director.panel != null and p.parked,"cinematic blocks movement")
	check(root.get_node("ControllerUI").screen()==life.director.panel,"cinematic owns input focus")
	guide._process(.1)
	check(not guide.panel.visible,"mission guidance yields during scene")
	root.get_node("ControllerUI").back()
	await process_frame
	check(life.director.panel==null and p.parked==was_parked and p.global_transform==before and root.get_camera_3d()==old_camera,"skip restores camera/input/player position")
	await process_frame
	life.director.enqueue("Natural finish","A new friend in Greenville.")
	life.director._process(.1)
	life.director._process(6.1)
	check(life.director.panel==null and p.parked==was_parked,"natural scene finish restores control")
	var at: Vector3 = host.content.place("story:daycare_mchan")
	check(Vector2(at.x,at.z).distance_to(Vector2(694.1,729.6))<1,"legacy daycare save key resolves to Alta Vista")
	p.position=at+Vector3.UP
	for i in 100: await physics_frame
	var hit = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.6,at-Vector3.UP*4))
	check(not hit.is_empty(),"Alta Vista daycare has physical support")
	if not hit.is_empty():
		var capsule := CapsuleShape3D.new(); capsule.radius=.35;capsule.height=1.8
		var query := PhysicsShapeQueryParameters3D.new();query.shape=capsule;query.transform.origin=hit.position+Vector3.UP
		query.exclude=[p.get_rid()]
		var blocked=p.get_world_3d().direct_space_state.intersect_shape(query)
		check(blocked.is_empty(),"Alta Vista entrance has standing clearance")
	print("B21 COMPLETE failures=",failures)
	host.queue_free()
	await process_frame
	quit(1 if failures else 0)
