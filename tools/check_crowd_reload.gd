extends SceneTree
## A slot switch reloads Main while the Crowd autoload stays alive.
## Exercise that boundary without building either city's entire terrain.
var joined := 0
var failed := false

func _initialize():
	run.call_deferred()

func join(crowd, host, generation: int):
	await crowd.ensure_ready(host)
	if is_instance_valid(host):
		joined=generation

func check(ok: bool, description: String):
	print("REJOIN ", "PASS " if ok else "FAIL ",description)
	failed = failed or not ok

func run():
	var crowd := root.get_node("Crowd")
	var scene: PackedScene=load("res://main.tscn")
	load("res://world/env.gd").save_quality("Basic")
	var count := -1
	for slot in [1,2,3]:
		var host=scene.instantiate()
		root.add_child(host)
		current_scene=host
		join(crowd,host,slot)
		var deadline:=Time.get_ticks_msec()+11000
		while joined!=slot and Time.get_ticks_msec()<deadline:
			await process_frame
		check(joined==slot and crowd.main==host and crowd._load_done,"slot %d binds the current city (stage %d)"%[slot,crowd._boot_stage])
		if failed: break
		if count<0: count=crowd.get_child_count()
		check(crowd.get_child_count()==count,"slot %d has one set of transit and distant walkers"%slot)
		check(is_instance_valid(crowd.traffic) and crowd.trolley.is_inside_tree() and crowd.pedicab.is_inside_tree(),"slot %d has all transit services"%slot)
		current_scene=null
		host.queue_free()
		await process_frame
		await process_frame
	quit(1 if failed else 0)
