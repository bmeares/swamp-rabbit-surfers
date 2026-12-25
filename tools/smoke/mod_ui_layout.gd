extends RefCounted
# In-game UI (from check_b39_ui.gd "_game"): with a tip, the mission card, a toast, a Greenville note, a journal toast,
# an unlock toast and the tutorial up at once, no two visible transient panels overlap at 1920x1080, 1280x800 and a
# phone (portrait + landscape, touch controls); one notice at a time; the pause menu's Difficulty row changes the level.

var s
var host: Node
var LAYOUT: Script

func _flood():
	var info = host.get_node("InfoCards")
	info.dismiss()
	info.state().hidden = false
	info.remember("place:smoke_%d" % randi(), "Falls Park on the Reedy", "Liberty Bridge curves over the falls: a 355-foot suspension bridge.")
	var guide = host.lifestyle.guide
	guide.peek()
	host.msg = "A toast from main.msg %d" % randi()
	guide.lore_notes.show_note({"title": "Textile Crescent", "text": "Greenville was once called the Textile Center of the World.", "source": "smoke"})
	var ix: Node = s.root.get_node_or_null("Interact")
	if ix and ix.explore and ix.explore.has_method("show_toast"): ix.explore.show_toast("Journal", "A heron by the falls", "Saved to your journal", 6.0)
	var prog = host.lifestyle.get("progression")
	if prog and prog.has_method("toast"): prog.toast("New gear", "Smoke-run helmet")
	var ob = guide.onboarding
	ob.start_tips()
	for i in 4: ob.tick(0.5)
	host.hud_prompt = "F to talk to Main St Mike"
	await s.settle(1.2)

func _no_overlap(where: String):
	var vr: Rect2 = s.root.get_visible_rect()
	var real := []
	for e in LAYOUT.entries:
		if is_instance_valid(e.c) and LAYOUT.showing(e.c) and vr.intersects(e.c.get_global_rect()) and not LAYOUT.held(e.c):
			real.append([e.c, e.c.get_global_rect()])
	if s.broke("overlap") and real.size() >= 2: real[1][1] = real[0][1]  # fault injection: two panels on the same rect
	var bad := []
	for i in real.size():
		for j in range(i + 1, real.size()):
			if real[i][1].grow(-1.0).intersects(real[j][1]): bad.append("%s × %s" % [real[i][0].name, real[j][0].name])
	if OS.get_environment("SMOKE_DEBUG") != "":
		for e in LAYOUT.entries:
			if is_instance_valid(e.c): print("LAYOUT ", e.c.name, " group=", e.group, " showing=", LAYOUT.showing(e.c), " held=", LAYOUT.held(e.c), " vis=", e.c.is_visible_in_tree(), " rect=", e.c.get_global_rect())
	var notices := 0
	for e in LAYOUT.entries:
		if is_instance_valid(e.c) and e.group == "notice" and LAYOUT.showing(e.c) and not LAYOUT.held(e.c) and vr.intersects(e.c.get_global_rect()): notices += 1
	var voices := []     # beside what D-pad up shows together (the flood asks for it) at most one panel speaks
	for e in LAYOUT.entries:
		if is_instance_valid(e.c) and e.voice >= 0 and e.voice not in LAYOUT.TOGETHER and LAYOUT.showing(e.c) and not LAYOUT.held(e.c) and vr.intersects(e.c.get_global_rect()): voices.append(str(e.c.name))
	s.check(voices.size() <= 1, "layout %s: one voice at a time (%s)" % [where, ", ".join(voices)])
	s.check(bad.is_empty() and real.size() >= 3 and notices <= 1, "layout %s: %d panels up at once (%s), none overlap, %d notice%s" % [where, real.size(), ", ".join(real.map(func(r): return str(r[0].name))), notices, s.list(bad)])

func run(smoke) -> void:
	s = smoke
	host = s.host
	LAYOUT = load("res://ui/ui_layout.gd")
	s.fresh_story_save()
	host.save["mission_guidance_hidden"] = false
	host.save.difficulty = 1
	var ob = host.lifestyle.guide.onboarding
	ob.auto_check = false
	ob.stage = ""
	ob.fresh = true
	host.save.erase("first_steps")
	s.root.size = Vector2i(1280, 800)
	await s.settle(0.3)
	await _flood()
	_no_overlap("1280x800")
	s.root.size = Vector2i(1920, 1080)
	await s.settle(0.3)
	await _flood()
	_no_overlap("1920x1080")
	var hud = host.get_node("HUD")
	var own_touch := false
	if hud.touch == null:
		hud.touch = load("res://ui/touch_controls.gd").new()
		hud.root.add_child(hud.touch)
		own_touch = true
	s.root.size = Vector2i(720, 1560)
	await s.settle(0.3)
	await _flood()
	_no_overlap("phone portrait 720x1560 + touch")
	s.root.size = Vector2i(1560, 720)
	await s.settle(0.3)
	await _flood()
	_no_overlap("phone landscape 1560x720 + touch")
	if own_touch:
		hud.touch.queue_free()
		hud.touch = null
	s.root.size = Vector2i(1280, 800)
	ob.skip()
	await s.settle(0.3)
	# pause: the Difficulty row
	host.menus.open_pause()
	await s.frames(4)
	var row: Node = host.menus.pause_ui.find_child("Difficulty", true, false) if host.menus.pause_ui else null
	if s.check(row != null, "pause: a Difficulty row in the Game tab"):
		s.check((row.find_child("Medium", true, false) as Button).button_pressed, "pause: the current level (Medium) is selected")
		(row.find_child("Hard", true, false) as Button).pressed.emit()
		await s.frames(1)
		s.check(int(host.save.get("difficulty", 0)) == 2 and s.DIFF.level(host) == 2, "pause: choosing Hard changes the level at once")
	host.menus.close_pause()
	await s.frames(2)
	host.save.erase("difficulty")
	host.msg = ""
	host.hud_prompt = ""
	host.get_node("InfoCards").dismiss()
