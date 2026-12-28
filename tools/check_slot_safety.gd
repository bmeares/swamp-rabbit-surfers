extends SceneTree
## Run with tools/run_check.sh check_slot_safety in disposable user data.
const SAVE = preload("res://save_file.gd")
var failures := 0

class OldWorld extends Node3D:
	func state(): return {"hour":22., "season":"winter"}

func _initialize():
	run.call_deferred()

func check(ok: bool, what: String):
	if not ok:
		failures += 1
		print("SLOT SAFETY FAIL ",what)

func frames():
	for i in 5: await process_frame

func run():
	var SLOT = load("res://ui/slot_info.gd")
	var main = load("res://../tools/startup_loading_fixture.gd").new()
	root.add_child(main)
	current_scene = main
	await frames()
	var occupied := "user://slot_2.json"
	var original := {"bucks":502, "appearance":{"outfit":"hoodie"},"difficulty":2,"flags":["keep"]}
	check(SAVE.write(occupied,original), "seed old slot")
	var image := Image.create_empty(6,6,false,Image.FORMAT_RGB8)
	image.save_jpg(SLOT.thumb_path(occupied))
	var raw := FileAccess.get_file_as_bytes(occupied)
	# A second player filled the slot while the wardrobe was open.
	main.menus.start_new_game(2,"free",0,{"outfit":"casual"})
	await frames()
	check(FileAccess.get_file_as_bytes(occupied)==raw and SLOT.load_thumb(occupied)!=null,"a late Start preserves both the other rider and the thumbnail")
	check(main.begin_calls.is_empty(),"a failed start never continues somebody else's game")
	var error = main.menus.title_ui.get_node_or_null("ModeChoice")
	check(error!=null and error.find_child("SlotProblem",true,false)!=null, "the player can get back to their slots")
	if error: main.menus._close_slots(error)
	await frames()
	main.begin_calls.clear()
	main.menus.start_new_game(3,"story",2,{"outfit":"hoodie"})
	var third = SAVE.read("user://slot_3.json")
	check(third is Dictionary and third.appearance.outfit == "hoodie" and int(third.difficulty)==2, "appearance and difficulty on the new slot")
	main.select_slot(3)
	check(not main.create_slot(4, "free"), "a pending slot selection prevents a second creation")
	await frames()
	check(main.begin_calls.size()==1,"a double tap starts only once")
	main.begin_calls.clear()
	# A directory at the index path simulates a write failure even as root.
	DirAccess.rename_absolute(main.SLOT_INDEX,"user://held-index")
	DirAccess.make_dir_absolute(main.SLOT_INDEX)
	main.select_slot(2)
	await frames()
	check(main.begin_calls.is_empty() and main.SAVE=="user://slot_3.json", "no switch with unwritable index")
	check(not main.delete_slot(2) and FileAccess.get_file_as_bytes(occupied)==raw, "no deletion with an unwritable index")
	check(not FileAccess.file_exists(main.SLOT_INDEX+".new"), "a failed rename leaves no misleading partial index")
	DirAccess.remove_absolute(main.SLOT_INDEX)
	DirAccess.rename_absolute("user://held-index",main.SLOT_INDEX)
	var broken := "user://slot_1.json"
	var file := FileAccess.open(broken, FileAccess.WRITE)
	file.store_string('{"time":')
	file.close()
	main.select_slot(1)
	check(main.begin_calls.is_empty() and main.slots()[0].exists and not main.create_slot(1,"story"), "an unreadable slot stays occupied")
	check(main.delete_slot(3) and SAVE.read(main.SLOT_INDEX).active == 2 and main.save.bucks == 502, "deleting the current ride skips a broken save on the way to the next good one")
	# After returning to the title, the last ride's environment is still in
	# memory. A subsequent window close should never write that world's clock.
	main.env = OldWorld.new()
	main.add_child(main.env)
	main.save_time()
	check(FileAccess.get_file_as_bytes(occupied)==raw, "the previous world's clock cannot enter the next ride")
	# A failed scene reload must leave the buttons usable and forget the
	# pending request so it cannot fire during a different scene change.
	main.env.name = "World"
	current_scene = null
	paused = true
	main.select_slot(2)
	check(paused and not has_meta("start_slot") and not main._slot_pending, "a failed reload leaves the title ready for another selection")
	current_scene = main
	paused = false
	main.env.name = "Previous"
	check(main.delete_slot(1) and SAVE.read(main.SLOT_INDEX).active == 2, "deleting a different slot keeps Continue")
	check(main.delete_slot(2) and not FileAccess.file_exists(SLOT.thumb_path(occupied)), "successful deletion removes the matching image")
	check(SAVE.read(main.SLOT_INDEX).legacy_migrated, "last deletion keeps the migration flag")
	main.save_time()
	check(main.slots().all(func(slot): return not slot.exists), "quitting at the title does not bring an erased game back")
	main.env = null
	while not main._title_preloads_complete: await process_frame
	print("SLOT SAFETY ",failures," failure(s)")
	quit(1 if failures else 0)
