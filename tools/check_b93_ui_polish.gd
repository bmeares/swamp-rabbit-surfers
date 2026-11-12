extends SceneTree
# b93 UI jank pass: the systemic fixes stay fixed.
#   tools/run_check.sh --timeout=420 check_b93_ui_polish            (desktop phase, then re-runs itself with --touch)
#   tools/run_check.sh check_b93_ui_polish -- --phase=touch         (touch phase only)
# 1 glyphs: every non-ASCII character in a UI string literal (game/**/*.gd) or content JSON (game/data/**) has a real
#   glyph in the body, button, heading, small-caps fonts and Godot's default font (bundled Noto Symbols fallbacks).
# 2 text size: no visible text under MIN_PX real pixels on the audited screens at 1280x800 (Standard UI size).
# 3 bounds: no text-bearing control outside the viewport (outside scroll areas) and no two visible siblings of a
#   non-container parent overlapping, at 1280x800, 1920x1080 and 1600x720.
# 4 focus: every audited modal screen has an initial focus inside it, and its D-pad neighbour graph reaches every
#   focusable control from that focus (no dead ends / unreachable buttons).
# 5 touch: with --touch, every visible button on the audited screens is at least 44 px in both directions.
# 6 the specific b93 fixes: rebind shows stick / trigger bindings, the pause forecast line sits on the Game page,
#   controller names in the controls text are Xbox names, the updates panel is a centred card.
const MIN_PX := 14.0
const TOUCH_MIN := 44.0
const SIZES := [Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(1600, 720)]
var failures := 0
var assertions := 0
var host: Node
var cui: Node
var touch := false

func check(ok: bool, text: String):
	assertions += 1
	print("B93_UI ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1

func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func settle(sec := 0.3):
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0): await process_frame

# --- 1 glyph coverage -------------------------------------------------------------------------------------------
func _files(dir: String, ext: String, out: Array):
	var d := DirAccess.open(dir)
	if d == null: return
	for f in d.get_files():
		if f.get_extension() == ext: out.append(dir.path_join(f))
	for sub in d.get_directories():
		if sub.begins_with("."): continue
		_files(dir.path_join(sub), ext, out)

func _chars_in(text: String, into: Dictionary, src: String):
	for i in text.length():
		var c := text.unicode_at(i)
		if c > 127 and not into.has(c): into[c] = src

func glyphs():
	var used := {}
	var gd: Array = []
	_files("res://", "gd", gd)
	var lit := RegEx.create_from_string("\"(?:[^\"\\\\\\n]|\\\\.)*\"")
	for p in gd:
		var t := FileAccess.get_file_as_string(p)
		for line in t.split("\n"):
			var code := line
			var hash := _comment_at(line)
			if hash >= 0: code = line.substr(0, hash)
			for m in lit.search_all(code): _chars_in(m.get_string(), used, p)
	var js: Array = []
	_files("res://data", "json", js)
	for p in js: _chars_in(FileAccess.get_file_as_string(p), used, p)
	var th: Theme = load("res://ui/menus.gd").make_theme()
	var fonts := {"body": th.get_font("font", "Label"), "button": th.get_font("font", "Button"), "heading": th.get_font("font", "Heading"),
		"caps": th.get_font("font", "SmallCaps"), "default": ThemeDB.fallback_font}
	var emoji := func(c: int) -> bool: return c >= 0x1F000 or (c >= 0xFE00 and c <= 0xFE0F) or c == 0x200D  # colour emoji: drawn by the OS, never UI copy
	var missing := {}
	for c in used:
		if emoji.call(c): continue
		for k in fonts:
			if k == "heading" and c < 0x2000: continue  # Fraunces headings are Latin copy; symbols must still resolve there
			if not fonts[k].has_char(c):
				missing["%s U+%04X %s" % [String.chr(c), c, k]] = used[c]
	var keys := missing.keys()
	check(keys.is_empty(), "every UI / content character has a glyph in every UI font (%d characters) %s" % [used.size(), " ".join(keys.slice(0, 8).map(func(k): return "%s(%s)" % [k, str(missing[k]).get_file()]))])
	for c in [0x2605, 0x2606, 0x25CE, 0x23F1, 0x2315, 0x21BA, 0x2502]:
		check(fonts.body.has_char(c) and fonts.default.has_char(c), "%s U+%04X resolves in body + default font (known tofu)" % [String.chr(c), c])

# A '#' outside a string literal starts a comment.
func _comment_at(line: String) -> int:
	var q := ""
	var i := 0
	while i < line.length():
		var ch := line[i]
		if q != "":
			if ch == "\\": i += 1
			elif ch == q: q = ""
		elif ch == "\"" or ch == "'": q = ch
		elif ch == "#": return i
		i += 1
	return -1

# --- integration defects (coordinator, b93) ---------------------------------------------------------------------
# A tiny stand-in object with the named properties (main / world_missions / arena / content ...).
func _stub(props: Dictionary) -> Node:
	var src := "extends Node\n"
	for k in props: src += "var %s\n" % k
	var sc := GDScript.new()
	sc.source_code = src
	sc.reload()
	var n: Node = sc.new()
	for k in props: n.set(k, props[k])
	return n

func defects():
	# 1 ui_layout._discover: an arena whose banner was freed with its HUD (cancel / clear) must not error, and the
	#   probes after it (popup) still run.
	var hud_layer := Control.new()
	var banner := PanelContainer.new()
	var popup := Label.new()
	root.add_child(hud_layer); root.add_child(popup)
	hud_layer.add_child(banner)
	var arena := _stub({"banner": banner, "popup": popup})
	var wm := _stub({"arena": arena})
	var fake_main := _stub({"world_missions": wm, "content": null})
	root.add_child(fake_main)
	hud_layer.free()  # frees the banner too, as the arena's clear() does
	var LAYOUT = load("res://ui/ui_layout.gd")
	var lay: Node = LAYOUT.new()
	lay.main = fake_main
	root.add_child(lay)
	lay._discover()
	check(LAYOUT.entries.any(func(e): return is_instance_valid(e.c) and e.c == popup), "ui_layout: a freed arena banner is skipped and the popup after it is still registered")
	# the arena drops its banner / popup references when it clears
	var src := FileAccess.get_file_as_string("res://content/mission_arena.gd")
	check(RegEx.create_from_string("hud = null\\s*\\n\\s*banner = null").search(src) != null, "mission_arena.clear(): banner / popup references cleared with the HUD")
	lay.queue_free(); popup.queue_free(); fake_main.queue_free()
	# 2 trolley.riding_me(): main freed (shutdown, quit to title) answers false instead of touching a freed object
	var TROLLEY = load("res://crowd/trolley.gd")
	var tr: Node = TROLLEY.new()
	var gone := _stub({"content": null})
	var crowd := _stub({"main": gone})
	tr.crowd = crowd
	tr.t = {"node": null}
	gone.free()
	var answer = tr.riding_me()
	check(typeof(answer) == TYPE_BOOL and answer == false, "trolley.riding_me(): false (no error) once main is freed (got %s)" % answer)
	var no_crowd: Node = TROLLEY.new()
	var answer2 = no_crowd.riding_me()
	check(typeof(answer2) == TYPE_BOOL and answer2 == false, "trolley.riding_me(): false with no crowd (got %s)" % answer2)
	tr.free(); no_crowd.free(); crowd.free()
	# 3 the kids' playground loop in cutscenes.gd plays at -2 dB like room_to_grow/opening_beat.gd (was +8 dB)
	var cs := FileAccess.get_file_as_string("res://content/cutscenes.gd")
	check(cs.contains('sfx_loop("playground_kids_distant", tour_kids[0], -2.0)'), "cutscenes: kids' distant loop at -2 dB, not +8")
	await frames(2)

# --- screen measurements ---------------------------------------------------------------------------------------
func scale_of(c: CanvasItem) -> float:
	return root.get_final_transform().x.x * c.get_global_transform_with_canvas().x.length()

func _texts(n: Node, out: Array):
	if n is CanvasItem and not n.is_visible_in_tree(): return
	if n is CanvasLayer and not n.visible: return
	if n is Control and n.modulate.a > 0.05:
		var t := ""
		if n is Label or n is Button or n is LineEdit: t = n.text
		elif n is RichTextLabel: t = n.get_parsed_text()
		if t.strip_edges() != "" and n.size.x > 1: out.append(n)
	for c in n.get_children(): _texts(c, out)

func in_scroll(c: Node) -> bool:
	var p := c.get_parent()
	while p:
		if p is ScrollContainer: return true
		p = p.get_parent()
	return false

func measure(name: String, top: Node, size_check := true):
	var texts := []
	_texts(top, texts)
	var vis := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(2)
	var small := []
	var out := []
	for c: Control in texts:
		var key := "normal_font_size" if c is RichTextLabel else "font_size"
		var px: float = c.get_theme_font_size(key) * scale_of(c)
		if px < MIN_PX - 0.01: small.append("%s(%.1f)" % [c.name, px])
		if not in_scroll(c) and c.get_global_rect().size.x > 0 and not vis.encloses(c.get_global_rect()):
			out.append("%s%s" % [c.name, c.get_global_rect()])
	if size_check: check(small.is_empty(), "%s @%s: text >= %d px (%d labels) %s" % [name, root.size, MIN_PX, texts.size(), " ".join(small.slice(0, 6))])
	check(out.is_empty(), "%s @%s: no text off screen %s" % [name, root.size, " ".join(out.slice(0, 4))])
	# siblings of plain Controls / PanelContainers (containers lay their children out themselves)
	var bad := []
	for p in [top] + top.find_children("*", "Control", true, false):
		if not (p is Control) or not p.is_visible_in_tree() or p is Container: continue
		var kids: Array = p.get_children().filter(func(k): return k is Control and k.is_visible_in_tree() and k.modulate.a > 0.05 and k.mouse_filter != Control.MOUSE_FILTER_IGNORE and not (k is ColorRect or k is TextureRect) and k.get_global_rect().has_area())
		for i in kids.size():
			for j in range(i + 1, kids.size()):
				var a: Rect2 = kids[i].get_global_rect().grow(-1)
				var b: Rect2 = kids[j].get_global_rect().grow(-1)
				if a.intersects(b) and not a.encloses(b) and not b.encloses(a): bad.append("%s×%s" % [kids[i].name, kids[j].name])
	check(bad.is_empty(), "%s @%s: no overlapping siblings %s" % [name, root.size, " ".join(bad.slice(0, 4))])

func focus_loop(name: String, top: Node):
	var focusables: Array[Control] = []
	cui._focusables(top, focusables)
	cui.focus_screen(top)
	var f: Control = root.gui_get_focus_owner()
	var inside: bool = f != null and (f == top or top.is_ancestor_of(f))
	check(inside, "%s: initial focus inside the screen (%s)" % [name, f.name if f else "none"])
	if not inside or focusables.size() < 2: return
	var seen := {f: true}
	var queue: Array = [f]
	while not queue.is_empty():
		var c: Control = queue.pop_front()
		for side in [SIDE_TOP, SIDE_BOTTOM, SIDE_LEFT, SIDE_RIGHT]:
			var path: NodePath = c.get_focus_neighbor(side)
			var nb: Node = c.get_node_or_null(path) if not path.is_empty() else null
			if nb is Control and not seen.has(nb) and nb in focusables:
				seen[nb] = true
				queue.append(nb)
	var missed := focusables.filter(func(c): return not seen.has(c)).map(func(c): return str(c.name))
	check(missed.is_empty(), "%s: D-pad reaches all %d controls from the initial focus %s" % [name, focusables.size(), " ".join(missed.slice(0, 5))])

func touch_targets(name: String, top: Node):
	var small := []
	var vis := root.get_visible_rect()
	for b: BaseButton in top.find_children("*", "BaseButton", true, false):
		if not b.is_visible_in_tree() or b.modulate.a < 0.05: continue
		var r := b.get_global_rect()
		if not vis.intersects(r): continue
		var k := b.get_global_transform_with_canvas().get_scale().x
		if minf(r.size.x, r.size.y) * k < TOUCH_MIN - 0.5: small.append("%s(%dx%d)" % [b.name, r.size.x * k, r.size.y * k])
	check(small.is_empty(), "%s @%s touch: every button >= %d px %s" % [name, root.size, TOUCH_MIN, " ".join(small.slice(0, 6))])

func screen(name: String, open: Callable, close: Callable, sizes := SIZES, do_focus := true):
	for sz in sizes:
		root.size = sz
		await frames(2)
		await open.call()
		await frames(3)
		await settle(0.25)
		var top: Node = cui.screen()
		if top == null:
			check(false, name + ": opens as a controller screen")
			return
		measure(name, top, sz == Vector2i(1280, 800) and not touch)
		if touch: touch_targets(name, top)
		elif do_focus and sz == Vector2i(1280, 800): focus_loop(name, top)
		await close.call()
		await frames(3)

func run():
	touch = "--touch" in OS.get_cmdline_user_args()
	var phase := "all"
	for a in OS.get_cmdline_user_args(): if a.begins_with("--phase="): phase = a.trim_prefix("--phase=")
	if touch: phase = "touch"
	if phase in ["all", "desktop", "defects"]: await defects()
	if phase == "defects":
		finish(); return
	if phase in ["all", "desktop"]: glyphs()
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(3)
	root.size = Vector2i(1280, 800)
	cui = root.get_node("ControllerUI")
	cui.pad_active = not touch
	var M = host.menus
	var title_close := func(): M.show_title(); await frames(2)
	await screen("title", func(): M.show_title(), func(): pass)
	await screen("title_settings", func():
		M.show_title(); await frames(2)
		M.title_ui.get_node("Menu/Settings").grab_focus()
		M.title_ui.get_node("SettingsPanel").visible = true, title_close, [Vector2i(1280, 800), Vector2i(1920, 1080)])
	await screen("slots", func(): M.show_slots(true), title_close)
	await screen("mode_choice", func(): M.show_mode_choice(1), title_close)
	await screen("difficulty", func(): M.show_difficulty(1), title_close)
	await screen("friends", func(): M.show_friends(), title_close)
	await screen("join_friend", func(): M.show_join_friend(), title_close)
	var gu := root.get_node_or_null("GameUpdate")
	await screen("updates", func(): M.open_updates(), func(): if gu: gu.close_menu())
	if gu and not touch:
		M.open_updates(); await frames(3)
		var card: Control = gu.panel.find_child("Card", true, false) if is_instance_valid(gu.panel) else null
		var vr := root.get_visible_rect()
		check(card != null and card is PanelContainer and absf(card.get_global_rect().get_center().x - vr.get_center().x) < 4.0 and card.size.x < vr.size.x - 40,
			"updates: a centred themed card, not a full-screen sheet (%s)" % (card.get_global_rect() if card else "none"))
		var back: Array = gu.panel.find_children("*", "Button", true, false).filter(func(b): return b.text == "Back")
		check(not back.is_empty(), "updates: the close button reads Back (it opens from the title too)")
		gu.close_menu(); await frames(2)
	# --- in game
	host._offline()
	await frames(2)
	M.hide_title()
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	await frames(10)
	await screen("pause", func(): M.open_pause(), func(): M.close_pause())
	await screen("rebind", func():
		M.open_pause(); await frames(2)
		M.open_rebind(), func(): M.close_pause(), [Vector2i(1280, 800), Vector2i(1600, 720)])
	await screen("scrapbook", func():
		M.open_pause(); await frames(2)
		M.open_scrapbook("Journal"), func(): M.close_pause(), [Vector2i(1280, 800), Vector2i(1600, 720)])
	await screen("store", func(): host.lifestyle.shop(), func(): host.lifestyle.close_panel())
	if phase == "touch":
		finish(); return
	# --- 6 specific b93 fixes
	root.size = Vector2i(1280, 800)
	var A11Y = load("res://ui/a11y_prefs.gd")
	check(A11Y.pad_name("sprint") == "LT / RT" and A11Y.pad_name("move_forward").begins_with("Left stick up"), "rebind: stick / trigger bindings named (sprint '%s', forward '%s'), not '—'" % [A11Y.pad_name("sprint"), A11Y.pad_name("move_forward")])
	var pad_text: String = M.CONTROLS_PAD
	check(not RegEx.create_from_string("\\b[LR][12]\\b").search(pad_text) and pad_text.contains("Sprint: LT or RT"), "controls text: Xbox names only (LT / RT / LB / RB), no L2 / R1 mixed in")
	check(not M.CONTROLS_KEYBOARD.contains("Actions: H") and M.CONTROLS_KEYBOARD.contains("Hammock: H"), "controls text: H / L3 is the Hammock, not a second 'Actions'")
	M.open_pause(); await frames(2)
	var wx := Label.new(); wx.name = "WeatherLine"; wx.text = "Clear all day"
	var layout: Node = M.pause_ui.find_children("*", "VBoxContainer", true, false)[0]
	layout.add_child(wx); layout.move_child(wx, 1)  # exactly what weather.gd _attach does
	await frames(3)
	check(is_instance_valid(wx) and wx.get_parent() and wx.get_parent().name == "GamePage", "pause: the forecast line moves onto the Game page (in %s)" % (wx.get_parent().name if is_instance_valid(wx) and wx.get_parent() else "none"))
	M.close_pause(); await frames(2)
	var th: Theme = M.make_theme()
	var sw: Texture2D = th.get_icon("unchecked", "CheckButton")
	check(sw != null and sw.get_width() >= 36, "desktop theme: CheckButton draws the pill switch (%s)" % (str(sw.get_size()) if sw else "none"))
	# HUD at Deck size: text floor and nothing off screen
	var hud: Node = host.get_node_or_null("HUD")
	if hud:
		for sz in SIZES:
			root.size = sz
			await settle(0.3)
			measure("hud", hud, sz == Vector2i(1280, 800))
	# phone pass in a child process
	if phase == "all":
		var outp := []
		var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://../tools/check_b93_ui_polish.gd", "--", "--touch"]
		var code := OS.execute(OS.get_executable_path(), args, outp, true)
		var lines: PackedStringArray = "".join(outp).split("\n")
		var tp := 0
		var tf := 0
		for l in lines:
			if l.begins_with("B93_UI PASS"): tp += 1
			elif l.begins_with("B93_UI FAIL"):
				tf += 1
				print("  touch ", l)
		check(code == 0 and tf == 0 and tp > 0, "touch phase (--touch child run): %d passed, %d failed, exit %d" % [tp, tf, code])
	finish()

func finish():
	print("B93_UI %s %d assertions, %d failures" % ["PASS" if failures == 0 else "FAIL", assertions, failures])
	quit(1 if failures else 0)
