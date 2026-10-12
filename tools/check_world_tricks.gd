extends SceneTree
# Lightweight real rider/input-map checks, with no world or character assets.
var RIDER: GDScript
var COOP: GDScript
var fails:=0
class MenuFixture extends Node:
 var title_ui: Control
class MainFixture extends Node:
 var menus: Node
 var travel_pending:=false
 var cutscenes: Node
func _initialize(): call_deferred("run")
func ok(value: bool, label: String):
 print("WORLD_TRICKS ","PASS " if value else "FAIL ",label)
 if not value: fails+=1
func frames():
 for i in 2: await process_frame
func tick(r: Node, count:=1):
 for i in count: r._trick_input(0.05)
func press(action: String="trick"):
 Input.action_press(action)
func release(action: String="trick"):
 Input.action_release(action)
func run():
 RIDER=load("res://../tools/world_tricks_rider_fixture.gd")
 COOP=load("res://coop/coop.gd")
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 # Existing ABI3 installers have no project input action for the new trick.
 ok(not ProjectSettings.has_setting("input/trick"),"trick leaves installer bootstrap input configuration unchanged")
 if InputMap.has_action("trick"): InputMap.erase_action("trick")
 Engine.set_meta("coop_host_device",3)
 var startup = COOP.new()
 ok(InputMap.has_action("trick"),"existing-installer missing action registers during Coop initialization")
 var bindings: Array=InputMap.action_get_events("trick")
 ok(bindings.any(func(e): return e is InputEventKey and e.physical_keycode==KEY_K),"runtime trick registers physical K")
 ok(bindings.any(func(e): return e is InputEventJoypadButton and e.button_index==JOY_BUTTON_RIGHT_STICK and e.device==3),"registration precedes restored nonzero host narrowing")
 var count: int=bindings.size()
 COOP._ensure_trick_action()
 ok(InputMap.action_get_events("trick").size()==count,"runtime registration is idempotent")
 startup._widen_p1()
 startup.free()
 Engine.remove_meta("coop_host_device")
 ok(InputMap.action_get_events("trick").any(func(e): return e is InputEventJoypadButton and e.device==-1),"runtime original pad binding restores to all devices on teardown")
 InputMap.action_erase_events("trick")
 var custom:=InputEventKey.new()
 custom.physical_keycode=KEY_L
 InputMap.action_add_event("trick",custom)
 COOP._ensure_trick_action()
 ok(InputMap.action_get_events("trick").size()==1 and InputMap.action_get_events("trick")[0]==custom,"runtime registration preserves existing custom action bindings")
 InputMap.erase_action("trick")
 COOP._ensure_trick_action()
 var r = RIDER.new()
 r.name="1"
 root.add_child(r)
 r.process_mode=Node.PROCESS_MODE_DISABLED
 for mode in ["bike","ebike","cargo_bike","bmx","scooter","longboard"]:
  r.mode=mode
  r.floor_fixture=true
  var before:=Vector3(3,2,-5)
  r.velocity=before
  var hops: int=r.air_hops_used
  press()
  tick(r,60)
  ok(r.trick_kind==("manual" if mode=="longboard" else "wheelie") and is_equal_approx(r.trick_balance,1),"held balance stays up on "+mode)
  r.animate_trick(3.0)
  ok(r.trick_kind!="" and not r.visual.transform.is_equal_approx(Transform3D.IDENTITY),"held pose outlasts scripted duration")
  ok(r.velocity==before and r.air_hops_used==hops,"trick leaves physics and hop count unchanged")
  var base: Transform3D=r._trick_base
  release()
  tick(r)
  ok(r.trick_balance>0 and r.trick_balance<1,"release eases balance down")
  tick(r,10)
  ok(r.trick_kind=="" and r.visual.transform.is_equal_approx(base),"release restores original mesh transform")
  await frames()
 for mode in ["bike","scooter","longboard","skates"]:
  r.mode=mode
  r.floor_fixture=false
  await frames()
  press()
  tick(r)
  ok(r.trick_kind in (["twirl"] if mode=="skates" else ["tabletop","superman"]),"air click chooses trick on "+mode)
  release()
  r.animate_trick(0.2)
  r.floor_fixture=true
  tick(r)
  ok(r.trick_kind=="" and r.visual.transform.is_equal_approx(r._trick_base),"landing ends air pose cleanly")
  await frames()
 for mode in ["walk","jetpack","plane","trishaw"]:
  r.mode=mode
  press()
  tick(r)
  ok(r.trick_kind=="","unsupported mode ignores trick: "+mode)
  release()
 r.mode="bike"
 for guard in ["parked","indoors","party_locked"]:
  r.set(guard,true)
  press()
  tick(r)
  ok(r.trick_kind=="","trick blocked while "+guard)
  r.set(guard,false)
  release()
 r.knock_t=1
 press()
 tick(r)
 ok(r.trick_kind=="","knockdown blocks trick")
 r.knock_t=0
 r.water_fixture=true
 tick(r)
 ok(r.trick_kind=="","swimming/gliding blocks trick")
 r.water_fixture=false
 release()
 press()
 tick(r,5)
 r.parked=true
 tick(r)
 ok(r.trick_kind=="" and not r.trick_controlled,"parking cancels active direct trick")
 r.parked=false
 release()
 var main:=MainFixture.new()
 main.name="Main"
 root.add_child(main)
 var menu:=MenuFixture.new()
 main.add_child(menu)
 main.menus=menu
 menu.title_ui=Control.new()
 menu.add_child(menu.title_ui)
 press()
 tick(r)
 ok(r.trick_kind=="","visible menu blocks tricks")
 release()
 main.free()
 # Actual copied controller events must stay owned by their rider.
 InputMap.erase_action("trick")
 var coop = COOP.new()
 coop._claim_host(0)
 coop._make_actions(2,2)
 ok(InputMap.has_action("p2_trick") and InputMap.action_get_events("p2_trick").any(func(e): return e is InputEventJoypadButton and e.button_index==JOY_BUTTON_RIGHT_STICK and e.device==2),"missing runtime action is registered before guest action cloning")
 var guest = RIDER.new()
 guest.name="2"
 guest.coop_index=2
 guest.input_prefix="p2_"
 root.add_child(guest)
 guest.process_mode=Node.PROCESS_MODE_DISABLED
 guest.mode="bike"
 var event:=InputEventJoypadButton.new()
 event.device=2
 event.button_index=JOY_BUTTON_RIGHT_STICK
 event.pressed=true
 Input.parse_input_event(event)
 Input.flush_buffered_events()
 tick(guest,5)
 tick(r,5)
 ok(guest.trick_kind=="wheelie" and r.trick_kind=="","guest R3 affects only guest rider")
 var up: InputEventJoypadButton=event.duplicate()
 up.pressed=false
 Input.parse_input_event(up)
 Input.flush_buffered_events()
 tick(guest,10)
 ok(guest.trick_kind=="","guest button release clears its balance pose")
 # The host R3 binding must work without driving the guest's balance pose.
 var host_event:=InputEventJoypadButton.new()
 host_event.device=0
 host_event.button_index=JOY_BUTTON_RIGHT_STICK
 host_event.pressed=true
 Input.parse_input_event(host_event)
 Input.flush_buffered_events()
 tick(r,5)
 tick(guest,5)
 ok(r.trick_kind=="wheelie" and guest.trick_kind=="","runtime host R3 affects only host rider")
 var host_up: InputEventJoypadButton=host_event.duplicate()
 host_up.pressed=false
 Input.parse_input_event(host_up)
 Input.flush_buffered_events()
 tick(r,10)
 ok(r.trick_kind=="","runtime host R3 releases its balance pose")
 # Remote animation consumes the replicated pose rather than reading local buttons.
 var remote = RIDER.new()
 remote.name="3"
 root.add_child(remote)
 remote.process_mode=Node.PROCESS_MODE_DISABLED
 remote.set_multiplayer_authority(3)
 remote.mode="bike"
 r.mode="bike"
 press()
 tick(r,5)
 r.animate_trick(0.2)
 for property in ["trick_kind","trick_time","trick_duration","trick_controlled","trick_balance"]: remote.set(property,r.get(property))
 remote.animate_trick(0.05)
 ok(remote.visual.transform.is_equal_approx(r.visual.transform),"replicated balance matches local wheelie visual")
 remote.stop_trick()
 ok(remote.visual.transform.is_equal_approx(Transform3D.IDENTITY),"remote trick reset restores mesh base")
 release()
 r.stop_trick()
 r.start_trick("wheelie",0.4)
 press()
 tick(r,10)
 ok(not r.trick_controlled and r.trick_balance==0,"direct control preserves activity scripted tricks")
 r.animate_trick(0.5)
 ok(r.trick_kind=="","scripted trick still expires normally")
 release()
 var config: SceneReplicationConfig=r.get_node("Sync").replication_config
 for property in ["trick_kind","trick_time","trick_duration","trick_controlled","trick_balance"]:
  ok(config.get_properties().has(NodePath(".:"+property)),"remote visuals replicate "+property)
 coop._drop_actions(2)
 coop._widen_p1()
 coop.free()
 if Engine.has_meta("coop_host_device"): Engine.remove_meta("coop_host_device")
 print("WORLD_TRICKS COMPLETE failures=",fails)
 quit(int(fails>0))
