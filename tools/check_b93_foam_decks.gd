extends "res://../tools/check_b81_party_ui.gd"
# A real Player capsule climbs every Foam Tag stair, crosses the bridge both
# ways and comes back down, driven by held keys through the production movement
# code: tank steering (Split view) and world-aligned keys (Shared view). Also
# covers ground jumps and dropping off a deck through a parapet gap.
var game: RefCounted
var rider: Node3D
var H:=0.0
var evidence: Array=[]
class SharedCamera extends Node:
 var camera: Camera3D
 func enabled() -> bool:return true
 func walk_direction(input: Vector2) -> Vector3:return Vector3(input.x,0,input.y).limit_length(1.0)
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("FOAM_DECKS93 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 evidence.append({"ok":value,"label":label,"detail":detail})
 if not value:failures+=1
func local(at: Vector3) -> Vector3:return game.bots.local3(at)
func place(at: Vector3,yaw:=0.0):
 rider.global_position=game.arena.world(at)+Vector3.UP*.05;rider.rotation.y=yaw;rider.velocity=Vector3.ZERO;rider.speed=0.0;rider.knock_t=0.0
 for i in 8:rider.step(1.0/60)
# Hold keys toward each waypoint like a player: forward plus left/right turns
# (Split), or the matching world-direction keys (Shared).
func drive(points: Array,shared: bool,limit:=12.0) -> Dictionary:
 var low:=INF;var high:=-INF;var time:=0.0;var reached:=0
 for target: Vector3 in points:
  var goal: Vector3=game.arena.world(target)
  while time<limit:
   var flat:=Vector2(goal.x-rider.global_position.x,goal.z-rider.global_position.z)
   if flat.length()<.45:reached+=1;break
   rider.keys.clear()
   if shared:
    var dir:=flat.normalized()
    if dir.x>.38:rider.keys.move_right=1.0
    elif dir.x< -.38:rider.keys.move_left=1.0
    if dir.y>.38:rider.keys.move_back=1.0
    elif dir.y< -.38:rider.keys.move_forward=1.0
   else:
    var error:=wrapf(atan2(-flat.x,-flat.y)-rider.rotation.y,-PI,PI)
    if absf(error)<.7:rider.keys.move_forward=1.0
    if error>.09:rider.keys.move_left=1.0
    elif error< -.09:rider.keys.move_right=1.0
   rider.step(1.0/60);time+=1.0/60
   var y:=local(rider.global_position).y;low=minf(low,y);high=maxf(high,y)
   if int(time*60)%15==0:await physics_frame
 rider.keys.clear()
 for i in 20:rider.step(1.0/60)
 var end:=local(rider.global_position)
 return {"reached":reached==points.size(),"low":low,"high":high,"time":snappedf(time,.01),"end":end,"floor":rider.is_on_floor()}
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/foam_keyboard_fixture.gd");await setup(1)
 check(party.start_round("shootout","unity",{"format":"practice","arena_camera":"split","participants":[{"type":"human","id":"1"}]}),"Foam Tag starts for one keyboard rider")
 freeze();party.state.phase="playing";party._clock=20;party.state.elapsed=10;party._prepare();freeze();game=party._game_module();H=game.ARENA.DECK_H
 rider=main.me();rider.party_locked=false;await physics_frame;await physics_frame
 for mode in ["split","shared"]:
  var shared: bool=mode=="shared";var saved: Node=party._arena_camera;var fake:=SharedCamera.new()
  if shared:party._arena_camera=fake
  for i in game.arena.stairs.size():
   var stair: Dictionary=game.arena.stairs[i];var dir: Vector2=stair.dir
   var outside: Vector2=stair.bottom+dir*2.8;var foot: Vector2=stair.bottom+dir*.5;var top: Vector2=stair.top-dir*1.7
   place(Vector3(outside.x,0,outside.y),atan2(dir.y,dir.x)) # start facing sideways
   var up:=await drive([Vector3(foot.x,0,foot.y),Vector3(top.x,H,top.y)],shared)
   check(up.reached and absf(up.end.y-H)<.08 and up.floor and game.arena.level_of(rider.global_position)==1,"%s keys climb stair %d onto the deck"%[mode,i],up)
   var down:=await drive([Vector3(foot.x,0,foot.y),Vector3(outside.x,0,outside.y)],shared)
   check(down.reached and absf(down.end.y)<.08 and down.floor and down.low> -.05,"%s keys walk stair %d back down to the floor"%[mode,i],down)
  # Bridge: deck to deck over the middle lane, both directions, never dropping.
  place(Vector3(0,H,-12.5),0.0)
  var across:=await drive([Vector3(0,H,-8),Vector3(0,H,0),Vector3(0,H,8),Vector3(0,H,12.5)],shared)
  check(across.reached and across.low>H-.08 and absf(across.end.y-H)<.08,"%s keys cross the bridge from the Blue deck to the Gold deck"%mode,across)
  var back:=await drive([Vector3(0,H,8),Vector3(0,H,0),Vector3(0,H,-8),Vector3(0,H,-12.5)],shared)
  check(back.reached and back.low>H-.08 and absf(back.end.y-H)<.08,"%s keys cross the bridge back"%mode,back)
  if shared:party._arena_camera=saved;fake.free()
 # A ground jump clears a low wall's height; no air hop follows.
 place(Vector3(-20,0,0),0.0)
 var peak:=0.0;var hop:=false
 for i in 100:
  rider.keys.clear()
  if i<18 or (i>=40 and i<46):rider.keys.jump=1.0 # a held jump, then a second press in the air
  var before: float=rider.velocity.y
  rider.step(1.0/60);peak=maxf(peak,local(rider.global_position).y)
  if i>=40 and i<46 and rider.velocity.y>before+3.0:hop=true
 check(peak>1.3 and not hop and absf(local(rider.global_position).y)<.05,"Jump rises over low-wall height; no mid-air hop",{"peak":peak})
 # Walking off an open edge drops to the floor under ordinary gravity.
 place(Vector3(-6,H,-13.5),0.0)
 var drop:=await drive([Vector3(-6,H,-15.6)],false,4.0)
 for i in 60:rider.step(1.0/60)
 check(drop.reached and absf(local(rider.global_position).y)<.05 and rider.is_on_floor(),"walking through a parapet gap drops safely to the floor",local(rider.global_position))
 # A parapet panel stops walking off the deck.
 place(Vector3(-4.75,H,-10.5),0.0)
 var blocked:=await drive([Vector3(-4.75,H,-7.5)],false,2.5)
 check(not blocked.reached and absf(blocked.end.y-H)<.08,"a parapet panel holds a rider on the deck",blocked)
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b93/foam"))
 FileAccess.open("res://../build/b93/foam/decks.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence},"  "))
 await clear();print("FOAM_DECKS93_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
