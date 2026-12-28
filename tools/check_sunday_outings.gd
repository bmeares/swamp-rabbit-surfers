extends SceneTree
## A fresh slot can borrow a bike anywhere, follow the concert calendar,
## keep the record at home and leave the show without muting story music.
var failures:=0
var checks:=0
var host:Node
const STAGE:=preload("res://world/civic_walks.gd")
const SHOW:="noma_concerts"
const KEY:="noma_concerts/catch_shows"

func _initialize(): run.call_deferred()

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		print("OUTINGS FAIL ",label)

func run():
	host=load("res://main.tscn").instantiate()
	host.SAVE="user://outings-check.json"
	root.add_child(host)
	current_scene=host
	for i in 4: await process_frame
	host.save.free_play=true
	host.save.new_slot=true
	host.save.done=[]
	host.save.story_completed=[]
	host.save.quests={}
	host.save.time={"hour":10.3,"season":"spring","day":0}
	host.save.calendar_month=4
	await host.begin(false)
	for i in 8: await process_frame
	var p:Node3D=host.me()
	if not p:
		check(false, "the Free Play world finished loading")
		quit(1)
		return
	p.set_physics_process(false)
	var w:=host.get_node("World")
	var c:Node=host.content
	check(w.bcycle_docks.size()==14 and w.stats.get("bcycle_no_site",0)==0,"all fourteen stations sited")
	var home:Node=host.get_node("Home")
	# The face of the rack is local -Z. A bike with its front wheel at
	# +0.72 m used to float free of its lock despite looking OK head-on.
	for i in w.bcycle_docks.size():
		var dock:=w.get_node("bcycle_%d"%i) as Node3D
		var bikes:Array=w.bcycle_docks[i][1]
		check(bikes.size()==5,"five locks at %d"%i)
		for slot in bikes.size():
			var wheel:Node3D=bikes[slot].find_child("wheel_front",true,false)
			check(dock.to_local(wheel.global_position).distance_to(Vector3(slot-2.,.34,0.))<.002,
				"station %d lock %d"%[i,slot])
		for x in 16:
			for z in 7:
				var at:=dock.to_global(Vector3(-3.88+.46*x,0.,-.76+.49*z))
				var q:=Vector2(at.x,at.z)
				var lift:float=at.y-w.ground_y(q)
				check(not w._in_river_water(q,.71) and not w._in_pond(q) and lift>0. and lift<.30,
					"dry paving %d at %s over ground by %s"%[i,q,lift])
		var post:=dock.to_global(Vector3(2.706,0.,.02))
		var mark:Array=c.access.bcycle[i]
		check(Vector2(mark[0],mark[1]).distance_to(Vector2(post.x,post.z))<.05,"sign lookup %d"%i)
		p.global_position=post+Vector3.UP*.1
		check(c.near_bcycle(p.global_position)==c.places.bcycle[i].name,"enter station %d"%i)
		c.rent(p)
		check(p.mode=="ebike" and host.save.bcycle_rented and not bikes[0].visible,"borrow from %d"%i)
		p.global_position=w.get_node("bcycle_%d"%((i+1)%14)).global_position
		c.rent(p)
		check(not host.save.bcycle_rented and bikes[0].visible,"return at the next station")
	var sea:Node=get_first_node_in_group("seasonal_events")
	sea.set_process(false)
	var center:=STAGE.noma_point(STAGE.AUDIENCE)
	p.global_position=host.ground(center)
	sea.force_date(2026,4,2,18.6)
	var stage:Node=sea.concert
	check(stage!=null,"stage exists")
	var music:Node=root.get_node("Audio/Music")
	var track:String=stage.SONG
	check(stage.live and stage.playing and music._top().get("id")==track,"trio playing in the square")
	stage.listen(true,p.global_position+Vector3.RIGHT*36.)
	check(stage.playing,"the song keeps playing near the edge")
	stage.listen(true,p.global_position+Vector3.RIGHT*42.)
	check(not stage.playing and music._top().get("id")!=track,"leaving restores the city score")
	stage.listen(true,p.global_position)
	music.play("finale_rise",{"priority":70})
	check(music._top().get("id")=="finale_rise","story music takes precedence")
	music.stop("finale_rise")
	check(music._top().get("id")==track,"show resumes")
	var initial:int=home.record_count()
	sea._activities(SHOW,p,18.,true)
	sea.force_date(2026,4,3,18.6)
	sea._activities(SHOW,p,3.,true)
	check(sea.state().nights.get(KEY,[]).is_empty(),"a partial Thursday is not banked for Friday")
	sea._activities(SHOW,p,17.05,true)
	check(home.record_count()==initial+1 and sea.state().nights.get(KEY,[]).size()==1,"one evening unlocks the record")
	sea._activities(SHOW,p,70.,true)
	check(sea.state().nights.get(KEY,[]).size()==1,"one stamp per date")
	sea.force_date(2026,4,4,18.6)
	sea._activities(SHOW,p,60.,true)
	check(not stage.live and not stage.playing and sea.state().nights.get(KEY,[]).size()==1,"off night")
	for date in [9,10]:
		sea.force_date(2026,4,date,18.6)
		sea._activities(SHOW,p,20.01,true)
	check(sea.is_done(SHOW,"catch_shows") and SHOW in sea.state().badges,"three distinct visits")
	sea.force_date(2026,12,17,18.6)
	check(home.record_count()==initial+1 and music._top().get("id")!=track,"record is kept out of season")
	print("OUTINGS ",checks," checks, ",failures," failures")
	quit(int(failures!=0))
