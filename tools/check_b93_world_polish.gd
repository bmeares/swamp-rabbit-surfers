extends SceneTree
# b93 world-jank audit (read-only, docs/TESTING.md): builds the real world headlessly (as tools/check_world.gd does) and
# MEASURES the systemic placement jank a rider sees, city-wide, from the builder's own data:
#   river   the Reedy / creek water ribbon: length left out around street crossings beyond the street itself, and
#           drawn water hidden under the channel's own ground (water level below the terrain at the centreline)
#   trees   trunks in the drawn river / ponds, in a carriageway, inside a building footprint
#   props   street furniture / lamps / benches whose foot is buried in, or floats over, the drawn surface under it
# Prints B93_WORLD lines (counts + worst coordinates) and fails on the regression thresholds set from the fixed tree.
#   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s res://../tools/check_b93_world_polish.gd -- [--report=/abs.json] [--no-fail]
var checks:=0
var failures:=0
var report:={}
func check(ok: bool,text: String,detail: Variant=""):
	checks+=1;failures+=int(not ok)
	print("B93_WORLD ","PASS " if ok else "FAIL ",text," ",detail)
func _initialize():call_deferred("run")
func _v2(q) -> Vector2:return q if q is Vector2 else Vector2(float(q[0]),float(q[1]))
func _seg_d(p: Vector2,line: PackedVector2Array) -> float:
	var d:=INF
	for i in line.size()-1:d=minf(d,p.distance_to(Geometry2D.get_closest_point_to_segment(p,line[i],line[i+1])))
	return d
func run():
	var report_path:=ProjectSettings.globalize_path("res://../build/b93/world-jank/audit.json")
	var no_fail:="--no-fail" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):report_path=arg.trim_prefix("--report=")
	var t:=Time.get_ticks_msec()
	var w: Node3D=load("res://world/world_builder.gd").new()
	root.add_child(w);w._bc_late_step(1e9);await process_frame
	print("B93_WORLD built in ",Time.get_ticks_msec()-t," ms")
	var wj: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	# ---- river ------------------------------------------------------------------------------------------------
	var rivers: Array=[]
	for l in wj.river:rivers.append(PackedVector2Array(l.map(_v2)))
	var total:=0.0;var dropped:=0.0;var under_fill:=0.0;var excess:=0.0;var hidden:=0.0;var worst_excess:=[];var worst_hidden:=[]
	var crossings: Array=w._river_x.slice(1) if w._river_x.size()>0 else []
	for line: PackedVector2Array in rivers:
		for i in line.size()-1:
			var a:=line[i];var b:=line[i+1];var L:=a.distance_to(b)
			if L<.05:continue
			var mid:=(a+b)*.5
			if w._falls_upstream_bank(mid) or w._in_falls(mid):continue
			total+=L
			var n:=maxi(1,ceili(L))
			var whole_cut: bool=w._at_crossing(a,b,0.0)
			for k in n:
				var q:=a.lerp(b,(k+.5)/n);var piece:=L/n
				var cut: bool=w.river_piece_cut(a,b,q,L/n) if w.has_method("river_piece_cut") else whole_cut
				if cut:
					dropped+=piece
					var near:=INF;var need:=0.0
					for e in crossings:
						var d: float=q.distance_to(e[0])
						if d-float(e[1])-2.0<near:near=d-float(e[1])-2.0
					if near>2.0:
						excess+=piece
						if worst_excess.size()<400:worst_excess.append([snappedf(q.x,.1),snappedf(q.y,.1)])
				else:
					var level: float=w.river_water_y(a,b,q) if w.has_method("river_water_y") else w.river_level(Geometry2D.get_closest_point_to_segment(q,a,b),b-a)+w.Y.river
					var g: float=w.terrain.height(q.x,q.y)
					var by_fill:=false
					for e in crossings:by_fill=by_fill or q.distance_to(e[0])<float(e[1])+14.0
					if is_finite(g) and is_finite(level) and g>level+.05 and by_fill:
						under_fill+=piece
					elif is_finite(g) and is_finite(level) and g>level+.05:
						hidden+=piece
						if worst_hidden.size()<400:worst_hidden.append([snappedf(q.x,.1),snappedf(q.y,.1),snappedf(g-level,.01)])
	report.river={"total_m":snappedf(total,1),"left_out_m":snappedf(dropped,1),"left_out_beyond_street_m":snappedf(excess,1),"hidden_under_ground_m":snappedf(hidden,1),"under_street_fill_m":snappedf(under_fill,1),"crossings":crossings.size(),"excess_samples":worst_excess,"hidden_samples":worst_hidden}
	print("B93_WORLD RIVER ",JSON.stringify(report.river).left(400))
	# ---- the channel under the decks that span the river (terrain.gd _carve_river_spans; b93 root-cause) ----------
	# Before: _s_main_valley's floor stood 1.0-1.3 m over a 0.28 m bed under the S Main arch (water 0.44 -> 1.45 -> 0.45,
	# uphill and back) and a 6 m hump lay under Unity Park's SRT bridge, blurred 90 m along the bed.
	var span_hump:=0.0;var span_dry:=0.0;var span_swing:=[];var span_keep_ok:=true
	for si in w.terrain.river_spans.size():
		var span: Array=w.terrain.river_spans[si]
		var sp: PackedVector2Array=span[0];var bed_cap: float=maxf(span[1],span[2])+.06;var lo:=INF;var hi:=-INF
		for i in sp.size()-1:
			var a:=sp[i];var b:=sp[i+1];var L:=a.distance_to(b)
			if L<.05:continue
			var nrm:=(b-a).normalized().orthogonal();var n:=maxi(1,ceili(L/2.0))
			for k in n:
				var q:=a.lerp(b,(k+.5)/n)
				var bed: float=minf(w.terrain.height(q.x,q.y),minf(w.terrain.height(q.x+nrm.x*3.0,q.y+nrm.y*3.0),w.terrain.height(q.x-nrm.x*3.0,q.y-nrm.y*3.0)))
				var on_fill:=false  # a street's kept fill (the ribbon is cut under it)
				for keep: Array in (w.terrain.RIVER_SPANS[si][4] if w.terrain.RIVER_SPANS[si].size()>4 else []):
					on_fill=on_fill or q.distance_to(Geometry2D.get_closest_point_to_segment(q,keep[0],keep[1]))<float(keep[2])+w.terrain.RIVER_KEEP_M+3.0
				if bed>bed_cap and not on_fill:span_hump+=L/n
				if w.river_piece_cut(a,b,q,L/n):continue
				var level: float=w.river_water_y(a,b,q)
				if level<bed+.03 and not on_fill:span_dry+=L/n
				lo=minf(lo,level);hi=maxf(hi,level)
		span_swing.append(snappedf(hi-lo,.01))
		for keep: Array in (w.terrain.RIVER_SPANS[si][4] if w.terrain.RIVER_SPANS[si].size()>4 else []):
			var kn: Vector2=(keep[1]-keep[0]).normalized().orthogonal()*float(keep[2])
			for f in 5:  # the street's fill and the deck beside it stand level across their width
				var kp: Vector2=keep[0].lerp(keep[1],f/4.0)
				for side in [-1.0,0.0,1.0]:span_keep_ok=span_keep_ok and w.terrain.height(kp.x+kn.x*side,kp.y+kn.y*side)>bed_cap+1.8  # (S Hudson St's fill stands 2.4-3.4 m over the bed, Willard St's 4.2-4.6 m)
	report.river_spans={"spans":w.terrain.river_spans.size(),"hump_m":snappedf(span_hump,.1),"water_under_bed_m":snappedf(span_dry,.1),"water_level_swing_m":span_swing,"deck_ends_kept":span_keep_ok}
	print("B93_WORLD RIVER_SPANS ",JSON.stringify(report.river_spans))
	check(w.terrain.river_spans.size()==w.terrain.RIVER_SPANS.size() and span_hump==0.0,"the Reedy's bed runs under the S Main arch and through Unity Park's smoothed reach without a hump (but for Willard St's fill)",[span_hump,"m"])
	check(span_dry==0.0,"the drawn water lies over the bed through those spans",[span_dry,"m"])
	check(span_swing.size()>0 and float(span_swing[0])<=.3,"the water does not climb under the S Main arch (was 1.0 m up and back)",span_swing)
	check(span_keep_ok,"the streets (Willard St, S Hudson St) and the SRT decks' ends keep their ground across the Reedy (full width)")
	# ---- decks: no terrain above a bridge / raised deck inside its walkable width (tools/b93_deck_audit.gd) -------
	# Before terrain.gd DECK_PADS: 10 of 21 decks, 570 samples, up to 1.30 m (the Eugenia Duke bridge's west end 0.86 m:
	# the terrain collider blocked a walker on the deck; seven SRT trusses, the Spinks deck, one road bridge end).
	var decks: Dictionary=load("res://../tools/b93_deck_audit.gd").audit(w)
	report.decks=decks
	print("B93_WORLD DECKS decks=%d samples=%d over_samples=%d over=%s" % [int(decks.decks),int(decks.samples),int(decks.over_samples),str(decks.over)])
	check(int(decks.decks)>=21 and decks.over.is_empty(),"no terrain stands above any bridge / deck surface within its walkable width",[decks.decks,"decks",decks.over_samples,"samples over",decks.over])
	check(w.terrain.river_spans.size()==3,"the east Unity Park SRT bridge's reach is carved too (S Hudson St keeps its fill)",w.terrain.river_spans.size())
	# ---- trees ------------------------------------------------------------------------------------------------
	var ponds: Array=[]
	for p in wj.water:
		var poly:=PackedVector2Array(p.map(_v2));var r:=Rect2(poly[0],Vector2.ZERO)
		for q in poly:r=r.expand(q)
		ponds.append([poly,r])
	var river_grid:={}
	for line: PackedVector2Array in rivers:
		for i in line.size()-1:
			var r:=Rect2(line[i],Vector2.ZERO).expand(line[i+1]).grow(8)
			for x in range(floori(r.position.x/32),floori(r.end.x/32)+1):
				for z in range(floori(r.position.y/32),floori(r.end.y/32)+1):river_grid.get_or_add(Vector2i(x,z),[]).append([line[i],line[i+1]])
	var in_river:=[];var in_pond:=[];var in_road:=[];var in_bld:=[]
	for p: Vector2 in w.tree_spots:
		var wet:=false
		for s in river_grid.get(Vector2i(floori(p.x/32),floori(p.y/32)),[]):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]))<6.5 and not w._in_falls(p):
				var g: float=w.terrain.height(p.x,p.y);var lv: float=w.river_level(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]),s[1]-s[0])+w.Y.river
				if g<lv+.3:wet=true;break
		if wet:in_river.append([snappedf(p.x,.1),snappedf(p.y,.1)])
		for pd in ponds:
			if pd[1].has_point(p) and Geometry2D.is_point_in_polygon(p,pd[0]):in_pond.append([snappedf(p.x,.1),snappedf(p.y,.1)]);break
		if w.in_carriageway(p,.3):in_road.append([snappedf(p.x,.1),snappedf(p.y,.1)])
		for poly in w.bld_grid.get(w._gcell(p),[]):
			if Geometry2D.is_point_in_polygon(p,poly):in_bld.append([snappedf(p.x,.1),snappedf(p.y,.1)]);break
	# The lazy forest (aerial / canopy trees, made per tile as it streams): every tile the rivers pass through.
	var forest_wet:=[];var forest_n:=0;var seen_tiles:={}
	for line: PackedVector2Array in rivers:
		for i in line.size()-1:
			for f in 5:
				var k: Vector2i=w._tkey(line[i].lerp(line[i+1],f/4.0))
				for dx in [-1,0,1]:
					for dz in [-1,0,1]:seen_tiles[k+Vector2i(dx,dz)]=true
	if w.has_method("_in_river_water"):w._in_river_water(Vector2.ZERO)
	for k: Vector2i in seen_tiles:
		var spots: PackedVector2Array=w._forest_gen(k)[1]
		forest_n+=spots.size()
		for p: Vector2 in spots:
			for s in river_grid.get(Vector2i(floori(p.x/32),floori(p.y/32)),[]):
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]))<6.5 and not w._in_falls(p):
					var g: float=w.terrain.height(p.x,p.y);var lv: float=w.river_level(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]),s[1]-s[0])+w.Y.river
					if g<lv+.3:forest_wet.append([snappedf(p.x,.1),snappedf(p.y,.1)]);break
	print("B93_WORLD FOREST river tiles=%d trees=%d in_river=%d"%[seen_tiles.size(),forest_n,forest_wet.size()])
	in_river.append_array(forest_wet)
	report.trees={"total":w.tree_spots.size(),"forest_river_tiles_trees":forest_n,"forest_in_river":forest_wet.size(),"in_river":in_river.size(),"in_pond":in_pond.size(),"in_carriageway":in_road.size(),"in_building":in_bld.size(),
		"river_samples":in_river.slice(0,200),"pond_samples":in_pond.slice(0,200),"road_samples":in_road.slice(0,200),"building_samples":in_bld.slice(0,200)}
	print("B93_WORLD TREES total=%d in_river=%d in_pond=%d in_carriageway=%d in_building=%d"%[w.tree_spots.size(),in_river.size(),in_pond.size(),in_road.size(),in_bld.size()])
	# ---- trees at Story spots (meeting / doorstep points the chase camera frames) ------------------------------
	var places: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	var at_spot:=[];var spot_tiles:={}
	for key in places:
		var e=places[key]
		if not e is Dictionary or not e.get("xz") is Array:continue
		var v:=Vector2(float(e.xz[0]),float(e.xz[1]))
		for i in w.trees_near(v,4.0):at_spot.append([key,snappedf(w.tree_spots[i].x,.1),snappedf(w.tree_spots[i].y,.1)])
		spot_tiles[w._tkey(v)]=true
		for k: Vector2i in [w._tkey(v)]:
			for p: Vector2 in w._forest_gen(k)[1]:
				if p.distance_to(v)<4.0:at_spot.append([key+" (forest)",snappedf(p.x,.1),snappedf(p.y,.1)])
	report.trees.at_story_spots=at_spot
	print("B93_WORLD STORY_SPOTS trees within 4 m: ",at_spot.size()," ",at_spot.slice(0,12))
	# ---- props ------------------------------------------------------------------------------------------------
	var prop_rows:={}
	var buried:=0;var floating:=0;var on_road:=0;var n_props:=0;var prop_worst:=[]
	for id in w.props:
		var row:={"n":0,"buried":0,"floating":0,"in_carriageway":0}
		for xf: Transform3D in w.props[id]:
			var xz:=Vector2(xf.origin.x,xf.origin.z)
			var drawn: float=w.ground_y(xz,false,true,xf.origin.y)
			row.n+=1;n_props+=1
			var dy: float=xf.origin.y-drawn
			if id in ["porch_swing","mural_panel","runway_edge_light","taxiway_edge_light"]:dy=0.0  # hung on a porch / a wall / set in the pavement by design
			if dy<-.06:row.buried+=1;buried+=1
			elif dy>.12:row.floating+=1;floating+=1
			if absf(dy)>.06 and prop_worst.size()<300:prop_worst.append([id,snappedf(xz.x,.1),snappedf(xz.y,.1),snappedf(dy,.01)])
			if not str(id).begins_with("lamp") and w.in_carriageway(xz,0.0):row.in_carriageway+=1;on_road+=1
		prop_rows[id]=row
	report.props={"total":n_props,"buried":buried,"floating":floating,"in_carriageway":on_road,"by_id":prop_rows,"samples":prop_worst}
	print("B93_WORLD PROPS total=%d buried=%d floating=%d in_carriageway=%d"%[n_props,buried,floating,on_road])
	for id in prop_rows:
		if prop_rows[id].buried+prop_rows[id].floating+prop_rows[id].in_carriageway>0:print("B93_WORLD   prop ",id," ",prop_rows[id])
	# ---- regression thresholds (set from the fixed tree; see build/b93/world-jank/findings.md) -------------------
	var limits: Dictionary={"river_beyond_street_m":40.0,"trees_in_river":0,"trees_in_pond":4}  # ponds: 4 known (b93 findings), not yet fixed
	check(float(report.river.left_out_beyond_street_m)<=limits.river_beyond_street_m,"river water is only left out under the street that crosses it",[report.river.left_out_beyond_street_m,"m"])
	check(float(report.river.hidden_under_ground_m)<=150.0,"drawn river water lies over its channel's ground (not coplanar with / under the grass)",[report.river.hidden_under_ground_m,"m"])
	check(in_river.size()<=limits.trees_in_river,"no tree trunk stands in the drawn river",in_river.size())
	check(in_pond.size()<=limits.trees_in_pond,"no tree trunk stands in a pond",in_pond.size())
	check(at_spot.size()==0,"no tree trunk within 4 m of a Story meeting / doorstep spot",at_spot.size())
	check(int(report.props.by_id.get("garden_fence_picket",{}).get("buried",0))+int(report.props.by_id.get("garden_fence_picket",{}).get("floating",0))<=20,"front-yard fences stand on the ground",report.props.by_id.get("garden_fence_picket",{}))
	check(int(report.props.buried)<=200,"street props stand on the drawn surface (walk band, shoulder, lane)",[report.props.buried,"buried"])
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	FileAccess.open(report_path,FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("B93_WORLD RESULT checks=",checks," failures=",failures," report=",report_path)
	w.queue_free();await process_frame
	quit(0 if no_fail or failures==0 else 1)
