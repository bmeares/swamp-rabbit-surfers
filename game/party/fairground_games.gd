extends RefCounted
# All scores, projectile motion, targets and checkpoints are host-owned snapshots.
const KINDS := ["cornhole", "balloon_pop", "platform_climb"]
const CENTER := Vector2(-950, -455)
const BAGS := 6
const CHARGE_TIME := 1.4
const THROW_LINE := 6.0
const BALLOONS := 30
const BALLOON_WAVES := 3
const WAVE_BREAK := 3.0
const STEPS := 12
const STEP_RISE := 1.45
const START_HEIGHT := 8.0
var party: Node
var seen_round := -1
var bags := {}
var balloons: Array = []
var aim_markers := {}
var platform_markers: Array = []
func _init(owner: Node): party=owner
func _ensure():
 if seen_round==int(party.state.round): return
 seen_round=int(party.state.round)
 if party.state.has("fairground"): return
 party.state.fairground={"done":false,"winner":"","shots":[],"targets":[],"popped":0,"serial":0,"wave":1,"wave_pause":0.0}
 party.state.fairground.targets=_balloon_targets(1)
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]
  row.bag_number=0; row.pop_wait=0.0; row.bags=BAGS; row.charge=-1.0; row.step=0; row.finish=-1.0; row.bounce_until=0.0; row.bouncing=false; row.pop_flash=0.0
func _balloon_targets(wave: int) -> Array:
 var out: Array=[]
 for i in BALLOONS:
  var angle: float=i*2.399963+(wave-1)*.55
  var radius: float=4.0+float(i%4)*3.0
  out.append({"at":[CENTER.x+cos(angle)*radius,_floor()+1.8+float(i%3)*.45,CENTER.y+sin(angle)*radius],"live":true,"popped_at":-1.0})
 return out
func _difficulty(id: String) -> String:
 return str(party.state.roster[id].get("bot_card",{}).get("difficulty","normal"))
func _pop_cadence(id: String) -> float:
 return 4.0 if _difficulty(id)=="hard" else 5.5 if _difficulty(id)=="easy" else 4.7
func _floor() -> float: return party._ground(CENTER).y-1.2
func platform(index: int) -> Vector3:
 if index==0: return Vector3(CENTER.x,_floor()+START_HEIGHT,CENTER.y)
 var angle: float=(index-1)*PI/4.0
 return Vector3(CENTER.x+cos(angle)*6.5,_floor()+START_HEIGHT+index*STEP_RISE,CENTER.y+sin(angle)*6.5)
func spawn(_id: String,index: int) -> Vector3:
 _ensure()
 if party.state.kind=="platform_climb": return platform(0)+Vector3((index%3-1)*1.0,1.2,(index/3)*1.0-.5)
 if party.state.kind=="cornhole": return party._ground(CENTER+Vector2((index-2.5)*3.0,10))
 var angle:=index*TAU/maxi(1,party.state.roster.size())
 return party._ground(CENTER+Vector2(cos(angle)*12,sin(angle)*12))
func prepare_rider(rider: Node,_row: Dictionary):
 _ensure()
 if rider.mode!="walk": rider.mode="walk"
 if rider.allowed!=["walk"]: rider.allowed=["walk"]
 if rider.party_stats.get("hops",-1)!=0 or rider.party_stats.get("turn",0)!=240.0:
  rider.party_stats={"speed":6.6,"accel":22.0,"turn":240.0,"hops":0}
 rider.air_hops_max=0
func _box(at: Vector3,size: Vector3,color: Color,solid:=false):
 var parent: Node3D=party._world
 if solid:
  var body:=StaticBody3D.new(); body.position=at
  var collision:=CollisionShape3D.new(); var shape:=BoxShape3D.new(); shape.size=size; collision.shape=shape
  body.add_child(collision); party._world.add_child(body); parent=body
 var mesh:=BoxMesh.new(); mesh.size=size
 return party._mesh(mesh,Vector3.ZERO if solid else at,color,parent)
func board() -> Vector3: return Vector3(CENTER.x,_floor()+.35,CENTER.y-8)
func build_world():
 _ensure(); bags.clear(); balloons.clear(); aim_markers.clear(); platform_markers.clear()
 if party.state.kind=="cornhole":
  _box(board(),Vector3(6,.45,4),Color("e8c547"),true)
  var hole:=CylinderMesh.new(); hole.top_radius=.6; hole.bottom_radius=.6; hole.height=.035
  party._mesh(hole,board()+Vector3(0,.25,-.65),Color("283848"),party._world)
  var rim:=TorusMesh.new(); rim.inner_radius=.6; rim.outer_radius=.68
  party._mesh(rim,board()+Vector3(0,.26,-.65),Color("f5eee4"),party._world)
  party._sign(party._ground(CENTER+Vector2(0,-11)),"CORNHOLE · HOLE 3 / BOARD 1 · SIX BAGS")
  _box(Vector3(CENTER.x,_floor()+.025,CENTER.y+6),Vector3(25,.05,.15),Color("f08a6c"))
  for id in party.state.roster:
   var ring:=TorusMesh.new(); ring.inner_radius=.35; ring.outer_radius=.5
   aim_markers[id]=party._mesh(ring,Vector3.ZERO,party.COLORS[party.state.roster.keys().find(id)%party.COLORS.size()],party._world)
 else:
  if party.state.kind=="balloon_pop":
   for i in BALLOONS:
    var sphere:=SphereMesh.new(); sphere.radius=.55; sphere.height=1.35
    var mesh=party._mesh(sphere,Vector3.ZERO,Color("e8c547") if i%5==0 else party.COLORS[i%party.COLORS.size()],party._world)
    balloons.append(mesh)
    var string_mesh:=CylinderMesh.new(); string_mesh.top_radius=.018; string_mesh.bottom_radius=.018; string_mesh.height=1.1
    party._mesh(string_mesh,Vector3(0,-1.0,0),Color("f5eee4"),mesh)
   party._sign(party._ground(CENTER),"BALLOON POP · 3 WAVES · GOLD = 3")
  else:
   for i in STEPS+1:
    _box(platform(i)-Vector3.UP*.2,Vector3(4.4,.4,4.4) if i else Vector3(6,.4,6),party.COLORS[i%party.COLORS.size()],true)
    party._sign(platform(i)+Vector3(0,.2,0),"SUMMIT" if i==STEPS else "%02d →" % i)
    var ring:=TorusMesh.new(); ring.inner_radius=1.8; ring.outer_radius=1.9
    platform_markers.append(party._mesh(ring,platform(i)+Vector3.UP*.03,Color("e8c547"),party._world))
   var trampoline:=CylinderMesh.new(); trampoline.top_radius=11; trampoline.bottom_radius=11; trampoline.height=.2
   party._mesh(trampoline,Vector3(CENTER.x,_floor()+.1,CENTER.y),Color("283848"),party._world)
   var rim:=TorusMesh.new(); rim.inner_radius=10.8; rim.outer_radius=11.2
   party._mesh(rim,Vector3(CENTER.x,_floor()+.2,CENTER.y),Color("ef96bf"),party._world)
   party._sign(Vector3(CENTER.x,_floor()+.5,CENTER.y+7),"TRAMPOLINE · FALL, BOUNCE, TRY AGAIN")
   _box(Vector3(CENTER.x-9.5,_floor()+.24,CENTER.y),Vector3(1.8,.05,2.8),Color("e8c547"))
   party._sign(Vector3(CENTER.x-9.5,_floor()+.5,CENTER.y+2),"BOUNCE UP ↑ · STEER TO 00")
 sync_visuals()
func _aim(rider: Node3D) -> Vector3:
 var direction: Vector3=-rider.global_basis.z; direction.y=0
 return direction.normalized()
func _power(charge: float) -> float: return lerpf(7.0,19.0,clampf(charge/CHARGE_TIME,0,1))
func landing(origin: Vector3,direction: Vector3,charge: float) -> Vector3:
 var vy:=6.0; var dy:=origin.y-(board().y+.23)
 var flight: float=(vy+sqrt(vy*vy+19.6*maxf(0,dy)))/9.8
 return origin+direction*_power(charge)*flight+Vector3.UP*(-dy)
func bag_score(at: Vector3) -> int:
 var delta:=at-board()
 if Vector2(delta.x,delta.z+.65).length()<=.6: return 3
 return 1 if absf(delta.x)<=3 and absf(delta.z)<=2 else 0
func _behind_line(rider: Node3D) -> bool: return rider.global_position.z>=CENTER.y+THROW_LINE
func _throw(id: String,rider: Node3D):
 var row: Dictionary=party.state.roster[id]
 if not _behind_line(rider):
  row.charge=-1.0
  return
 var charge: float=clampf(float(party.state.elapsed)-float(row.charge),0,CHARGE_TIME)
 var origin: Vector3=rider.global_position+Vector3.UP*.7
 var direction:=_aim(rider)
 var velocity:=direction*_power(charge)+Vector3.UP*6
 var game: Dictionary=party.state.fairground; game.serial+=1
 game.shots.append({"serial":game.serial,"id":id,"at":[origin.x,origin.y,origin.z],"v":[velocity.x,velocity.y,velocity.z],"age":0.0,"landed":false})
 row.bags-=1; row.bag_number+=1; row.charge=-1.0; row.ready=party._clock+(4.5 if _difficulty(id)=="hard" else 6.0 if _difficulty(id)=="easy" else 5.2) if row.get("bot",false) else party._clock+.5
func action(id: String,action_name: String) -> bool:
 if not party._authority(): return true
 _ensure()
 if not party.state.roster.has(id): return true
 var rider: Node3D=party._riders().get(id)
 if not is_instance_valid(rider): return true
 var row: Dictionary=party.state.roster[id]
 if action_name in ["interact","rescue"]:
  if party._clock>=float(row.ready):
   row.ready=party._clock+2; row.charge=-1.0
   party._effect(id,"rescue",spawn(id,party.state.roster.keys().find(id)),Vector2.ZERO)
  return true
 if action_name!="use" or party._clock<float(row.ready): return true
 if party.state.kind=="cornhole" and int(row.bags)>0:
  if not _behind_line(rider): row.charge=-1.0; return true
  if float(row.charge)<0: row.charge=float(party.state.elapsed)
  else: _throw(id,rider)
 elif party.state.kind=="balloon_pop":
  if float(party.state.fairground.wave_pause)>0 or float(row.pop_wait)>party._clock: return true
  row.ready=party._clock+.8 if row.get("bot",false) else party._clock+.35
  var origin:=rider.global_position+Vector3.UP*.5
  var chosen:=-1; var best:=7.0
  for i in party.state.fairground.targets.size():
   var target: Dictionary=party.state.fairground.targets[i]
   if not target.live: continue
   var delta:=Vector3(target.at[0],target.at[1],target.at[2])-origin
   if delta.length()<best and _aim(rider).dot(Vector3(delta.x,0,delta.z).normalized())>.86:
    best=delta.length(); chosen=i
  var direction:=_aim(rider)
  if chosen>=0:
   var raw: Array=party.state.fairground.targets[chosen].at
   direction=(Vector3(raw[0],raw[1],raw[2])-origin).normalized()
   _pop(id,chosen)
  party._shot(origin,direction,"foam")
 return true
func _pop(id: String,index: int):
 var game: Dictionary=party.state.fairground
 if not game.targets[index].live or float(game.wave_pause)>0: return
 var row: Dictionary=party.state.roster[id]
 if row.get("bot",false) and float(row.pop_wait)>party._clock: return
 if row.get("bot",false): row.pop_wait=party._clock+_pop_cadence(id)
 game.targets[index].live=false; game.targets[index].popped_at=float(party.state.elapsed); game.popped+=1
 party.state.roster[id].points+=3 if index%5==0 else 1
 party.state.roster[id].pop_flash=party.state.elapsed+.35
 if int(game.popped)>=BALLOONS*BALLOON_WAVES: game.done=true
 elif game.targets.all(func(target): return not target.live): game.wave_pause=WAVE_BREAK
func tick(dt: float,riders: Dictionary):
 _ensure()
 if not party._authority() or party.state.phase!="playing": sync_visuals(riders); return
 var game: Dictionary=party.state.fairground
 if party.state.kind=="balloon_pop" and float(game.wave_pause)>0:
  game.wave_pause=maxf(0,float(game.wave_pause)-dt)
  if float(game.wave_pause)<=0:
   game.wave+=1; game.targets=_balloon_targets(int(game.wave))
  sync_visuals(riders); return
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var row: Dictionary=party.state.roster[id]
  if party.state.kind=="cornhole":
   if not _behind_line(rider): row.charge=-1.0
   if float(row.charge)>=0 and float(party.state.elapsed)-float(row.charge)>=CHARGE_TIME: _throw(id,rider)
  elif party.state.kind=="balloon_pop":
   for i in game.targets.size():
    var target: Dictionary=game.targets[i]
    if target.live and (rider.global_position+Vector3.UP*.5).distance_to(Vector3(target.at[0],target.at[1],target.at[2]))<1.4: _pop(id,i)
  else:
   if row.bouncing and rider.is_on_floor() and rider.global_position.y>_floor()+START_HEIGHT-.1: row.bouncing=false
   var next:=mini(STEPS,int(row.step)+1)
   var delta: Vector3=rider.global_position-platform(next)
   # Horizontal proximity alone never awards a platform: stand on its top.
   if absf(delta.x)<2.15 and absf(delta.z)<2.15 and delta.y>=-.08 and delta.y<=.3 and rider.velocity.y<=.5 and (not rider.is_multiplayer_authority() or rider.is_on_floor()):
    row.step=next; row.points=next
    if next==STEPS and float(row.finish)<0:
     row.finish=party.state.elapsed; game.done=true; game.winner=id
   var offset:=Vector2(rider.global_position.x,rider.global_position.z)-CENTER
   if rider.global_position.y<=_floor()+.45 and rider.velocity.y<=0 and float(party.state.elapsed)>=float(row.bounce_until):
    var blocked: bool=offset.length()>10.8
    for index in STEPS+1:
     var under: Vector3=rider.global_position-platform(index)
     if absf(under.x)<3.4 and absf(under.z)<3.4: blocked=true; break
    var launch:=Vector3(CENTER.x-9.5,_floor()+.3,CENTER.y) if blocked else rider.global_position
    row.launch_at=[launch.x,launch.z]
    if blocked: party._effect(id,"rescue",launch,Vector2.ZERO)
    party._effect(id,"trampoline",Vector3.ZERO,Vector2.ZERO,"15.0")
    row.bounce_until=float(party.state.elapsed)+1.5; row.bouncing=true
  if party.state.kind!="platform_climb" and (Vector2(rider.global_position.x,rider.global_position.z)-CENTER).length()>25:
   party._effect(id,"rescue",spawn(id,party.state.roster.keys().find(id)),Vector2.ZERO)
 if party.state.kind=="cornhole":
  for shot in game.shots:
   if shot.landed: continue
   var previous:=Vector3(shot.at[0],shot.at[1],shot.at[2]); var velocity:=Vector3(shot.v[0],shot.v[1],shot.v[2])
   var at:=previous+velocity*dt-Vector3.UP*4.9*dt*dt; velocity.y-=9.8*dt
   var top:=board().y+.23
   if at.y<=top and velocity.y<0:
    var fraction:=clampf((previous.y-top)/maxf(.001,previous.y-at.y),0,1)
    at=previous.lerp(at,fraction); shot.landed=true
    party.state.roster[shot.id].points+=bag_score(at)
   shot.at=[at.x,at.y,at.z]; shot.v=[velocity.x,velocity.y,velocity.z]; shot.age+=dt
  if party.state.roster.values().all(func(row): return int(row.bags)==0) and game.shots.all(func(shot): return shot.landed): game.done=true
 sync_visuals(riders)
func sync_visuals(riders: Dictionary={}):
 if riders.is_empty(): riders=party._riders()
 var game: Dictionary=party.state.fairground
 for i in balloons.size():
  if not is_instance_valid(balloons[i]): continue
  var popping: bool=not game.targets[i].live and float(party.state.elapsed)-float(game.targets[i].popped_at)<.3
  balloons[i].visible=game.targets[i].live or popping
  balloons[i].scale=Vector3.ONE*(1.0+2.0*(float(party.state.elapsed)-float(game.targets[i].popped_at))) if popping else Vector3.ONE
  var raw: Array=game.targets[i].at
  balloons[i].position=Vector3(raw[0],raw[1],raw[2])
 for shot in game.shots:
  var key: String=str(shot.serial)
  if not bags.has(key):
   var mesh:=BoxMesh.new(); mesh.size=Vector3(.35,.15,.35)
   bags[key]=party._mesh(mesh,Vector3.ZERO,party.COLORS[party.state.roster.keys().find(shot.id)%party.COLORS.size()],party._world)
  var raw: Array=shot.at; bags[key].position=Vector3(raw[0],raw[1],raw[2])
 for id in aim_markers:
  var rider: Node3D=riders.get(id); var row: Dictionary=party.state.roster[id]
  aim_markers[id].visible=is_instance_valid(rider) and int(row.bags)>0 and _behind_line(rider)
  if aim_markers[id].visible:
   var charge: float=0 if float(row.charge)<0 else float(party.state.elapsed)-float(row.charge)
   aim_markers[id].position=landing(rider.global_position+Vector3.UP*.7,_aim(rider),charge)+Vector3.UP*.03
func finished() -> bool: return bool(party.state.fairground.done)
func ahead(a: String,b: String) -> bool:
 var aa: Dictionary=party.state.roster[a]; var bb: Dictionary=party.state.roster[b]
 if party.state.kind=="platform_climb":
  if (float(aa.finish)>=0)!=(float(bb.finish)>=0): return float(aa.finish)>=0
  if float(aa.finish)>=0 and float(bb.finish)>=0: return float(aa.finish)<float(bb.finish)
 return int(aa.points)>int(bb.points)
func bot_goal(id: String,rider: Node3D) -> Vector3:
 _ensure()
 var row: Dictionary=party.state.roster[id]
 if party.state.kind=="cornhole":
  # Aim at the same visible hole and use the same charge/ballistic rules as humans.
  var spread: float=.75 if _difficulty(id)=="hard" else 3.2 if _difficulty(id)=="easy" else 1.7
  var shot_seed: float=float(posmod(id.hash(),31))+float(row.bag_number)*2.7
  var target:=board()+Vector3(sin(shot_seed)*spread,0,-.65+cos(shot_seed*1.3)*spread*.65)
  var delta:=target-rider.global_position; delta.y=0
  rider.rotation.y=atan2(-delta.x,-delta.z)
  if float(row.ready)<=party._clock and int(row.bags)>0:
   if float(row.charge)<0: action(id,"use")
   else:
    var origin:=rider.global_position+Vector3.UP*.7
    var ideal: float=clampf((delta.length()/((6.0+sqrt(36.0+19.6*(origin.y-board().y-.23)))/9.8)-7.0)/12.0,0,1)*CHARGE_TIME
    if float(party.state.elapsed)-float(row.charge)>=ideal: action(id,"use")
  return rider.global_position
 if party.state.kind=="platform_climb":
  var target:=platform(0 if row.bouncing else mini(STEPS,int(row.step)+1))+Vector3.UP*1.2
  if rider.global_position.y<_floor()+START_HEIGHT+.1 and not rider.is_on_floor():
   # Rise beside the tower before steering over its underside.
   var launch: Array=row.get("launch_at",[CENTER.x-9.5,CENTER.y])
   return Vector3(launch[0],target.y,launch[1])
  if rider.has_method("is_on_floor") and rider.is_on_floor() and rider.global_position.y>_floor()+START_HEIGHT-.5:
   rider.controls.jump=1.0
  return target
 var nearest:=INF; var goal:=rider.global_position
 for target in party.state.fairground.targets:
  if not target.live: continue
  var at:=Vector3(target.at[0],target.at[1],target.at[2]); var distance:=rider.global_position.distance_squared_to(at)
  if distance<nearest: nearest=distance; goal=at
 var away:=Vector3(rider.global_position.x-goal.x,0,rider.global_position.z-goal.z)
 if away.length_squared()<.05: away=Vector3.RIGHT
 if nearest<36.0:
  var aim:=goal-rider.global_position
  rider.rotation.y=atan2(-aim.x,-aim.z)
  if float(row.ready)<=party._clock: action(id,"use")
 return Vector3(goal.x,_floor(),goal.z)+away.normalized()*3.0
func camera_points() -> Array:
 if party.state.kind=="platform_climb": return [platform(0),platform(STEPS)]
 return [party._ground(CENTER-Vector2(19,15)),party._ground(CENTER+Vector2(19,15))]
func status(id: String) -> String:
 _ensure()
 var row: Dictionary=party.state.roster[id]
 if party.state.kind=="cornhole":
  var rider: Node3D=party._riders().get(id)
  if is_instance_valid(rider) and int(row.bags)>0 and not _behind_line(rider): return "Step behind the throwing line · Charge canceled · Bags kept"
  return "%d pts · %d bags · %s" % [row.points,row.bags,"Press throw to charge" if float(row.charge)<0 else "Charge %d%% · Press again to toss" % int(clampf((float(party.state.elapsed)-float(row.charge))/CHARGE_TIME,0,1)*100)]
 if party.state.kind=="balloon_pop":
  var game: Dictionary=party.state.fairground
  if float(game.wave_pause)>0: return "%d pts · Wave %d/%d cleared · Next in %ds" % [row.points,game.wave,BALLOON_WAVES,ceili(game.wave_pause)]
  return "%d pts · Wave %d/%d · %d left · Touch or aim + pop" % [row.points,game.wave,BALLOON_WAVES,BALLOONS*BALLOON_WAVES-int(game.popped)]
 return "Platform %d/%d · Jump toward the next number · Falls bounce back" % [row.step,STEPS]

func guidance_target(id: String) -> Dictionary:
 _ensure()
 if party.state.kind=="cornhole": return {"at":board()+Vector3(0,.3,-.65),"label":"Hole · 3 points","color":Color("e8c547")}
 if party.state.kind=="platform_climb":
  var next:=mini(STEPS,int(party.state.roster[id].step)+1)
  return {"at":platform(next),"label":"SUMMIT" if next==STEPS else "Platform %d" % next,"color":Color("e8c547")}
 var rider: Node3D=party._riders().get(id)
 var nearest:=INF; var goal:=Vector3(CENTER.x,_floor()+1,CENTER.y)
 for target in party.state.fairground.targets:
  if not target.live: continue
  var at:=Vector3(target.at[0],target.at[1],target.at[2])
  var distance: float=rider.global_position.distance_squared_to(at) if is_instance_valid(rider) else 0.0
  if distance<nearest: nearest=distance; goal=at
 return {"at":goal,"label":"Balloon · Aim + pop","color":Color("ef96bf")} if nearest<INF else {}
