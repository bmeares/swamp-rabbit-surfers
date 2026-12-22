extends CanvasLayer
# Per-slot archive. Dismissal only hides the overlay; facts remain retrievable.
var main:Node
var panel:PanelContainer
const NOTICE = preload("res://ui/ride_notice.gd")
var sign: NOTICE
var current:Dictionary={}
var elapsed:=0.0
var minimized:=false  # b35: unused (no minimize any more); kept so older checks can still assign it
# b35 (Bennett): cards only during free exploration (never in a mission, mini-game, cutscene or conversation). A card
# that arrives while suppressed is dropped from the overlay (it is still saved in the library), so nothing piles up
# for after a mission. A shown card fades out after SHOW_S; no minimize dot left on screen.
# While she rides it leaves the way free sooner, and it stays away while she is close enough to talk to somebody.
const SHOW_S:=9.0
const RIDE_S:=5.0
const COMPANY_M:=6.0
const AGAIN_MS:=60000        # the same place names itself at most once a minute
const ROOM:=140              # letters on the card; the whole text is in the Scrapbook
const NO_END:=["st","dr","mr","mrs","ms","ave","rd","blvd","jr","sr","no","co","inc","rev","gen","ft","mt","ca","vs","capt","col","gov","sen"]
var _said:={}                # title -> when it was last on screen (ms)
var _company:=false
var _look_t:=0.0
var _waited:=0.0
var _fade:=0.0
var hint:Label
var _park_detail := ""
var _discovery:Control
var _discovery_title := ""

# The archive, hidden spot and park counter can all fire on a single step.
# Let the discovery ticket carry the reward. Otherwise show it on the
# Greenville note. The HUD keeps a separate fallback for other sessions.
func has_discovery() -> bool:
	return is_instance_valid(_discovery) and _discovery.visible

func featured(title: String) -> bool:
	return has_discovery() and _discovery_title==title

func feature(card: Control, title: String):
	_discovery=card
	_discovery_title=title
	if not current.is_empty():
		if current.title==title and not _park_detail.is_empty():
			_append_park(_park_detail)
		dismiss()

func _append_park(detail: String):
	var row: Label=_discovery.get_node("Box/Park")
	row.text=detail
	row.show()

func merge_park(title: String, detail: String) -> bool:
	if featured(title):
		_append_park(detail)
		return true
	if current.get("title","")!=title or state().hidden: return false
	_park_detail=detail
	sign.show_text("Park discovered",title,sign.line.text,detail)
	return true

func _ready():
	name="InfoCards";layer=8
	panel=PanelContainer.new();panel.modulate.a=0.0;add_child(panel)
	panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	sign=NOTICE.new("info")
	panel.add_child(sign)
	hint=sign.hint
	panel.mouse_filter=Control.MOUSE_FILTER_PASS
	panel.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT: read_current())
	panel.hide()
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
	if c and (c.get("seat_kind") not in ["",null] or c.get("photo_cam")!=null or (c.get("talk") and c.talk.visible)):return false
	if c and not story_api and not c.st().get("quests",{}).is_empty():return false  # STORY knows gigs from missions
	if m.has_method("busy") and m.busy(m.multiplayer.get_unique_id()):return false
	var wm=m.get("world_missions")
	if wm and wm.get("arena") and wm.arena.active():return false
	var life=m.get("lifestyle")
	# Replaying the tutorial between missions also owns View. Keep newly
	# discovered cards in the archive without competing for the button.
	var guide = life.get("guide") if life else null
	var intro = guide.get("onboarding") if guide else null
	if intro and intro.stage == "tips":return false
	if life and (is_instance_valid(life.get("panel")) or life.get("inside") or not life.concert_return.is_empty()):return false
	return true
func state()->Dictionary:
	return main.save.get_or_add("info_cards",{"history":[],"hidden":false})
func persist():
	if main.econ.has(1):main.econ[1].info_cards=state()
	if main.lifestyle: main.lifestyle.save()      # a guest in a network game has none

func _split_screen() -> bool:
	var coop: Node = main.get("coop")
	return is_instance_valid(coop) and coop.has_method("split_active") and coop.split_active()

func remember(id:String,title:String,body:String,source:String="",automatic:=true):
	# A Party visit has no save slot. Calendar events can arrive before the
	# exploration services exist, or while a previous solo slot is suspended.
	if main.get("party_session"): return
	var history:Array=state().get_or_add("history",[])
	var entry:Dictionary={"id":id,"title":title,"body":body,"source":source}
	var existing:=false
	for item in history:
		if item.id==id:existing=true;break
	if not existing:
		history.append(entry)
		if history.size()>150:history.pop_front()
		persist()
	if _split_screen(): return
	if automatic and (existing or state().hidden or has_discovery() or not free_exploration(main)):return
	var place:=title.trim_prefix("Now entering ").strip_edges().to_lower()
	if automatic and Time.get_ticks_msec()-int(_said.get(place,-AGAIN_MS))<AGAIN_MS:return
	_said[place]=Time.get_ticks_msec()
	_park_detail=""
	current=entry;elapsed=0;_waited=0.0
	sign.show_text("Greenville",title,opening(body,ROOM),"Saved in your Scrapbook")

# As many whole sentences as fit; a first sentence that is too long ends at a word. "St." or "N." ends no sentence.
static func opening(text:String,room:int)->String:
	text=text.strip_edges()
	if text.length()<=room:return text
	var cut:=0
	for i in range(1,room):
		if text[i] not in [".","!","?"] or i+1>=text.length() or text[i+1] not in [" ","\n"]:continue
		var from:=i
		while from>0 and text[from-1] not in [" ","\n"]:from-=1
		var word:=text.substr(from,i-from).to_lower()
		if word.length()>1 and "." not in word and word not in NO_END:cut=i+1
	if cut>0:return text.left(cut)
	return text.left(text.rfind(" ",room)).rstrip(",;:")+"…"

# Somebody she could talk to is near: the card would hide the face. Looked up four times a second.
func _near_somebody()->bool:
	var p:Node3D=main.me()
	if p==null or main.content==null:return false
	for n in main.content.npcs.values():
		if is_instance_valid(n) and n.global_position.distance_squared_to(p.global_position)<COMPANY_M*COMPANY_M:return true
	return false
func dismiss():
	current={};panel.hide();_fade=0.0;panel.modulate.a=0.0
	_park_detail=""
func _process(dt):
	if not main.menus:return
	if not current.is_empty() and _split_screen():
		dismiss()
		return
	var allowed:bool=not current.is_empty() and not state().hidden and free_exploration(main)
	if not current.is_empty() and not allowed and _fade>0.0 and elapsed>0.5:
		dismiss()  # a mission / scene / talk began over the card: drop it (it stays in the library)
		return
	if current.is_empty():
		panel.visible=false
		return
	_look_t-=dt
	if _look_t<=0.0:
		_look_t=0.25
		_company=allowed and _near_somebody()
	if _company:
		_waited+=dt
		if _waited>20.0:  # a long stop with a neighbor: old news by now, and it is in the Scrapbook
			dismiss()
			return
	elif allowed and not preload("res://ui/ui_layout.gd").held(panel):elapsed+=dt
	var rider:Node=main.me()
	var stay:=RIDE_S if rider and rider.mode!="walk" and absf(rider.speed)>3.0 else SHOW_S
	var want:=1.0 if allowed and not _company and elapsed<stay else 0.0
	_fade=move_toward(_fade,want,dt/(0.3 if want>_fade else 0.7))
	panel.modulate.a=_fade
	# A fresh discovery can arrive in the same step as a conversation or menu.
	# Never fade over a modal, even during the initial half-second grace period.
	panel.visible=allowed and _fade>0.01
	if allowed and elapsed>=stay and _fade<=0.0:current={}
	if panel.visible and _park_detail.is_empty():  # b33: the buttons are mouse / touch; a pad reads the card with View
		var pad:=preload("res://ui/input_prompts.gd").pad()
		hint.text="Saved in your Scrapbook · View to read" if pad else "Saved in your Scrapbook"
# b33 Steam Deck: View (the button left of the Deck's screen) reads the card on screen; it is free in play.
func _input(e:InputEvent):
	if panel and panel.visible and e is InputEventJoypadButton and e.pressed and e.button_index==JOY_BUTTON_BACK and free_exploration(main):
		read_current();get_viewport().set_input_as_handled()
func read_current():
	if current.is_empty():return
	var entry:=current.duplicate();dismiss();read_entry(entry)
func read_entry(entry:Dictionary):
	var life=main.lifestyle
	life.show_panel(entry.title,entry.body+("\n\nSource: "+entry.source if entry.source!="" else ""))
	life.button("Back to Info Cards",open_library)
# Some discoveries arrive from both the map and a story or park boundary.
# One page per place. Keep the saved event ids intact so old saves and
# discovery rewards are independent of the way the album groups them.
func library_entries() -> Array:
	var history: Array = state().get("history", []).duplicate(true)
	history.reverse()
	var lore = get_node_or_null("/root/Events/Lore")
	if lore:
		var known: Array = lore.read_ids()
		for c in lore.cards:
			if c.id in known and not history.any(func(e): return e.id == "lore:" + c.id):
				history.append({"id":"lore:" + c.id, "title":c.title, "body":c.one_liner + "\n\n" + c.detail, "source":c.source_note})
	return group_notes(history)

static func group_notes(newest_first: Array) -> Array:
	var pages := {}
	for entry in newest_first:
		var title: String = str(entry.title).trim_prefix("Now entering ").strip_edges()
		var key := title.to_lower()
		if not pages.has(key):
			pages[key] = {"id":entry.id, "title":title, "body":"", "source":"", "parts":[], "sources":[]}
		var page: Dictionary = pages[key]
		var body := str(entry.get("body", "")).strip_edges()
		var source := str(entry.get("source", "")).strip_edges()
		if body != "" and body not in page.parts: page.parts.append(body)
		if source != "" and source not in page.sources: page.sources.append(source)
	for page in pages.values():
		if page.parts.size() > 1: page.parts.erase("Explore the neighborhood and meet its people.")
		page.body = "\n\n".join(page.parts)
		page.source = " · ".join(page.sources)
		page.erase("parts")
		page.erase("sources")
	return pages.values()

func open_library():
	dismiss()
	var life=main.lifestyle
	life.show_panel("Info Cards","Saved place discoveries and landmark stories. Dismissing a card never removes it from this library.")
	life.button("Show automatic cards" if state().hidden else "Hide all automatic cards",func():state().hidden=not state().hidden;persist();open_library())
	life.button("Show mission guidance",func():main.save["mission_guidance_hidden"]=false;life.save();life.close_panel();life.guide.peek())
	for entry in library_entries():
		life.button(entry.title,read_entry.bind(entry))

# b39: hidden the moment the pause lands (its _process stops while paused, so it would stay frozen behind the menu)
func _notification(what):
	if what == NOTIFICATION_PAUSED and is_instance_valid(panel): panel.visible = false
