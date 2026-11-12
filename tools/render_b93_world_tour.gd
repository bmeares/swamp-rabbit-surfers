extends SceneTree
# b93 world-jank tour: the real Story world (main.tscn, streamed city) seen the way a player sees it, from a
# rider chase camera and a low aerial at every Story mission place, signature place, Party venue and every
# ~250 m of the Swamp Rabbit Trail (--set=trail), plus dusk/night/winter looks at a few signature places.
#   python3 tools/render_b93_cup_ui.py tools/render_b93_world_tour.gd build/b93/world-jank/before --display=:237 -- --set=places
#   sets: places (default), trail, night, all;  --only=<substring>  --quality=High|Low  --step=250
# Writes PNGs plus tour.json (name, focus, ground, timings). Software renderer: placement evidence, not performance.
var host: Node
var world: Node
var rider: Node3D
var out:="/tmp/srs-b93-tour"
var report: Array=[]
var only:=""
func _initialize():call_deferred("run")
func frames(n:=3):
	for i in n:await process_frame
func until(test: Callable,seconds:=20.0) -> bool:
	var deadline:=Time.get_ticks_msec()+int(seconds*1000)
	while not test.call() and Time.get_ticks_msec()<deadline:await process_frame
	return test.call()
func gy(xz: Vector2) -> float:
	var p: Vector3=host.ground(xz)
	return p.y if is_finite(p.y) else 0.0
# b93 root-cause: travel the way a player does, then wait on the game's own readiness. The first driver wrote the rider's
# position itself and photographed after a 30 s cap: under llvmpipe 60 of 62 places hit the cap with the rider's own tile
# still half built (no river mesh yet), and from the Paris Mountain summit on the rider (the world's streaming focus)
# was no longer where the camera was, so Terrain3D had no region under the camera (KGMU, the Zoo, Cleveland Park...).
# main.teleport releases whatever holds the rider (glide, rides, panels), streams terrain + tiles round the landing
# and holds its cover until the landing ring is built; the driver then waits for the whole pictured ring
# (world.ring_progress == 1: every tile finished, none in progress), with no early release. `ready` is recorded.
var not_ready: Array=[]
var last_ready:=true
func stream(xz: Vector2,radius:=60.0):
	var began:=Time.get_ticks_msec()
	host.teleport(Vector3(xz.x,0,xz.y))
	await frames(2)
	await until(func():return not host.travel_pending,60)
	if host.menus and is_instance_valid(host.menus._travel_cover):host.menus._travel_cover.hide()
	var ready:=false
	var play_budget: float=world.STREAM_BUDGET_MS
	while Time.get_ticks_msec()-began<420000:
		# llvmpipe draws 2-4 frames a second and the game builds tiles for pump_budget_ms (2 ms in play) per FRAME: minutes a
		# tile. The driver gives the pump the loading screen's kind of budget while it waits (restored below).
		world.pump_budget_ms=500.0
		world.terrain.stream(xz);world.stream([xz]);await frames(2)
		var here: Vector3=rider.global_position
		# Tiles are the gate (as main.teleport's landing / nearby rings); optional landmark visuals get a bounded extra wait below.
		if Vector2(here.x,here.z).distance_to(xz)<3.0 and world.ring_progress(xz,radius,false)>=.999 and world._cm_jobs.is_empty():ready=true;break
	var extra:=Time.get_ticks_msec()
	while ready and Time.get_ticks_msec()-extra<20000 and not (world.ring_progress(xz,radius,true)>=.999 and world._dt_fill_q.is_empty()):
		world.pump_budget_ms=500.0;world.stream([xz]);await frames(2)
	world.pump_budget_ms=play_budget
	world._dt_stream([xz],true)
	world.update_colliders([Vector3(xz.x,0,xz.y)])
	for i in 4:await physics_frame
	if host.content and host.content.has_method("_settle_npcs"):host.content._settle_npcs()
	await frames(4)
	last_ready=ready
	return Time.get_ticks_msec()-began
func shoot(name: String,eye: Vector3,target: Vector3,fov:=60.0):
	var cam:=Camera3D.new();host.add_child(cam);cam.fov=fov;cam.far=4000;cam.global_position=eye
	if eye.distance_to(target)>.01:cam.look_at(target,Vector3.UP if absf((target-eye).normalized().y)<.98 else Vector3.FORWARD)
	cam.make_current();root.canvas_cull_mask=0
	for n in host.find_children("*","CanvasLayer",true,false):n.visible=false
	await frames(4);await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name+".png"));cam.queue_free()
# A place: rider standing at xz facing `heading` (radians, 0 = -Z); chase cam behind/above; aerial from 45 m.
func place(name: String,xz: Vector2,heading:=0.0,aerial:=true,radius:=80.0):
	if only!="" and not name.contains(only):return
	var ms: int=await stream(xz,radius)
	var y:=gy(xz);var fwd:=Vector3(-sin(heading),0,-cos(heading))
	rider.global_position=Vector3(xz.x,y,xz.y);rider.rotation=Vector3(0,heading,0)
	var at:=rider.global_position
	await shoot(name+"-chase",at-fwd*5.5+Vector3.UP*2.3,at+fwd*18+Vector3.UP*1.2)
	if aerial:await shoot(name+"-aerial",at-fwd*38+Vector3.UP*30+fwd.cross(Vector3.UP)*12,at)
	var row:={"name":name,"xz":[xz.x,xz.y],"ground":y,"stream_ms":ms,"ready":last_ready}
	if not last_ready:not_ready.append(name);print("TOUR NOT_READY ",name," ring=",world.ring_progress(xz,radius,true))
	var T=world.terrain
	if T.t3d:  # b93 root-cause: the terrain's own state at the photographed spot
		var loc:=Vector2i((xz/T._reg_m).floor());var focus: Array=host.get_tree().get_nodes_in_group("collide_focus")
		row.terrain={"region":[loc.x,loc.y],"region_live":T._is_on(loc),"t3d_y":snappedf(float(T.t3d.data.get_height(Vector3(xz.x,0,xz.y))),.01),"model_y":snappedf(T.height(xz.x,xz.y),.01),
			"stream_at":[snappedf(T._stream_at.x,.1),snappedf(T._stream_at.y,.1)],"proxy_cam":[snappedf(T.cam.global_position.x,.1),snappedf(T.cam.global_position.z,.1)],
			"focus":focus.map(func(n): return [str(n.name),snappedf(n.global_position.x,.1),snappedf(n.global_position.z,.1)]),"t3d_visible":T.t3d.is_visible_in_tree(),
			"ring":snappedf(world.ring_progress(xz,80.0,true),.001),"tile_in_progress":str(world._cur.get("k","-"))}
		print("TOUR_TERRAIN ",JSON.stringify(row.terrain))
	report.append(row)
	print("TOUR ",name," y=",snappedf(y,.01)," stream_ms=",ms)
func places_list() -> Array:
	var S: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	var L: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	var lm:={}
	for x: Dictionary in L:lm[x.id]=Vector2(float(x.x),float(x.z))
	var sp:=func(k: String) -> Vector2:return Vector2(float(S[k].xz[0]),float(S[k].xz[1]))
	return [
		["story-mikes-pizza",sp.call("mikes_pizza"),PI],["story-pizza-mchan",sp.call("pizza_5"),0.0],["story-pizza-earle",sp.call("pizza_earle"),0.0],
		["story-td-stage",sp.call("festival_stage"),PI*.5],["story-city-hall",sp.call("shannon_city_hall"),0.0],["story-one-city-plaza",sp.call("tina_one_city_plaza"),0.0],
		["story-bike-valet",sp.call("bike_valet"),PI*.5],["story-unity-board",sp.call("ty_trail_hub"),PI*.75],["story-trail-wayfinding",sp.call("ty_trail_wayfinding"),0.0],
		["story-tower-view",sp.call("calin_trail_connection"),PI],["story-south-hudson",sp.call("srt_hudson_crossing"),PI*.7],["story-academy-crossing",sp.call("srt_academy_crossing"),PI*.7],
		["story-falls-trailhead",sp.call("srt_falls_trailhead"),PI],["story-tina-alta-vista",sp.call("daycare_mchan"),0.0],["story-conference",sp.call("conference_plan"),PI*.5],
		["story-reedy-rides",sp.call("reedy_rides"),0.0],["story-cafe",sp.call("world_cafe_pickup"),0.0],["story-court-square",sp.call("cameron_court_square"),0.0],
		["story-library",sp.call("shanna_library"),0.0],["story-rtg-mcdaniel",sp.call("rtg_play_space"),0.0],
		["sig-liberty-bridge",lm.liberty_bridge+Vector2(-30,-12),PI*.55],["sig-falls-cascade",sp.call("tour_falls"),-PI*.5],["sig-riverplace",Vector2(-10,-60),PI*.5],
		["sig-main-street",lm.main_street,0.0],["sig-main-north",Vector2(160,-800),PI],["sig-fluor-field",lm.fluor_field,-PI*.5],["sig-unity-welcome",sp.call("world_unity_welcome"),PI*.25],
		["sig-honor-tower",lm.unity_park_observation_tower+Vector2(15,15),PI*.25],["sig-auro-bridge",lm.unity_park_bridge+Vector2(0,20),0.0],["sig-spinks-bridge",lm.unity_park_bridge_west+Vector2(10,10),PI*.25],
		["sig-splash-pad",lm.unity_park_splash_pad+Vector2(0,15),0.0],["sig-mayberry",sp.call("mayberry_field"),0.0],["sig-pkl",sp.call("pkl_park"),0.0],["sig-southernside",sp.call("southernside"),0.0],
		["sig-peace-center",lm.peace_center+Vector2(20,20),PI*.25],["sig-hyatt",lm.hyatt_regency+Vector2(0,40),0.0],["sig-sirrine",lm.sirrine_stadium+Vector2(0,60),0.0],
		["sig-furman-lake",sp.call("world_furman_tower_view"),0.0],["sig-paris-summit",lm.paris_mountain_fire_tower_ruin+Vector2(10,10),0.0],["sig-kgmu",lm.kgmu_downtown_airport,0.0],
		["sig-springer-tunnel",sp.call("springer_west_mouth"),-PI*.5],["sig-travelers-rest",lm.travelers_rest_main_st,0.0],["sig-trailblazer",lm.trailblazer_park,0.0],
		["sig-swamp-rabbit-cafe",lm.swamp_rabbit_cafe+Vector2(15,15),0.0],["sig-hampton-station",lm.hampton_station+Vector2(20,20),0.0],["sig-cultural-corridor",lm.cultural_corridor,0.0],
		["sig-zoo-gate",lm.greenville_zoo_gate+Vector2(0,20),0.0],["sig-cleveland-park",sp.call("world_cleveland_meadow"),0.0],
		["river-main-arch",Vector2(120,-30),PI*.6],["river-s-main-arch",Vector2(-18,-44),0.15],["river-riverplace",Vector2(-30,-20),PI*.1],["river-unity-crossing",Vector2(-1395,-1000),PI*.75],["river-above-falls",Vector2(60,40),PI*.6],["river-unity-bank",sp.call("world_unity_river_view"),PI*.25],["river-west-bank",sp.call("world_unity_westbank"),0.0],
		["hood-mchan",sp.call("pizza_4"),PI*.5],["hood-earle",sp.call("pizza_earle")+Vector2(80,0),PI*.5],["hood-overbrook",sp.call("pizza_overbrook"),0.0],["hood-west-greenville",sp.call("daycare_west_greenville"),0.0],
		["road-augusta-split",Vector2(-280,330),0.0],["road-church-st",Vector2(60,780),0.0],["road-academy",Vector2(-331,-300),PI*.5],
		# b93 root-cause: deck ends the terrain stood over (standing on the approach, looking along the deck); --only=bridge-
		["bridge-eugenia-west",Vector2(-82.3,-105.1),-1.905],["bridge-srt-3",Vector2(1691.3,882.2),2.668],["bridge-srt-7",Vector2(-2007.1,-3063.4),-2.777],["bridge-unity-east",Vector2(-845.7,-471.5),-0.507],
	]
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
		if arg.begins_with("--only="):only=arg.trim_prefix("--only=")
	var tour_set:="places";var step:=250.0;var quality:="High"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--set="):tour_set=arg.trim_prefix("--set=")
		if arg.begins_with("--step="):step=float(arg.trim_prefix("--step="))
		if arg.begins_with("--quality="):quality=arg.trim_prefix("--quality=")
	if DisplayServer.get_name()=="headless":quit(77);return
	DirAccess.make_dir_recursive_absolute(out)
	load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://world/env.gd").save_quality(quality)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size)
	host=load("res://main.tscn").instantiate();host.SAVE="user://b93-tour.json";root.add_child(host);await frames(2)
	host.save.free_play=true;host.save.new_slot=false;host.save.done=["q_mike_pizza"];host.save.story_completed=["q_mike_pizza"];host.save.owned=["bike"]
	await host.begin(false)
	if not await until(func():return host.world_ready and host.me()!=null and host.content!=null,180):print("TOUR FAIL boot");quit(1);return
	if host.menus.title_ui:host.menus.hide_title()
	host.env.set_hour(13);host.env.frozen=true;host.lifestyle.director.set_process(false)
	world=host.get_node("World")
	rider=host.me();rider.set_physics_process(false)
	for n in host.find_children("*","CanvasLayer",true,false):n.visible=false
	if tour_set in ["places","all"]:
		var from:=0;var count:=1000  # --from=N --count=M: a slice (a long software-rendered session loses terrain regions after ~40 places)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--from="):from=int(arg.trim_prefix("--from="))
			if arg.begins_with("--count="):count=int(arg.trim_prefix("--count="))
		for p: Array in places_list().slice(from,from+count):await place(p[0],p[1],p[2])
	if tour_set in ["night","all"]:
		for look: Array in [["dusk",19.6,"fall"],["night",22.5,"fall"],["winter",13.0,"winter"],["spring",13.0,"spring"]]:
			host.env.set_season(look[2]);host.env.set_hour(look[1]);await frames(6)
			for p: Array in places_list():
				if p[0] in ["sig-liberty-bridge","sig-main-street","sig-unity-welcome","story-td-stage","sig-fluor-field","story-mikes-pizza","hood-mchan"]:
					await place(look[0]+"-"+p[0],p[1],p[2],look[0]!="spring")
		host.env.set_season("fall");host.env.set_hour(13)
	if tour_set in ["trail","all"]:
		var w: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
		var index:=0
		for li in w.srt:
			var line: Array=w.trail[int(li)];var carry:=step*.5
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1]);var seg:=a.distance_to(b);var t:=carry
				while t<seg:
					var at:=a.lerp(b,t/seg);var d:=(b-a).normalized()
					await place("trail-%03d"%index,at,atan2(-d.x,-d.y),index%4==0,45.0);index+=1;t+=step
				carry=t-seg
	FileAccess.open(out.path_join("tour.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("TOUR_DONE shots=",report.size()," not_ready=",not_ready)
	host.free();await frames()
	quit(0 if not_ready.is_empty() else 1)
