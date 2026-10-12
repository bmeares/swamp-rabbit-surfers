extends SceneTree
# Autonomous opponents, actual streamed world and real physics; no route teleports.
var host: Node
var failed:=0
var only:=""
var audit_flight:=false
var high:=false
func _initialize(): call_deferred("run")
func check(ok: bool,text: String):
 print("BOT_SOAK ","PASS " if ok else "FAIL ",text)
 if not ok: failed+=1
func audit_routes(party: Node):
 var world: Node=host.get_node("World")
 var canopy=load("res://camera/canopy.gd")
 for course in ["unity","falls","downtown"]:
  party.start_round("jetpack_race",course,{"course_vote":false})
  party.set_physics_process(false)
  var points: Array=party.rings.duplicate()
  var focus: Array=points.map(func(at): return Vector2(at.x,at.z))
  for point in focus: world.terrain.stream(point)
  for i in 30:
   world.stream(focus,2.0); world.update_colliders(points)
   await physics_frame
  var exclude: Array[RID]=[]
  for rider in party._riders().values(): exclude.append(rider.get_rid())
  for i in points.size():
   var point: Vector3=points[i]
   var query:=PhysicsShapeQueryParameters3D.new()
   var sphere:=SphereShape3D.new(); sphere.radius=5.7
   query.shape=sphere; query.collision_mask=1; query.exclude=exclude
   query.transform=Transform3D(Basis(),point)
   var hits: Array=host.get_world_3d().direct_space_state.intersect_shape(query,8)
   var crowns:=false
   for tree in world.trees_near(Vector2(point.x,point.z),canopy.NEAR_R+5.7):
    crowns=crowns or canopy.in_tree(world,tree,point,5.7)
   print("BOT_FLIGHT_AUDIT course=",course," ring=",i+1," point=",point," hits=",hits.map(func(hit): return str(hit.collider.get_path()))," crown=",crowns)
   check(hits.is_empty() and not crowns,"flight ring %s/%d has full ring and rider margin clear of colliders and tree crowns"%[course,i+1])
  party.stop_round(); party.set_physics_process(true)

func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--only="): only=arg.trim_prefix("--only=")
  if arg=="--audit-flight": audit_flight=true
  if arg=="--high": high=true
 load("res://world/env.gd").save_quality("Basic" if DisplayServer.get_name()=="headless" and not high else "High")
 host=load("res://main.tscn").instantiate(); root.add_child(host)
 host._offline()
 if host.menus.title_ui: host.menus.hide_title()
 host.set_free_play(true)
 var party: Node=host.competitive_party()
 check(host.world_ready,"real world loaded")
 if audit_flight: await audit_routes(party)
 for kind in ["race","bumper","shootout","jetpack_race","jetpack_battle","ctf","soccer"]:
  if only!="" and kind not in only.split(","): continue
  var duration: float=90 if kind in ["race","jetpack_race","ctf","soccer"] else 45
  check(party.start_round(kind,"unity",{"participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}],"duration":duration,"course_vote":false,"score_target":3}),kind+" starts six participants")
  if party.state.is_empty(): continue
  var start:=Time.get_ticks_msec()
  var samples:=0; var frame_peak:=0.0; var last:=Time.get_ticks_usec()
  while party.active() and Time.get_ticks_msec()-start<(duration+15)*1000:
   await physics_frame
   var now:=Time.get_ticks_usec(); frame_peak=maxf(frame_peak,(now-last)/1000.0); last=now; samples+=1
  var progress: Array=[]; var hits:=0; var finished:=0; var out:=0; var bonks:=0
  for id in party.state.get("roster",{}):
   var row: Dictionary=party.state.roster[id]
   if not row.get("bot",false): continue
   progress.append({"id":id,"rings":row.ring,"tags":row.points,"hits":row.hits,"out":row.eliminated,"finish":row.finish})
   hits+=int(row.hits); out+=int(row.eliminated); finished+=int(row.finish>=0)
   bonks+=int(party._bots.actors[id].bonks)
  print("BOT_SOAK RESULT kind=",kind," elapsed=",party.state.get("elapsed",0)," frame_peak_ms=",frame_peak," samples=",samples," opponents=",progress," winner=",party.result_headline())
  check(progress.size()==5,kind+" keeps five live opponents")
  if kind in ["race","jetpack_race"]: check(finished>0,"autonomous opponent completes ordered race course")
  elif kind=="bumper": check(out>0 and bonks>0 and float(party.state.elapsed)>1.0,"autonomous bumper opponents exchange real hits before falling")
  elif kind in ["shootout","jetpack_battle"]: check(hits>0,"autonomous opponents land real projectile tags")
  else: check(party.state.get("team_game",{}).get("scores",[0,0]).max()>0,"autonomous team opponents score against the other team")
  party.stop_round()
  for i in 6: await physics_frame
 host.queue_free(); await process_frame
 print("BOT_SOAK DONE failures=",failed); quit(1 if failed else 0)
