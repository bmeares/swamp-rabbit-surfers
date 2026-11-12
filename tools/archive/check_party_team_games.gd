extends "res://../tools/check_party.gd"
# ARCHIVED b93: Capture the Flag-first team checks (CTF unreachable since 2.56); soccer team play is covered by check_b88_soccer and check_b93_soccer_plays.
const BONKS=preload("res://party/bonks.gd")
class VisibleRider extends Rider:
 var visual: Node3D
 func _ready():
  visual=Node3D.new()
  add_child(visual)
  var sk:=Skeleton3D.new()
  sk.add_bone("upper_arm_l")
  sk.add_bone("thigh_l")
  sk.set_bone_pose_rotation(0,Quaternion(Vector3.UP,.42))
  visual.add_child(sk)
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var w:=World.new()
 root.add_child(w)
 var a:=VisibleRider.new()
 a.name="1"
 var b:=VisibleRider.new()
 b.name="2"
 a.allowed=["walk","bike","ebike","skates","jetpack"]
 w.players.add_child(a)
 w.players.add_child(b)
 var party: Node=PARTY.new()
 party.main=w
 w.add_child(party)
 party.set_physics_process(false)
 var humans: Array=[{"type":"human","id":"1"},{"type":"human","id":"2"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]
 ok(party.start_round("ctf","falls",{"participants":humans,"score_target":3}),"CaptureFlag starts through actual competition dispatch")
 party.state.phase="playing"
 ok(a.allowed==["walk","bike"] and a.party_stats.vehicles,"CTF offers only the chosen wheel and walking")
 a.mode="walk"
 party._prepare()
 ok(a.mode=="walk" and not a.allowed.has("ebike"),"prepare preserves walking without broadening the match loadout")
 var driving: Dictionary=party.drive_config(a,load("res://player/player.gd").MODES.walk)
 ok(is_equal_approx(driving.speed,4.8),"team vehicle switches use balanced per-vehicle stats")
 var module=party._game_module()
 var game: Dictionary=party.state.team_game
 ok(party.state.roster["1"].team==0 and party.state.roster["2"].team==1,"human teams assigned consistently")
 a.position=module._base(1)
 b.position=module._base(1)+Vector3(0,0,5)
 module.tick(.1,party._riders())
 ok(game.flags[1].carrier=="1","opponent flag attaches to capturing rider")
 a.rotation.y=PI/2
 module.sync_visuals()
 var carried: Vector3=module.flags[1].position-a.global_position
 ok(absf(carried.dot(a.global_basis.x)-.58)<.001 and is_equal_approx(module.flags[1].rotation.y,a.rotation.y),"carried flag follows heading close beside rider torso")
 a.position=module._base(0)+Vector3(1,0,12)
 module.tick(.1,party._riders())
 ok(game.scores[0]==0,"carried flag cannot score just outside the marked end zone")
 a.position=module._base(0)+Vector3(-3,0,12)
 module.tick(.1,party._riders())
 ok(game.scores[0]==1 and game.flags[1].home,"bringing enemy flag to end zone corner scores and resets flags")
 game.reset=0.0
 a.position=module._base(1)
 b.position=module._base(0)
 module.tick(.1,party._riders())
 a.position=module._base(0)
 b.position=module._base(0)+Vector3(0,0,6)
 module.tick(.1,party._riders())
 ok(game.scores[0]==2,"capture scores even while our own flag is stolen")
 game.reset=0.0
 game.flags[0].home=false
 game.flags[0].at=[b.position.x,b.position.y,b.position.z]
 var defender_goal: Vector3=module.bot_goal("1",a)
 game.flags[1].carrier="teammate"
 defender_goal=module.bot_goal("1",a)
 var own_stolen: Vector3=Vector3(game.flags[0].at[0],game.flags[0].at[1],game.flags[0].at[2])
 ok(defender_goal==own_stolen,"noncarrier defends by pursuing enemy carrying our flag")
 game.flags[1].carrier="1"
 a.knock_t=1.0
 module.tick(.1,party._riders())
 ok(game.flags[1].carrier=="" and not game.flags[1].home,"bonk drops carried enemy flag")
 a.knock_t=0
 b.position=Vector3(game.flags[1].at[0],game.flags[1].at[1],game.flags[1].at[2])
 module.tick(.1,party._riders())
 ok(game.flags[1].home,"teammate touching dropped flag returns it")
 game.flags[0]=module._flag(0)
 a.position=module._base(1)
 b.position=module._base(1)+Vector3(0,0,5)
 module.tick(.1,party._riders())
 party._action("1","interact")
 ok(game.flags[1].carrier=="" and game.scores[0]==2,"rescue drops carried flag and cannot teleport-capture")
 game.flags[1]=module._flag(1)
 a.position=module._base(1)
 module.tick(.1,party._riders())
 a.position=Vector3(module.CENTER.x-module.HALF_LENGTH-6,1.2,module.CENTER.y)
 module.tick(.1,party._riders())
 ok(game.flags[1].carrier=="" and game.flags[1].at[0]>=module.CENTER.x-module.HALF_LENGTH,"field respawn drops flag at reachable boundary without teleporting it")
 ok(a.position.distance_to(module.spawn("1",0))<.1,"leaving field respawns at safe team base")
 party.stop_round()
 ok(party.start_round("soccer","falls",{"participants":humans,"score_target":3}),"Soccer starts through actual competition dispatch")
 party.state.phase="playing"
 module=party._game_module()
 game=party.state.team_game
 a.position=Vector3(-950,1.2,-455)
 b.position=Vector3(-950,1.2,-448)
 a.rotation.y=-PI/2
 party._action("1","use")
 ok(game.ball_velocity[0]>18 and game.last_touch=="1","Use kicks ball toward facing direction")
 # A farther CPU cannot override a closer human merely by iterating last.
 party.state.roster["1"].ready=0; party.state.roster["2"].ready=0
 a.position=Vector3(-950.4,0,-455); b.position=Vector3(-948.8,0,-455)
 game.ball=[-950.0,-.75,-455.0]; game.ball_velocity=[0.0,0.0]
 module._ball_tick(.01,{"1":a,"2":b})
 ok(game.last_touch=="1" and game.ball_velocity[0]>0,"closest rider controls dribble without CPU roster-order priority")
 b.position=Vector3(-950,1.2,-448)
 game.ball=[module.CENTER.x+module.HALF_LENGTH-1,.45,module.CENTER.y]
 game.ball_velocity=[20.0,0.0]
 a.position=Vector3(-960,1.2,-460)
 module.tick(.2,party._riders())
 ok(game.scores[0]==1 and game.ball[0]==-950 and game.reset>0,"swept soccer goal scores for attacking team and resets ball")
 game.reset=0
 game.ball=[module.CENTER.x+module.HALF_LENGTH-1,.45,module.CENTER.y+module.GOAL_HALF_WIDTH+2.5]
 game.ball_velocity=[20.0,0.0]
 module.tick(.2,party._riders())
 ok(game.scores[0]==1 and game.ball_velocity[0]<0,"outside goal opening bounces without phantom score")
 game.scores=[3,0]
 ok(module.finished() and module.ahead("1","2"),"team target and standings finish match")
 party.state.roster["1"].points=3
 party.state.roster["2"].points=0
 ok(party._ahead("1","2"),"competition ranking delegates team score")
 party.stop_round()
 # Contacts are shared by Party/FreePlay and never change physics themselves.
 var contacts=BONKS.new()
 a.position=Vector3.ZERO
 b.position=Vector3(1,0,0)
 a.velocity=Vector3(10,0,0)
 b.velocity=Vector3.ZERO
 var events: Array=contacts.contacts({"1":a,"2":b},.1)
 ok(events.size()==1 and events[0].attacker=="1" and not events[0].stomp,"moving ram produces one harmless bonk event")
 ok(contacts.contacts({"1":a,"2":b},.1).is_empty(),"pair cooldown prevents repeated rapid bonks")
 a.position=Vector3(0,1.2,0)
 a.velocity=Vector3(0,-3,0)
 events=contacts.contacts({"1":a,"2":b},1.2)
 ok(events.size()==1 and events[0].stomp,"descending jump makes a stomp bonk")
 var before: Vector3=a.velocity
 BONKS.flop(a,Vector2.RIGHT)
 var pose: Node=a.get_node("PartyBonkPose")
 pose._process(.2)
 var cloned_sk: Skeleton3D=pose.skeletons[0]
 ok(not a.visual.visible and absf(pose.rotation.z)>.1 and not cloned_sk.get_bone_pose_rotation(0).is_equal_approx(Quaternion.IDENTITY),"visual flop tumbles actual rider skeleton and loosens arms")
 ok(a.velocity==before,"ragdoll visual leaves collision physics untouched")
 var expected: Quaternion=Quaternion(Vector3.UP,.42)
 pose._process(1.699)
 ok(cloned_sk.get_bone_pose_rotation(0).is_equal_approx(expected),"ragdoll returns to captured bone pose without identity reset")
 pose.finish()
 ok(not pose.copy.visible and a.get_node_or_null("PartyBonkPose")==null,"finish hides deferred clone and releases pose ownership immediately")
 ok(a.visual.visible,"flop restores original mesh immediately on finish")
 w.queue_free()
 print("PARTY_TEAM_GAMES failures=",fails)
 quit(1 if fails else 0)
