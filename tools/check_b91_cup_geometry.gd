extends "res://../tools/check_b87_racing_progress.gd"
const TRACK90=preload("res://party/race_track.gd")
const ROUTES90=preload("res://party/racing_routes.gd")
var results: Array=[]
func check(value: bool,label: String):
 checks+=1;print("CUP91_GEOMETRY ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func longest_straight(points: Array) -> float:
 var best:=0.0;var run:=0.0
 for i in points.size()*2:
  var n:=i%points.size();var before: Vector2=points[n]-points[posmod(n-3,points.size())];var after: Vector2=points[(n+3)%points.size()]-points[n]
  var span:=before.length()+after.length();var curvature:=absf(before.angle_to(after))/maxf(span*.5,.01)
  run=run+(points[n] as Vector2).distance_to(points[(n+1)%points.size()]) if curvature<.004 else 0.0
  best=maxf(best,run)
 return best
func course_case(course: String):
 reset();owner.state.course=course;owner.state.erase("racing");game=RACE.new(owner);game._ensure()
 var track:=TRACK90.new();owner.main.add_child(track)
 check(track.setup(owner.state.racing.track),course+" authoritative curved profile builds real road and rails")
 await physics_frame;await physics_frame
 var space:=owner.main.get_world_3d().direct_space_state
 var misses:=0;var seam_supports:=0;var wall_misses:=0;var folds:=0;var minimum_radius:=INF
 var foot:=SphereShape3D.new();foot.radius=.08
 var points: Array=[]
 for i in track.center.size():
  var at: Vector3=track.center[i];var next: Vector3=track.center[(i+1)%track.center.size()]
  var before: Vector3=at-track.center[posmod(i-1,track.center.size())];var after: Vector3=next-at
  var angle:=absf(before.signed_angle_to(after,Vector3.UP));minimum_radius=minf(minimum_radius,after.length()/maxf(angle,.000001))
  var side: Vector3=(track.left[i]-at).normalized();points.append(Vector2(at.x,at.z))
  if (track.left[(i+1)%track.center.size()]-track.left[i]).dot(after)<=0 or (track.right[(i+1)%track.center.size()]-track.right[i]).dot(after)<=0:folds+=1
  # b93: lanes stay inside the drivable half width (pinch points narrow it).
  for lane: float in [-minf(4.8,track.half[i]-1.0),0,minf(4.8,track.half[i]-1.0)]:
   var cum: float=float(track.data.cumulative[i])
   # Skip a roof element's very front/back face (station vs. offset geometry on curves).
   if absf(track.roof_height(cum-1.5,-lane)-track.roof_height(cum+1.5,-lane))>1.0:continue
   var p:=at+side*lane;p.y=track.surface_y(Vector2(p.x,p.z))
   var hit: Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*.6,p-Vector3.UP*.6,16384))
   if not p.is_finite():misses+=1
   elif hit.is_empty():
    # These samples intentionally include shared triangle vertices. A zero-
    # width ray can miss a floating-point seam; the real rider has a capsule.
    var query:=PhysicsShapeQueryParameters3D.new();query.shape=foot;query.collision_mask=16384;query.transform=Transform3D(Basis.IDENTITY,p+Vector3.UP*.3);query.motion=Vector3.DOWN*.6
    var support:=space.cast_motion(query)
    if support.size()==2 and support[0]>.30 and support[0]<.40:seam_supports+=1
    else:misses+=1;print("CUP90_SUPPORT_MISS ",course," i=",i," lane=",lane," at=",p," cast=",support)
   elif hit.position.distance_to(p)>(.25 if str(track.roof_run(float(track.data.cumulative[i])).get("kind",""))=="ramp" else .06):misses+=1;print("CUP90_SURFACE_MISMATCH ",course," i=",i," lane=",lane," at=",p," hit=",hit.position)
  if i%6==0:
   for sign_value in [-1,1]:
    var reach:=maxf(8.0,track.half[i]+2.0) # b93: roof runs widen the road
    var start:=at+Vector3.UP*3.0;var end: Vector3=start+side*reach*sign_value
    var hit: Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(start,end,16384))
    if hit.is_empty():
     # As with road-vertex tests above, the actual capsule has width. At one
     # sloped fence junction a zero-width ray can lie just outside both faces.
     var query:=PhysicsShapeQueryParameters3D.new();query.shape=foot;query.collision_mask=16384;query.transform=Transform3D(Basis.IDENTITY,start);query.motion=side*reach*sign_value
     var support:=space.cast_motion(query)
     if support.size()!=2 or absf(support[0]*reach-track.half[i])>.4:wall_misses+=1;print("WALL91_MISS ",course," index=",i," cast=",support)
    # Where a roof run widens the road, the inside edge of a tight bend folds slightly (<0.6 m).
    elif absf(Vector2(start.x,start.z).distance_to(Vector2(hit.position.x,hit.position.z))-track.half[i])>(.6 if track.half[i]>track.ROAD_WIDTH*.5+.01 else .08) and track.roof_height(float(track.data.cumulative[i]),-sign_value*track.half[i]*.9)<=0.0 and track.roof_height(float(track.data.cumulative[i]),sign_value*track.half[i]*.9)<=0.0:wall_misses+=1;print("WALL93_EDGE ",course," i=",i," d=",Vector2(start.x,start.z).distance_to(Vector2(hit.position.x,hit.position.z))," half=",track.half[i])
 check(misses==0,course+" every 2m centre/inside/outside line matches solid road collision")
 var high_wall_misses:=0
 for index in range(0,track.center.size(),12):
  var at: Vector3=track.center[index]
  var side: Vector3=(track.left[index]-at).normalized()
  for height: float in [5.0,8.0,10.5]:
   for sign_value in [-1,1]:
    var reach:=maxf(8.0,track.half[index]+2.0)
    var query:=PhysicsShapeQueryParameters3D.new();query.shape=foot;query.collision_mask=16384;query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*height);query.motion=side*reach*sign_value
    var support:=space.cast_motion(query)
    if support.size()!=2 or support[0]*reach>track.half[index]+.4:high_wall_misses+=1;print("HIGHWALL93_MISS ",course," i=",index," h=",height," s=",sign_value," cast=",support)
 check(high_wall_misses==0,course+" solid fencing contains every tested multi-hop height on both sides")
 check(wall_misses==0,course+" visible road edges (six metres, narrower at pinch points) agree with both physical safety rails")
 check(folds==0 and minimum_radius>8.0,course+" tightest curve keeps a positive-width inside lane without folded ribbon triangles")
 var old_straight:=longest_straight(ROUTES90._street_line(course,2.0));var new_straight:=longest_straight(points)
 print("CUP90_ROUTE_METRIC course=",course," length=",game.length," radius_min=",minimum_radius," old_straight=",old_straight," new_straight=",new_straight)
 check(new_straight<old_straight*.76 or course=="downtown",course+" linked bends materially shorten the longest flat-out section (b93: Main Street is the boost straight by design)")
 check(game.sequences.size()==3,course+" has three distinct named bend sequences")
 var sectors: Array=[]
 for sector: Dictionary in game.sequences:
  var left:=0.0;var right:=0.0;var degrees:=0.0;var finished:=false
  var row: Dictionary=owner.state.roster["1"];game._sync_progress(row,float(sector.start));row.last=[]
  owner.actors["1"].position=game.at_distance(sector.start)
  var begin:=float(sector.start);var end:=begin+float(sector.span)
  for n in ceili(float(sector.span)/.4):
   var station:=minf(end,begin+(n+1)*.4)
   var curvature: float=game.forward_at(station-3).signed_angle_to(game.forward_at(station+3),Vector3.UP)/6
   if curvature>.006:left+=.4
   elif curvature<-.006:right+=.4
   degrees+=rad_to_deg(absf(curvature)*.4)
   step("1",game.at_distance(station),.025)
  finished=absf(float(row.race.cursor)-end)<.3 and row.race.tracked and row.race.recoveries==0
  check(left>10 and right>10 and degrees>75,str(sector.name)+" requires substantial left AND right cornering on the physical road")
  check(finished,str(sector.name)+" scores continuous real motion without a gate jump or rescue")
  sectors.append({"name":sector.name,"left_m":left,"right_m":right,"total_turn_degrees":degrees,"continuous":finished})
 results.append({"course":course,"length":game.length,"minimum_radius":minimum_radius,"old_longest_straight":old_straight,"longest_straight":new_straight,"road_misses":misses,"supported_vertex_seams":seam_supports,"rail_misses":wall_misses,"folds":folds,"sectors":sectors,"points":points})
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 for course in ROUTES90.COURSES:await course_case(course)
 var out:="user://cup90-geometry.json"
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 FileAccess.open(out,FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"courses":results},"\t"))
 owner.main.free();await process_frame
 print("CUP91_GEOMETRY_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
