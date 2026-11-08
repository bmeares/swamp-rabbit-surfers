extends SceneTree
# Actual Player input edges and the real bot snapshot transport, isolated from
# scoring so this contract can be reviewed independently of Soccer's tuning.
class Party extends Node:
 var main: Node
 var state: Dictionary={"kind":"soccer","round":1,"phase":"playing"}
 var actions: Array=[]
 var _arena_camera: Node
 func active() -> bool:return true
 func drive_config(_rider: Node,base: Dictionary) -> Dictionary:return base
 func rider_action(_rider: Node,action: String):actions.append(action)
 func _authority() -> bool:return false
class Main extends Node:
 var menus: Node
 var map: Control
 var lifestyle: Node
 var content: Node
 var travel: Control
 var menu: Control
 var shop: Control
 var rider: Node
 func me() -> Node:return rider
var rider: Node3D
var party: Node
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("MOVE88_INPUT ","PASS " if ok else "FAIL ",label)
func step():
 await physics_frame
 rider._physics_process_body(1.0/60)
func click(pressed: bool):
 var event:=InputEventMouseButton.new();event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed
 rider._unhandled_input(event)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var feel:=load("res://player/feel_prefs.gd");feel.set_reduce_motion(true)
 var main:=Main.new();main.name="Main";root.add_child(main)
 party=Party.new();party.name="Party";party.main=main;main.add_child(party)
 var body:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=WorldBoundaryShape3D.new();body.add_child(shape);root.add_child(body)
 rider=load("res://player/player.gd").new();rider.name="1";root.add_child(rider);rider.set_physics_process(false);rider.party_stats={"hops":1};main.rider=rider
 await step();party.actions.clear();click(true);await step();click(false);await step()
 check(party.actions==["use","use_release"],"PC left click passes exactly one press and release to Soccer")
 party.actions.clear();Input.action_press("gear");await step();Input.action_release("gear");await step()
 check(party.actions==["use","use_release"],"controller and touch fire action produce the same charge/release contract")
 party.actions.clear();Input.action_press("gear");await step();await step();await step();Input.action_release("gear");await step()
 check(party.actions==["use","use_release"],"holding fire does not repeatedly restart the charge")
 party.state.kind="platform_climb";party.actions.clear();click(true);await step();click(false);await step()
 check(party.actions==["use"],"release actions are scoped to Soccer and cannot duplicate blaster shots")
 party.state.kind="soccer";party.actions.clear();click(false);rider.party_locked=true;await step();rider.party_locked=false;await step()
 check(party.actions.is_empty() and not rider._mouse_fire_release_pending,"a release canceled by a round lock cannot fire on the next frame")
 rider._mouse_fire_release_pending=true;rider._mouse_fire_release_tick=Engine.get_physics_frames()-4
 check(not rider.party_fire_released(),"a stale mouse release never reaches gameplay")
 rider.coop_index=2;rider.input_prefix="p2_"
 if not InputMap.has_action("p2_gear"):InputMap.add_action("p2_gear")
 Input.action_press("gear");await physics_frame
 check(not rider.party_fire_pressed(),"a second local rider ignores the first player's fire action")
 Input.action_release("gear");Input.action_press("p2_gear");await physics_frame
 check(rider.party_fire_pressed(),"a second local rider receives its own mapped fire edge")
 Input.action_release("p2_gear");await physics_frame
 check(rider.party_fire_released(),"a second local rider receives its own mapped release edge")
 rider.coop_index=0;rider.input_prefix=""
 var manager: Node3D=load("res://party/party_bots.gd").new();manager.party=party;main.add_child(manager);manager.set_physics_process(false)
 var card: Dictionary={"id":"bot1","type":"bot","appearance":rider.appearance.duplicate(true),"difficulty":"normal","vehicle":"bike","build":"balanced","name":"Motion bot"}
 manager._reconcile({"bot1":card})
 var bot: Node3D=manager.actors.bot1;bot.set_physics_process(false)
 bot.motion_hint=Vector2(-3,0);bot._dive_t=.65;bot._dive_floor_time=.12
 var snapshots: Dictionary=manager.poses()
 check(snapshots.bot1.motion==Vector2(-3,0) and snapshots.bot1.dive==Vector2(.65,.12),"real bot snapshots include the contact phase and airborne pose hint")
 bot._dive_t=0;bot._dive_floor_time=-1;bot.motion_hint=Vector2.ZERO;bot.set_multiplayer_authority(2)
 manager.receive({"roster":{"bot1":{"bot":true,"bot_card":card}},"bot_poses":snapshots})
 check(is_equal_approx(bot._dive_t,.65) and is_equal_approx(bot._dive_floor_time,.12) and bot.motion_hint==Vector2(-3,0),"real bot receive restores the owner's physical presentation")
 check(bot.get_node_or_null("PartyDivePose")!=null,"a late snapshot starts the remote dive presentation")
 bot._physics_process(.05)
 check(bot._dive_t<.65 and bot._dive_floor_time>.12,"remote bot presentation advances between snapshots")
 bot.controls={"gear":0};bot._previous_controls={"gear":1}
 check(bot._ijr("gear"),"bot synthetic controls expose a real release edge")
 bot._previous_controls={"gear":0}
 check(not bot._ijr("gear"),"a released bot control produces no repeated edge")
 var config: SceneReplicationConfig=rider.get_node("Sync").replication_config
 check(config.has_property(NodePath(".:motion_hint")) and config.has_property(NodePath(".:_dive_t")) and config.has_property(NodePath(".:_dive_floor_time")),"human co-op replication carries the same grounded and dive contact state")
 Input.action_release("gear");Input.action_release("p2_gear");manager.clear();main.free();rider.free();await process_frame
 print("MOVE88_INPUT_RESULT ",checks-failures,"/",checks);quit(int(failures>0))
