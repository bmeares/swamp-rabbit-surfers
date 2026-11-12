extends "res://../tools/check_party.gd"
# ARCHIVED b93: starts ctf with the removed team_picnic playlist semantics; see check_b93_round_flow, check_greenville_cup
func _initialize(): call_deferred("release_run")
func release_run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var feel=load("res://player/feel_prefs.gd")
 ok(feel.turn_sensitivity()==0.6 and feel.camera_sensitivity()==0.5,"fresh controls have calmer defaults")
 feel.set_turn_sensitivity(0.85); feel.reload()
 ok(feel.turn_sensitivity()==0.85,"left stick slider survives settings reload")
 var photo=load("res://ui/photo_mode.gd")
 ok(is_equal_approx(photo.fov_for(photo.MM_MIN),65.0),"wide lens matches gameplay")
 var terrain=load("res://world/terrain.gd").new()
 var polygons: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json")).water
 for lake in JSON.parse_string(FileAccess.get_file_as_string("res://interact/lakes.json")).lakes: polygons.append(lake.pts)
 var count:=0
 var exposed:=0
 var worst:=-INF
 for raw in polygons:
  var pts:=PackedVector2Array()
  for q in raw: pts.append(Vector2(q[0],q[1]))
  var bounds:=Rect2(pts[0],Vector2.ZERO)
  for q in pts: bounds=bounds.expand(q)
  var surface: float=terrain.lake_level(pts)
  var local_exposed:=0
  var example:=Vector2.ZERO
  for z in range(ceili(bounds.position.y),floori(bounds.end.y),4):
   for x in range(ceili(bounds.position.x),floori(bounds.end.x),4):
    var at:=Vector2(x,z)
    # The OSM catalog extends outside the playable DEM. Its clamped far backdrop is not lake terrain.
    if x<terrain.origin.x+6 or z<terrain.origin.y+6 or x>terrain.origin.x+(terrain.img.get_width()-1)*terrain.px-6 or z>terrain.origin.y+(terrain.img.get_height()-1)*terrain.px-6: continue
    if not Geometry2D.is_point_in_polygon(at,pts): continue
    var edge:=INF
    for i in pts.size(): edge=minf(edge,at.distance_to(Geometry2D.get_closest_point_to_segment(at,pts[i],pts[(i+1)%pts.size()])))
    if edge<6: continue
    count+=1
    var protrusion: float=terrain.height(x,z)-surface
    worst=maxf(worst,protrusion)
    if protrusion>0: exposed+=1; local_exposed+=1; example=at
  if local_exposed: print("EXPOSED ",pts[0]," surface ",surface," bad ",local_exposed," example ",example)
 ok(count>100 and exposed==0,"lake interiors stay below water: %d samples, %d exposed, highest %.2f" % [count,exposed,worst])
 terrain.free()
 var w:=World.new(); root.add_child(w)
 for i in 2:
  var r:=Rider.new(); r.name=str(i+1); w.players.add_child(r)
 var party: Node=PARTY.new(); party.main=w; w.add_child(party); party.set_physics_process(false)
 var playlist=load("res://party/playlist.gd")
 var cards: Array=[{"type":"human","id":"1"},{"type":"human","id":"2"},{"type":"bot"},{"type":"bot"}]
 ok(party.start_round("ctf","unity",{"playlist":playlist.team_picnic(),"crew_team":true,"participants":cards,"course_vote":false,"duration":90}),"cooperative cup starts")
 party._prepare()
 var spawn_points: Dictionary={}
 for id in party.state.roster: spawn_points[party._riders()[id].global_position]=true
 ok(spawn_points.size()==4,"cooperative teammates and CPUs all spawn in distinct places")
 for id in party.state.roster:
  ok(party._game_module().team_of(id)==(1 if party.state.roster[id].get("bot",false) else 0),"humans share a team against CPUs: "+id)
 for i in 3:
  party.state.phase="playing"; party._finish()
  if i<2: ok(party.advance_stage(),"team cup advances stage")
 ok(party.state.cup_complete and party.state.stage_number==3,"team cup ends after three rounds")
 party.stop_round(); w.free()
 print("B77_RELEASE checks complete, failures=",fails)
 quit(1 if fails else 0)
