extends SceneTree
# b93 Duck Derby stills in the real streamed world (software renderer):
#   python3 tools/render_b93_cup_ui.py render_b93_duck_derby.gd build/b93/duck-derby/visual --display=:196
# toss line-up, mid-river pack, the lip of the falls, mid-plunge, the finish banner,
# the diagonal victory split, plus the lobby preview (ui/party_previews/duck_derby.png with --preview).
var host: Node
var party: Node
var game: RefCounted
var output:="/tmp/srs-duck-b93"
var camera: Camera3D
var report: Dictionary={"captures":[],"scope":"Mesa llvmpipe software render; appearance evidence only."}
func _initialize():call_deferred("run")
func frames(count:=3):
	for i in count:await process_frame
func physics(count: int):
	for i in count:await physics_frame
func warm(at: Vector3,seconds:=6.0):
	var world: Node=host.get_node("World");var began:=Time.get_ticks_msec();var xz:=Vector2(at.x,at.z)
	while Time.get_ticks_msec()-began<int(seconds*1000):
		world.terrain.stream(xz);world.stream([xz],2);await frames(2)
		if Time.get_ticks_msec()-began>1200 and world.ring_progress(xz,90,true)>.999:break
func shot(name: String):
	await RenderingServer.frame_post_draw
	var path:=output.path_join(name+".png")
	root.get_texture().get_image().save_png(path);report.captures.append(path);print("DUCK_RENDER ",path)
## [draw calls, primitives, ms per frame] averaged over n rendered frames.
func _draw_sample(n: int) -> Array:
	var draws:=0;var prims:=0;var began:=Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		draws+=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prims+=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	return [draws/n,prims/n,snappedf((Time.get_ticks_usec()-began)/1000.0/n,.1)]
func look(from: Vector3,at: Vector3,fov:=55.0):
	camera.fov=fov;camera.global_position=from;camera.look_at(at,Vector3.UP);camera.make_current()
func stage(s: float,spread:=2.2,lane_lats:=[]):
	var course: RefCounted=game.course;var index:=0
	for id: String in party.state.roster:
		var rider: Node3D=party._riders().get(id)
		var body: RefCounted=game._body(rider)
		if body==null:continue
		var lim: Vector2=course.lat_limits(s-index*spread*.6)
		var lat:=float(lane_lats[index]) if index<lane_lats.size() else lerpf(lim.x+.5,lim.y-.5,float(index%3)/2.0)
		body.place(course,s-index*spread*.6,clampf(lat,lim.x,lim.y))
		rider.global_position=body.pos
		var row: Dictionary=party.state.roster[id].duck;row.s=body.s;row.lat=body.lat;row.last=[body.pos.x,body.pos.y,body.pos.z];row.pending=false;row.credit=8.0
		index+=1
func run():
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
	if DisplayServer.get_name()=="headless" or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(64);return
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
	load("res://world/env.gd").save_quality("High");load("res://player/feel_prefs.gd").set_first_person(false)
	host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames(4);host.begin_party()
	party=host.competitive_party()
	var crew: Array=[{"type":"human","id":"1","name":"Bennett"}]
	for i in 5:crew.append({"type":"bot","difficulty":["hard","normal","easy","normal","hard"][i]})
	var ok: bool=await host.launch_party("duck_derby","falls",{"format":"practice","participants":crew})
	print("DUCK_RENDER launched ",ok)
	game=party._game_module()
	camera=Camera3D.new();camera.far=2000;host.add_child(camera)
	var course: RefCounted=game.course
	if "--couch-only" in OS.get_cmdline_user_args():
		await couch_views(course);party.stop_round();await frames(3);quit(0);return
	# 1. Toss line-up on the RiverPlace bank, meters up, two ducks mid-air.
	await warm(course.world(course.start_s,0))
	while party.state.phase!="playing":await physics(1)
	await physics(80)
	var bank: Vector3=course.bank[2].at;var facing: Vector3=course.bank[2].facing
	var over_water: Vector3=course.world(course.start_s+3.0,-course.bank_side*2.0)+Vector3.UP*3.4
	look(over_water,bank+Vector3.UP*1.0-facing*1.5,62)
	await physics(30);await shot("01-toss-lineup")
	while game.phase()=="toss":await physics(1)
	await physics(50)
	look(course.world(course.start_s-4,0)+Vector3.UP*4.0-course.forward3(course.start_s)*6.0,course.world(course.start_s+3,0),58)
	await physics(10);await shot("02-horn-splashdown")
	# 2. Mid-river pack.
	var mid: float=course.start_s+(course.lip_s-course.start_s)*.45
	await warm(course.world(mid,0));stage(mid,2.4);await physics(40)
	var lead: Vector3=game.course.world(mid+2,0)
	look(lead-course.forward3(mid)*12.0+Vector3.UP*6.5+Vector3(course.right(mid).x,0,course.right(mid).y)*3.0,lead+course.forward3(mid)*2.0,55)
	await physics(4);await shot("03-mid-river-pack")
	for id: String in party.state.roster:
		var r: Node3D=party._riders().get(id);var p: Vector2=course.project_global(Vector2(r.global_position.x,r.global_position.z))
		print("DUCK_RENDER ground ",id," s=",snappedf(p.x,.1)," lat=",snappedf(p.y,.1)," y=",snappedf(r.global_position.y,.01)," surf=",snappedf(course.surface(p.x),.01)," terrain=",snappedf(host.get_node("World").terrain.height(r.global_position.x,r.global_position.z),.01)," ground=",snappedf(host.ground(Vector2(r.global_position.x,r.global_position.z)).y,.01))
	# 3. The lip: three chutes.
	await warm(course.world(course.lip_s,0))
	var lim: Vector2=course.lat_limits(course.lip_s-8)
	stage(course.lip_s-5,1.6,[lim.x+.8,0.0,lim.y-.8,lim.x+1.6,.6,lim.y-1.6]);await physics(25)
	var lip: Vector3=course.world(course.lip_s,0)
	look(lip-course.forward3(course.lip_s)*16.0+Vector3.UP*7.5,lip+course.forward3(course.lip_s)*6.0-Vector3.UP*1.0,58)
	await physics(2);await shot("04-falls-lip-chutes")
	# 4. Mid-plunge: wait for the player's duck to be airborne on the cascade.
	var me: Node3D=host.me()
	for i in 600:
		await physics(1)
		var b: RefCounted=game._body(me)
		if b and b.air and b.s>course.lip_s+6 and b.s<course.base_s-6:break
	var plunge: Vector3=me.global_position
	var s_now: float=course.project_global(Vector2(plunge.x,plunge.z)).x
	# The player's own camera: it has swung to the low downstream falls view by now.
	if me.get("cam") is Camera3D:me.cam.make_current()
	await physics(2);await shot("05-mid-plunge")
	camera.make_current()
	var base: Vector3=course.world(course.base_s,0)
	look(base+course.forward3(course.base_s)*18.0+Vector3.UP*7.0,course.world(course.lip_s+20,0),62)
	await physics(30);await shot("06-falls-from-below")
	# 5. The finish banner.
	await warm(course.world(course.finish_s,0))
	stage(course.finish_s-4,1.4);await physics(30)
	var fin: Vector3=course.world(course.finish_s,0)
	look(fin+course.forward3(course.finish_s)*10.0+Vector3.UP*3.5,fin-course.forward3(course.finish_s)*3.0,58)
	await physics(2);await shot("07-finish-banner")
	# 6. Victory split (real flow: everyone home -> victory).
	var draws_race: Array=await _draw_sample(4)    # the race view before the victory
	while game.phase()=="race":await physics(1)
	await frames(1)
	var draws_early: Array=await _draw_sample(6)   # split fading in: main view + two victory views
	await physics(40)
	var draws_covered: Array=await _draw_sample(6) # fully revealed: covered views stop rendering 3D
	report.victory_cost={"race":draws_race,"fading_in":draws_early,"covered":draws_covered}
	print("DUCK_RENDER victory draws/prims/frame-ms race=",draws_race," fading_in=",draws_early," covered=",draws_covered)
	await frames(2);await shot("08-victory-split")
	await couch_views(course)
	if "--preview" in OS.get_cmdline_user_args():
		var img: Image=Image.load_from_file(output.path_join("03-mid-river-pack.png")).get_region(Rect2i(60,110,1104,690)) # no HUD
		img.resize(640,400,Image.INTERPOLATE_LANCZOS);img.save_png(ProjectSettings.globalize_path("res://ui/party_previews/duck_derby.png"))
	FileAccess.open(output.path_join("render.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	party.stop_round();await frames(3)
	quit(0)

## Two couch seats: the river-following Shared camera, then Split chase cams.
func couch_views(course: RefCounted):
	party.stop_round();await frames(3)
	print("DUCK_RENDER join ",not host.coop.join(71,0).is_empty())
	await frames(3)
	var cards: Array=[]
	for actor in host.local_riders():cards.append({"type":"human","id":party._id(actor)})
	while cards.size()<6:cards.append({"type":"bot","difficulty":"normal"})
	var started:=false
	for attempt in 120:
		started=party.start_round("duck_derby","falls",{"format":"practice","arena_camera":"shared","participants":cards})
		if started:break
		for actor in host.local_riders():
			if attempt==0:
				var ix: Node=root.get_node_or_null("Interact")
				print("DUCK_RENDER seat ",actor.name," parked=",actor.get("parked")," at=",actor.global_position," bank=",course.bank[0].at," swimming=",ix.swim.swimming if ix else null," hold=",actor.get("hold_clip"))
		await physics(5)
	print("DUCK_RENDER couch start ",started," notice=",party.notice," seats=",host.local_riders().size())
	if not started:return
	game=party._game_module()
	party.state.countdown=0.0
	while party.state.phase!="playing":await physics(1)
	party.state.duck.toss_left=.05
	while game.phase()!="race":await physics(1)
	await physics(20)
	var mid: float=course.start_s+(course.lip_s-course.start_s)*.62
	await warm(course.world(mid,0));stage(mid,2.0);await physics(45)
	party.set_camera_view("shared");party._arena_camera.sync();await physics(30)
	await shot("09-couch-shared-river-cam")
	party.set_camera_view("split");party._arena_camera.sync();await physics(40)
	await shot("10-couch-split-chase-cams")
	# Both seats over the falls in Split: each view swings to the cascade.
	var lim: Vector2=course.lat_limits(course.lip_s-4)
	stage(course.lip_s-3.0,1.2,[lim.x+1.0,0.0,lim.y-1.0,-1.0,1.0,0.5])
	for i in 300:
		await physics(1)
		var b: RefCounted=game._body(host.me())
		if b and b.s>course.lip_s+8:break
	await shot("11-couch-split-falls")
