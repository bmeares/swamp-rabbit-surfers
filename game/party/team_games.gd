extends RefCounted
# Host-authoritative playground team games. State is plain data for network snapshots.
const CENTER:=Vector2(-950,-455)
const HALF_LENGTH:=23.0
const HALF_WIDTH:=14.0
const HOME_LINE:=18.0
const GOAL_HALF_WIDTH:=5.5
const KICK_REACH:=3.2
const TEAM_COLORS:=[Color("70baf0"),Color("e8c547")]
var party: Node
var flags: Array=[]
var ball_mesh: Node3D
var markers: Dictionary={}
var seen_round:=-1
func _init(owner: Node): party=owner
func _ensure():
 if seen_round==int(party.state.round): return
 seen_round=int(party.state.round)
 if not party.state.has("team_game"):
  var index:=0
  for id in party.state.roster:
   party.state.roster[id].team=index%2
   index+=1
  var ball_at: Vector3=party._ground(CENTER)-Vector3.UP*.75
  party.state.team_game={"scores":[0,0],"flags":[_flag(0),_flag(1)],"ball":[ball_at.x,ball_at.y,ball_at.z],"ball_velocity":[0.0,0.0],"last_touch":"","reset":0.0}
func _flag(team: int) -> Dictionary:
 var at:=_base(team)
 return {"carrier":"","home":true,"at":[at.x,at.y,at.z],"return":0.0}
func _base(team: int) -> Vector3:
 return party._ground(CENTER+Vector2(-HOME_LINE if team==0 else HOME_LINE,0))
func _position(raw: Array) -> Vector3: return Vector3(raw[0],raw[1],raw[2])
func team_of(id: String) -> int:
 _ensure()
 return int(party.state.roster.get(id,{}).get("team",0))
func spawn(id: String, index: int) -> Vector3:
 _ensure()
 return _base(team_of(id))+Vector3(3 if team_of(id)==0 else -3,0,(floori(index/2.0)%3-1)*3.0)
func prepare_rider(rider: Node, row: Dictionary):
 preload("res://party/vehicle_rules.gd").configure(rider,str(party.state.kind),str(row.tuning.vehicle))

func drive_config(rider: Node, base: Dictionary) -> Dictionary:
 # A wheel switch changes handling while preserving the selected balanced build.
 var cfg: Dictionary=party.LOADOUTS[party.state.roster[party._id(rider)].tuning.build]
 var balanced: Dictionary=party.LOADOUTS.balanced
 return preload("res://party/vehicle_rules.gd").drive(base,cfg,balanced)
func _box(size: Vector3, at: Vector3, color: Color, parent: Node):
 var box:=BoxMesh.new()
 box.size=size
 return party._mesh(box,at,color,parent)
func build_world():
 _ensure()
 flags.clear()
 markers.clear()
 for id in party.state.roster:
  var halo:=TorusMesh.new()
  halo.inner_radius=.85
  halo.outer_radius=1.0
  markers[id]=party._mesh(halo,Vector3.ZERO,TEAM_COLORS[team_of(id)],party._world)
 for team in 2:
  var base:=_base(team)-Vector3.UP*1.2
  var goal_x: float=CENTER.x+(-HALF_LENGTH if team==0 else HALF_LENGTH)
  if party.state.kind=="ctf":
   # The whole marked home end zone accepts captures, including its corners.
   var zone_x: float=CENTER.x+(-1 if team==0 else 1)*(HOME_LINE+HALF_LENGTH)*.5
   var zone_at: Vector3=party._ground(Vector2(zone_x,CENTER.y))-Vector3.UP*1.17
   _box(Vector3(HALF_LENGTH-HOME_LINE,.025,HALF_WIDTH*2),zone_at,TEAM_COLORS[team].darkened(.45),party._world)
   var circle:=TorusMesh.new()
   circle.inner_radius=2.5
   circle.outer_radius=2.8
   party._mesh(circle,base+Vector3.UP*.08,TEAM_COLORS[team],party._world)
   var flag:=Node3D.new()
   party._world.add_child(flag)
   var pole:=CylinderMesh.new()
   pole.top_radius=.065
   pole.bottom_radius=.065
   pole.height=2.4
   party._mesh(pole,Vector3(0,1.2,0),Color("f5eacb"),flag)
   _box(Vector3(.95,.60,.06),Vector3(.48,2,0),TEAM_COLORS[team],flag)
   flag.position=base
   flags.append(flag)
   party._sign(base,"BLUE HOME" if team==0 else "GOLD HOME")
  else:
   var ground: Vector3=party._ground(Vector2(goal_x,CENTER.y))-Vector3.UP*1.2
   for side in [-1,1]: _box(Vector3(.20,2.6,.20),ground+Vector3(0,1.3,side*GOAL_HALF_WIDTH),TEAM_COLORS[team],party._world)
   _box(Vector3(.20,.20,GOAL_HALF_WIDTH*2+.2),ground+Vector3(0,2.6,0),TEAM_COLORS[team],party._world)
   # Lightweight net lines make each goal recognizable from either end.
   for z in range(-5,6): _box(Vector3(.05,2.5,.05),ground+Vector3(-1 if team==0 else 1,1.3,z),Color("f5eacb"),party._world)
   for y in [0.4,1.0,1.6,2.2]: _box(Vector3(.05,.05,GOAL_HALF_WIDTH*2),ground+Vector3(-1 if team==0 else 1,y,0),Color("f5eacb"),party._world)
   party._sign(ground,"BLUE GOAL" if team==0 else "GOLD GOAL")
 for z in [-HALF_WIDTH,HALF_WIDTH]:
  _box(Vector3(HALF_LENGTH*2,.035,.09),party._ground(CENTER+Vector2(0,z))-Vector3.UP*1.18,Color("f5eacb"),party._world)
 for x in [-HALF_LENGTH,0,HALF_LENGTH]:
  _box(Vector3(.09,.035,HALF_WIDTH*2),party._ground(CENTER+Vector2(x,0))-Vector3.UP*1.18,Color("f5eacb"),party._world)
 if party.state.kind=="soccer":
  var ball:=SphereMesh.new()
  ball.radius=.45
  ball.height=.9
  ball_mesh=party._mesh(ball,party._ground(CENTER)-Vector3.UP*.75,Color("f5eacb"),party._world)
  _soccer_patches(ball_mesh)
 sync_visuals()
func _soccer_patches(parent: Node):
 var tool:=SurfaceTool.new()
 tool.begin(Mesh.PRIMITIVE_TRIANGLES)
 for axis: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.FORWARD,Vector3.BACK]:
  var tangent:=axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
  var across:=axis.cross(tangent)
  var edge: Array[Vector2]=[]
  for corner in 5:
   var first:=Vector2(cos(corner*TAU/5),sin(corner*TAU/5))*.42
   var next:=Vector2(cos((corner+1)*TAU/5),sin((corner+1)*TAU/5))*.42
   for segment in 4: edge.append(first.lerp(next,segment/4.0))
  # Subdivide and project each face onto the sphere. Dark patches stay round
  # with the ball, never protruding as the old rectangular blocks did.
  for ring in 4:
   for index in edge.size():
    var next: int=(index+1)%edge.size()
    var uv: Array[Vector2]=[edge[index]*(ring/4.0),edge[next]*(ring/4.0),edge[index]*((ring+1)/4.0),edge[next]*((ring+1)/4.0)]
    for triangle in [[0,2,3],[0,3,1]]:
     for vertex: int in triangle:
      var normal: Vector3=(axis+tangent*uv[vertex].x+across*uv[vertex].y).normalized()
      tool.set_normal(normal)
      tool.add_vertex(normal*.456)
 var patch: MeshInstance3D=party._mesh(tool.commit(),Vector3.ZERO,Color("25394b"),parent)
 patch.material_override.cull_mode=BaseMaterial3D.CULL_DISABLED
func action(id: String, action_name: String) -> bool:
 _ensure()
 var rider: Node3D=party._riders().get(id)
 if rider==null: return true
 var row: Dictionary=party.state.roster[id]
 if action_name in ["rescue","interact"] and party._clock>=float(row.ready):
  row.ready=party._clock+3.0
  _drop_flags(id,rider.global_position)
  party._effect(id,"rescue",spawn(id,party.state.roster.keys().find(id)),Vector2.ZERO)
 elif action_name=="use" and party.state.kind=="soccer" and party._clock>=float(row.ready):
  var ball: Vector3=_position(party.state.team_game.ball)
  if Vector2(ball.x-rider.global_position.x,ball.z-rider.global_position.z).length()<KICK_REACH and absf(ball.y-rider.global_position.y)<2.4:
   var direction: Vector3=-rider.global_basis.z
   var facing:=Vector2(direction.x,direction.z).normalized()
   # Every rider gets the same goal assist. Turning supplies gentle placement.
   var goal:=Vector2(CENTER.x+(HALF_LENGTH if team_of(id)==0 else -HALF_LENGTH),CENTER.y)
   var aimed: Vector2=(goal-Vector2(ball.x,ball.z)).normalized()
   var planar: Vector2=(aimed*.85+facing*.15).normalized()
   party.state.team_game.ball_velocity=[planar.x*19,planar.y*19]
   party.state.team_game.last_touch=id
   row.ready=party._clock+.55
 return true
func _drop_flags(id: String, position: Vector3):
 for flag in party.state.team_game.flags:
  if flag.carrier!=id: continue
  flag.carrier=""
  flag.home=false
  flag["return"]=12.0
  var offset:=Vector2(position.x,position.z)-CENTER
  var safe: Vector3=party._ground(CENTER+Vector2(clampf(offset.x,-HALF_LENGTH,HALF_LENGTH),clampf(offset.y,-HALF_WIDTH,HALF_WIDTH)))
  flag.at=[safe.x,safe.y,safe.z]
func _score(team: int):
 var game: Dictionary=party.state.team_game
 game.scores[team]+=1
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]
  row.points=int(game.scores[int(row.team)])
 game.reset=1.8
 if party.state.kind=="ctf": game.flags=[_flag(0),_flag(1)]
 else:
  var at: Vector3=party._ground(CENTER)-Vector3.UP*.75
  game.ball=[at.x,at.y,at.z]
  game.ball_velocity=[0.0,0.0]
func tick(dt: float, riders: Dictionary):
 _ensure()
 var game: Dictionary=party.state.team_game
 if not party._authority(): sync_visuals(dt); return
 game.reset=maxf(0,float(game.reset)-dt)
 if party.state.kind=="ctf" and float(game.reset)<=0: _flags_tick(dt,riders)
 for id in riders:
  if not party.state.roster.has(id): continue
  var rider: Node3D=riders[id]
  var offset:=Vector2(rider.global_position.x,rider.global_position.z)-CENTER
  if absf(offset.x)>HALF_LENGTH+5 or absf(offset.y)>HALF_WIDTH+5:
   _drop_flags(id,rider.global_position)
   party._effect(id,"rescue",spawn(id,party.state.roster.keys().find(id)),Vector2.ZERO)
 if float(game.reset)>0: sync_visuals(); return
 if party.state.kind=="soccer": _ball_tick(dt,riders)
 sync_visuals()
func _in_home_zone(team: int, at: Vector3) -> bool:
 var offset:=Vector2(at.x,at.z)-CENTER
 var depth: float=offset.x*(-1.0 if team==0 else 1.0)
 # Use the lawn footprint rather than a sphere around the flag pole. Height
 # still rejects flying high over home and tolerates ordinary ground jumps.
 return depth>=HOME_LINE and depth<=HALF_LENGTH+1.0 and absf(offset.y)<=HALF_WIDTH and absf(at.y-party._ground(Vector2(at.x,at.z)).y)<=3.0

func _crossed_home_zone(team: int, previous: Vector3, at: Vector3) -> bool:
 if _in_home_zone(team,at): return true
 # Clip the traveled segment against the full end-zone footprint. Test ground
 # height at the crossing, so slopes and a fast frame cannot hide a delivery.
 var first:=Vector2(previous.x,previous.z)-CENTER
 var last:=Vector2(at.x,at.z)-CENTER
 var low:=Vector2(-HALF_LENGTH-1,-HALF_WIDTH) if team==0 else Vector2(HOME_LINE,-HALF_WIDTH)
 var high:=Vector2(-HOME_LINE,HALF_WIDTH) if team==0 else Vector2(HALF_LENGTH+1,HALF_WIDTH)
 var enter:=0.0
 var leave:=1.0
 for axis in 2:
  var delta: float=last[axis]-first[axis]
  if absf(delta)<.0001:
   if first[axis]<low[axis] or first[axis]>high[axis]: return false
  else:
   var a: float=(low[axis]-first[axis])/delta
   var b: float=(high[axis]-first[axis])/delta
   enter=maxf(enter,minf(a,b)); leave=minf(leave,maxf(a,b))
 if enter>leave: return false
 var crossed: Vector3=previous.lerp(at,enter)
 return _in_home_zone(team,crossed)

func _flags_tick(dt: float, riders: Dictionary):
 var game: Dictionary=party.state.team_game
 for team in 2:
  var flag: Dictionary=game.flags[team]
  var carrier: Node3D=riders.get(flag.carrier)
  if flag.carrier!="":
   if not is_instance_valid(carrier) or float(carrier.get("knock_t"))>0:
    flag.carrier=""
    flag.home=false
    flag["return"]=12.0
   else:
    var at: Vector3=carrier.global_position
    var previous: Vector3=_position(flag.at)
    flag.at=[at.x,at.y,at.z]
    var own_team:=team_of(str(flag.carrier))
    if own_team!=team and _crossed_home_zone(own_team,previous,at):
     _score(own_team)
     return
  elif not flag.home:
   flag["return"]=maxf(0,float(flag["return"])-dt)
   if float(flag["return"])<=0: game.flags[team]=_flag(team); continue
  var returned:=false
  if flag.carrier=="" and not flag.home:
   # A defender touching their dropped flag returns it before an opponent can
   # immediately reclaim it; dictionary iteration order must not decide this.
   for id in riders:
    if not party.state.roster.has(id) or team_of(id)!=team: continue
    var defender: Node3D=riders[id]
    if float(defender.get("knock_t"))<=0 and defender.global_position.distance_to(_position(flag.at))<=2.4:
     game.flags[team]=_flag(team)
     returned=true
     break
  if returned: continue
  for id in riders:
   if not party.state.roster.has(id) or flag.carrier!="": continue
   var rider: Node3D=riders[id]
   if float(rider.get("knock_t"))>0 or rider.global_position.distance_to(_position(flag.at))>2.4: continue
   if team_of(id)==team:
    if not flag.home: game.flags[team]=_flag(team); break
   else:
    flag.carrier=id
    flag.home=false
    flag.at=[rider.global_position.x,rider.global_position.y,rider.global_position.z]
    if _in_home_zone(team_of(id),rider.global_position):
     _score(team_of(id))
     return
    break
func _ball_tick(dt: float, riders: Dictionary):
 var game: Dictionary=party.state.team_game
 var at: Vector3=_position(game.ball)
 var vel:=Vector2(game.ball_velocity[0],game.ball_velocity[1])
 var contact_id: String=""
 var nearest:=1.65
 for id in riders:
  if not party.state.roster.has(id): continue
  var rider: Node3D=riders[id]
  var delta:=Vector2(at.x-rider.global_position.x,at.z-rider.global_position.z)
  if float(party.state.roster[id].ready)>party._clock or float(rider.get("knock_t"))>0: continue
  if absf(at.y-rider.global_position.y)>2.4: continue
  var distance:=delta.length()
  if distance<nearest-.001 or (absf(distance-nearest)<.001 and str(id)==str(game.last_touch)):
   nearest=distance; contact_id=str(id)
 if contact_id!="":
  var rider: Node3D=riders[contact_id]
  var rv: Vector3=rider.get("velocity")
  # Closest rider controls the dribble; roster order cannot give CPUs priority.
  var goal:=Vector2(CENTER.x+(HALF_LENGTH if team_of(contact_id)==0 else -HALF_LENGTH),CENTER.y)
  vel=(goal-Vector2(at.x,at.z)).normalized()*maxf(5,Vector2(rv.x,rv.z).length()*.85)
  game.last_touch=contact_id
 var old_x:=at.x
 at.x+=vel.x*dt
 at.z+=vel.y*dt
 if absf(at.z-CENTER.y)>HALF_WIDTH:
  at.z=CENTER.y+clampf(at.z-CENTER.y,-HALF_WIDTH,HALF_WIDTH)
  vel.y=-vel.y*.72
 if absf(at.x-CENTER.x)>=HALF_LENGTH:
  # Swept goal plane: large steps cannot skip the opening or score through side netting.
  var edge: float=CENTER.x+(-HALF_LENGTH if at.x<CENTER.x else HALF_LENGTH)
  var fraction:=clampf((edge-old_x)/maxf(absf(at.x-old_x),.0001)*signf(at.x-old_x),0,1)
  var crossing_z: float=float(game.ball[2])+(at.z-float(game.ball[2]))*fraction
  if absf(crossing_z-CENTER.y)<GOAL_HALF_WIDTH-.2:
   _score(1 if at.x<CENTER.x else 0)
   return
  at.x=edge
  vel.x=-vel.x*.72
 at.y=party._ground(Vector2(at.x,at.z)).y-.75
 vel=vel.move_toward(Vector2.ZERO,dt*3.2)
 game.ball=[at.x,at.y,at.z]
 game.ball_velocity=[vel.x,vel.y]
func _carried_flag_position(carrier: Node3D) -> Vector3:
 # The grip follows the animated wrist vertically and fore/aft. Keep the pole
 # just beyond the shoulder so swinging walk/run arms cannot draw cloth into
 # the face. Its shorter carried form grips at .84m above the pole foot.
 var grip:=Vector3(.58,.9,-.08)
 var skeleton: Skeleton3D=carrier.get("rider_skel")
 if is_instance_valid(skeleton):
  for bone_name in ["hand.L","hand.R"]:
   var bone: int=skeleton.find_bone(bone_name)
   if bone<0: continue
   var hand: Vector3=carrier.to_local(skeleton.to_global(skeleton.get_bone_global_pose(bone).origin))
   if hand.x>0:
    grip.y=hand.y
    grip.z=hand.z
    break
 return carrier.to_global(grip-Vector3.UP*.84)

func sync_visuals(dt:=0.0):
 _ensure()
 var game: Dictionary=party.state.team_game
 var riders: Dictionary=party._riders()
 for id in markers:
  if not is_instance_valid(markers[id]): continue
  var rider: Node3D=riders.get(id)
  markers[id].visible=is_instance_valid(rider)
  if is_instance_valid(rider):
   var xz:=Vector2(rider.global_position.x,rider.global_position.z)
   markers[id].position=party._ground(xz)-Vector3.UP*1.08
 for team in flags.size():
  if not is_instance_valid(flags[team]): continue
  var flag: Dictionary=game.flags[team]
  var carrier: Node3D=riders.get(str(flag.carrier))
  if is_instance_valid(carrier):
   # Keep both pole and cloth outside the torso, following the rider heading.
   flags[team].rotation.y=carrier.global_rotation.y
   flags[team].scale=Vector3.ONE*.7
   flags[team].position=_carried_flag_position(carrier)
  else:
   flags[team].rotation.y=0
   flags[team].scale=Vector3.ONE
   flags[team].position=_position(flag.at)-Vector3.UP*1.2
 if is_instance_valid(ball_mesh):
  var target: Vector3=_position(game.ball)
  ball_mesh.position=ball_mesh.position.lerp(target,1.0-exp(-dt*12)) if dt>0 and not party._authority() else target
func finished() -> bool:
 _ensure()
 return party.state.team_game.scores.max()>=int(party.state.config.get("score_target",3))
func ahead(a: String,b: String) -> bool: return int(party.state.roster[a].points)>int(party.state.roster[b].points)
func bot_goal(id: String, rider: Node3D) -> Vector3:
 _ensure()
 var team:=team_of(id)
 var game: Dictionary=party.state.team_game
 if party.state.kind=="ctf":
  if game.flags[1-team].carrier==id: return _base(team)
  if not game.flags[team].home: return _position(game.flags[team].at)
  return _position(game.flags[1-team].at)
 var ball: Vector3=_position(game.ball)
 # Approach from our defending side so contact/kick sends the ball toward the other goal.
 return ball+Vector3(-1.0 if team==0 else 1.0,0,0)

func camera_points() -> Array:
 var points: Array=[]
 for x in [-HALF_LENGTH-2,HALF_LENGTH+2]:
  for z in [-HALF_WIDTH-2,HALF_WIDTH+2]:
   var at: Vector3=party._ground(CENTER+Vector2(x,z))
   points.append(at)
   points.append(at+Vector3.UP*4.5)
 return points

func status(id: String) -> String:
 _ensure()
 var team:=team_of(id)
 var game: Dictionary=party.state.team_game
 var score: String="Blue %d · Gold %d" % game.scores
 var home: String="BLUE" if team==0 else "GOLD"
 var opponent: String="GOLD" if team==0 else "BLUE"
 if party.state.kind=="ctf" and game.flags[1-team].carrier==id:
  return score+" · Bring flag to your %s end!" % home
 if party.state.kind=="soccer": return home+" team · "+score+" · Run into ball; Use shoots at %s goal" % opponent
 return home+" team · "+score+" · Steal %s flag; deliver to %s end" % [opponent,home]


func guidance_target(id: String) -> Dictionary:
 _ensure()
 var team:=team_of(id)
 var game: Dictionary=party.state.team_game
 if party.state.kind=="soccer":
  return {"at":_position(game.ball),"label":"BALL · Run into it; Use shoots","color":Color("f5eacb")}
 if game.flags[1-team].carrier==id:
  return {"at":_base(team),"label":"DELIVER TO BLUE END" if team==0 else "DELIVER TO GOLD END","color":TEAM_COLORS[team]}
 return {"at":_position(game.flags[1-team].at),"label":"STEAL GOLD FLAG" if team==0 else "STEAL BLUE FLAG","color":TEAM_COLORS[1-team]}
