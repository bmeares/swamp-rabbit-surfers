extends SceneTree
## Check the route from the public sidewalk to both chairs and the front door,
## then exercise the catalog against a live local save. Use tools/run_check.sh.
const Feel = preload("res://player/feel_prefs.gd")
var failures := 0
var count := 0
var main
var home
var p

func _initialize():
	run.call_deferred()

func frames(n:=4):
	for i in n: await process_frame

func verify(result: bool, copy: String):
	count+=1
	if not result:
		failures+=1
		print("PINCKNEY FAIL ",copy)

func walk():
	var spot: Vector2 = home.travel_xz()
	var entrance: Vector3 = main.ground(spot)
	p.select_vehicle("walk")
	await main.teleport(entrance+Vector3.UP*.35,true)
	p.global_basis = home.lot_xf.basis
	p.velocity = Vector3.ZERO
	p.speed = 0.
	await frames(24)
	var inv: Transform3D = home.lot_xf.affine_inverse()
	print("PINCKNEY start ",inv*p.global_position)
	verify(not home.near_door(p) and home.porch_seat(p).is_empty(),"nothing on the porch activates across the railing")
	Input.action_press("move_forward")
	for i in 110:
		await physics_frame
		if home.near_door(p): break
	Input.action_release("move_forward")
	await frames(12)
	print("PINCKNEY at door ",inv*p.global_position)
	verify(home.near_door(p),"walk from sidewalk to door without jumping")
	verify(home.prompt(p).contains("Go inside"),"house key works")
	p.global_position = home.lot(Vector3(-2.23,.51,4.761))
	verify(home.porch_seat(p).is_empty(),"no use prompt through the porch rail")

func chairs():
	var sit = root.get_node("Interact").explore.sit
	var initial := Feel.reduce_motion()
	var original_frozen: bool = main.env.frozen
	for i in 2:
		Feel.set_reduce_motion(i==1)
		p.global_position = home.lot(Vector3(-2.245 if i==0 else -.64,.66,4.092))
		p.global_basis = home.lot_xf.basis
		p.velocity = Vector3.ZERO
		p.speed = 0.
		await frames(16)
		var before: Transform3D = p.global_transform
		verify("Rest on the porch" in home.prompt(p),"prompt from inside the rail")
		verify(main.content.use(p) and main.content.porch_rocker==i,"nearest chair selected")
		await frames(118)
		verify(p.parked and p.hold_clip=="sit" and sit.seated,"seat is active")
		var rocking: bool = not home._rockers[i].transform.is_equal_approx(home.ROCKERS[i])
		verify(rocking==(i==0),"chair obeys reduced motion")
		var relative: Vector3 = home._rockers[i].to_local(p.global_position)
		verify(relative.distance_to(Vector3(0,-.045,.025))<.005,"rider stays with the seat")
		verify(is_instance_valid(sit.cam) and sit.cam.is_position_in_frustum(p.global_position+Vector3.UP),"camera frames the rider")
		await create_timer(3.4).timeout   # it starts after three quiet seconds, however fast the frames run
		await frames()
		verify(sit.watching and "On your porch" in sit.caption.text,"the porch clock starts")
		Input.action_press("move_left")
		await frames(2)
		Input.action_release("move_left")
		await frames()
		verify(not p.parked and not main.content.sitting and not sit.watching,"stand with movement")
		verify(home._rockers[i].transform.is_equal_approx(home.ROCKERS[i]),"chair settles")
		verify(main.env.frozen==original_frozen and main.content.porch_rocker<0,"normal clock restored")
		verify(p.global_position.distance_to(before.origin)<.16 and p.global_basis.y.dot(Vector3.UP)>.999,"back on the boards, upright")
	Feel.set_reduce_motion(initial)

func shopping():
	p.global_transform = home.door_out()
	await frames(6)
	await home.enter_home(true)
	await frames(24)
	verify(home.inside,"enter cottage")
	var n: Vector3 = -p.global_basis.z
	verify(n.x<-.8,"face the starter hearth")
	await tomatoes()
	verify(home.KIT.BUILT.size()>=22,"dedicated furniture meshes")
	for item in home.store_items():
		var art: Node3D = home.KIT.build(item)
		var mesh: Mesh = art.get_node("Mesh").mesh
		verify(mesh!=null and mesh.get_surface_count()>0,"preview "+item.id)
		art.free()
	var accounts: Dictionary = home.st()
	var id := "armchair"
	var original: int = home.owned_n(id)
	var cost := int(home.items[id].price)
	for free in [false,true]:
		main.save.free_play=free
		accounts.free_play=free
		accounts.bucks = 0
		home.open_catalog("Storage")
		await frames(8)
		var panel = main.lifestyle.panel
		panel.tab="Shop"
		panel.sel=id
		panel.refresh()
		await frames(8)
		verify(panel.sel==id and panel.place_b.visible,"preview selection")
		verify(panel.place_b.disabled!=free,"unaffordable in story, free in Free Play")
		for i in panel.shop_cats.size():
			panel._cat_step(1)
			await frames(3)
			verify(home.items[panel.sel].cat==panel.shop_label.text,"shelf follows triggers")
		accounts.bucks=cost+37
		panel._select(id)
		await frames()
		verify(not panel.place_b.disabled,"funds enable order")
		panel.place_b.pressed.emit()
		await frames(5)
		var expected := cost+37 if free else 37
		original+=1
		verify(home.owned_n(id)==original and home.st().bucks==expected,"matching wallet and quantity after order")
		verify(panel.place_b.text=="Place it now","next press starts placement")
		panel.place_b.pressed.emit()
		await frames(10)
		verify(home.placing!=null and home.st().bucks==expected and home.owned_n(id)==original,"second press does not purchase twice")
		if home.placing: home.end_placement()
		await frames()
		accounts=home.st()
	await delivery()
	await records()
	await home.leave_home(true)
	verify(home.record_index==-1 and root.get_node("Audio/Music")._stack.all(func(c):return c.prio!=15),"leaving releases the record")
	await frames()
	verify(not home.inside,"exit to the porch")
	main.save_time()
	var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	verify(int(saved.home.owned[id])==original,"persist acquired pieces in the slot")

func tomatoes():
	var spot: Dictionary = home.living.has("tomato")
	verify(not spot.is_empty(), "a seedling on the new mantel")
	if spot.is_empty(): return
	var before: Transform3D = p.global_transform
	var pos: Vector3 = spot.middle
	home.living.set_down(p, pos + Vector3.RIGHT*.84)
	var way: Vector3 = p.global_position - spot.node.global_position
	p.rotation.y = atan2(way.x, way.z)
	p.reset_physics_interpolation()
	await frames()
	verify(home.prompt(p).contains("Pick a garden tomato"), "a child can reach the tomato from the floor")
	var friends: Node = main.content.friends
	var count_before := int(friends.bag().get("tomato", 0))
	if not home.prompt(p).contains("Pick a garden tomato"): return
	home.use(p)
	await frames()
	verify(int(friends.bag().get("tomato", 0)) == count_before+1 and not home.prompt(p).contains("tomato"), "picking puts it in Gifts and clears the prompt")
	var gave: Dictionary = friends.give("walt_pruitt", "tomato")
	verify(gave.get("tier") == "love" and "fence" in str(gave.get("line","")), "Walt remembers giving a tomato over the fence")
	verify(int(friends.bag().get("tomato", 0)) == count_before, "one gift used")
	p.global_transform = before
	p.reset_indoor_motion()
	p.reset_physics_interpolation()

func delivery():
	# Keep the mantel full. An automatic souvenir might then land on a
	# table that is only in the save because a move is in progress.
	var h: Dictionary = home.state()
	var original := h.duplicate(true)
	h.placed = []
	for i in home.ROOM.mantel_cells().size():
		home.grant_item("test_mantel_%d" % i)
	var table := {"uid":home._new_uid(), "id":"coffee_table", "x":8, "z":4, "rot":0, "on":-1, "wall":-1, "u":0}
	h.owned.coffee_table = 1
	h.placed.append(table)
	home.rebuild_decor()
	home.begin_placement()
	await frames()
	home.point_at(table)
	verify(home.primary() and home.held_from == table, "pick up the only table")
	home.cursor = {"wall":-1, "c":Vector2i(10,10), "u":0}
	home.grant_item("test_gift")
	verify(not home.has_things_on_top(table), "a delivery skips the table in transit")
	verify(home.primary(), "a new gift does not block a table move")
	for item in home.state().placed:
		verify(home.can_place(item) == "", "gifts stay on their supports")
	home.decor_history.step(home, false)
	verify(home.rec_by_uid(table.uid) == table and home.owned_n("test_gift") == 1, "undo returns the table and keeps the gift")
	home.end_placement()
	home.st().home = original
	home.rebuild_decor()
	await frames()

func records():
	var music=root.get_node("Audio/Music")
	var h: Dictionary=home.state()
	h.owned.record_console=1
	var item:={"uid":home._new_uid(),"id":"record_console","x":7,"z":1,"rot":0,"on":-1,"wall":-1,"u":0}
	verify(home.can_place(item)=="","record console fits against the wall")
	h.placed.append(item)
	home.rebuild_decor()
	var console=home.nodes[item.uid]
	p.global_position=console.to_global(Vector3(0,.05,.964))
	p.global_basis=console.global_basis
	await frames(6)
	verify(home.living.nearest(p).get("kind","")=="records" and "record" in home.prompt(p),"console is interactive")
	verify(home.record_count()==7,"seven records on a new shelf")
	home.change_record(7)
	verify(home.record_index==-1,"the new LP stays at the square until a concert")
	var g=get_first_node_in_group("seasonal_events").state()
	g.nights["noma_concerts/catch_shows"]=[4]
	verify(home.record_count()==8,"one concert earns the NOMA record")
	home.use(p)
	await frames(8)
	var panel=main.lifestyle.panel
	verify(panel and panel.name=="RecordPlayer","record sleeves open in the cottage")
	if not panel or panel.name!="RecordPlayer": return
	for size in ["Standard","Large","Larger"]:
		load("res://ui/ui_size.gd").apply(root,size)
		await frames(8)
		verify(root.get_visible_rect().encloses(panel.get_global_rect()),"player fits "+size)
	var first: String=panel.RECORDS[0].path
	for i in panel.RECORDS.size():
		panel._tracks[i].pressed.emit()
		await frames(6)
		verify(home.record_index==i and music._top().id==panel.RECORDS[i].path,"one selected track "+str(i))
		verify(music._stack.filter(func(c):return c.prio==15).size()==1,"no duplicate requests")
		verify(music._top().loop==true,"sides play in a loop")
	panel._tracks[-1].pressed.emit()
	verify(home.record_index==-1 and music._stack.all(func(c):return c.prio!=15),"second press stops")
	var all_button: Button = panel.find_child("PlayAll",true,false)
	verify(all_button!=null, "play a whole shelf while decorating")
	if all_button:
		panel._tracks[-1].grab_focus()
		await frames(2)
		all_button.pressed.emit()
		music._story_tick(.3,false)
		verify(music.story_id()==panel.RECORDS[-1].path and not music._top().loop,"play all starts with the selected record")
		music.sp[music.scur].finished.emit()
		await frames(2)
		verify(music.story_id()==first and home.record_index==0, "turning the last record over starts the shelf again")
		all_button.pressed.emit()
		verify(home.record_index==-1 and not home.play_shelf,"stop all releases the music request")
	panel._tracks[0].pressed.emit()
	main.lifestyle.close_panel()
	await frames()
	verify(music._top().id==first and not p.parked,"walk away with music")
	music.play("calm_morning",{"priority":50})
	verify(music._top().id=="calm_morning","story music wins")
	music.stop("calm_morning")
	verify(music._top().id==first,"record returns")
	home.change_record(5, true)
	music._story_tick(1.,false)
	music._story_tick(1.,false)  # a third pick at once: the oldest voice clears first, then this one starts
	verify(music.sid[music.scur]==home.RECORD_PLAYER.RECORDS[5].path and music.sp[music.scur].playing,"the last pick is the one that plays")
	music.sp[music.scur].finished.emit()
	verify(home.record_index==6 and music.story_id().ends_with("/river_windows.ogg"),"the next song starts with the lid down")
	home.change_record(0, true)
	home.begin_placement()
	home.cursor.c=Vector2i(8,1)
	verify(home.primary() and home.record_index==0,"moving a console preserves the music")
	music.cue_finished.emit(home.RECORD_PLAYER.RECORDS[0].path)
	verify(home.record_index == 1 and home.play_shelf, "a song can finish during the move")
	verify(home.cancel() and home.record_index == 1 and home.primary(), "cancel keeps the next song playing")
	verify(home.store() and home.record_index==-1,"storage stops the music")
	home.end_placement()
	h.placed.append(item)
	home.rebuild_decor()
	home.change_record(0)

func run():
	load("res://world/env.gd").save_quality("Basic")
	main=load("res://main.tscn").instantiate()
	main.SAVE="user://check-pinckney.json"
	root.add_child(main)
	current_scene=main
	await frames()
	main.save.free_play=true
	main.save.new_slot=true
	main.save.calendar_month=4
	main.save.time={"hour":15.,"season":"spring","day":0}
	await main.begin(false)
	await frames(26)
	p=main.me()
	if not p:
		verify(false, "the Free Play world finished loading")
		quit(1)
		return
	home=main.get_node("Home")
	home._slow_tick()
	await walk()
	await chairs()
	await shopping()
	main.queue_free()
	await frames()
	print("PINCKNEY DONE ",count," failures=",failures)
	quit(1 if failures else 0)
