# Journal page (pause menu -> JOURNAL): a panel beside the pause column in the menus' theme (ui/menus.gd make_theme).
# Title row: "Journal" in Fraunces with the species progress "7 / 11" in gold small caps. Wildlife: a card per species
# world/wildlife.gd shows (name; when and where it is seen; once seen, its one-line fact and a "first seen at <place>,
# <date>" stamp; unseen cards keep the fact back). Hidden spots, "found 3 / 8": found ones carry their name, the lore
# and the frame they unlocked; the rest a gentle hint. Scrolls; Close (or the link again, or Esc) leaves.
extends PanelContainer

const MENUS = preload("res://ui/menus.gd")
var ex: Node
var progress: Label
var spots_progress: Label

func _ready():
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 72 + 460 + 28
	offset_right = -56
	offset_top = 36
	offset_bottom = -36
	var j: Dictionary = ex.journal()
	var wl: Node = ex.main.wildlife
	var species: Array = wl.SPECIES if wl else []
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	var title := HBoxContainer.new()
	title.name = "TitleRow"
	var h := Label.new()
	h.text = "Journal"
	h.theme_type_variation = "Heading"
	title.add_child(h)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(gap)
	progress = Label.new()
	progress.name = "Progress"
	progress.theme_type_variation = "SmallCaps"
	progress.add_theme_font_size_override("font_size", 18)
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.text = "%d / %d" % [species.filter(func(s): return j.species.has(s.id)).size(), species.size()]
	title.add_child(progress)
	var close := Button.new()
	close.name = "Close"
	close.text = "Close"
	close.theme_type_variation = "ChipButton"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func(): ex.open_page(name))
	title.add_child(close)
	v.add_child(title)
	v.add_child(_rule())
	_missions_section(v)  # b33: the mission log
	v.add_child(_rule())
	if _social_sections(v): v.add_child(_rule())  # b36: friends and photo requests
	v.add_child(_section("Activities", "Choose one adventure. Progress is saved as you explore."))
	var activities := VBoxContainer.new()
	activities.name = "Activities"
	activities.add_theme_constant_override("separation", 8)
	v.add_child(activities)
	_refresh_activities(activities)
	v.add_child(_rule())
	_lore_section(v)
	v.add_child(_rule())
	v.add_child(_section("Wildlife", "Stand near an animal and watch it for a moment: within 26 feet, a second and a half."))
	var grid := GridContainer.new()
	grid.name = "Species"
	# b33 QA: two columns need ~510 design units; at the Deck's Large size the page is ~450 wide and the grid pushed the
	# whole page off the right edge (a ScrollContainer takes its content's min width). One column when narrow.
	grid.columns = 2 if get_viewport_rect().size.x - (72 + 460 + 28 + 56) >= 560.0 else 1
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for s in species:
		grid.add_child(_species_card(s, j.species.get(s.id, {})))
	v.add_child(grid)
	var sp_list: Array = ex.spots.list
	var found: int = sp_list.filter(func(s): return j.spots.has(s.id)).size()
	var head := _section("Hidden spots", "Eight quiet places along the trail and in the parks. Each one leaves you a postcard frame.")
	spots_progress = Label.new()
	spots_progress.name = "SpotsProgress"
	spots_progress.theme_type_variation = "SmallCaps"
	spots_progress.text = "FOUND %d / %d" % [found, sp_list.size()]
	head.get_child(0).add_child(spots_progress)
	v.add_child(head)
	var sl := VBoxContainer.new()
	sl.name = "Spots"
	sl.add_theme_constant_override("separation", 10)
	for s in sp_list:
		sl.add_child(_spot_card(s, j.spots.get(s.id, {})))
	v.add_child(sl)
	sc.add_child(v)
	add_child(sc)
	close.grab_focus()

func _refresh_activities(box: VBoxContainer):
	for child in box.get_children(): child.queue_free()
	for a in ex.minigames.entries():
		var card := PanelContainer.new()
		card.name = a.id
		card.add_theme_stylebox_override("panel", card_box(a.done or a.selected))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := Label.new()
		title.text = a.name
		title.theme_type_variation = "Heading"
		title.add_theme_font_size_override("font_size", 19)
		words.add_child(title)
		var desc := Label.new()
		desc.text = a.hint
		if a.total == 0: desc.text += "\nZoo exhibits are being prepared."
		elif a.locked and not a.done: desc.text += "\nUnlocks after the story milestone."
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 15)
		words.add_child(desc)
		if a.kind == "architecture":
			var facts: Dictionary = a.get("facts", {})
			var found: Dictionary = ex.minigames.state().progress.get(a.id, {})
			for key in found:
				if facts.has(key):
					var fact := Label.new()
					fact.text = facts[key]
					fact.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					fact.add_theme_font_size_override("font_size", 15)
					words.add_child(fact)
		row.add_child(words)
		var action := Button.new()
		action.name = "Select"
		action.theme_type_variation = "ChipButton"
		action.text = "DONE" if a.done else ("ACTIVE" if a.selected else ("UNLOCK LATER" if a.locked else "SELECT"))
		action.disabled = a.done or a.selected or a.locked or a.total == 0
		action.tooltip_text = "Zoo exhibits are being prepared." if a.total == 0 else ("Finish the story milestone first." if a.locked else "")
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		action.pressed.connect(func():
			ex.minigames.select(a.id)
			_refresh_activities(box))
		row.add_child(action)
		var count := Label.new()
		count.text = "%d / %d" % [a.found, a.total]
		count.theme_type_variation = "SmallCaps"
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(count)
		card.add_child(row)
		box.add_child(card)

func _rule() -> TextureRect:
	var r := TextureRect.new()
	r.texture = MENUS._gradient(Vector2(1, 0), [[0.0, Color(MENUS.ACCENT, 0.85)], [0.6, Color(MENUS.ACCENT, 0.4)], [1.0, Color(MENUS.ACCENT, 0.0)]])
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.custom_minimum_size = Vector2(320, 1)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return r

func _section(title: String, line: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var h := Label.new()
	h.text = title
	h.theme_type_variation = "Heading"
	h.add_theme_font_size_override("font_size", 24)
	row.add_child(h)
	v.add_child(row)
	var l := Label.new()
	l.text = line
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.7))
	v.add_child(l)
	return v

static func card_box(seen: bool) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color(0.2, 0.135, 0.085, 0.62) if seen else Color(MENUS.INK, 0.45)
	b.border_color = Color(MENUS.ACCENT, 0.4 if seen else 0.14)
	b.set_border_width_all(1)
	b.set_corner_radius_all(6)
	b.content_margin_left = 14
	b.content_margin_right = 14
	b.content_margin_top = 10
	b.content_margin_bottom = 12
	return b

func _species_card(s: Dictionary, seen: Dictionary) -> PanelContainer:
	var c := PanelContainer.new()
	c.name = s.id
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.add_theme_stylebox_override("panel", card_box(not seen.is_empty()))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var n := Label.new()
	n.name = "Name"
	n.text = s.name
	n.theme_type_variation = "Heading"
	n.add_theme_font_size_override("font_size", 20)
	n.add_theme_constant_override("shadow_outline_size", 0)
	if seen.is_empty():
		n.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.55))
	v.add_child(n)
	var w := Label.new()
	w.text = s.seen.to_upper()
	w.theme_type_variation = "SmallCaps"
	w.add_theme_font_size_override("font_size", 15)
	w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.62))
	v.add_child(w)
	var f := Label.new()
	f.name = "Fact"
	f.text = s.fact if seen else "Not seen yet."
	f.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	f.add_theme_font_size_override("font_size", 15)
	if seen.is_empty():
		f.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.45))
	v.add_child(f)
	if seen:
		var st := Label.new()
		st.name = "Stamp"
		st.text = ("First seen at %s, %s" % [seen.get("place", "Greenville"), seen.get("short", seen.get("date", ""))]).to_upper()
		st.theme_type_variation = "SmallCaps"
		st.add_theme_font_size_override("font_size", 15)
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(st)
	c.add_child(v)
	return c

func _spot_card(s: Dictionary, found: Dictionary) -> PanelContainer:
	var c := PanelContainer.new()
	c.name = s.id
	c.add_theme_stylebox_override("panel", card_box(not found.is_empty()))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var row := HBoxContainer.new()
	var n := Label.new()
	n.name = "Name"
	n.text = s.name if found else "An undiscovered place"
	n.theme_type_variation = "Heading"
	n.add_theme_font_size_override("font_size", 20)
	n.add_theme_constant_override("shadow_outline_size", 0)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if found.is_empty():
		n.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.55))
	row.add_child(n)
	if found:
		var sw := ColorRect.new()  # the frame's colours, a small swatch
		sw.color = Color(s.reward.border)
		sw.custom_minimum_size = Vector2(22, 22)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var inner := ColorRect.new()
		inner.color = Color(s.reward.rule)
		inner.position = Vector2(6, 6)
		inner.size = Vector2(10, 10)
		sw.add_child(inner)
		row.add_child(sw)
	v.add_child(row)
	var l := Label.new()
	l.name = "Lore"
	l.text = s.lore if found else s.hint
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 15)
	if found.is_empty():
		l.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.55))
	v.add_child(l)
	if found:
		var st := Label.new()
		st.name = "Stamp"
		st.text = ("Found %s, %s  ·  %s frame" % [found.get("short", ""), found.get("clock", ""), s.reward.name]).to_upper()
		st.theme_type_variation = "SmallCaps"
		st.add_theme_font_size_override("font_size", 15)
		v.add_child(st)
	c.add_child(v)
	return c

# b32 Greenville Lore: the true local history picked up on missions (newest first), then the landmark
# lore cards read so far, each with its source. Unread cards keep their facts back.
func _lore_section(v: VBoxContainer):
	var m: Node = ex.main
	var lore = get_node_or_null("/root/Events/Lore")
	var cards: Array = lore.cards if lore else []
	var read: Array = lore.read_ids() if lore else []
	var notes: Array = []
	if m and m.content: notes = m.content.mission_lore_entries(m.save, m.content.data.quests)
	var head := _section("Greenville Lore", "Real history behind the places you visit. Mission steps add notes here; landmark cards open with %s where a card prompt appears." % preload("res://ui/input_prompts.gd").action("use"))
	head.name = "GreenvilleLore"
	var count := Label.new()
	count.name = "LoreProgress"
	count.theme_type_variation = "SmallCaps"
	count.text = "NOTES %d  ·  CARDS %d / %d" % [notes.size(), read.size(), cards.size()]
	head.get_child(0).add_child(count)
	v.add_child(head)
	var box := VBoxContainer.new()
	box.name = "LoreNotes"
	box.add_theme_constant_override("separation", 8)
	notes.reverse()
	for n in notes:
		box.add_child(_lore_card(n.get("title", ""), n.text, n.get("source", ""), n.get("quest", "")))
	for c in cards:
		if c.id in read: box.add_child(_lore_card(c.title, c.one_liner + " " + c.detail, c.get("source_title", c.source_note), ""))
	if notes.is_empty() and read.is_empty():
		var empty := Label.new()
		empty.text = "Nothing yet. Finish a mission step or read a landmark card to start your collection."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.55))
		box.add_child(empty)
	v.add_child(box)

func _lore_card(title: String, text: String, source: String, quest: String) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", card_box(true))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	var n := Label.new()
	n.text = title
	n.theme_type_variation = "Heading"
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.add_theme_font_size_override("font_size", 19)
	n.add_theme_constant_override("shadow_outline_size", 0)
	col.add_child(n)
	var t := Label.new()
	t.text = text
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_font_size_override("font_size", 15)
	col.add_child(t)
	var st := Label.new()
	st.text = (("From " + quest + "  ·  ") if quest != "" else "") + "Source: " + source
	st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st.add_theme_font_size_override("font_size", 15)
	st.add_theme_color_override("font_color", Color(MENUS.ACCENT, 0.85))
	col.add_child(st)
	c.add_child(col)
	return c

# --- b33 mission log -------------------------------------------------------------------------------------------
# The main story in order with its state (complete / in progress with the current task / where to start / what to
# finish first), the World Missions count, and the side missions you have going or can pick up. Finished missions
# say so; nothing here restarts one.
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

func _missions_section(v: VBoxContainer):
	var content = ex.main.get("content") if ex and ex.main else null
	if content == null or ex.main.free_play():
		return
	var story := mission_rows(content)
	var done := story.filter(func(r): return r.status == "done").size()
	var head := _section("Missions", "Your story so far. Finished missions stay finished; friends remember what you did together.")
	var count := Label.new()
	count.name = "MissionsProgress"
	count.theme_type_variation = "SmallCaps"
	count.text = "STORY %d / %d" % [done, story.size()]
	head.get_child(0).add_child(count)
	v.add_child(head)
	var box := VBoxContainer.new()
	box.name = "Missions"
	box.add_theme_constant_override("separation", 8)
	for r in story: box.add_child(_mission_card(r))
	v.add_child(box)
	# b35: Rabbit Bucks gigs, low-key side jobs that open after the final chapter.
	var gigs := gig_rows(content)
	var gigs_done := gigs.filter(func(r): return r.status == "done").size()
	var open_story: bool = content.has_method("story_complete") and not content.story_complete()
	var gigs_ready: bool = content.has_method("gigs_open") and content.gigs_open()  # b36: open after Mike's first shift, between chapters
	var ghead := _section("Rabbit Bucks gigs", ("Optional side jobs for neighbors, paid in Rabbit Bucks. Take one whenever you're between story chapters; look for $ over a neighbor's head." if gigs_ready else "Side jobs for neighbors, paid in Rabbit Bucks. They open after your first pizza shift with Main St Mike.") if open_story else "Optional side jobs for neighbors, paid in Rabbit Bucks. Look for $ over a neighbor's head.")
	var gcount := Label.new()
	gcount.name = "GigsProgress"
	gcount.theme_type_variation = "SmallCaps"
	gcount.text = "GIGS %d / %d" % [gigs_done, gigs.size()]
	ghead.get_child(0).add_child(gcount)
	v.add_child(ghead)
	var gbox := VBoxContainer.new()
	gbox.name = "Gigs"
	gbox.add_theme_constant_override("separation", 8)
	var open := gigs.filter(func(r): return r.status in ["active", "available"])
	open.sort_custom(func(a, b): return a.status == "active" and b.status != "active")
	for r in open.slice(0, 6):
		var row: Dictionary = r.duplicate()
		if int(row.get("bucks", 0)) > 0: row.detail = "%s  ·  +%d Rabbit Bucks" % [row.detail, int(row.bucks)]
		gbox.add_child(_mission_card(row))
	if open.is_empty():
		var none := Label.new()
		none.text = (("Finish the story chapter you're on, then check back with neighbors." if content.story_mission_active() else "No gig on offer right now. Explore, and check back with neighbors.") if gigs_ready else "Do a pizza shift for Main St Mike first: the gigs open after that.") if open_story else ("Every gig is done. Thank you, neighbor!" if gigs_done == gigs.size() else "No gig on offer right now. Explore, and check back with neighbors.")
		none.add_theme_font_size_override("font_size", 15)
		none.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.8))
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gbox.add_child(none)
	v.add_child(gbox)

func _mission_card(r: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = r.id
	card.add_theme_stylebox_override("panel", card_box(r.status in ["done", "active"]))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var mark := Label.new()
	mark.text = {"done": "✓", "active": "→", "available": "!", "locked": "○"}.get(r.status, "○")
	mark.add_theme_font_size_override("font_size", 22)
	mark.add_theme_color_override("font_color", MENUS.GOLD if r.status != "locked" else Color(MENUS.TEXT, 0.4))
	mark.custom_minimum_size.x = 22
	row.add_child(mark)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := Label.new()
	title.text = r.title
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 19)
	words.add_child(title)
	var detail := Label.new()
	detail.text = r.detail
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 15)
	detail.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.85 if r.status != "locked" else 0.55))
	words.add_child(detail)
	row.add_child(words)
	card.add_child(row)
	return card

# --- b36 SOCIAL: friends (hearts) and photo requests -------------------------------------------------------------------
func _social_sections(v: VBoxContainer) -> bool:
	var content = ex.main.get("content") if ex and ex.main else null
	if content == null or content.get("friends") == null: return false
	var pr = content.get("photo_requests")
	var reqs: Array = pr.journal_rows() if pr else []
	var phead := _section("Photo requests", "Neighbors would love a photo. Frame it in photo mode, then hand it over in person. No rush, and new asks turn up as you go.")
	var pc := Label.new()
	pc.name = "PhotoProgress"
	pc.theme_type_variation = "SmallCaps"
	pc.text = "DELIVERED %d / %d" % [pr.state().delivered.size(), pr.by_id.size()] if pr else ""
	phead.get_child(0).add_child(pc)
	v.add_child(phead)
	var pbox := VBoxContainer.new()
	pbox.name = "PhotoRequests"
	pbox.add_theme_constant_override("separation", 8)
	for r in reqs:
		var detail: String = ("Photo taken · deliver it to %s" % r.npc) if r.status == "taken" else "%s · asked by %s" % [r.hint, r.npc]
		detail += "  ·  +%d Rabbit Bucks" % int(r.bucks)
		if r.tracked: detail += "  ·  on your map"
		pbox.add_child(_mission_card({"id": r.id, "title": r.title, "detail": detail, "status": "active" if r.status == "taken" else "available"}))
	if reqs.is_empty():
		var none := Label.new()
		none.text = "No photo requests right now. Chat with neighbors: someone will ask."
		none.add_theme_font_size_override("font_size", 15)
		pbox.add_child(none)
	v.add_child(pbox)
	v.add_child(_rule())
	var f = content.friends
	var rows: Array = f.journal_rows()
	var fhead := _section("Friends", "Chat once a day, finish their gigs, bring a gift they'd like, take the photos they ask for. Every heart unlocks something.")
	var fc := Label.new()
	fc.name = "FriendsProgress"
	fc.theme_type_variation = "SmallCaps"
	fc.text = "%d MET" % rows.size()
	fhead.get_child(0).add_child(fc)
	v.add_child(fhead)
	var fbox := VBoxContainer.new()
	fbox.name = "Friends"
	fbox.add_theme_constant_override("separation", 8)
	for r in rows: fbox.add_child(_friend_card(r))
	if rows.is_empty():
		var none := Label.new()
		none.text = "Say hello to a neighbor: walk up and talk."
		none.add_theme_font_size_override("font_size", 15)
		fbox.add_child(none)
	v.add_child(fbox)
	return true

func _friend_card(r: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = str(r.id)
	card.add_theme_stylebox_override("panel", card_box(int(r.level) > 0))
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 3)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = str(r.name)
	title.theme_type_variation = "Heading"
	title.add_theme_font_size_override("font_size", 19)
	row.add_child(title)
	var hearts: Control = preload("res://content/hearts.gd").new(16.0)
	hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hearts.set_value(int(r.level), float(r.frac))
	row.add_child(hearts)
	var lvl := Label.new()
	lvl.text = str(r.level_name).to_upper()
	lvl.theme_type_variation = "SmallCaps"
	lvl.add_theme_color_override("font_color", MENUS.GOLD)
	lvl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lvl)
	words.add_child(row)
	var detail := Label.new()
	var bits: Array[String] = []
	if not r.likes.is_empty(): bits.append("Loves: " + ", ".join(PackedStringArray(r.likes)))
	bits.append(("Next heart: " + str(r.next)) if int(r.level) < 5 else "Best friends")
	if r.gifted: bits.append("Gift given today")
	detail.text = "  ·  ".join(PackedStringArray(bits))
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size", 15)
	detail.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.85))
	words.add_child(detail)
	card.add_child(words)
	return card
