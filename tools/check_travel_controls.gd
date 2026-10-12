extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,message: String):
	print("TRAVEL_CONTROLS ","PASS " if ok else "FAIL ",message)
	if not ok: failures+=1
func run():
	for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
	var fx=load("res://../tools/travel_control_fixture.gd")
	var riders=load("res://../tools/passenger_camera_fixture.gd")
	var carry=load("res://player/carry.gd")
	var main=fx.Main.new(); main.name="Main"; root.add_child(main)
	main.add_child(main.players)
	var world=fx.World.new(); world.name="World"; main.add_child(world)
	main.menus=fx.Menu.new(); main.add_child(main.menus)
	var p=riders.Rider.new(); p.name="1"; main.players.add_child(p)
	var driver=riders.Rider.new(); driver.coop_index=2; driver.name="2"; driver.add_to_group("coop_riders"); main.players.add_child(driver)
	for mode in ["trishaw","jetpack"]:
		driver.mode=mode; driver.position=Vector3(0,20,0); p.position=driver.position+Vector3.RIGHT
		p.pressed="use"; carry.tick(p,0.016); p.pressed=""
		check(p.parked and p.carried_by==driver,"reproduce parked "+mode+" passenger before travel")
		await main.teleport(Vector3(100,0,100))
		check(not p.parked and p.carried_by==null and driver.carrying==null and not main.travel_pending,"travel from "+mode+" releases seat and controls")
		var landed: Vector3=p.position; carry.tick(p,0.016)
		check(p.position.is_equal_approx(landed),mode+" passenger does not snap back after travel")
	# Travel by a pilot releases its passenger at the departure point.
	p.mode="jetpack"; p.position=Vector3(0,20,0); driver.mode="walk"; driver.position=p.position+Vector3.RIGHT
	driver.pressed="use"; carry.tick(driver,0.016); driver.pressed=""
	await main.teleport(Vector3(120,0,120))
	check(not driver.parked and driver.carried_by==null and p.carrying==null,"traveling pilot releases local passenger")
	# Interrupt during streaming, then ensure the old await cannot change a new trip.
	p.mode="walk"; world.ready_ring=false
	main.teleport(Vector3(140,0,140))
	await process_frame; await process_frame
	check(main.travel_pending and p.parked,"streaming transition owns parked while landing loads")
	main._cancel_travel_transition(main._travel_serial,p,false)
	check(not p.parked and not main.travel_pending and not main.menus._travel_cover.visible,"cancelled transition restores controls and closes cover")
	world.ready_ring=true
	await main.teleport(Vector3(160,0,160))
	check(not p.parked and not main.travel_pending and p.position.x==160,"new travel completes after interrupted old await")
	# A disappearing local rider must not strand pending state for the next game.
	world.ready_ring=false
	main.teleport(Vector3(180,0,180)); await process_frame
	p.free()
	for i in 4: await process_frame
	check(not main.travel_pending and not main.menus._travel_cover.visible,"removed rider aborts transition without leaving a control lock")
	p=riders.Rider.new(); p.name="1"; main.players.add_child(p)
	main.env=fx.Env.new(); main.add_child(main.env)
	main.teleport(Vector3(200,0,200)); await process_frame
	main.to_title()
	check(not main.travel_pending and main.me()==null and not main.menus._travel_cover.visible,"return to title cancels suspended travel before deleting its rider")
	p=riders.Rider.new(); p.name="1"; main.players.add_child(p)
	world.ready_ring=true
	await main.teleport(Vector3(220,0,220))
	check(not p.parked and not main.travel_pending and p.position.x==220,"next session travels normally after quitting during travel")
	main.free()
	print("TRAVEL_CONTROLS DONE failures=",failures)
	quit(1 if failures else 0)
