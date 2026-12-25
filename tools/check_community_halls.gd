extends SceneTree
## Normal placement, elevation and streaming. No manual fixtures or tile replacement.
const HALLS=preload("res://world/meeting_halls.gd")
const TOWER=preload("res://world/tower_drive.gd")
var bad:=0
var tests:=0

func _initialize(): run.call_deferred()
func check(ok:bool,info:String):
	tests+=1
	if not ok:
		print("HALL FAIL ",info)
		bad+=1

func run():
	var w=load("res://world/world_builder.gd").new()
	w.force_quality="High"
	w.async_boot=true
	w.prepared_boot=true
	w.stream_focus=Vector2(-508.,-1307.)
	root.add_child(w)
	await w.build()
	w._bc_late_step(1e9)
	var expected:=HALLS.sites()
	print("HALLS placed=",w.hall_sites.size()," types ",w.church_types," schools=",w.schools," bells=",w.bells.size())
	check(w.hall_sites.size()==expected.size() and expected.size()>=38,"expected inventory")
	check(w.bells.size()>=w.churches and w.church_types.size()>=3 and w.schools>=5,"bells and variants")
	for fid in expected:
		check(w.hall_sites.has(fid),"footprint "+str(fid))
		var row:Dictionary=expected[fid]
		var center:Vector2=row.at
		var y:float=w.terrain.height(center.x,center.y)
		var footprint:=HALLS.outline(row)
		# Sample the four shell edges as well as the center of the steps.
		var offset:=.0
		for j in 4:
			for i in 12:
				var p:=footprint[j].lerp(footprint[(j+1)%4],float(i)/12.)
				offset=maxf(offset,absf(w.terrain.height(p.x,p.y)-y))
		check(offset<.035,"foundation %d y=%.3f spread=%.3f"%[fid,y,offset])
		var step:Vector2=row.step
		check(absf(y-w.terrain.height(step.x,step.y))<.025,"entry "+str(fid))
		check(not w.in_carriageway(step,.48),"room for step "+str(fid))
		var clear:=true
		for j in 9:
			var p:=step.lerp(row.curb,j/8.)
			if not w.trees_near(p,1.31).is_empty(): clear=false
		check(clear,"tree in walk "+str(fid))
		print("LOT ",fid," ",row.model," ",step," to ",row.curb," grade ",snappedf(y,.01)," delta ",snappedf(w.terrain.height(row.curb.x,row.curb.y)-y,.01))
	for sx in [-2.,0.,2.]:
		for sz in [-3.,0.,3.]:
			var c:=HALLS.PAVILION
			check(absf(w.terrain.height(c.x+sx,c.y+sz)-w.terrain.height(c.x,c.y))<.015,"gazebo grade")
	var terminal=w.find_child("kgmu_terminal_*",true,false)
	check(terminal and terminal.transform.is_equal_approx(TOWER.frame()),"Tower Drive")
	var data=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var goal:=TOWER.world(TOWER.STAND)
	check(absf(w.ground_y(goal)-TOWER.HEIGHT-.098)<.01,"trainer on pavement")
	var links:=TOWER.links()
	check(links.size()==2,"apron exits")
	var graph:=AStar2D.new()
	var ids:={}
	for lane in data.taxiways+links:
		var prev:=-1
		for q in lane:
			var v:=Vector2(q[0],q[1])
			var id:int=ids.get_or_add(v,ids.size())
			if not graph.has_point(id): graph.add_point(id,v)
			if prev!=-1 and prev!=id: graph.connect_points(prev,id)
			prev=id
	var runway:Array=data.runways.filter(func(r):return r.ref=="01/19")[0].pts
	var away:=INF
	for a in range(graph.get_point_count()):
		var pt:=graph.get_point_position(a)
		for j in range(1,runway.size()):
			var p0:=Vector2(runway[j-1][0],runway[j-1][1])
			var p1:=Vector2(runway[j][0],runway[j][1])
			if Geometry2D.get_closest_point_to_segment(pt,p0,p1).distance_to(pt)>4.:continue
			if graph.get_id_path(graph.get_closest_point(goal),a).size()>1: away=minf(away,pt.distance_to(goal))
	check(away<1200.,"connected Tower Ramp to 01/19")
	for lane in data.taxiways:
		for i in range(1,lane.size()):
			var a:=Vector2(lane[i-1][0],lane[i-1][1])
			var b:=Vector2(lane[i][0],lane[i][1])
			var close:=Geometry2D.get_closest_point_to_segment(TOWER.CENTER,a,b)
			check(close.distance_to(TOWER.CENTER)>31.,"terminal separation")
	print("HALLS DONE checks=",tests," failures=",bad)
	quit(int(bad>0))
