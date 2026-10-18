extends SceneTree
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
	await main._boot_wait()
	main.free()
	print("STARTUP DONE failures=",failures)
	quit(1 if failures else 0)
