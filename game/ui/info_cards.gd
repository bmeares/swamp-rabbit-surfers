extends CanvasLayer
# Per-slot archive. Dismissal only hides the overlay; facts remain retrievable.
var main:Node
var panel:PanelContainer
var label:Label
var current:Dictionary={}
var elapsed:=0.0
var minimized:=false  # b35: unused (no minimize any more); kept so older checks can still assign it
# b35 (Bennett): cards only during free exploration (never in a mission, mini-game, cutscene or conversation). A card
# that arrives while suppressed is dropped from the overlay (it is still saved in the library), so nothing piles up
# for after a mission. A shown card fades out after SHOW_S; no minimize dot left on screen.
const SHOW_S:=9.0
var _fade:=0.0
var hint:Label
func _ready():
	name="InfoCards";layer=8
	panel=PanelContainer.new();panel.modulate.a=0.0;add_child(panel)
	var col:=VBoxContainer.new();panel.add_child(col)
	label=Label.new();label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;col.add_child(label)
	label.minimum_size_changed.connect(func():panel.reset_size.call_deferred())
	# b40 UX: a passive notice, no buttons: one quiet line says where the card lives (Pause -> Scrapbook -> Info cards).
	# A pad can still read it at once with View; a click or tap on the card opens it too.
	hint=Label.new();hint.name="Hint";hint.theme_type_variation="SmallCaps";hint.add_theme_color_override("font_color",Color(0.894,0.737,0.459));col.add_child(hint)
	panel.mouse_filter=Control.MOUSE_FILTER_PASS;panel.gui_input.connect(func(e):if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:read_current())
	for c in [col,label,hint]:c.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.hide();get_viewport().size_changed.connect(layout);layout.call_deferred()
	# b39: one notice at a time, placed by the arbiter (ui/ui_layout.gd); a held card waits with its timer paused
	preload("res://ui/ui_layout.gd").add(panel,"tr",20,{"group":"notice","coop":true})  # right side, under the minimap: the centre stays play space
# True while the player is simply exploring: STORY's story_state.is_free_exploration() when present, plus local checks.
static func free_exploration(m:Node)->bool:
	if m==null or m.get("menus")==null or m.menus==null or m.me()==null:return false
	if bool(m.get("party_session")):return false
	var party: Node=m.get_node_or_null("Party")
	if party and party.has_method("engaged") and party.engaged(): return false
	var tree:=m.get_tree()
	if m.menus.title_ui!=null or m.menus.pause_ui!=null or tree.paused or ControllerUI.blocks_gameplay():return false
	var ss:=tree.get_first_node_in_group("story_state")
	var story_api:bool=ss!=null and ss.has_method("is_free_exploration")
	if story_api and not ss.is_free_exploration():return false
	if m.get("map") and m.map.visible:return false
	if m.get("cutscenes") and m.cutscenes.has_method("active") and m.cutscenes.active():return false
	var c=m.get("content")
	if c and (c.get("photo_cam")!=null or (c.get("talk") and c.talk.visible)):return false
	if c and not story_api and not c.st().get("quests",{}).is_empty():return false  # STORY knows gigs from missions
	if m.has_method("busy") and m.busy(m.multiplayer.get_unique_id()):return false
	var wm=m.get("world_missions")
	if wm and wm.get("arena") and wm.arena.active():return false
	var life=m.get("lifestyle")
	if life and (is_instance_valid(life.get("panel")) or life.get("inside") or not life.concert_return.is_empty()):return false
	return true
func state()->Dictionary:
	return main.save.get_or_add("info_cards",{"history":[],"hidden":false})
func persist():
	if main.econ.has(1):main.econ[1].info_cards=state()
	main.lifestyle.save()
func remember(id:String,title:String,body:String,source:String="",automatic:=true):
	var history:Array=state().get_or_add("history",[])
	var entry:Dictionary={"id":id,"title":title,"body":body,"source":source}
	var existing:=false
	for item in history:
		if item.id==id:existing=true;break
	if not existing:
		history.append(entry)
		if history.size()>150:history.pop_front()
		persist()
	if automatic and (existing or state().hidden or not free_exploration(main)):return
	current=entry;elapsed=0
	label.text=title+"\n"+body.left(180)+( "…" if body.length()>180 else "")
func dismiss():
	current={};panel.hide();_fade=0.0;panel.modulate.a=0.0
func layout():
	if not main or not main.menus:return
	var view:=get_viewport().get_visible_rect().size
	var dp:float=preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0
	panel.theme=main.menus.touch_theme(dp)
	if hint:hint.add_theme_font_size_override("font_size",int(14*dp))
	var width:=minf(view.x-32*dp,clampf(view.x*0.34,380.0,470.0)*dp)  # b40 UX: wider, shorter blocks
	panel.position=Vector2((view.x-width)*.5,90*dp);panel.size.x=width;panel.custom_minimum_size.x=width
	label.add_theme_font_size_override("font_size",int(17*dp))
	var M=main.MENUS
	var style:StyleBoxFlat=M._box(Color(M.INK,0.86),Color(M.ACCENT,0.5),1,14,int(16*dp),int(10*dp));style.border_width_left=int(4*dp);style.shadow_color=Color(0,0,0,0.28);style.shadow_size=12;style.shadow_offset=Vector2(0,3);panel.add_theme_stylebox_override("panel",style)
	panel.reset_size()
func _process(dt):
	if not main.menus:return
	var allowed:bool=not current.is_empty() and not state().hidden and free_exploration(main)
	if not current.is_empty() and not allowed and _fade>0.0 and elapsed>0.5:
		dismiss()  # a mission / scene / talk began over the card: drop it (it stays in the library)
		return
	if allowed and not preload("res://ui/ui_layout.gd").held(panel):elapsed+=dt
	var want:=1.0 if allowed and elapsed<SHOW_S else 0.0
	_fade=move_toward(_fade,want,dt/(0.3 if want>_fade else 0.7))
	panel.modulate.a=_fade
	panel.visible=_fade>0.01
	if allowed and elapsed>=SHOW_S and _fade<=0.0:current={}
	if panel.visible:  # b33: the buttons are mouse / touch; a pad reads the card with View
		var pad:=preload("res://ui/input_prompts.gd").pad()
		hint.text="Saved in your Scrapbook · View to read" if pad else "Saved in your Scrapbook"
# b33 Steam Deck: View (the button left of the Deck's screen) reads the card on screen; it is free in play.
func _input(e:InputEvent):
	if panel and panel.visible and e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_BACK:
		read_current();get_viewport().set_input_as_handled()
func read_current():
	if current.is_empty():return
	var entry:=current.duplicate();dismiss();read_entry(entry)
func read_entry(entry:Dictionary):
	var life=main.lifestyle
	life.show_panel(entry.title,entry.body+("\n\nSource: "+entry.source if entry.source!="" else ""))
	life.button("Back to Info Cards",open_library)
func open_library():
	dismiss()
	var life=main.lifestyle
	life.show_panel("Info Cards","Saved place discoveries and landmark stories. Dismissing a card never removes it from this library.")
	life.button("Show automatic cards" if state().hidden else "Hide all automatic cards",func():state().hidden=not state().hidden;persist();open_library())
	life.button("Show mission guidance",func():main.save["mission_guidance_hidden"]=false;life.save();life.close_panel();life.guide.peek())
	var history:Array=state().get("history",[]).duplicate();history.reverse()
	for entry in history:life.button(entry.title,read_entry.bind(entry))
	var lore=get_node_or_null("/root/Events/Lore")
	if lore:
		for c in lore.cards:
			if c.id in lore.read_ids() and not history.any(func(e):return e.id=="lore:"+c.id):
				var entry:Dictionary={"id":"lore:"+c.id,"title":c.title,"body":c.one_liner+"\n\n"+c.detail,"source":c.source_note}
				life.button(c.title,read_entry.bind(entry))

# b39: hidden the moment the pause lands (its _process stops while paused, so it would stay frozen behind the menu)
func _notification(what):
	if what == NOTIFICATION_PAUSED and is_instance_valid(panel): panel.visible = false
