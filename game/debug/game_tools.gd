extends CanvasLayer
# Graphical local save tools. Opened only through Pause > Game > Game tools.
const DIFF = preload("res://content/difficulty.gd")
const UI = preload("res://ui/menus.gd")
const ICONS = preload("res://ui/icons.gd")
var main: Node
var panel: PanelContainer
var status: Label
var previous_focus: Control
var backed_up := false
var mission_choices: OptionButton
var step_choices: OptionButton
var portrait: TextureRect
var was_paused := false
func _ready():
 layer=100; process_mode=Node.PROCESS_MODE_ALWAYS; name="GameTools"
func is_open() -> bool: return is_instance_valid(panel) and panel.visible
func open():
 if is_open(): return
 previous_focus=get_viewport().gui_get_focus_owner(); was_paused=get_tree().paused
 get_tree().paused=true
 if is_instance_valid(panel): panel.queue_free()
 panel=PanelContainer.new(); panel.name="GameToolsPanel"
 panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 panel.offset_left=24; panel.offset_right=-24; panel.offset_top=24; panel.offset_bottom=-24
 panel.theme=UI.make_theme()
 panel.add_theme_stylebox_override("panel",UI._box(Color("152b2a"),Color("b69965"),1,16,20,20))
 panel.set_meta("on_back",close); add_child(panel)
 var column:=VBoxContainer.new(); column.add_theme_constant_override("separation",12); panel.add_child(column)
 var header:=HBoxContainer.new(); column.add_child(header)
 var title:=label("Game tools",28); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; header.add_child(title)
 header.add_child(button("Back","quit",close))
 column.add_child(label("Changes save to this slot. Your original save is backed up before the first edit.",16))
 var scroll:=ScrollContainer.new(); scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL; column.add_child(scroll)
 var body:=VBoxContainer.new(); body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation",14); scroll.add_child(body)
 body.add_child(label("Missions",22))
 var grid:=GridContainer.new(); grid.columns=3 if get_viewport().get_visible_rect().size.x>=1000 else 2; body.add_child(grid)
 var portraits:=preload("res://debug/npc_portraits.gd").new(); panel.add_child(portraits)
 for id: String in main.content.STORY_CHAIN:
  var quest: Dictionary=main.content.data.quests[id]
  var card:=PanelContainer.new(); card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  card.add_theme_stylebox_override("panel",UI._box(Color("203d3a"),Color("54756b"),1,10,12,10)); grid.add_child(card)
  var row:=HBoxContainer.new(); card.add_child(row)
  var image:=TextureRect.new(); image.custom_minimum_size=Vector2(74,92); image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(image)
  portraits.request(image,main.content.npc(quest.giver))
  var details:=VBoxContainer.new(); details.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(details)
  details.add_child(label(main.content.npc(quest.giver).name,18)); var caption:=label(quest.title,16); caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; details.add_child(caption)
  var go:=button("Meet NPC","mission",func(): report(jump_mission(id))); go.name="Meet_"+id; details.add_child(go)
 body.add_child(label("More missions & steps",20))
 var mission_row:=HBoxContainer.new(); body.add_child(mission_row)
 mission_choices=OptionButton.new(); mission_choices.name="MissionChoice"; mission_choices.size_flags_horizontal=Control.SIZE_EXPAND_FILL; mission_row.add_child(mission_choices)
 for id: String in main.content.data.quests:
  mission_choices.add_item(main.content.data.quests[id].title); mission_choices.set_item_metadata(mission_choices.item_count-1,id)
 step_choices=OptionButton.new(); step_choices.name="StepChoice"; mission_row.add_child(step_choices)
 mission_choices.item_selected.connect(func(_i): update_steps())
 update_steps()
 mission_row.add_child(button("Go","mission",func(): report(jump_mission(str(mission_choices.get_item_metadata(mission_choices.selected)),step_choices.selected-1))))
 body.add_child(label("Rabbit Bucks",22))
 var money:=HBoxContainer.new(); body.add_child(money)
 var balance:=label("Balance: %d" % int(main.content.st().bucks),18); balance.name="Balance"; balance.size_flags_horizontal=Control.SIZE_EXPAND_FILL; money.add_child(balance)
 for amount in [-100,100,1000]:
  money.add_child(button("%+d" % amount,"bucks",func(): report(change_bucks(amount)); balance.text="Balance: %d" % int(main.content.st().bucks)))
 var amount:=SpinBox.new(); amount.name="BucksAmount"; amount.max_value=1000000000; amount.value=main.content.st().bucks; amount.step=100; money.add_child(amount)
 money.add_child(button("Set","bucks",func(): report(change_bucks(int(amount.value),true)); balance.text="Balance: %d" % int(main.content.st().bucks)))
 body.add_child(label("Travel",22))
 var travel_row:=HBoxContainer.new(); body.add_child(travel_row)
 var places:=OptionButton.new(); places.name="PlaceChoice"; places.size_flags_horizontal=Control.SIZE_EXPAND_FILL; travel_row.add_child(places)
 for key: String in main.lm:
  places.add_item(key.capitalize()); places.set_item_metadata(places.item_count-1,key)
 for key: String in main.content.story_places:
  places.add_item(main.content.story_places[key].get("name",key.capitalize())); places.set_item_metadata(places.item_count-1,"story:"+key)
 for kind in ["restaurants","hammock_spots"]:
  for key: String in main.content.places.get(kind,{}):
   places.add_item(key.capitalize()); places.set_item_metadata(places.item_count-1,key)
 travel_row.add_child(button("Travel","map",func(): report(travel_to(str(places.get_item_metadata(places.selected))))))
 status=label("",16); status.name="ToolsStatus"; column.add_child(status)
 var issue:=_editable()
 if issue!="": status.text=issue
 get_node("/root/ControllerUI").focus_screen(panel)
func close():
 if not is_open(): return
 panel.hide(); get_tree().paused=was_paused
 if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree(): previous_focus.grab_focus()
func update_steps():
 step_choices.clear(); step_choices.add_item("Before NPC · mission not started")
 var id: String=mission_choices.get_item_metadata(mission_choices.selected)
 for i in main.content.data.quests[id].steps.size(): step_choices.add_item("Step %d" % (i+1))
func label(value: String, px: int) -> Label:
 var item:=Label.new(); item.text=value; item.add_theme_font_size_override("font_size",px); return item
func button(value: String, icon: String, callback: Callable) -> Button:
 var item:=Button.new(); item.text=value; item.custom_minimum_size.y=42; item.icon=ICONS.texture(icon,22); item.pressed.connect(callback); return item
func report(value: String):
 if is_instance_valid(status): status.text=value
func change_bucks(amount: int, absolute := false) -> String:
 var issue:=_editable()
 if issue!="": return issue
 if absi(amount)>1000000000: return "Choose an amount between -1000000000 and 1000000000."
 if not _backup(): return "Could not back up this slot. Check the save folder."
 var save: Dictionary=main.content.st(); save.bucks=clampi(amount if absolute else int(save.bucks)+amount,0,1000000000)
 main.content.commit(""); return "Rabbit Bucks: %d" % save.bucks
func travel_to(place: String) -> String:
 var issue:=_editable()
 if issue!="": return issue
 var at=main.content.place(place)
 if not at is Vector3 or not at.is_finite(): return "Choose a reachable destination."
 _resume_for_travel(); main.teleport(at); return "Traveling to "+place

func _editable() -> String:
 if main == null or main.content == null or main.me() == null or main.begin_pending: return "Load a game first."
 if not (main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer) or main.party_session: return "Use a single-player slot for Game tools."
 if main.travel_pending or main.content._mission_resetting: return "Wait for the current transition to finish."
 if main.cutscenes and main.cutscenes.active(): return "Finish or skip the cutscene first."
 return ""

func _backup() -> bool:
 if backed_up: return true
 if FileAccess.file_exists(main.SAVE):
  if DirAccess.copy_absolute(main.SAVE, main.SAVE + ".tools-backup") != OK: return false
 backed_up = true
 return true

func jump_mission(id: String, step := -1) -> String:
 var issue:=_editable()
 if issue!="": return issue
 var staged:=step>=0
 var c: Node = main.content
 if not c.data.quests.has(id): return "Choose a valid mission."
 var q: Dictionary = c.data.quests[id]
 if step < -1 or step >= q.steps.size(): return "Choose a valid mission step."
 if not c.quest_reachable(q): return "That mission is outside the playable map."
 if not _backup(): return "Could not back up this slot. Check the save folder."
 main._release_travel_activities(main.me())
 c.close_talk()
 if main.world_missions:
  main.world_missions.arena.cancel()
  main.world_missions._cancel_session(false)
  main.world_missions._last_route = ""
 if main.lifestyle:
  main.lifestyle.director.queue.clear()
  main.lifestyle.director.finish(false)
 if is_instance_valid(c.mission_complete):
  c.mission_complete.cancel()
 for ring in c.rings:
  if is_instance_valid(ring[0]): ring[0].queue_free()
 c.rings.clear()
 var save: Dictionary = c.st()
 save.free_play = false
 var chapter: int = c.STORY_CHAIN.find(id)
 if chapter >= 0:
  for other in c.STORY_CHAIN:
   save.quests.erase(other)
   for key in ["done", "story_completed"]:
    var completed: Array = save.get_or_add(key, [])
    completed.erase(other)
    if c.STORY_CHAIN.find(other) < chapter: completed.append(other)
   if c.STORY_CHAIN.find(other) < chapter:
    for field in ["unlock", "vehicle_reward"]:
     var value = c.data.quests[other].get(field)
     var reward: String = str(value) if value != null else ""
     if reward != "" and reward not in save.owned: save.owned.append(reward)
 else:
  save.quests.erase(id)
  save.done.erase(id)
  save.get_or_add("story_completed", []).erase(id)
 for key in ["pre:" + id, "post:" + id, "finale"]: save.get_or_add("cutscenes_seen", []).erase(key)
 # With no step, prepare the chapter but leave its acceptance to the NPC.
 # An explicit step still stages that step for recordings, without opening an activity.
 if staged:
  save.quests[id] = {"step": step, "n": 0.0, "v": 62, "tier": DIFF.level(main), "elapsed": 0.0}
  if id == c.TRAIL.QUEST: save.quests[id].v = c.TRAIL.LAYOUT_VERSION  # the one-quest trail layout, not a pre-merge save
  if main.world_missions: main.world_missions.on_started(q)
  c._step_begin(id)
 c._paid_tier.erase(id)
 c.spawn_npcs()
 c.commit("")
 var at: Vector3 = c.story_meeting(q.giver)
 var giver: Node3D = c.npcs.get(q.giver)
 var forward: Vector3 = -giver.basis.z if is_instance_valid(giver) else Vector3(0,0,1)
 var approach: Vector3 = at+forward*2.5
 _resume_for_travel()
 if at.is_finite():
  main.teleport(approach + Vector3.UP, q.giver == "mary_mcgowan")
  _face_giver_after_travel(at)
 return "%s · %s" % [q.title, "step %d/%d staged; talk to the NPC" % [step+1,q.steps.size()] if staged else "ready to begin; talk to the NPC"]

func _resume_for_travel():
 close()
 if main.menus.pause_ui: main.menus.close_pause()
 get_tree().paused = false

func _face_giver_after_travel(at: Vector3):
 while main.travel_pending: await get_tree().process_frame
 var player: Node3D=main.me()
 if is_instance_valid(player):
  player.rotation.y=atan2(player.global_position.x-at.x,player.global_position.z-at.z)
  player.velocity=Vector3.ZERO
  player.cam_yaw=0.0
  player._cam_fresh=true
