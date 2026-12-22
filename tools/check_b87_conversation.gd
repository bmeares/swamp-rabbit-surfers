extends SceneTree
# Real conversation controls/camera and actual joypad A/B across desktop/phone
# sizes, Largest captions, child bones and scaled adults. No world bake/GPU needed.
# XDG_DATA_HOME=/tmp/srs-conversation-qa godot --headless --path game --audio-driver Dummy \
#   --script ../tools/check_b87_conversation.gd [-- --touch]

const A11Y=preload("res://ui/a11y_prefs.gd")
var errors:=0
var checks:=0
class Rider extends CharacterBody3D:
 var mode:="bike"
 var hold_clip:=""
 var parked:=false
 func ground_for_conversation():pass
class Menus extends Node:
 var title_ui=null
 var pause_ui=null
 func touch_theme(_dp):return load("res://ui/menus.gd").make_theme()
class Host extends Node3D:
 var menus: Node
 var content: Node
 var rider: Node3D
 var map=null
 var lifestyle=null
 var travel=null
 var menu=null
 var shop=null
 var cutscenes=null
 var freecam:=false
 var party_session:=false
 var _pause_escape_frame:=0
 var world_ready:=true
 var begin_pending:=false
 func me():return rider
class Chat extends Node:
 var main: Node
 var npcs: Dictionary={}
 var talk_npc:="ty_houck"
 var talk: Node
 var photo_cam=null
 var menu=null
 var log_panel=null
 func stand_for_conversation(_id):return "bike"
 func close_talk():talk.finish();talk.hide()
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;errors+=int(not ok);print("NPC_UI ","PASS " if ok else "FAIL ",label)
func frames(n:=4):
 for i in n:await process_frame
func tap(button: int):
 var e:=InputEventJoypadButton.new();e.device=1;e.button_index=button;e.pressed=true;Input.parse_input_event(e);await frames(2);e=InputEventJoypadButton.new();e.device=1;e.button_index=button;e.pressed=false;Input.parse_input_event(e);await frames(2)
func run():
 var profile:=ProjectSettings.globalize_path("user://")
 if not (profile.begins_with("/tmp/") or "/build/" in profile):
  printerr("NPC_UI requires isolated XDG_DATA_HOME under /tmp or build; no player files changed");quit(2);return
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 root.get_node("ControllerUI").process_mode=Node.PROCESS_MODE_ALWAYS
 root.content_scale_size=Vector2i.ZERO
 var main:=Host.new();main.name="Main";root.add_child(main)
 main.menus=Menus.new();main.add_child(main.menus)
 main.rider=Rider.new();main.rider.position=Vector3(0,0,2.4);main.add_child(main.rider)
 var previous:=Camera3D.new();main.add_child(previous);previous.position=Vector3(0,2,5);previous.make_current()
 var c:=Chat.new();main.content=c;c.main=main;main.add_child(c)
 var npc:=Node3D.new();main.add_child(npc);c.npcs={"ty_houck":npc,"calin_owens":npc}
 var ui:=CanvasLayer.new();main.add_child(ui)
 var chat: Control=load("res://ui/conversation.gd").new();c.talk=chat;ui.add_child(chat)
 var coop: Node=load("res://coop/coop.gd").new();coop.main=main;main.add_child(coop);coop.set_process(false);coop.set_physics_process(false);coop.set_process_input(false)
 var controls:=root.get_node("ControllerUI");controls.pad_active=true
 var dialogue: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/dialogue.json"))
 var people: GDScript=load("res://content/content.gd")
 var rows: Array=JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
 for case in [{"id":"child_fixture","row":rows.filter(func(r):return r.get("age_band","")=="child")[0],"scale":Vector3.ONE},{"id":"scaled_adult","row":rows.filter(func(r):return r.id=="ty_houck")[0],"scale":Vector3(.8,.65,.8)}]:
  var subject:=Node3D.new();main.add_child(subject);subject.scale=case.scale
  var body: Node3D=people.npc_body(case.row);subject.add_child(body)
  var lod: Node3D=body.get_meta("lod1",null)
  if lod:lod.free();body.remove_meta("lod1")
  c.npcs[case.id]=subject;dialogue[case.id]=dialogue.ty_houck
  var head: Vector3=chat._speaker_head(subject)
  check(head.y>.5 and head.y<1.5,case.id+" actual skinned/animated head follows short body scale rather than adult1.62m")
 await frames()
 var resolutions: Array=[Vector2i(1920,1080),Vector2i(1280,720),Vector2i(960,540)]
 if "--touch" in OS.get_cmdline_user_args():resolutions=[Vector2i(1080,2340),Vector2i(2340,1080),Vector2i(720,1600),Vector2i(1170,540)]
 for resolution in resolutions:
  root.size=resolution
  for caption in ["Standard","Largest"]:
   A11Y.set_caption_size(caption)
   for id in ["ty_houck","calin_owens","child_fixture","scaled_adult"]:
    c.talk_npc=id
    for node in chat.get_children():chat.remove_child(node);node.queue_free()
    var text:=Label.new();text.text=dialogue[id].nodes.start.text+"\n\nDo a pizza shift for Main St Mike first, then come back and see me: I’ll have a paying gig for you. Rabbit Bucks!";text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;chat.add_child(text)
    var selected: Array=[false]
    for choice in dialogue[id].nodes.start.choices:
     var button:=Button.new();button.text=choice.text;button.pressed.connect(func():selected[0]=true);chat.add_child(button)
    chat.show();chat.begin(c);chat.change_shot();await frames(8);chat.layout();await frames(4)
    var screen: Vector2=load("res://content/framing.gd").screen_of(chat.camera.global_transform,chat.camera.fov,root.get_visible_rect().size.aspect(),chat._speaker_head(c.npcs[id]))
    var panel_y: float=chat.frame.position.y/root.get_visible_rect().size.y
    check(screen.y>=.115 and screen.y+.075<panel_y,"%s %s %s speaker face stays above panel (%s < %.3f)" % [id,resolution,caption,str(screen),panel_y])
    var footer_rect: Rect2=chat.footer.get_global_rect();var frame_rect: Rect2=chat.frame.get_global_rect()
    check(footer_rect.size.y>20 and frame_rect.encloses(footer_rect) and root.get_visible_rect().encloses(footer_rect),"Leave footer remains visible inside the conversation card and viewport")
    var old_at: Vector3=chat.camera.global_position;chat._compose_speaker();check(chat.camera.global_position.is_equal_approx(old_at),"composition preserves collision-tested lens position")
    controls.focus_screen(chat);await frames(2)
    check(controls.screen()==chat and root.gui_get_focus_owner()!=null and chat.is_ancestor_of(root.gui_get_focus_owner()),"actual conversation owns controller focus")
    check(coop._want_full(),"local co-op switches conversations to shared full view")
    if chat.speaking():
     await tap(JOY_BUTTON_A);check(not chat.speaking() and not selected[0],"the first A shows the whole sentence")
    await tap(JOY_BUTTON_A);check(selected[0],"actual guest-pad A selects a professional conversation choice")
    await tap(JOY_BUTTON_B);check(not chat.visible,"actual guest-pad B leaves the shared conversation")
    check(not main.rider.parked and main.rider.mode=="bike","conversation restores rider state")
    check(not coop._want_full(),"closing a professional conversation permits the prior split views again")
 var exploration: Node=load("res://interact/explore.gd").new();main.add_child(exploration);exploration.main=main;exploration.set_process(false)
 for child in exploration.get_children():
  if child is Node:child.set_process(false);child.set_physics_process(false)
 c.talk.hide();exploration.show_toast("Seasonal event","Before modal","",.03)
 check(exploration.toast.visible and not exploration._toast_modal_held,"ordinary exploration still presents an announcement")
 c.talk.show();exploration._sync_toast_modal();var elapsed: float=exploration._toast_tw.get_total_elapsed_time();await frames(8)
 check(not exploration.toast.visible and exploration._toast_modal_held and not exploration._toast_tw.is_running() and is_equal_approx(elapsed,exploration._toast_tw.get_total_elapsed_time()),"existing announcement hides and preserves only its presentation clock during dialogue")
 exploration.show_toast("Seasonal event","Replacement during modal","",.03)
 check(not exploration.toast.visible and exploration._toast_modal_held and exploration.toast.get_node("Title").text=="Replacement during modal","a replacement announcement cannot flash over a modal")
 c.talk.hide();exploration._sync_toast_modal()
 check(exploration.toast.visible and exploration._toast_tw.is_running() and not exploration._toast_modal_held,"closing the modal resumes the pending announcement")
 await create_timer(1.6).timeout
 check(not exploration.toast.visible and not exploration._toast_modal_held,"resumed announcement finishes its normal visual lifetime")
 var keyboard:=Panel.new();keyboard.add_to_group("controller_keyboard");main.add_child(keyboard);exploration.show_toast("Event","Other modal","",.03)
 check(not exploration.toast.visible and exploration._toast_modal_held,"other modal screens also own the view without announcement overlap")
 keyboard.free();exploration._sync_toast_modal()
 check(exploration.toast.visible and not exploration._toast_modal_held,"announcement returns after the other modal closes")
 c.talk.show();exploration._sync_toast_modal();main.party_session=true;exploration._process(.016)
 check(not exploration.toast.visible and not exploration._toast_modal_held and exploration._toast_tw==null,"Party transition discards a held Story announcement")
 c.talk.hide();main.party_session=false;exploration._process(.016)
 check(not exploration.toast.visible and not exploration._toast_modal_held,"leaving Party cannot resurrect a stale Story announcement")
 print("NPC_UI_RESULT checks=",checks," failures=",errors)
 main.queue_free();await frames(6);quit(int(errors>0))
