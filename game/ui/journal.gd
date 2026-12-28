extends PanelContainer
## Field notes in the Scrapbook. The standalone pause panel uses the same
## entries on one scrolling sheet, without a second set of tabs.
const MENUS = preload("res://ui/menus.gd")
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const BASKET = preload("res://explore/flower_basket.gd")

var in_book := false
var book: Control
var ex: Node
var progress: Label
var spots_progress: Label
var _index: VBoxContainer
var _sheet: VBoxContainer
var _scroll: ScrollContainer
var _tabs := {}
var _pages := {}
var _current := ""
var _activities: VBoxContainer
var _compact := false

func _ready():
	_compact = not in_book or book.size.x < 760 or TOUCH.wanted()
	var spread := HBoxContainer.new()
	spread.add_theme_constant_override("separation", 10 if _compact else 18)
	add_child(spread)
	if in_book:
		_index = VBoxContainer.new()
		_index.name = "Index"
		_index.add_theme_constant_override("separation", 6)
		spread.add_child(_index)
	else:
		anchor_right = 1.
		anchor_bottom = 1.
		offset_left = minf(560., maxf(20., get_viewport_rect().size.x - 506.))
		offset_right = -36
		offset_top = 36
		offset_bottom = -36
	_scroll = preload("res://ui/touch_scroll.gd").new() if TOUCH.wanted() else ScrollContainer.new()
	_scroll.name = "Pages"
	if in_book and TOUCH.wanted(): _scroll.show_position()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	spread.add_child(_scroll)
	_sheet = VBoxContainer.new()
	_sheet.size_flags_horizontal = SIZE_EXPAND_FILL
	_sheet.add_theme_constant_override("separation", 18)
	_scroll.add_child(_sheet)
	if not in_book:
		var row := _row(_sheet)
		_text(row, "Journal", 26, P.PAPER, ART.heading())
		var close := _button(row, "Close", "Close")
		close.pressed.connect(func(): ex.open_page(name))
		close.grab_focus()
	if not ex.main.free_play() and ex.main.content: _story()
	_activities = _page("Activities", "Activities", "bike", "Choose an outing. Switch anytime and keep your progress.")
	_refresh_activities()
	_nature()
	_places()
	_social()
	_history()
	if in_book:
		add_to_group("pad_wired")  # controller_ui.gd asks for _wire_page() again whenever it has laid its own way
		resized.connect(_fit)
		_open(_tabs.keys()[0])
		_fit()

func _fit():
	if size.x < 1 or not in_book: return
	var tight := size.y < 330.
	var tiny := size.x < 624.
	for key in _tabs:
		var tab: Button = _tabs[key]
		tab.text = "" if tiny else tab.get_meta("caption")
		tab.custom_minimum_size = Vector2(44 if tiny else 152,36 if tight else 46)
		tab.alignment = HORIZONTAL_ALIGNMENT_CENTER if tiny else HORIZONTAL_ALIGNMENT_LEFT
	# Keep the active category's name visible when the index is just icons.
	for key in _pages:
		_pages[key].get_node("Summary/Caption").visible = tiny

func _row(parent: Node, gap := 10) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", gap)
	parent.add_child(r)
	return r

func _column(parent: Node, gap := 3) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", gap)
	parent.add_child(v)
	return v

func _text(parent: Node, txt: String, px := 16, color := P.LEATHER, font: Font = null, key := "") -> Label:
	var l := Label.new()
	if key != "": l.name = key
	ART.type(l, font if font else ART.body(), px, color)
	l.text = txt
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func _button(parent: Node, caption: String, key: String) -> Button:
	var b := Button.new()
	b.name = key
	b.text = caption
	b.theme_type_variation = "ChipButton"
	b.add_theme_font_override("font", ART.bold())
	b.add_theme_font_size_override("font_size", 17)
	b.custom_minimum_size = Vector2(80,42)
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	parent.add_child(b)
	return b

func _page(key: String, caption: String, icon: String, intro: String, count := "", counter := "") -> VBoxContainer:
	var page := _column(_sheet, 9)
	page.name = key + "Page"
	var head := _row(page)
	head.name = "Summary"
	var title := _text(head, caption, 22, P.PAPER, ART.heading(), "Caption")
	title.visible = not in_book
	if count != "":
		var n := _text(head, count, 16, P.HONEY, ART.bold(), counter)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.autowrap_mode = TextServer.AUTOWRAP_OFF
		n.size_flags_horizontal = SIZE_SHRINK_END
	var note := _text(page, intro, 16, P.PAPER, ART.body(), "Note")
	if in_book:
		page.visible = false
		_pages[key] = page
		var tab := _button(_index, caption, key+"Index")
		tab.set_meta("caption",caption)
		tab.tooltip_text = caption
		tab.icon = ART.ICONS.texture(icon,24,P.HONEY,P.WALNUT)
		tab.toggle_mode = true
		tab.pressed.connect(_open.bind(key))
		tab.focus_entered.connect(_open.bind(key))
		_tabs[key] = tab
		# Normal book width fits the one-line summary and tally side by side.
		if not _compact:
			note.reparent(head)
			head.move_child(note,1)
	var entries := _column(page, 9)
	entries.name = key
	return entries

func _open(key: String):
	for k in _tabs:
		_tabs[k].set_pressed_no_signal(k == key)
		_pages[k].visible = k == key
	if key != _current:
		_current = key
		_scroll.scroll_vertical = 0
		_wire_page()

# The left edge of every list always leads back to the selected category.
# Focus on the entire card scrolls its clue into view, even without a button.
func _wire_page():
	if not in_book: return
	var tab: Button = _tabs[_current]
	var prev: Control
	tab.focus_neighbor_right = NodePath(".")
	var list: Control = _pages[_current].get_node(_current)
	if _current == "Species":
		_wire_species(tab, list.get_child(0))
		return
	for card in list.get_children():
		var targets: Array = card.find_children("*", "Button", true, false).filter(func(b): return not b.disabled)
		if targets.is_empty():
			card.focus_mode = FOCUS_ALL
			targets.append(card)
		for target in targets:
			var reveal := _reveal_card.bind(card, target)
			if not target.focus_entered.is_connected(reveal):
				target.focus_entered.connect(reveal)
			target.focus_neighbor_left = target.get_path_to(tab)
			if not prev:
				tab.focus_neighbor_right = tab.get_path_to(target)
			else:
				target.focus_neighbor_top = target.get_path_to(prev)
				prev.focus_neighbor_bottom = prev.get_path_to(target)
			prev = target

# ScrollContainer follows the button, which leaves taller cards' hints,
# tickets and rewards below the page. Wait for the new text to wrap after
# pressing Start. For cards taller than the pane, keep following the button.
func _reveal_card(card: Control, target: Control):
	for i in 2: await get_tree().process_frame  # the first may still belong to the frame of the press itself
	if not is_instance_valid(target) or not target.has_focus(): return
	if card.size.y <= _scroll.size.y: _scroll.ensure_control_visible(card)

# Read the wildlife guide like the grid on the page. Left returns to
# the category only from the first column. Down keeps the current column
# except when only one animal remains in the last row.
func _wire_species(tab: Button, grid: GridContainer):
	var count := grid.get_child_count()
	var cols := grid.columns
	for i in count:
		var card := grid.get_child(i) as Control
		card.focus_mode = FOCUS_ALL
		if i==0: tab.focus_neighbor_right = tab.get_path_to(card)
		var col := i % cols
		var left := tab if col==0 else grid.get_child(i-1)
		var right := card if col==cols-1 or i+1>=count else grid.get_child(i+1)
		card.focus_neighbor_left = card.get_path_to(left)
		card.focus_neighbor_right = card.get_path_to(right)
		if i>=cols: card.focus_neighbor_top = card.get_path_to(grid.get_child(i-cols))
		var next := mini(i+cols,count-1) if i-col+cols<count else i
		card.focus_neighbor_bottom = card.get_path_to(grid.get_child(next))

func _card(parent: Node, key: String, art := "", active := false, icon := "") -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = key
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	var frame := MENUS._box(P.GOLD if active else P.PAPER, P.HONEY if active else P.OAT, 2, 16, 10 if _compact else 14, 10)
	panel.add_theme_stylebox_override("panel", frame)
	panel.focus_entered.connect(func(): frame.border_color = P.PERSIMMON)
	panel.focus_exited.connect(func(): frame.border_color = P.HONEY if active else P.OAT)
	parent.add_child(panel)
	var row := _row(panel, 8 if _compact else 14)
	row.name = "Row"
	if art != "" or icon != "":
		var picture := TextureRect.new()
		picture.name = "Illustration"
		picture.mouse_filter = MOUSE_FILTER_IGNORE
		picture.texture = load(art) if art != "" else ART.ICONS.texture(icon, 38, P.MOSS, P.PAPER)
		picture.custom_minimum_size = Vector2.ONE * ((62 if _compact else 92) if art != "" else 38)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(picture)
	var words := _column(row)
	words.name = "Entry"
	words.size_flags_vertical = SIZE_SHRINK_CENTER
	return words

func _name(words: Node, title: String):
	_text(words, title, 19 if _compact else 21, P.INK, ART.heading(), "Name")

func _stamp(words: Node, txt: String):
	_text(words, txt, 15, P.MOSS, ART.bold(), "Stamp")

func _trick_card(records: Dictionary):
	var words := _card(_activities, "TrickRecords", "", false, "bike")
	var chain := int(records.get("best_chain", 0))
	var wheelie := int(records.get("best_wheelie_tenths", 0))
	var manual := int(records.get("best_manual_tenths", 0))
	_name(words, "Trick challenge")
	var key := PROMPTS.key("trick")
	if chain == 0:
		_text(words, "Ride a bike and hold %s for a two-second wheelie. Try it on a longboard for a manual." % key)
	elif chain < 3:
		_text(words, "Link three tricks. Tap %s in the air, land cleanly, then start the next trick within three seconds." % key)
	elif wheelie < 50:
		_text(words, "Try a five-second wheelie. Hold %s on a moving bike and steer through a turn." % key)
	elif manual < 50:
		_text(words, "Try a five-second manual. Hold %s while rolling on a longboard." % key)
	else:
		_text(words, "Go for a chain of %d. Try a midair twirl on skates with %s." % [chain + 1, key])
	if chain > 0:
		var best := ["Best chain ×%d" % chain]
		if wheelie > 0: best.append("Wheelie %.1f s" % (wheelie / 10.0))
		if manual > 0: best.append("Manual %.1f s" % (manual / 10.0))
		_stamp(words, "   ·   ".join(best))

func _flowers():
	var save: Dictionary = ex.st()
	var progress = save.get("trail_finds")
	var stems: Array = progress.stems if progress is Dictionary and progress.get("stems") is Array else []
	var secrets := get_tree().get_first_node_in_group("secrets") if book and ex.main.free_play() else null
	var trail: Node = secrets.finds if secrets else null
	if stems.is_empty() and not trail: return
	var bunch := BASKET.last_bouquet(save)
	var count := stems.size() % BASKET.FULL
	var guided: bool = trail and trail.guiding_flowers()
	var words := _card(_activities, "TrailFlowers", "", guided, "leaf" if stems.is_empty() else "")
	_name(words, "A flower ride" if bunch.is_empty() else "Pressed flowers")
	if not stems.is_empty():
		var plate := preload("res://ui/pressed_flowers.gd").new()
		plate.custom_minimum_size.y = 62.
		words.add_child(plate)
		plate.show_bunch(stems if bunch.is_empty() else bunch)
	var detail := "Pick five bunches by the trail to make a bouquet and a postcard frame."
	if not bunch.is_empty(): detail = "These five are yours to keep, even if you give the bouquet away."
	if count:
		detail = "%d of 5 bunches. Ride through flowers beside the trail to fill your basket." % count if bunch.is_empty() else "Your latest bouquet. You have %d of 5 bunches for the next one." % count
	var note := _text(words,detail)
	if not book: return
	var actions := _column(words if _compact else words.get_parent(),6)
	actions.size_flags_horizontal = SIZE_FILL
	actions.size_flags_vertical = SIZE_SHRINK_CENTER
	if not bunch.is_empty():
		var open := _button(actions,"Use frame","PressedCamera")
		open.pressed.connect(ex.camera_from_book.bind(book,BASKET.FRAME.id))
	if trail and (guided or (not ex.main.bakery and ex.main.map_block_reason() == "")):
		var ride := _button(actions,"Stop directions" if guided else "Find flowers","FlowerRide")
		ride.pressed.connect(func():
			if ex.page != book or not is_instance_valid(trail): return
			if guided and trail.guiding_flowers(): ex.main.lifestyle.guide.set_outing({})
			elif not trail.start_flower_ride():
				note.text = "No more flowers nearby today. Try again tomorrow."
				return
			book.close_book(false)
			ex.main.menus.close_pause())

func _refresh_activities(focus_id := ""):
	var page_at := _scroll.scroll_vertical
	for item in _activities.get_children():
		_activities.remove_child(item)
		item.queue_free()
	var focus: Button
	_flowers()
	if ex.main.free_play():
		_trick_card(ex.main.save.get("bike_tricks", {}))
	for a in ex.minigames.entries():
		var words := _card(_activities,a.id,"res://ui/guide/%s.png" % a.kind,a.selected)
		var line := _row(words)
		_name(line,a.name)
		var count := _text(line,"%d / %d" % [a.found,a.total],16,P.MOSS,ART.bold(),"Count")
		count.autowrap_mode = TextServer.AUTOWRAP_OFF
		count.size_flags_horizontal = SIZE_SHRINK_END
		if a.done:
			count.hide()
			line.add_child(preload("res://interact/outing_stamp.gd").new(a.kind,a.stamped,a.times,70.))
		var desc: String = a.hint
		var route: Dictionary = {}
		if a.total == 0: desc = "The zoo is getting ready for visitors."
		elif a.locked and not a.done: desc += " Opens later in the story."
		elif a.selected and ex.minigames.guide():
			route = ex.minigames.route_stop(a.id)
			if route.get("clue","") != "": desc = route.clue
		_text(words,desc)
		if a.kind=="campus":
			var ticket:=preload("res://ui/green_ticket.gd").new()
			words.add_child(ticket)
			ticket.show_progress(ex.minigames.state().progress.get(a.id,{}),"",P.GOLD if a.selected else P.PAPER)
		if a.kind == "architecture":
			var facts: Dictionary = a.get("facts",{})
			for key in ex.minigames.state().progress.get(a.id,{}):
				if facts.has(key): _text(words,facts[key])
		if a.done and not a.selected: _stamp(words,"Completed" if a.times<2 else "Completed %d times" % a.times)
		if not a.locked and a.total > 0:
			if a.selected: _stamp(words, "Next stop  ·  " + route.label if route.get("label","") != "" else "In progress")
			var actions := _column(words if _compact else words.get_parent(),6)
			actions.size_flags_horizontal = SIZE_FILL
			actions.size_flags_vertical = SIZE_SHRINK_CENTER
			if not route.is_empty():
				var pin := _button(actions,"Hide route" if ex.minigames.is_guided(a.id) else "Guide me","Guide")
				pin.pressed.connect(_change.bind(a.id,"guide"))
			var button := _button(actions, "Stop" if a.selected else "Again" if a.done else "Start", "Select")
			button.pressed.connect(_change.bind(a.id,"stop" if a.selected else "start"))
			if focus_id == a.id: focus = button
	if focus_id != "":
		_wire_page()
		if focus:
			focus.grab_focus()
			_scroll.scroll_vertical = page_at  # the new cards have no place yet: the page stays where she was reading

func _change(id: String, action: String):
	match action:
		"start": ex.minigames.select(id)
		"stop": ex.minigames.cancel()
		"guide": ex.minigames.toggle_pin(id)
	_refresh_activities(id)

func _nature():
	var j: Dictionary = ex.journal()
	var wl: Node = ex.main.wildlife
	var animals: Array = wl.SPECIES if wl else []
	var seen: int = animals.filter(func(a): return j.species.has(a.id)).size()
	var list := _page("Species","Wildlife","leaf","Stay near an animal for a moment to record a sighting.", "%d / %d" % [seen,animals.size()],"Progress")
	progress = list.get_node("../Summary/Progress")
	var grid := GridContainer.new()
	grid.columns = 1 if _compact else 2
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",10)
	list.add_child(grid)
	for s in animals:
		var record: Dictionary = j.species.get(s.id,{})
		var words := _card(grid,s.id,"res://ui/guide/%s.png" % s.id)
		_name(words,s.name)
		_text(words,s.seen,15,P.MOSS,ART.bold())
		_text(words,s.fact if record else "Not seen yet.",16,P.LEATHER,null,"Fact")
		if record:
			_stamp(words,"First seen at %s, %s" % [record.get("place","Greenville"),record.get("short",record.get("date",""))])
			if int(record.get("petted",0)) > 0: _stamp(words,"Dogs petted: %d" % int(record.petted))

func _places():
	var j: Dictionary = ex.journal()
	var places: Array = ex.spots.list
	var found: int = places.filter(func(s): return j.spots.has(s.id)).size()
	var list := _page("Spots","Hidden spots","map","Find the quiet corners that unlock new postcard frames.","Found %d / %d" % [found,places.size()],"SpotsProgress")
	spots_progress = list.get_node("../Summary/SpotsProgress")
	for i in places.size():
		var s: Dictionary = places[i]
		var record: Dictionary = j.spots.get(s.id,{})
		var words := _card(list,s.id,"",false,"postcard" if record else "map")
		var title := _row(words)
		_name(title,s.name if record else "Clue %02d" % (i+1))
		_text(words,s.lore if record else s.hint,16,P.LEATHER,null,"Lore")
		if record:
			var swatch := Panel.new()
			swatch.custom_minimum_size = Vector2(40,28)
			swatch.add_theme_stylebox_override("panel",MENUS._box(Color(s.reward.rule),Color(s.reward.border),5,4,0,0))
			title.add_child(swatch)
			_stamp(words,"Found %s, %s  ·  %s frame" % [record.get("short",""),record.get("clock",""),s.reward.name])

func _story():
	var story := mission_rows(ex.main.content)
	var done := story.filter(func(r): return r.status == "done").size()
	var list := _page("Missions","Story","journal","Your rides around Greenville, one chapter at a time.","%d / %d" % [done,story.size()],"MissionsProgress")
	for r in story:
		var icon: String = {"locked":"lock","active":"mission","done":"check"}.get(r.status,"bike")
		var giver: String = ex.main.content.data.quests[r.id].giver
		var path := "res://sunday/portraits/%s.png" % giver
		if r.status == "locked" or not ResourceLoader.exists(path): path = ""
		var words := _card(list,r.id,path,r.status == "active",icon)
		_name(words,r.title)
		_text(words,r.detail)

func _social():
	var content = ex.main.content
	if content == null or content.get("friends") == null: return
	var rows: Array = content.friends.journal_rows()
	var list := _page("Friends","Friends","person","Chat, bring a gift or deliver a photo to grow a friendship.","%d met" % rows.size(),"FriendsProgress")
	for r in rows:
		var path := "res://sunday/portraits/%s.png" % r.id
		var words := _card(list,r.id,path if ResourceLoader.exists(path) else "",false,"person")
		_name(words,r.name)
		var row := _row(words)
		var hearts: Control = preload("res://content/hearts.gd").new(16.0)
		hearts.size_flags_vertical = SIZE_SHRINK_CENTER
		hearts.set_value(int(r.level),float(r.frac))
		row.add_child(hearts)
		_text(row,r.level_name,16,P.MOSS,ART.bold())
		if not r.likes.is_empty(): _text(words,"Loves " + ", ".join(PackedStringArray(r.likes)))
		_text(words,"Next heart  ·  " + str(r.next) if int(r.level)<5 else "Best friends")
		if r.gifted: _stamp(words,"Gift given today")
	if rows.is_empty():
		var words := _card(list,"MeetSomeone","res://ui/guide/coffee.png")
		_name(words,"Say hello")
		_text(words,"Walk up to someone with a name above their head. You'll find their favorite things here after you meet.")
	if in_book: return
	var pr = content.get("photo_requests")
	if not pr: return
	var reqs: Array = pr.journal_rows()
	var requests := _page("PhotoRequests","Photo requests","postcard","Take a photo and bring it back to your neighbor.","%d / %d" % [pr.state().delivered.size(),pr.by_id.size()],"PhotoProgress")
	for r in reqs:
		var words := _card(requests,r.id,"",r.tracked,"postcard")
		_name(words,r.title)
		_text(words,"Deliver the photo to %s" % r.npc if r.status == "taken" else "%s  ·  %s" % [r.hint,r.npc])
		_stamp(words,"+%d Rabbit Bucks" % int(r.bucks) + ("  ·  On your map" if r.tracked else ""))
	if reqs.is_empty(): _text(requests,"Ask around for a new request.",16,P.PAPER)

func _history():
	var m: Node = ex.main
	var lore = get_node_or_null("/root/Events/Lore")
	var cards: Array = lore.cards if lore else []
	var read: Array = lore.read_ids() if lore else []
	var notes: Array = []
	if m and m.content: notes = m.content.mission_lore_entries(m.save,m.content.data.quests)
	var list := _page("LoreNotes","Local history","info","Read landmark cards with %s to save their stories." % PROMPTS.action("use"),"%d notes  ·  %d / %d cards" % [notes.size(),read.size(),cards.size()],"LoreProgress")
	notes.reverse()
	for i in notes.size():
		var n: Dictionary = notes[i]
		var words := _card(list,"Note%d"%i,"",false,"journal")
		_name(words,n.get("title",""))
		_text(words,n.text)
		var q: String = n.get("quest","")
		_stamp(words,(q + "  ·  " if q != "" else "") + "Source: " + n.get("source",""))
	for c in cards:
		if c.id in read:
			var words := _card(list,c.id,"",false,"card")
			_name(words,c.title)
			_text(words,c.one_liner + " " + c.detail)
			_stamp(words,"Source: " + c.get("source_title",c.source_note))
	if notes.is_empty() and read.is_empty():
		var words := _card(list,"StartHere","res://ui/guide/architecture.png")
		_name(words,"Stories in the stone")
		_text(words,"Look for a card at a Greenville landmark. Your first discovery will go here.")

static func _mission_row(content, q: Dictionary) -> Dictionary:
	var s: Dictionary = content.st()
	var giver: String = content.npc(q.giver).get("name", q.giver)
	if content.quest_completed(q.id) and not s.quests.has(q.id):
		return {"id": q.id, "title": q.title, "status": "done", "detail": "Complete · " + giver}
	if s.quests.has(q.id):
		return {"id": q.id, "title": q.title, "status": "active", "detail": "In progress · step %d of %d · %s" % [int(s.quests[q.id].step) + 1, q.steps.size(), content.describe(content.step(q.id))]}
	if content.quest_available(q):
		return {"id": q.id, "title": q.title, "status": "available", "detail": "Ready · meet %s" % giver}
	var why: String = content.quest_locked_reason(q)
	return {"id": q.id, "title": q.title, "status": "locked", "detail": why if why != "" else "Opens later in the story"}

# b35: the six chapters in story order (content.STORY_CHAIN); Knox's is labelled the Final Chapter.
static func mission_rows(content) -> Array:
	var rows := []
	var chain: Array = content.STORY_CHAIN if content.has_method("is_gig") else []
	var ids: Array = chain if not chain.is_empty() else content.data.quests.values().filter(func(q): return q.get("story", false) and not q.get("world_mission", false)).map(func(q): return q.id)
	for i in ids.size():
		var q: Dictionary = content.data.quests.get(ids[i], {})
		if q.is_empty(): continue
		var r := _mission_row(content, q)
		r.chapter = "Final Chapter" if q.get("final", false) else "Chapter %d" % (i + 1)
		r.title = "%s · %s" % [r.chapter, q.title]
		rows.append(r)
	return rows

static func side_rows(content) -> Array:
	var rows := []
	for q in content.data.quests.values():
		if not q.get("story", false): rows.append(_mission_row(content, q))
	return rows

# b35: every quest outside the story chain is a Rabbit Bucks gig (side quests and World Missions), open after the final
# chapter. Rows carry the bucks so the journal can show the pay.
static func gig_rows(content) -> Array:
	var rows := []
	for q in content.data.quests.values():
		if content.has_method("is_gig") and not content.is_gig(q): continue
		if not content.has_method("is_gig") and q.get("story", false): continue
		var r := _mission_row(content, q)
		r.bucks = content.quest_reward(q.id) if content.has_method("quest_reward") else int(q.get("reward_bucks", 0))  # b39 difficulty pay
		r.world = q.get("world_mission", false)
		rows.append(r)
	return rows
