extends "res://../tools/check_b81_party_net.gd"
# b93 Fort Fight over real ENet (run by tools/check_fort_roles_net.py): a guest
# BONKs the host's rider with its own streamed physical bat, mounts and fires its
# turret through the existing validated up-RPCs, and cannot spoof another seat.
var session: Node3D
var live:=false
var guest_id:=""
func check(value: bool,label: String):
 print("FORT_NET93 ",role," ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func barrier(key: String):check(await until(func():return seen(key)),"barrier "+key)
func _physics_process(dt: float) -> bool:
 if live and is_instance_valid(session) and not party.state.is_empty():
  for actor in session.players.get_children():actor._physics_process_body(dt)
  party._physics_process(dt)
 return false
func module() -> RefCounted:return party._game_module().baseball()
func put(actor: Node3D,at: Vector3,facing: Vector3):
 actor.global_position=at;actor.velocity=Vector3.ZERO;actor.rotation.y=atan2(-facing.x,-facing.z)
func run():
 Engine.physics_ticks_per_second=30
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var peer:=ENetMultiplayerPeer.new();var err:=peer.create_server(port,1) if role=="host" else peer.create_client("127.0.0.1",port)
 check(err==OK,"ENet socket opens");get_multiplayer().multiplayer_peer=peer
 check(await until(func():return peer.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED and (not get_multiplayer().get_peers().is_empty() if role=="host" else true)),"actual host and guest connect")
 var guest: int=get_multiplayer().get_peers()[0] if role=="host" else get_multiplayer().get_unique_id();guest_id=str(guest)
 session=SessionWorld.new();session.name="Main";root.add_child(session);current_scene=session
 var fixture: Script=load("res://../tools/party_bots_fixture.gd")
 for id: int in [1,guest]:
  var actor: Node3D=fixture.Human.new();actor.name=str(id);session.players.add_child(actor);actor.set_multiplayer_authority(id);actor._build_visual()
  actor.cam=Camera3D.new();actor.add_child(actor.cam)
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=Vector3(500,1,500);floor.position.y=-.5;floor.add_child(shape);session.add_child(floor)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=session;session.party=party;session.add_child(party);party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":guest_id}]
 if role=="host":
  mark("host_ready");await barrier("guest_ready")
  check(party.start_round("baseball","unity",{"format":"practice","participants":crew}),"host starts two-player Fort Fight")
  freeze();party.state.phase="playing";party.state.elapsed=0;party._clock=0;party._prepare();party._publish();mark("playing")
 else:
  await barrier("host_ready");mark("guest_ready");await barrier("playing")
  check(await until(func():return party.state.get("phase","")=="playing"),"guest receives Fort Fight");freeze()
 var game: RefCounted=module()
 check(game.team_of("1")!=game.team_of(guest_id),"host and guest play on opposite teams")
 live=true
 mark(role+"_live");await barrier(("guest" if role=="host" else "host")+"_live")
 await _bonk(game)
 await _gun(game)
 await _spoof(game)
 await _ring_mount(game)
 await _down_guest(game)
 live=false
 if role=="host":party.stop_round();await barrier("stopped")
 else:check(await until(func():return party.state.is_empty()),"stop propagates");mark("stopped")
 get_multiplayer().multiplayer_peer=null;session.queue_free();await process_frame
 var audio: Node=root.get_node("Audio")
 for voice in audio._pool2d+audio._pool3d:voice.stop();voice.stream=null
 for voice in audio.music.sp:voice.stop();voice.stream=null
 await create_timer(.15).timeout
 print("FORT_NET93_RESULT ",role," failures=",failures);quit(failures)

## Guest swings its own physical bat at the host's rider standing in the arc.
func _bonk(game: RefCounted):
 var team_g=int(game.team_of(guest_id));var spot: Vector3=game.ground(Vector3(0,0,game.BAG_Z))+Vector3.UP*.02
 var face: Vector3=game.forward(team_g)
 if role=="guest":
  var actor: Node3D=session.me();put(actor,spot,face)
  await create_timer(.5).timeout;mark("guest_placed")
  await barrier("victim_placed")
  for attempt in 6:
   if int(party.state.longball.get("bonk_seq",0))>0:break
   await until(func():return float(party.state.elapsed)>=float(party.state.roster[guest_id].swing_ready)+.05)
   put(actor,spot,face);party.rider_action(actor,"use")
   await create_timer(.8).timeout
  check(await until(func():return int(party.state.longball.get("bonk_seq",0))>0),"guest sees its BONK replicate (seq counter)")
  check(party.state.longball.events.any(func(event):return event.kind=="bonk" and str(event.actor)==guest_id),"guest receives the bonk event for its comic pop")
  mark("bonk_seen")
 else:
  await barrier("guest_placed")
  var victim: Node3D=session.players.get_node("1");var attacker: Node3D=session.players.get_node(guest_id)
  # Stand in the guest bat's strike zone (ahead and a little to the bat side).
  var across:=Vector3.UP.cross(face)
  var place:=func():put(victim,attacker.global_position+face*1.05+across*.25,-face);victim.knock_t=0;party.state.roster["1"].tag_immune_until=0.0
  place.call();mark("victim_placed")
  var end:=Time.get_ticks_msec()+9000
  while int(party.state.longball.bonk_seq)==0 and Time.get_ticks_msec()<end:
   if victim.knock_t<=0:place.call()
   await physics_frame
  check(int(party.state.longball.bonk_seq)>0 and str(party.state.longball.events.back().actor)==guest_id,"host awards the guest's streamed-shaft BONK")
  check(int(party.state.longball.by_source.bonk[team_g])==2,"bonk pays +2 to the guest's team")
  check(victim.knock_t>.3 or float(party.state.roster["1"].tag_immune_until)>float(party.state.elapsed),"host rider is knocked down by the remote bat")
  party._publish();await barrier("bonk_seen")

## Guest mounts with Use (round_action_up interact) and holds fire (batting_swing_up refreshes).
func _gun(game: RefCounted):
 var team_g=int(game.team_of(guest_id))
 if role=="guest":
  var actor: Node3D=session.me();actor.knock_t=0
  put(actor,game.turret.mount_point(team_g),game.forward(team_g))
  await create_timer(.3).timeout
  party.rider_action(actor,"interact")
  check(await until(func():return str(game.turret.row(team_g).get("gunner",""))==guest_id),"guest mounts its turret through the validated interact RPC")
  await create_timer(.3).timeout
  check(actor.global_position.distance_to(game.turret.stand_top(team_g))<1.0,"owner pins its mounted rider on the raised seat")
  mark("guest_mounted");await barrier("target_placed")
  var target: Node3D=session.players.get_node("1");var cosmetic:=0
  var swings_before:=int(party.state.roster[guest_id].get("swing_seq",0))
  var end:=Time.get_ticks_msec()+4000
  while Time.get_ticks_msec()<end:
   var aim: Vector3=(target.global_position+Vector3.UP-game.turret.pivot(team_g)).normalized()
   actor.cam_xf=Transform3D(Basis.looking_at(aim,Vector3.UP),actor.global_position+Vector3.UP*2)
   party.rider_action(actor,"use")
   cosmetic=maxi(cosmetic,game.turret.balls.filter(func(ball):return ball.live).size())
   await create_timer(.1).timeout
  check(int(game.turret.row(team_g).get("shot_seq",0))>=10,"guest's held fire replicates the host's turret shot counter")
  check(cosmetic>0,"guest draws the turret stream locally from the replicated fire window")
  check(int(party.state.roster[guest_id].get("swing_seq",0))==swings_before and actor.get_node("PartyBatSwing")._prediction.is_empty(),"mounted fire never starts a predicted bat swing")
  mark("gun_done");await barrier("gun_seen")
  # b95: W/A/S/D steer the guest's own turret; the aim reaches the host only through batting_swing_up.
  Input.action_press("move_left");await create_timer(.5).timeout;Input.action_release("move_left")
  await create_timer(.4).timeout
  var steered: float=game.turret.solve(team_g,game.local_aim(actor))[0]
  check(steered>.4,"guest's A key swings its own turret aim left (yaw %.2f)"%steered)
  end=Time.get_ticks_msec()+1200
  while Time.get_ticks_msec()<end:
   party.rider_action(actor,"use");await create_timer(.1).timeout
  print("FORT_NET93_WASD guest yaw=",steered)
  mark("wasd_done");await barrier("wasd_seen")
 else:
  await barrier("guest_mounted")
  check(str(game.turret.row(team_g).gunner)==guest_id,"host records the guest as the only gunner")
  var victim: Node3D=session.players.get_node("1");victim.knock_t=0;party.state.roster["1"].tag_immune_until=0.0
  var at: Vector3=game.turret.pivot(team_g)+game.forward(team_g)*9;at.y=0.02
  put(victim,at,-game.forward(team_g));var score_before:=int(party.state.longball.by_source.turret[team_g])
  mark("target_placed")
  var swings:=int(party.state.roster[guest_id].swing_seq)
  await barrier("gun_done")
  print("FORT_NET93_GUN shots=",game.turret.row(team_g).shot_seq," accepted=",game.turret.accepted_requests," turret_points=",party.state.longball.by_source.turret)
  check(int(game.turret.row(team_g).shot_seq)>=10 and int(party.state.roster[guest_id].swing_seq)==swings,"guest fire requests drive the turret, never a swing")
  check(int(party.state.longball.by_source.turret[team_g])>score_before,"the guest's barrage knocks the host rider down for points")
  party._publish();mark("gun_seen")
  await barrier("wasd_done")
  print("FORT_NET93_WASD host row yaw=",game.turret.row(team_g).yaw)
  check(float(game.turret.row(team_g).yaw)>.4,"host turret follows the guest's W/A/S/D aim through the validated fire RPC (yaw %.2f)"%float(game.turret.row(team_g).yaw))
  mark("wasd_seen")

## Spoofed / malformed turret traffic is rejected by the host.
func _spoof(game: RefCounted):
 var team_h=int(game.team_of("1"));var team_g=int(game.team_of(guest_id))
 if role=="host":
  var host_rider: Node3D=session.players.get_node("1");host_rider.knock_t=0
  put(host_rider,game.turret.mount_point(team_h),game.forward(team_h))
  var before=game.turret.accepted_requests
  mark("spoof_ready");await barrier("spoof_sent")
  await create_timer(.5).timeout
  check(str(game.turret.row(team_h).gunner)=="","a guest cannot mount another seat's rider (owner-validated RPC)")
  check(game.turret.accepted_requests-before<=3,"a burst of 30 fire RPCs in one frame is rate limited (%d accepted)"%(game.turret.accepted_requests-before))
  check(str(game.turret.row(team_g).gunner)==guest_id,"stale-round and non-unit-aim RPCs change nothing")
  mark("spoof_checked")
 else:
  await barrier("spoof_ready")
  var round_id:=int(party.state.round)
  party.round_action_up.rpc_id(1,"1","interact",round_id,Vector3.FORWARD)
  party.round_action_up.rpc_id(1,guest_id,"interact",round_id-1,Vector3.FORWARD)
  party.round_action_up.rpc_id(1,guest_id,"interact",round_id,Vector3.FORWARD*3)
  for index in 30:party.batting_swing_up.rpc_id(1,round_id,float(party.state.elapsed),game.forward(team_g))
  mark("spoof_sent");await barrier("spoof_checked")

## Review M3: a guest mounting from the edge of the prompt ring stays mounted, and
## hopping off leaves it standing on the ground, not pulled back onto the stand.
func _ring_mount(game: RefCounted):
 var team_g=int(game.team_of(guest_id))
 if role=="guest":
  var actor: Node3D=session.me();actor.knock_t=0
  party.rider_action(actor,"interact")
  check(await until(func():return str(game.turret.row(team_g).get("gunner",""))==""),"guest hops off before the ring test")
  await create_timer(.6).timeout
  var edge: Vector3=game.turret.base(team_g)+game.field.basis.z*(game.RULES.MOUNT_RANGE-.15)*(1 if team_g==0 else -1);edge.y=.02
  put(actor,edge,game.forward(team_g));await create_timer(.4).timeout
  check(game.turret.near_station(guest_id),"guest stands inside the Use prompt ring (%.2f m)"%Vector2(actor.global_position.x-game.turret.base(team_g).x,actor.global_position.z-game.turret.base(team_g).z).length())
  party.rider_action(actor,"interact")
  check(await until(func():return str(game.turret.row(team_g).get("gunner",""))==guest_id),"guest at the ring edge mounts")
  await create_timer(1.2).timeout
  check(str(game.turret.row(team_g).get("gunner",""))==guest_id,"a ring-edge guest mount is not revoked by the host")
  party.rider_action(actor,"interact")
  check(await until(func():return str(game.turret.row(team_g).get("gunner",""))==""),"guest Use hops off")
  await create_timer(1.0).timeout
  check(actor.global_position.y<game.turret.stand_top(team_g).y-.5,"after hopping off the guest stands on the ground (y %.2f)"%actor.global_position.y)
  mark("ring_done")
 else:
  await barrier("ring_done")

## Review M1: while the host has the guest knocked down, its swing, mount and Use are refused.
func _down_guest(game: RefCounted):
 var team_g=int(game.team_of(guest_id))
 if role=="host":
  await barrier("down_ready")
  party.state.roster[guest_id].tag_immune_until=0.0
  var swings:=int(party.state.roster[guest_id].swing_seq)
  check(game.knockdown(guest_id,"1",Vector2.ZERO,1.8),"host knocks the guest down")
  var spot: Vector3=session.players.get_node(guest_id).global_position
  party._publish();mark("guest_down");await barrier("down_tried")
  check(int(party.state.roster[guest_id].swing_seq)==swings,"a knocked-down guest's swing is refused")
  check(str(game.turret.row(team_g).gunner)=="","a knocked-down guest cannot mount the turret")
  check(session.players.get_node(guest_id).global_position.distance_to(spot)<1.0,"a knocked-down guest's Use does not teleport it home")
  mark("down_checked")
 else:
  var actor: Node3D=session.me();put(actor,game.turret.mount_point(team_g),game.forward(team_g))
  await create_timer(.3).timeout;mark("down_ready");await barrier("guest_down")
  await create_timer(.15).timeout
  # Simulate a client that keeps sending actions while its own knockdown plays.
  actor.knock_t=0.0;party.state.roster[guest_id].swing_ready=0.0
  party.rider_action(actor,"use");party.rider_action(actor,"interact");party.round_action_up.rpc_id(1,guest_id,"rescue",int(party.state.round),Vector3.FORWARD)
  await create_timer(.6).timeout;mark("down_tried");await barrier("down_checked")
