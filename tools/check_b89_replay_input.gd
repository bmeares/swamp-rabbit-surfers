extends "res://../tools/check_b81_party_ui.gd"
# Real viewport dispatch exercises ControllerUI and GUI activation as well as
# the replay handler. Calling _input alone misses hidden result-button leaks.
var ui: Node
var replay: Node
var clip: Dictionary
var round_id: int

func check(value: bool,label: String,detail: Variant=""):
 checks+=1
 print("B89_REPLAY_INPUT ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1

func dispatch_pad(device: int,button: int):
 for pressed in [true,false]:
  var event:=InputEventJoypadButton.new();event.device=device;event.button_index=button;event.pressed=pressed
  root.push_input(event);await frames(1)

func dispatch_key(keycode: Key):
 for pressed in [true,false]:
  var event:=InputEventKey.new();event.keycode=keycode;event.pressed=pressed
  root.push_input(event);await frames(1)

func begin_clip():
 replay.begin(clip);await frames(1);ui._process(.2)

func run():
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 root.size=Vector2i(1280,720)
 fixture=load("res://../tools/party_bots_fixture.gd")
 await setup(2)
 party.start_round("soccer","unity",{"format":"practice","participants":[{"id":"1","type":"human"},{"id":"local2","type":"human"}]})
 party._prepare();party.state.phase="playing";party.set_physics_process(false)
 for actor in main.local_riders():
  var visual:=Node3D.new();actor.add_child(visual);actor.visual=visual
  var mesh:=MeshInstance3D.new();mesh.mesh=BoxMesh.new();visual.add_child(mesh)
 var moments: Node=party.moments();moments.reset()
 for sample in 8:moments.tick(.14,party._riders())
 moments.record("1","goal",1);clip=moments.finish().replay
 party._finish();party._show_result_controls();round_id=int(party.state.round)
 replay=load("res://party/moment_replay.gd").new();replay.party=party;party.add_child(replay);party._replay=replay;replay.set_process(false)
 ui=root.get_node("ControllerUI");ui.process_mode=Node.PROCESS_MODE_ALWAYS;ui.set_process(true);ui.set_process_input(true)
 await begin_clip()
 var prior_size:=root.size;var prior_ui:=root.content_scale_factor
 root.size=Vector2i(1920,1080);root.content_scale_factor=1.32;await frames(2)
 replay._process(0);await frames(2)
 var wanted:=Vector2(root.size)-Vector2(0,122*root.get_final_transform().y.length())
 var pixel_error: Vector2=(Vector2(replay._viewport.size)-wanted).abs()
 check(pixel_error.x<=1 and pixel_error.y<=1,"highlight resizes to physical 1080p pixels with enlarged UI",[replay._viewport.size,wanted])
 root.size=prior_size;root.content_scale_factor=prior_ui;await frames(2);replay._process(0)
 check(ui.screen()==replay and ui.blocks_gameplay(),"active highlight owns the real ControllerUI screen")
 check(root.gui_get_focus_owner()==null,"periodic controller focus cannot select hidden result actions")
 await dispatch_pad(41,JOY_BUTTON_A)
 check(replay.active() and party.state.round==round_id and party.state.phase=="results","unjoined A cannot activate Play again through GUI dispatch")
 await dispatch_pad(41,JOY_BUTTON_B);await dispatch_pad(41,JOY_BUTTON_START)
 check(replay.active() and not is_instance_valid(party.panel) and party.state.round==round_id,"unjoined Back and Start cannot open underlying menus")
 var motion:=InputEventJoypadMotion.new();motion.device=41;motion.axis=JOY_AXIS_LEFT_Y;motion.axis_value=1
 root.push_input(motion);await frames(1)
 await dispatch_key(KEY_DOWN);await dispatch_key(KEY_TAB)
 ui._process(.2)
 check(replay.active() and root.gui_get_focus_owner()==null,"pad motion and keyboard navigation cannot focus hidden results")
 # Even a stale focused result control cannot accept a foreign controller.
 party._results_controls.get_child(0).grab_focus()
 await dispatch_pad(41,JOY_BUTTON_A)
 check(replay.active() and party.state.round==round_id,"modal consumes unjoined acceptance even with stale GUI focus")
 root.gui_get_focus_owner().release_focus()
 await dispatch_pad(1,JOY_BUTTON_A)
 check(not replay.active() and party.state.round==round_id and party.state.phase=="results","joined local A skips exactly the highlight without starting a rematch")
 check(ui.screen()==party._results_scroll and root.gui_get_focus_owner()!=null,"skip restores the current results screen and focus")
 await begin_clip();await dispatch_key(KEY_ENTER)
 check(not replay.active() and party.state.round==round_id,"Enter press and release skip without clicking Play again")
 await begin_clip();await dispatch_key(KEY_ESCAPE)
 check(not replay.active() and not is_instance_valid(party.panel) and party.state.round==round_id,"Escape skips without opening the Party menu")
 await begin_clip()
 var skip: Button=replay._layer.find_children("*","Button",true,false)[0]
 check(skip.focus_mode==Control.FOCUS_NONE,"pointer Skip cannot acquire pad focus")
 var at:=skip.get_global_rect().get_center()
 for pressed in [true,false]:
  var click:=InputEventMouseButton.new();click.button_index=MOUSE_BUTTON_LEFT;click.pressed=pressed;click.position=at;click.global_position=at
  root.push_input(click);await frames(1)
 check(not replay.active() and party.state.round==round_id,"real mouse click still dismisses the highlight")
 ui.process_mode=Node.PROCESS_MODE_DISABLED
 main.queue_free();await frames(2)
 print("B89_REPLAY_INPUT_RESULT checks=",checks," failures=",failures)
 quit(1 if failures else 0)
