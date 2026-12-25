extends SceneTree
## Same visit, stamp, guide and controller routes used in play.
## run_check.sh --fps check_heritage_green. Add --out=/path to a
## graphical run to capture the actual progress ticket and its reward.
const PASS=preload("res://interact/green_pass.gd")
const GREEN=preload("res://world/heritage_green.gd")
var host: Node
var tour: Node
var player: CharacterBody3D
var dest:=""
var checks:=0
var failures:=0
var world:Node
var camera:Camera3D

func _initialize():
	run.call_deferred()

func check(ok:bool,line:String):
	checks+=1
	if not ok:
		failures+=1
		print("CAMPUS FAIL ",line)

func frames(n:=6):
	for i in n:await process_frame

func shot(name:String):
	if dest.is_empty():return
	await frames(6)
	await RenderingServer.frame_post_draw
	print("CAMPUS PHOTO ",name)
	check(root.get_texture().get_image().save_png(dest.path_join(name+".png"))==OK,name)

func book(start:bool):
	host.menus.open_pause()
	await frames(4)
	var album=host.menus.open_scrapbook("Journal")
	await frames()
	for setting in ["Large","Larger"]:
		load("res://ui/ui_size.gd").apply(root,setting)
		await frames(5)
		album.show_tab("Journal")
		await frames(5)
		var page=album.current
		page._tabs.Activities.grab_focus()
		await frames()
		var row=page._activities.get_node(PASS.ID)
		var ticket:Control=row.find_child("HeritageTicket",true,false)
		check(ticket!=null and ticket.size.x>173.,setting+" six marks fit")
		var button:Button=row.find_child("Select",true,false)
		if button!=null:
			button.grab_focus()
			if start and not tour.state().selected==PASS.ID:
				button.pressed.emit()
				await frames(4)
				row=page._activities.get_node(PASS.ID)
				button=row.find_child("Select",true,false)
			check(button!=null and button.has_focus(),setting+" retain controller focus")
		check(tour.state().selected==PASS.ID,"outing selected")
		var count:int=tour.state().progress.get(PASS.ID,{}).size()
		await shot("ticket%d%s"%[count,setting])
		check(row.size.x<=page.size.x,"card fits the page")
		var pane=page._scroll.get_global_rect().grow(1.)
		check(pane.encloses(row.get_global_rect()),"whole ticket visible at "+setting)
	album.close_book(false)
	host.menus.close_pause()
	await frames()

func visit(id:String)->Vector3:
	var target:=PASS.target(host,id)
	var xf:Transform3D=GREEN.frame() if id==PASS.THEATRE else host.lmx[id]
	var axis:=xf.basis.z*(1. if id==PASS.THEATRE else -1.)
	var at:=target+axis*.92
	var pos:=Vector2(at.x,at.z)
	player.global_position=at
	player.rotation.y=atan2(axis.x,axis.z)
	player.reset_physics_interpolation()
	world.stream_focus=pos
	world.terrain.stream(pos)
	world.stream([pos],-1.)
	world._stream_glbs([pos])
	world._dt_stream([pos],true)
	world.update_colliders([at])
	await frames(3)
	var query:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.27,at-Vector3.UP*3.)
	query.exclude=[player.get_rid()]
	var hit:=player.get_world_3d().direct_space_state.intersect_ray(query)
	print("CAMPUS DOOR ",id," ",target," foot ",hit.get("position",Vector3.INF)," ",hit.get("collider"))
	check(not hit.is_empty(),id+" supported")
	if not hit.is_empty():
		at=hit.position+Vector3.UP*.018
	player.global_position=at
	player.velocity=Vector3.ZERO
	player.speed=0.
	player.reset_physics_interpolation()
	if camera:
		camera.current=true
		camera.look_at_from_position(at+axis*6.8+Vector3.UP*3.1,target+Vector3.UP*1.09)
		camera.reset_physics_interpolation()
	await frames(4)
	check(absf(at.y-target.y)<.52,id+" accessible threshold")
	check(PASS.nearest(host,at)==id,id+" within use range")
	return at

# Exercise all 30 journeys, including out-of-order stamps. A route to a
# neighboring front door must stay on campus and finish at the door.
func walking_map():
	var road=host.lifestyle.guide.road
	while not road.ready:
		road.update(Vector2.ZERO,Vector2.ZERO,0.)
		await process_frame
	for a in PASS.STOPS:
		for b in PASS.STOPS:
			if a==b: continue
			var start:=PASS.target(host,a)
			var goal:=PASS.target(host,b)
			road._solve(Vector2(start.x,start.z),Vector2(goal.x,goal.z))
			var valid:bool=road.path.size()>=2 and road.length()<GREEN.BOUNDS.size.length()
			for p:Vector2 in road.path:
				if not GREEN.BOUNDS.has_point(p): valid=false
			for end in [start,goal]:
				if road.path.is_empty(): break
				if road.path[0 if end==start else -1].distance_to(Vector2(end.x,end.z))>1.5: valid=false
			check(valid,a+" to "+b+" stays on the Green and reaches the door")
			print("GREEN PATH ",a," ",b," ",road.length()," ",road.path)
	road.destination=Vector2.INF

# Optional integration pass through the real stair, porch and street
# colliders. Resolve each footstep with the player controller in physics.
func stroll(reverse:bool):
	var road=host.lifestyle.guide.road
	var path:=PASS.STOPS.keys()
	path.append(PASS.LIBRARY)
	if reverse: path.reverse()
	for k in range(1,path.size()):
		var start:Vector3=await visit(path[k-1])
		var target:=PASS.target(host,path[k])
		var a:=Vector2(start.x,start.z)
		var b:=Vector2(target.x,target.z)
		road._solve(a,b)
		var route:PackedVector2Array=road.path.duplicate()
		var dt:=1./float(Engine.physics_ticks_per_second)
		var stopped:=false
		var last:=Vector2.INF
		var count:=0
		for j in range(1,route.size()):
			if stopped:break
			var goal:Vector2=route[j]
			var timeout:=int((route[j-1].distance_to(goal)+3.)/(5.*dt))+14
			for i in timeout:
				var here:Vector3=player.global_position
				var at:=Vector2(here.x,here.z)
				if at.distance_squared_to(goal)<.09:break
				if at.distance_squared_to(last)>12.*12.:
					world.terrain.stream(at)
					world.update_colliders([here])
					last=at
					await physics_frame
				var d:=at.direction_to(goal)
				player.rotation.y=atan2(-d.x,-d.y)
				player.velocity=Vector3(d.x*5.,player.velocity.y-24.*dt,d.y*5.)
				player._move_with_curb_step(dt,player.is_on_floor())
				count+=1
				if i==timeout-1:
					stopped=true
					var obj=player.get_last_slide_collision()
					print("CAMPUS BLOCK ",path[k]," ",j," ",here," toward ",goal," ",obj.get_collider() if obj else null)
				if count%100==0: await physics_frame
		player.velocity=Vector3.ZERO
		print("CAMPUS REACH ",path[k-1]," ",path[k]," walked ",count," ticks, remaining ",player.global_position.distance_to(target))
		check(PASS.nearest(host,player.global_position)==path[k],"walk to "+path[k])

func run():
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--out="):dest=opt.trim_prefix("--out=")
	if not dest.is_empty():
		root.mode=Window.MODE_WINDOWED
		root.size=Vector2i(1280,800)
	else:
		load("res://world/env.gd").save_quality("Basic")
	host=load("res://main.tscn").instantiate()
	host.SAVE="user://green-check.json"
	root.add_child(host)
	current_scene=host
	await frames()
	host.save.free_play=true
	host.save.new_slot=true
	host.save.done=[]
	host.save.flags=[]
	host.save.story_completed=[]
	host.save.quests={}
	host.save.time={"hour":10.5,"season":"spring","day":0}
	host.save.position=[-62.1,24.62,-1253.]
	host.save.calendar_month=4
	await host.begin(false)
	await frames(8)
	host.env.frozen=true
	var ex:Node=root.get_node("Interact").explore
	tour=ex.minigames
	world=host.get_node("World")
	world.tier=world.tier.duplicate()
	world.tier.stream=195.
	var c:Node=host.content
	player=host.me()
	player.select_vehicle("walk")
	player.set_physics_process(false)
	if not dest.is_empty():
		camera=Camera3D.new()
		root.add_child(camera)
	var s:Dictionary=c.st()
	var saved:int=s.bucks
	check(PASS.STOPS.keys()==tour.by_id[PASS.ID].targets,"ticket matches the doors")
	check(tour.route_stop(PASS.ID).get("position",Vector3.INF)==PASS.target(host,PASS.LIBRARY),"directions to library return")
	await walking_map()
	if "--follow" in OS.get_cmdline_user_args():
		await stroll(false)
		await stroll(true)
	await visit(PASS.LIBRARY)
	check(c.use(player) and c.st().bucks==saved+10,"ordinary book return before selecting tour")
	check(not tour.state().progress.has(PASS.ID),"unselected outing stays empty")
	await book(true)
	var total:=saved+10
	for id:String in [PASS.LIBRARY,"sigal_music_museum","upcountry_history_museum","childrens_museum_upstate","greenville_county_museum_of_art",PASS.THEATRE]:
		await visit(id)
		var at:int=tour.state().progress.get(PASS.ID,{}).size()
		check("ticket" in c.npc_prompt(player),id+" prompt")
		if id==PASS.LIBRARY: await shot("book-return")
		if id!=PASS.LIBRARY: total+=c.VISITS[id][0]
		check(c.use(player),id+" stamp")
		var found:Dictionary=tour.state().progress.get(PASS.ID,{})
		check(found.has(id) and found.size()==at+1,id+" progress")
		check(c.st().bucks==total,id+" unchanged daily payout")
		if not dest.is_empty():
			await create_timer(.85).timeout
			await shot(id)
			var pointer=host.lifestyle.guide.waypoint
			check(not pointer.visible or not ex.toast.visible or not ex.toast.get_global_rect().grow(19.).has_point(pointer.position),"marker outside ticket")
		check(not c._green_action(id) and not c.use(player) and tour.state().progress.get(PASS.ID,{}).size()==found.size() and c.st().bucks==total,id+" yields Use to history")
		if at==2:
			check(tour.select("mice_on_main"),"switch")
			check(tour.select(PASS.ID) and tour.state().progress.get(PASS.ID,{}).size()==3,"resume with three stamps")
			await book(false)
		var guide:Dictionary=tour.route_stop(PASS.ID)
		if at<5:check(not guide.is_empty() and guide.get("step",-1)==at+1,"directions advance")
	check(tour.state().completed.has(PASS.ID),"completion stored")
	check(not tour.is_guided(PASS.ID),"stop guiding after last ticket")
	check(ex.journal().frames.count(PASS.FRAME.id)==1,"one permanent gift")
	check(ex.spots.take_suggestion(player.global_position)==PASS.FRAME.id,"use Garden Ticket on first photo")
	check(ex.spots.take_suggestion(player.global_position)=="","respect next camera choice")
	check(ex.photo.frames().any(func(f):return f.id==PASS.FRAME.id),"new frame in camera")
	check(tour.select(PASS.ID) and tour.state().progress.get(PASS.ID,{}).is_empty() and c._can_stamp(PASS.LIBRARY),"the ticket can be walked once more")
	check(ex.journal().frames.count(PASS.FRAME.id)==1 and c.st().bucks==total,"no second prize")
	tour.cancel()
	await visit(PASS.LIBRARY)
	var transit="q_bus_loop"
	c.st().quests[transit]={"step":2,"n":0.}
	check(c._green_action(PASS.LIBRARY) and c.use(player),"Cameron can send you to the library even after the daily visit")
	check(c.st().quests.get(transit,{}).get("step")==3 and c.st().bucks==total,"library advances Cameron without duplicate reward")
	print("CAMPUS DONE ",checks," checks, ",failures," failures")
	if camera:camera.queue_free()
	host.queue_free()
	await frames()
	quit(int(failures>0))
