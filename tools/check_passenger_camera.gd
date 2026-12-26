extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,message: String):
	print("PASSENGER_CAMERA ","PASS " if ok else "FAIL ",message)
	if not ok: failures+=1
func run():
	for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
	var fixture=load("res://../tools/passenger_camera_fixture.gd")
	var carry=load("res://player/carry.gd")
	var world=fixture.World.new()
	world.name="Main"
	root.add_child(world)
	var passenger=fixture.Rider.new()
	passenger.name="1"
	world.players.add_child(passenger)
	var driver=fixture.Rider.new()
	driver.name="2"
	driver.coop_index=2
	driver.add_to_group("coop_riders")
	world.players.add_child(driver)
	passenger._passive.set_process(false)
	driver._passive.set_process(false)
	check(is_instance_valid(driver._passive),"local guest receives a passive camera owner")
	var guest=fixture.Rider.new()
	guest.name="Local3"
	guest.coop_index=3
	guest.input_prefix="p3_"
	guest.add_to_group("coop_riders")
	world.players.add_child(guest)
	guest._passive.set_process(false)
	var split:=SubViewport.new()
	split.size=Vector2i(640,360)
	split.world_3d=root.find_world_3d()
	root.add_child(split)
	var camera:=Camera3D.new()
	split.add_child(camera)
	camera.make_current()
	guest.cam=camera
	var index:=0
	for mode in ["trishaw","jetpack"]:
		driver.mode=mode
		driver.global_position=Vector3(0,20,0)
		guest.global_position=driver.global_position+Vector3.RIGHT
		guest.pressed="use"
		check(carry.tick(guest,1.0/60.0) and guest.carried_by==driver and guest.parked,"guest mounts "+mode)
		guest.pressed=""
		carry.tick(guest,1.0/60.0)
		var state: Dictionary=guest._passive.state()
		check(state.get("kind","")=="local_"+mode and state.get("cam")==camera,"split camera follows local "+mode+" despite another root camera")
		guest._passive._process(1.0/60.0)
		var before: Vector3=camera.global_position
		driver.global_position+=Vector3(12,8,-6)
		driver.rotation.y=0.7
		carry.tick(guest,1.0/60.0)
		guest._passive._process(1.0/60.0)
		check(camera.global_position.distance_to(before)>10.0 and camera.global_position.distance_to(driver.global_position)<12.0,"moving "+mode+" keeps passenger camera beside the pair")
		check(guest.cam_xf.is_equal_approx(camera.global_transform),"split "+mode+" publishes the actual passenger camera pose")
		if mode == "jetpack":
			Input.action_press("look_right")
			guest._passive._process(0.1)
			Input.action_release("look_right")
			check(not guest._passive.orbiting,"host look input does not orbit the passenger's split camera")
			for action in ["p3_look_left","p3_look_right"]:
				if not InputMap.has_action(action): InputMap.add_action(action)
			Input.action_press("p3_look_right")
			guest._passive._process(0.1)
			Input.action_release("p3_look_right")
			check(guest._passive.orbiting,"passenger's own pad look input orbits the traveling pair")
		# Dismount is accepted on consecutive riding ticks. Jump is a seat action in the trishaw.
		await physics_frame
		guest.pressed="interact" if mode == "trishaw" else "jump"
		carry.tick(guest,1.0/60.0)
		guest.pressed=""
		guest._passive._process(1.0/60.0)
		guest._follow_cam(1.0/60.0)
		check(guest.carried_by==null and not guest.parked and guest._passive.state().is_empty() and not guest._passive.handoff,"dismount "+mode+" hands back normal follow without stale carrier")
		index+=1
	# Carrier removal clears attachment and restores follow.
	driver.mode="jetpack"
	guest.global_position=driver.global_position+Vector3.RIGHT
	guest.pressed="use"
	carry.tick(guest,1.0/60.0)
	guest.pressed=""
	carry.tick(guest,1.0/60.0)
	guest._passive._process(1.0/60.0)
	driver.free()
	carry.tick(guest,1.0/60.0)
	guest._passive._process(1.0/60.0)
	guest._follow_cam(1.0/60.0)
	check(guest.carried_by==null and not guest.parked and guest._passive.state().is_empty(),"departed local carrier releases passenger and camera")
	# Existing online trishaw camera follows peer movement and detaches before peer destruction.
	var peer=fixture.Rider.new()
	peer.name="2"
	peer.coop_index=2
	peer.mode="trishaw"
	world.players.add_child(peer)
	peer._passive.set_process(false)
	var net:=root.get_node("Net")
	net.riding_with=peer
	passenger.parked=true
	passenger.hold_clip="sit"
	peer.global_position=Vector3(10,15,10)
	net._physics_process(1.0/60.0)
	passenger._passive._process(1.0/60.0)
	var online_before: Vector3=passenger.cam.global_position
	peer.global_position+=Vector3(15,6,4)
	net._physics_process(1.0/60.0)
	passenger._passive._process(1.0/60.0)
	check(passenger.cam.global_position.distance_to(online_before)>10.0 and passenger._passive.state().get("kind","")=="coop","online trishaw camera follows traveling peer")
	net._on_gone(2)
	passenger._passive._process(1.0/60.0)
	passenger._follow_cam(1.0/60.0)
	check(net.riding_with==null and not passenger.parked and passenger.hold_clip=="" and passenger._passive.state().is_empty(),"peer disconnection clears seat and camera owner")
	var gone=fixture.Rider.new()
	gone.coop_index=2; gone.mode="trishaw"; world.players.add_child(gone)
	net.riding_with=gone; passenger.parked=true; passenger.hold_clip="sit"
	gone.free()
	net._physics_process(1.0/60.0)
	check(net.riding_with==null and not passenger.parked and passenger.hold_clip=="","unexpected peer removal also releases passenger controls")
	world.free()
	split.free()
	print("PASSENGER_CAMERA DONE failures=",failures)
	quit(1 if failures else 0)
