extends SceneTree

class Residents extends Node:
	var npcs := {}

class MainFixture extends Node3D:
	var content := Residents.new()
	var begin_pending := false
	var ground_calls := 0
	var riders := []
	func local_riders() -> Array: return riders
	func me(): return null
	func ground(at: Vector2) -> Vector3:
		ground_calls += 1
		return Vector3(at.x, 0, at.y)

var failures := 0
func check(ok: bool, label: String):
	print("WILDLIFE_BUDGET ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	var main := MainFixture.new()
	root.add_child(main)
	main.add_child(main.content)
	var rider := Node3D.new()
	main.add_child(rider)
	main.riders=[rider]
	var animals: Node3D = load("res://../tools/wildlife_budget_fixture.gd").new()
	animals.main=main
	main.add_child(animals)
	animals.set_physics_process(false)
	var ids := []
	for i in 500:
		var id := "resident_%d" % i
		if absi(hash(id))%4!=0: continue
		var npc := Node3D.new()
		main.add_child(npc)
		npc.position=Vector3(1000+i*2,0,0)
		main.content.npcs[id]=npc
		ids.append(id)
	animals._dogs(1.0/60.0)
	check(animals.activations==0,"distant NPCs do not instantiate dog models")
	for i in 3: main.content.npcs[ids[i]].position=Vector3(i*3,0,0)
	animals._dog_scan_t=0
	animals._dogs(1.0/60.0)
	check(animals.activations==1,"a census activates at most one nearby dog")
	var census: int=animals.dog_metrics.censuses
	animals._dogs(1.0/60.0)
	check(animals.dog_metrics.censuses==census,"dog owner census is not repeated every physics tick")
	for i in 3:
		animals._dogs(.25)
	check(animals.dogs.size()==3,"nearby owners eventually receive all their dogs")
	var first: Dictionary=animals.dogs[ids[0]]
	var anim := AnimationPlayer.new()
	first.node.add_child(anim)
	first.anim=anim
	main.content.npcs[ids[0]].position.x=160
	animals._dogs(1.0/60.0)
	check(first.node.visible,"active dogs remain visible inside the outer hysteresis range")
	for i in 3: main.content.npcs[ids[i]].position.x=1000+i*3
	main.ground_calls=0
	for i in 60: animals._dogs(1.0/60.0)
	check(main.ground_calls==0 and animals.dog_metrics.sleeping==3 and not first.node.visible and not first.leash.visible and not anim.active,"distant dogs sleep for 60 ticks without ground queries, animations or leashes")
	rider.position.x=1000
	animals._dogs(1.0/60.0)
	check(first.node.visible and first.leash.visible and anim.active and first.node.global_position.distance_to(first.npc.global_position)<3,"returning to distant owners restores their dogs beside them")
	var guest := Node3D.new()
	main.add_child(guest)
	guest.position.x=2000
	main.riders.append(guest)
	main.content.npcs[ids[1]].position.x=2000
	animals._dogs(1.0/60.0)
	check(animals.dogs[ids[1]].node.visible,"a distant split-screen rider also keeps nearby dogs active")
	var camera := Camera3D.new()
	main.add_child(camera)
	camera.position.x=3000
	camera.make_current()
	main.content.npcs[ids[2]].position.x=3000
	animals._dogs(1.0/60.0)
	check(animals.dogs[ids[2]].node.visible,"cutscene cameras keep their nearby dogs active")
	var deferred_fill := [0]
	animals._todo.append(func(): deferred_fill[0]+=1)
	main.begin_pending=true
	animals._wild_tick(.1)
	check(deferred_fill[0]==0,"wildlife model initialization yields to pending world startup")
	main.begin_pending=false
	animals._wild_tick(.1)
	check(deferred_fill[0]==1,"wildlife initialization resumes once startup finishes")
	main.free()
	quit(1 if failures else 0)
