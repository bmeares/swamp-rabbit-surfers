extends SceneTree
# ARCHIVED b93: staging for the thirteen-game lobby: FAIRGROUND (balloon_pop / cornhole) picker rows, six-stage Quick Party; see check_b91_lobby, check_b88_lobby, check_b89_quick_party
var fails:=0
var render_dir:=""
func _initialize(): call_deferred("run")
func frames(count:=5):
 for i in count: await process_frame
func ok(condition: bool,label: String):
 print("PARTY_STAGING ","PASS " if condition else "FAIL ",label)
 if not condition: fails+=1
func check_card_labels(cards, context: String):
 for card: Button in cards.buttons:
  var bounds: Rect2=card.get_global_rect()
  for label: Label in card.find_children("*","Label",true,false):
   if label.is_visible_in_tree():
    ok(bounds.encloses(label.get_global_rect()),"%s %s/%s text stays inside card" % [context,card.name,label.name])
func check_roster_reachable(cards,scroll: ScrollContainer,primary: Control,context: String):
 var visible:=root.get_visible_rect().grow(1)
 var footer: Control=primary.get_parent()
 ok(visible.encloses(primary.get_global_rect()) and visible.encloses(footer.get_global_rect()) and not scroll.is_ancestor_of(footer),context+" Start/footer stay visible outside the roster scroll")
 var reachable: bool=cards.buttons.size()==6
 for card: Button in cards.buttons:
  card.grab_focus()
  scroll.ensure_control_visible(card)
  await frames(2)
  reachable=reachable and card.is_visible_in_tree() and card.focus_mode!=Control.FOCUS_NONE and root.gui_get_focus_owner()==card and scroll.get_global_rect().grow(1.5).encloses(card.get_global_rect()) and visible.encloses(primary.get_global_rect()) and visible.encloses(footer.get_global_rect())
 ok(reachable,context+" all six cards can focus and scroll into view while Start remains visible")
 primary.grab_focus()
 scroll.scroll_vertical=0
 await frames(2)

func tap(device: int, button: int):
 for pressed in [true,false]:
  var event:=InputEventJoypadButton.new()
  event.device=device
  event.button_index=button
  event.pressed=pressed
  Input.parse_input_event(event)
  await process_frame
 await frames()
func settle_window():
 if render_dir=="": return
 var started:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-started<1200:
  if DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_WINDOWED: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
  if root.size!=Vector2i(1280,800): root.size=Vector2i(1280,800)
  await process_frame
func shot(name: String,portraits: Node):
 if render_dir=="": return
 await settle_window()
 var start:=Time.get_ticks_msec()
 while (portraits.busy or not portraits.queue.is_empty()) and Time.get_ticks_msec()-start<12000: await process_frame
 await frames(4)
 await RenderingServer.frame_post_draw
 var image:=root.get_texture().get_image()
 image.save_png(render_dir.path_join(name+".png"))
 ok(image.get_size()==Vector2i(1280,800),"native framebuffer matches Deck size")
 print("PARTY_STAGING_SHOT ",name," ",image.get_size())
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--render="): render_dir=arg.trim_prefix("--render=")
 if render_dir!="": DirAccess.make_dir_recursive_absolute(render_dir)
 load("res://world/env.gd").save_quality("Basic")
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 if render_dir!="": DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.mode=Window.MODE_WINDOWED
 root.size=Vector2i(1280,800)
 var host: Node=load("res://main.tscn").instantiate()
 root.add_child(host)
 current_scene=host
 await frames(8)
 load("res://ui/input_prompts.gd").last_device="pad"
 for scale in ["Standard","Large","Larger"]:
  if render_dir!="":
   DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
   DisplayServer.window_set_size(Vector2i(1280,800))
  root.size=Vector2i(1280,800)
  load("res://ui/ui_size.gd").apply(root,scale)
  await frames(20)
  await settle_window()
  var started:=Time.get_ticks_msec()
  host.begin_party()
  var elapsed:=Time.get_ticks_msec()-started
  var party: Node=host.get_node("Party")
  var staging: Control=party.panel
  var cards=staging.get_meta("participant_cards")
  ok(elapsed<1000,"%s staging opens before world loading (%dms)" % [scale,elapsed])
  ok(not host.world_ready and host.me()==null,"staging does not construct or start the world")
  ok(cards.cards.size()==6 and cards.cards[0].type=="human" and cards.cards.filter(func(card): return card.type=="bot" and card.difficulty=="easy").size()==3 and cards.cards.filter(func(card): return card.type=="open").size()==2,"recommended solo party starts with one human, three easy CPUs and two open seats")
  var picker: OptionButton=staging.find_child("GameChoice",true,false)
  ok(picker.item_count==7 and picker.item_count==party.CIRCUIT.size(),"all seven games are discoverable in staging")
  for kind in party.FAIRGROUND:
   var selected: int=party.CIRCUIT.find(kind)
   picker.selected=selected; picker.item_selected.emit(selected)
   ok(picker.get_item_text(selected).contains(party._game_copy(kind).title),kind+" selection uses the user-facing game name")
   ok(staging.find_child("GameplayPreview",true,false).tooltip_text.contains(party.STAGE_NAMES[kind]),kind+" selection updates its gameplay preview identity")
   ok(load("res://party/vehicle_rules.gd").choices(kind,"ebike")==["walk"],kind+" gives equal on-foot controls regardless of selected wheel")
  picker.selected=0; picker.item_selected.emit(0)
  ok(staging.find_child("CustomPlaylist",true,false).get_child(0).max_value==16,"custom cup editor exposes all sixteen stage slots")
  await frames(8)
  var visible:=root.get_visible_rect().grow(1)
  ok(visible.encloses(staging.get_global_rect()),"%s lobby stays inside viewport" % scale)
  var scroll: ScrollContainer=staging.find_child("LobbyScroll",true,false)
  await check_roster_reachable(cards,scroll,staging.find_child("StartParty",true,false),scale+" recommended roster")
  ok(visible.encloses(staging.find_child("StartParty",true,false).get_global_rect()),"%s Start remains visible" % scale)
  check_card_labels(cards,scale+" open seats")
  staging.find_child("FillCPUs",true,false).pressed.emit()
  for i in range(1,6):
   cards.cards[i].vehicle="cargo_bike"
   cards.cards[i].build="balanced"
   cards.cards[i].difficulty="normal"
  cards.refresh()
  await frames(8)
  check_card_labels(cards,scale+" six riders")
  await check_roster_reachable(cards,scroll,staging.find_child("StartParty",true,false),scale+" filled roster")
  ok(cards.buttons.slice(1).all(func(button): return "Normal" in button.get_node("Content/Summary/Name").text),"CPU difficulty remains visible in each card title")
  cards.cpu_toggle.button_pressed=false
  await frames()
  await shot("staging_"+scale.to_lower(),cards.portraits)
  if scale=="Standard":
   ok(render_dir=="" or cards.buttons.all(func(button): return button.get_node("Content/Portrait").texture!=null),"native cards show actual chosen wardrobe portraits")
   staging.find_child("FillCPUs",true,false).pressed.emit()
   await frames()
   var snapshot: Dictionary=host.save.duplicate(true)
   cards.buttons[1].grab_focus()
   await tap(3,JOY_BUTTON_A)
   await frames()
   var editor: Control=staging.find_child("ParticipantEditor",true,false)
   ok(editor!=null and not cards.lobby.visible,"another controller opens the focused participant editor")
   var choice: OptionButton=editor.find_child("Ride",true,false)
   choice.selected=7
   choice.item_selected.emit(7)
   ok("recovery" in editor.find_child("RidePerk",true,false).text,"participant editor explains selected vehicle perk")
   var level: OptionButton=editor.find_child("Difficulty",true,false)
   level.selected=2
   editor.find_child("Wardrobe",true,false).pressed.emit()
   await frames()
   ok(is_instance_valid(cards.wardrobe),"per-card wardrobe provides an actual rider preview chooser")
   ok(root.get_node("ControllerUI").screen()==cards.wardrobe,"wardrobe is the active controller screen")
   cards.wardrobe.step("outfit",1)
   var chosen: Dictionary=cards.wardrobe.look.duplicate(true)
   await shot("participant_wardrobe",cards.portraits)
   cards.wardrobe.finish()
   await frames()
   editor.find_child("ApplyParticipant",true,false).pressed.emit()
   await frames()
   ok(cards.cards[1].vehicle=="bmx" and cards.cards[1].difficulty=="hard" and cards.cards[1].appearance==chosen,"card commits its own ride difficulty and chosen wardrobe")
   ok(host.save==snapshot,"participant appearance never writes host story/save appearance")
   cards.buttons[2].pressed.emit()
   await frames()
   editor=staging.find_child("ParticipantEditor",true,false)
   var kind: OptionButton=editor.find_child("Type",true,false)
   kind.selected=0
   kind.item_selected.emit(0)
   editor.find_child("ApplyParticipant",true,false).pressed.emit()
   await frames()
   ok(cards.cards[2].type=="open","an NPC card can become an open controller place")
   cards.buttons[0].grab_focus()
   await tap(0,JOY_BUTTON_A)
   ok(cards.editor.find_child("Type",true,false).disabled,"connected human cannot be replaced by an NPC")
   await tap(3,JOY_BUTTON_B)
   ok(cards.editor==null and cards.lobby.visible,"another controller returns from the participant editor")
   var config: Dictionary=party.normalized_config({"participants":cards.config(),"items":false,"duration":90,"score_target":12})
   ok(config.participants.size()==6 and not config.items and config.duration==90 and config.score_target==12,"selected roster and match rules survive normalization")
   await shot("staging_customized",cards.portraits)
   staging.find_child("OptionsToggle",true,false).button_pressed=true
   await frames()
   ok(staging.find_child("PartyItems",true,false).is_visible_in_tree(),"match items toggle is available in options")
   await shot("match_rules",cards.portraits)
  host.cancel_party_setup()
  await frames()
  ok(not host.party_session and host.menus.title_ui.visible,"Back from staging restores the title without a world/save slot")
 host.queue_free()
 await frames()
 print("PARTY_STAGING failures=",fails)
 quit(1 if fails else 0)
