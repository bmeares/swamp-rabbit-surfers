extends "res://../tools/check_party.gd"
# ARCHIVED b93: tests fairground_games.gd, deleted in b93 (unreachable since 2.56; passed until the deletion); no live equivalent (the game is gone)
const GAMES=preload("res://party/fairground_games.gd")

# The ordinary feet-origin capsule, ordinary jump impulse, actual engine collisions.
class Jumper extends CharacterBody3D:
 func _init():
  var c:=CollisionShape3D.new(); var shape:=CapsuleShape3D.new(); shape.radius=.35; shape.height=1.8; c.shape=shape; c.position.y=.9; add_child(c)
func run():
 var player=load("res://player/player.gd")
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var w:=World.new(); root.add_child(w)
 var a:=Rider.new(); a.name="1"; w.players.add_child(a)
 var b:=Rider.new(); b.name="2"; w.players.add_child(b)
 var party: Node=HumanParty.new(); party.main=w; w.add_child(party); party.set_physics_process(false)
 party.start_round("shootout"); party.process_mode=Node.PROCESS_MODE_DISABLED; party.state.phase="playing"
 party.state.kind="cornhole"
 var module:=GAMES.new(party); module.build_world()
 ok(module.bag_score(module.board()+Vector3(0,.23,-.65))==3,"Cornhole hole awards three")
 ok(module.bag_score(module.board()+Vector3(2,.23,0))==1,"Cornhole board awards one")
 ok(module.bag_score(module.board()+Vector3(4,.23,0))==0,"Cornhole misses award zero")
 a.position=module.spawn("1",0); a.rotation.y=0
 module.action("1","use")
 ok(party.state.roster["1"].charge==0.0 and party.state.roster["1"].bags==6,"First press charges without consuming bag")
 party.state.elapsed=.7; module.action("1","use")
 ok(party.state.roster["1"].bags==5 and party.state.fairground.shots.size()==1,"Second press throws exactly one bag")
 for i in 120: module.tick(1.0/60.0,party._riders())
 ok(party.state.fairground.shots[0].landed,"Authoritative ballistic bag lands and settles")
 var points: int=party.state.roster["1"].points
 module.tick(.1,party._riders()); ok(points==party.state.roster["1"].points,"Settled bags never score twice")
 a.position=module.board(); party.state.roster["1"].ready=0
 var kept_bags: int=party.state.roster["1"].bags
 module.action("1","use")
 ok(party.state.roster["1"].charge==-1 and party.state.roster["1"].bags==kept_bags,"Point-blank Cornhole charge rejected past foul line")
 party.state.roster["1"].charge=0.0
 module._throw("1",a)
 ok(party.state.roster["1"].charge==-1 and party.state.roster["1"].bags==kept_bags,"Crossing foul line cancels manual or automatic toss without consuming bag")
 party.state.kind="balloon_pop"
 module._pop("1",0); module._pop("2",0)
 ok(party.state.fairground.popped==1 and party.state.roster["2"].points==0,"One balloon cannot reward two players")
 for i in 30: module._pop("1",i)
 ok(not module.finished() and party.state.fairground.wave_pause>0,"First balloon wave clears into a visible replenishment break")
 for wave in range(2,module.BALLOON_WAVES+1):
  module.tick(module.WAVE_BREAK+.1,party._riders())
  for i in module.BALLOONS: module._pop("1",i)
 ok(module.finished() and party.state.fairground.popped==module.BALLOONS*module.BALLOON_WAVES,"Clearing all three balloon waves finishes the round")
 party.state.kind="platform_climb"; party.state.fairground.done=false
 for child in party._world.get_children(): child.free()
 module.build_world()
 b.set_multiplayer_authority(2)
 b.position=module.platform(3); module.tick(.01,{"2":b})
 ok(party.state.roster["2"].step==0,"Remote snapshots cannot skip numbered platforms")
 b.position=module.platform(1); module.tick(.01,{"2":b})
 ok(party.state.roster["2"].step==1,"Remote feet-at-top snapshot scores without host-owned floor contacts")
 var probe:=Jumper.new(); w.add_child(probe)
 probe.position=module.platform(0)+Vector3.UP*.05
 await physics_frame; await physics_frame
 for i in 12:
  probe.velocity=Vector3(0,-.5,0); probe.move_and_slide(); await physics_frame
 ok(probe.is_on_floor(),"Starting platform has a real grounded collider")
 var all_landed:=true
 for step in range(1,module.STEPS+1):
  var target: Vector3=module.platform(step)
  probe.velocity.y=sqrt(2.0*player.GRAVITY*player.JUMP_H)
  var landed:=false
  for frame in 110:
   var delta:=Vector2(target.x-probe.position.x,target.z-probe.position.z)
   var horizontal:=delta.normalized()*minf(6.6,delta.length()*12)
   probe.velocity.x=horizontal.x; probe.velocity.z=horizontal.y
   probe.velocity.y-=player.GRAVITY/60.0
   probe.move_and_slide(); await physics_frame
   if probe.is_on_floor() and absf(probe.position.y-target.y)<.12:
    landed=true; module.tick(1.0/60.0,{"1":probe}); break
  all_landed=all_landed and landed
  if not landed: print("FAILED_PHYSICS_STEP ",step," at ",probe.position," target ",target); break
 ok(all_landed,"Ordinary zero-air-hop capsule physically jumps every numbered platform")
 ok(party.state.roster["1"].step==module.STEPS and module.finished(),"Physical summit landing wins after ordered checkpoints")
 probe.position=Vector3(module.CENTER.x-9.5,module._floor()+.3,module.CENTER.y)
 probe.velocity=Vector3.UP*15.0
 var bounce_landed:=false
 for frame in 240:
  var goal: Vector3=module.platform(0)
  var delta:=Vector2(goal.x-probe.position.x,goal.z-probe.position.z)
  var horizontal:=Vector2.ZERO if probe.position.y<module._floor()+module.START_HEIGHT+.1 else delta.normalized()*minf(6.6,delta.length()*12)
  probe.velocity.x=horizontal.x; probe.velocity.z=horizontal.y; probe.velocity.y-=player.GRAVITY/60.0
  probe.move_and_slide(); await physics_frame
  if probe.is_on_floor() and absf(probe.position.y-goal.y)<.12: bounce_landed=true; break
 ok(bounce_landed,"Deep-fall trampoline launches real capsule beside tower and back onto starting platform")
 probe.free(); party.stop_round(); w.free()
 quit(0 if fails==0 else 1)
