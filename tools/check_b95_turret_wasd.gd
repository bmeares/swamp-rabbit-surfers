extends "res://../tools/check_b81_launch_off.gd"
# b95 owner playtest: a mounted Fort Fight gunner steers the turret with W/A/S/D (or that seat's own
# left stick), while the mouse / right stick / touch look keeps aiming too. Real rider rigs, the real
# follow camera (_follow_cam) and the real module tick + pin. Guest RPC path: check_fort_roles_net.gd.
var game: RefCounted
func check(value: bool,label: String):
 checks+=1;print("TURRET_WASD ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func step(n: int,dt:=1.0/60):
 for index in n:
  party.state.elapsed+=dt;party._clock=party.state.elapsed
  for rider in party._riders().values():rider._physics_process_body(dt) # real movement + follow camera
  game.tick(dt,party._riders())
  for rider in party._riders().values():game.prepare_rider(rider)
  await physics_frame
func aim(id: String) -> Array:
 return game.turret.solve(game.team_of(id),game.local_aim(party._riders()[id]))
func mount(id: String):
 var rider: Node3D=party._riders()[id];var team:=int(game.team_of(id))
 var at: Vector3=game.turret.mount_point(team);rider.global_position=at;rider.velocity=Vector3.ZERO;rider.knock_t=0
 var f: Vector3=game.forward(team);rider.rotation.y=atan2(-f.x,-f.z);rider.cam_yaw=0.0;rider.cam_pitch=deg_to_rad(rider.CAM_PITCH0)
 check(game.turret.mount(id),"seat %s mounts its team's turret"%id)
func hold(action: String,frames: int,strength:=1.0):
 Input.action_press(action,strength);await step(frames);Input.action_release(action);await step(1)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fx=load("res://../tools/party_bots_fixture.gd")
 await setup(2);game=party._game_module().baseball()
 var seats: Array=main.local_riders();var p1: String=party._id(seats[0]);var p2: String=party._id(seats[1]);var seat2: Node3D=seats[1]
 check(game.team_of(p1)!=game.team_of(p2),"the two seats play on opposite teams (one turret each)")
 # Seat 2 is a couch seat: its actions carry its own prefix (coop.gd _make_actions), never P1's keys.
 seat2.input_prefix="p2_" # (coop_index stays: it also keys the seat id in this fixture)
 for action in ["move_left","move_right","move_forward","move_back"]:
  if not InputMap.has_action("p2_"+action):InputMap.add_action("p2_"+action,.2)
 mount(p1);mount(p2)
 await step(20)
 # 1. A look offset (mouse drag / right stick / touch) holds still: no runaway to the yaw stop.
 var rider: Node3D=party._riders()[p1];rider.cam_yaw=.3
 await step(30);var early: float=aim(p1)[0]
 await step(60);var late: float=aim(p1)[0]
 print("TURRET_WASD drift early=",early," late=",late," limit=",game.turret.YAW_LIMIT)
 check(absf(late-early)<.03 and absf(late-.3)<.06,"a look offset gives a steady aim (%.2f -> %.2f rad), not a slow slew to the stop"%[early,late])
 # 2. W/A/S/D steer the mounted seat's aim.
 var start: Array=aim(p1)
 await hold("move_left",30)
 await step(20);var left: Array=aim(p1)
 check(left[0]>start[0]+.35,"A swings the turret left (yaw %.2f -> %.2f)"%[start[0],left[0]])
 await hold("move_right",60)
 await step(20);var right: Array=aim(p1)
 check(right[0]<left[0]-.6,"D swings it right (yaw %.2f -> %.2f)"%[left[0],right[0]])
 await hold("move_right",120)
 await step(20)
 check(absf(aim(p1)[0]+game.turret.YAW_LIMIT)<.03,"holding D stops at the turret's yaw limit (%.2f)"%aim(p1)[0])
 await hold("move_left",20)
 await step(20)
 check(aim(p1)[0]>-game.turret.YAW_LIMIT+.2,"A turns straight back from the stop: no wind-up past the limit")
 var low: Array=aim(p1)
 await hold("move_forward",40)
 await step(20);var high: Array=aim(p1)
 check(high[1]>low[1]+.2,"W raises the barrel (pitch %.1f -> %.1f deg)"%[rad_to_deg(low[1]),rad_to_deg(high[1])])
 await hold("move_back",40)
 await step(20)
 check(aim(p1)[1]<high[1]-.2,"S lowers it (pitch %.1f deg)"%rad_to_deg(aim(p1)[1]))
 check(rider.global_position.distance_to(game.turret.seat(game.team_of(p1),aim(p1)[0]))<.05,"W/A/S/D never walk the gunner off the seat")
 # 3. Holding fire sends the steered aim: the host's turret row follows.
 await hold("move_left",25)
 await step(10);var steered: Array=aim(p1)
 Input.action_press("gear");await step(6);Input.action_release("gear");await step(1)
 var row: Dictionary=game.turret.row(game.team_of(p1))
 check(absf(float(row.yaw)-steered[0])<.05 and absf(float(row.pitch)-steered[1])<.05,"fire uses the W/A/S/D aim (row %.2f/%.2f vs %.2f/%.2f)"%[row.yaw,row.pitch,steered[0],steered[1]])
 # 4. The right stick (and so mouse / touch look, same path) still aims while mounted.
 var before: float=aim(p1)[0]
 await hold("look_right",30)
 await step(30)
 check(aim(p1)[0]<before-.2,"right-stick look still turns the turret (%.2f -> %.2f)"%[before,aim(p1)[0]])
 rider._mouse_look=Vector2(-320,0);before=aim(p1)[0];await step(30)
 check(aim(p1)[0]>before+.2,"a mouse drag still turns the turret (%.2f -> %.2f)"%[before,aim(p1)[0]])
 # 5. Couch seats steer only their own turret with their own actions.
 var seat1: float=aim(p1)[0];var other: float=aim(p2)[0]
 await hold("p2_move_right",30)
 await step(60) # the follow camera eases onto the new heading
 check(aim(p2)[0]<other-.3 and absf(aim(p1)[0]-seat1)<.02,"seat 2's own stick steers its turret and leaves P1's alone")
 other=aim(p2)[0]
 await hold("move_left",20)
 await step(20)
 check(absf(aim(p2)[0]-other)<.02,"P1's W/A/S/D never steer seat 2")
 # 6. Bots keep their own aim.
 party._riders()[p2].set_meta("bot_aim",game.forward(game.team_of(p2)));other=float(game.turret.row(game.team_of(p2)).yaw)
 await hold("p2_move_left",20)
 check(float(game.turret.row(game.team_of(p2)).yaw)==other and party._riders()[p2].get_meta("bot_aim")==game.forward(game.team_of(p2)),"a bot gunner ignores stick input")
 party._riders()[p2].remove_meta("bot_aim")
 # 7. The control hint follows the device last used.
 var prompts=load("res://ui/input_prompts.gd");var was: String=prompts.last_device
 prompts.last_device="kb"
 var entries: Array=party._game_module().hud_entries(rider)
 var keys: Array=entries.map(func(entry):return prompts.key(entry[0]))
 print("TURRET_WASD kb entries=",entries," keys=",keys," status=",party.rider_status(rider))
 check(keys.has("WASD") and party.rider_status(rider).contains("WASD"),"a keyboard gunner sees W A S D as the aim keys")
 prompts.last_device="pad"
 keys=party._game_module().hud_entries(rider).map(func(entry):return prompts.key(entry[0]))
 print("TURRET_WASD pad keys=",keys," status=",party.rider_status(rider))
 check(not keys.has("WASD") and not party.rider_status(rider).contains("WASD"),"a gamepad gunner sees sticks, not keys")
 prompts.last_device=was
 game.turret.dismount(p1,false);await step(2)
 var walking: Array=party._game_module().hud_entries(rider)
 check(walking==load("res://party/kinds/baseball.gd").descriptor().hud,"off the turret the normal Fort Fight hints return")
 await clear()
 print("TURRET_WASD RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
