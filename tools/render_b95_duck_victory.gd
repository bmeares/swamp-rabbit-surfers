extends SceneTree
# b95 Duck Derby victory split, software renderer, the project's real canvas_items stretch (not disabled):
#   python3 tools/render_b93_cup_ui.py render_b95_duck_victory.gd build/b95/party/duck-victory-1080 --resolution=1920x1080 --display=:197
#   ... -- --size=1280x800 (the project starts maximised; pins a Steam Deck window)  --old=<pre-b95 duck_derby_victory.gd> (before/after pair)
# Stages every duck just above the finish, lets them float home, waits for the real victory and captures it
# (plus a 2x crop of the centre so resampling blur is visible), with the two views' render sizes in render.json.
var host: Node
var party: Node
var game: RefCounted
var output:="/tmp/srs-duck-b95"
var old_script:=""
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
	var image: Image=root.get_texture().get_image();var path:=output.path_join(name+".png")
	image.save_png(path);report.captures.append(path);print("DUCK_VICTORY ",path," ",image.get_size())
	# Centre crop at 2x (nearest) so the views' own pixel density shows.
	var size: Vector2i=image.get_size();var crop:=image.get_region(Rect2i(size.x*3/8,size.y*3/8,size.x/4,size.y/4))
	crop.resize(crop.get_width()*2,crop.get_height()*2,Image.INTERPOLATE_NEAREST);crop.save_png(output.path_join(name+"-crop2x.png"))
func stage(s: float):
	var course: RefCounted=game.course;var index:=0
	for id: String in party.state.roster:
		var rider: Node3D=party._riders().get(id);var body: RefCounted=game._body(rider)
		if body==null:continue
		var lim: Vector2=course.lat_limits(s-index*2.0)
		body.place(course,s-index*2.0,clampf(lerpf(lim.x+.6,lim.y-.6,float(index%3)/2.0),lim.x,lim.y))
		rider.global_position=body.pos
		var row: Dictionary=party.state.roster[id].duck;row.s=body.s;row.lat=body.lat;row.last=[body.pos.x,body.pos.y,body.pos.z];row.pending=false;row.credit=8.0
		index+=1
func run():
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
		if arg.begins_with("--old="):old_script=arg.trim_prefix("--old=")
	if DisplayServer.get_name()=="headless" or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(64);return
	DirAccess.make_dir_recursive_absolute(output)
	load("res://world/env.gd").save_quality("High");load("res://player/feel_prefs.gd").set_first_person(false)
	host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames(4);host.begin_party()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--size="): # the project starts maximised: pin the real window size (canvas_items stretch stays on)
			var wh: PackedStringArray=arg.trim_prefix("--size=").split("x");root.mode=Window.MODE_WINDOWED;root.size=Vector2i(int(wh[0]),int(wh[1]))
	party=host.competitive_party()
	var crew: Array=[{"type":"human","id":"1","name":"Bennett"}]
	for i in 5:crew.append({"type":"bot","difficulty":"normal"})
	print("DUCK_VICTORY launched ",await host.launch_party("duck_derby","falls",{"format":"practice","participants":crew}))
	game=party._game_module();var course: RefCounted=game.course
	party.state.countdown=0.0
	while party.state.phase!="playing":await physics(1)
	party.state.duck.toss_left=.05
	while game.phase()!="race":await physics(1)
	await warm(course.world(course.finish_s,0))
	stage(course.finish_s-5.0)
	while game.phase()=="race":await physics(1)
	var visuals: Node=game._visuals
	while not is_instance_valid(visuals._victory):await frames(1)
	if old_script!="":
		var winner: String=visuals._victory.winner;visuals._victory.free()
		var old: Node=load(old_script).new();old.name="DuckDerbyVictoryOld";visuals.add_child(old);old.setup(game,visuals,winner);visuals._victory=old
	var victory: Node=visuals._victory
	var ports: Array=victory.find_children("*","SubViewport",true,false).map(func(p):return [p.size.x,p.size.y,snappedf(p.scaling_3d_scale,.01)])
	report.variant="old" if old_script!="" else "new";report.winner=victory.winner;report.window=[root.size.x,root.size.y];report.canvas=root.get_visible_rect().size;report.view_sizes=ports
	print("DUCK_VICTORY variant=",report.variant," window=",root.size," canvas=",root.get_visible_rect().size," views=",ports)
	while float(victory.get("_time"))<.9:await frames(1)
	await shot("victory-%s-a" % report.variant)
	while float(victory.get("_time"))<1.7:await frames(1)
	await shot("victory-%s-b" % report.variant)
	FileAccess.open(output.path_join("render-%s.json" % report.variant),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	party.stop_round();await frames(3)
	quit(0)
