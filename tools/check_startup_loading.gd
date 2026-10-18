extends SceneTree
class RingWorld extends Node3D:
	const STREAM_BUDGET_MS := 2.0
	var pump_budget_ms := 24.0
	var progress := 0.0
	var detail_bubble_center := Vector2(5, 10)
	var detail_bubble_radius := 80.0
	func set_detail_bubble(center: Vector2, radius: float):
		detail_bubble_center = center
		detail_bubble_radius = radius
	func ring_progress(_at: Vector2, _radius: float, _scenery: bool) -> float:
		return progress

class StreetMain extends Node3D:
	var save := {"new_slot":true}
	func ground(point: Vector2) -> Vector3:
		return Vector3(point.x,0,point.y)

var failures := 0
func check(ok: bool, message: String):
	print("STARTUP ","PASS " if ok else "FAIL ",message)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("High")
	var main = load("res://../tools/startup_loading_fixture.gd").new()
	main.name="Main"
	root.add_child(main)
	current_scene=main
	for i in 4: await process_frame
	var unity := Vector2(main.lm.unity_park.x+10,main.lm.unity_park.z)
	main.save={"free_play":true,"new_slot":true}
	check(main._startup_focus()==unity,"new Free Play prepares its actual Unity Park spawn")
	main.save={"free_play":false,"new_slot":true}
	check(main._startup_focus()==main.STORY_START,"new Story prepares the Main Street opening stage")
	main.save={"free_play":false,"position":[-130,40,-181.9]}
	check(main._startup_focus()==Vector2(-130,-181.9),"Continue prepares valid saved rider coordinates")
	main.save={"free_play":true,"position":[INF,0,0]}
	check(main._startup_focus()==unity,"nonfinite saved coordinates use actual default spawn")
	main.save={"free_play":false,"position":[1000000,0,1000000]}
	check(main._startup_focus()==unity,"saved coordinates outside the playable focus use default spawn")
	main._party_launch={"kind":"race","course":"falls"}
	check(main._startup_focus()==main.competitive_party().COURSES.falls.points[0],"Party race prepares its selected course instead of loading Unity Park first")
	main._party_launch={"kind":"bumper","course":"falls"}
	check(main._startup_focus()==Vector2(51,-87),"bumper prepares Falls Tower directly")
	main._party_launch={"kind":"shootout","course":"unity"}
	check(main._startup_focus()==Vector2(-950,-455),"shootout prepares its actual arena")
	for kind in ["ctf","soccer"]:
		main._party_launch={"kind":kind,"course":"downtown"}
		check(main._startup_focus()==Vector2(-950,-455),kind+" prepares the team playground")
	for kind in ["jetpack_race","jetpack_battle"]:
		main._party_launch={"kind":kind,"course":"falls"}
		check(main._startup_focus()==Vector2(-40,50),kind+" prepares the chosen flight course")
	main._party_launch.clear()
	check(main.create_slot(3,"story",2),"scratch new Story slot creates successfully")
	var slot = JSON.parse_string(FileAccess.get_file_as_string("user://slot_3.json"))
	slot.appearance={"build":"female","outfit":"hoodie","hair":"bob"}
	var f := FileAccess.open("user://slot_3.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(slot))
	f.close()
	main.econ[42]={"bucks":123}
	var instance: int=main.get_instance_id()
	main.select_slot(3)
	for i in 3: await process_frame
	check(current_scene==main and main.get_instance_id()==instance,"initial slot selection retains prepared title scene")
	check(main.begin_calls==[{"new_game":false,"joining":false}],"selected new slot begins once through the normal deferred loading flow")
	check(main.SAVE=="user://slot_3.json" and main.save.appearance==slot.appearance and int(main.save.difficulty)==2,"slot selection preserves wardrobe appearance and Story difficulty")
	check(main.econ.is_empty(),"initial slot selection clears previous economy state")
	check(int(JSON.parse_string(FileAccess.get_file_as_string("user://slots.json")).active)==3,"selected slot index persists")
	var world := RingWorld.new()
	main.add_child(world)
	var started := Time.get_ticks_msec()
	check(not await main._wait_startup_ring(world,Vector2.ZERO,48.0,false,25),"unavailable required ground reaches its deadline")
	check(Time.get_ticks_msec()-started<1000,"ground timeout uses wall time without hanging")
	check(not await main._wait_startup_ring(world,Vector2.ZERO,160.0,true,25),"unavailable optional scenery reaches its own deadline")
	world.progress=1.0
	check(await main._wait_startup_ring(world,Vector2.ZERO,48.0,false,0),"ready ground succeeds even at the deadline")
	world.progress=0.0
	create_timer(.03).timeout.connect(func(): world.progress=1.0)
	check(await main._wait_startup_ring(world,Vector2.ZERO,48.0,false,500),"ground that finishes while waiting succeeds")
	var saved_bytes := FileAccess.get_file_as_bytes(main.SAVE)
	var loading: Control=main.menus.show_loading()
	main.begin_pending=true
	main._ensure_cutscenes().start_opening()
	main.cutscenes._skip=true
	await process_frame
	check(main.cutscenes.phase=="wait","opening waits while gameplay is unavailable")
	main._fail_startup(loading,world)
	for i in 3: await process_frame
	check(not main.begin_pending and not main.cutscenes.active() and main.menus.title_ui!=null,"failed ground loading closes the opening and returns to the menu")
	check(root.disable_3d and not world.visible and world.pump_budget_ms==world.STREAM_BUDGET_MS,"failed startup hides incomplete ground and restores streaming budget")
	check(FileAccess.get_file_as_bytes(main.SAVE)==saved_bytes and main.save.get("new_slot",false),"failed startup preserves the slot and its unseen opening for retry")
	check(main.menus.title_ui.get_node_or_null("ModeChoice")!=null,"failed startup presents a visible retry explanation")
	var street := StreetMain.new()
	root.add_child(street)
	street.set_process(true)
	var camera := Camera3D.new()
	street.add_child(camera)
	camera.position=Vector3(4,5,6)
	var original := camera.global_transform
	world.progress=0.0
	started=Time.get_ticks_msec()
	await load("res://world/story_pipeline_warmup.gd").run(self,street,world,camera,25)
	check(Time.get_ticks_msec()-started<1000,"desktop route preparation exits when a remote street never loads")
	check(camera.global_transform==original and street.is_processing() and world.detail_bubble_center==Vector2(5,10) and world.detail_bubble_radius==80.0,"route timeout restores the camera, detail bubble and main processing")
	street.free()
	await main._boot_wait()
	main.free()
	print("STARTUP DONE failures=",failures)
	quit(1 if failures else 0)
