extends SceneTree
# b36 FIXES: the Greenville Collection fits the screen at every size. Opens main.lifestyle.open_collection() with
# many "collection_provider" tabs (long titles like "Friends · 0 met · 0 best friends") at several window sizes and
# UI sizes (ui/ui_size.gd scales Window.content_scale_factor) and asserts the panel, the tab row, every tab, the list
# and the detail card lie inside the visible rect, no tab text is cut off without an ellipsis, and LB / RB
# (ControllerUI.cycle_tab) still walks every tab.
# Desktop / Deck: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b36_collection_fit.gd
# Phones:         ... -s res://../tools/check_b36_collection_fit.gd -- --touch
# Stills (Mac):   Godot --path game -s res://../tools/check_b36_collection_fit.gd -- --render --out=/abs/dir [--touch]
var failures := 0
var passes := 0
var render := false
var out := ""
var host: Node

class Provider extends Node:
	var title := ""
	var n_rows := 4
	func _ready(): add_to_group("collection_provider")
	func collection_tab_title() -> String: return title
	func collection_sections() -> Array:
		var rows := []
		for i in n_rows: rows.append({"label": "%s item %d with a fairly long label" % [title.get_slice(" · ", 0), i + 1], "value": "%d / 3" % (i % 4), "done": i % 2 == 0,
			"text": "A longer description so the detail card has several lines of text to wrap. " .repeat(3 + i)})
		return [{"title": title, "text": "Section text.", "rows": rows}, {"title": "More", "rows": rows.slice(0, 2)}]

const TITLES := ["Friends · 0 met · 0 best friends", "Home · 3 rooms · 12 pieces placed", "Seasons & festivals · 2 / 14",
	"District · Village of West Greenville · stage 2", "Photo requests · 1 / 9 delivered", "Shortcut gates · 4 / 11 open",
	"Explorer's journal of Greenville rooftops and hidden alleys"]

func check(ok: bool, label: String):
	print("B36C ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")

func frames(n := 2):
	for i in n: await process_frame

func inside(r: Rect2, vis: Rect2) -> bool:
	return r.position.x >= vis.position.x - 1.0 and r.position.y >= vis.position.y - 1.0 and r.end.x <= vis.end.x + 1.0 and r.end.y <= vis.end.y + 1.0

func run():
	var touch := "--touch" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if render: DirAccess.make_dir_recursive_absolute(out)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await frames(3)
	if host.menus.title_ui: host.menus.hide_title()
	if render: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var provs := []
	for i in TITLES.size():
		var p := Provider.new()
		p.name = "FitProvider%d" % i
		p.title = TITLES[i]
		p.n_rows = 3 + i
		root.add_child(p)
		provs.append(p)
	await process_frame
	var base := root.content_scale_factor
	# [label, window size, ui size factor (ui_size.gd SIZES; phones also get scale.mobile 1.15)]
	var cases := [["deck_1280x800_large", Vector2i(1280, 800), 1.2], ["deck_1280x800_larger", Vector2i(1280, 800), 1.32],
		["1920x1080", Vector2i(1920, 1080), 1.0], ["1920x1080_larger", Vector2i(1920, 1080), 1.32], ["1280x720", Vector2i(1280, 720), 1.0],
		["1280x720_larger", Vector2i(1280, 720), 1.32], ["1024x768", Vector2i(1024, 768), 1.0], ["2560x1080_ultrawide", Vector2i(2560, 1080), 1.0]]
	if touch:
		cases = [["phone_portrait_1080x2340", Vector2i(1080, 2340), 1.15], ["phone_portrait_1080x2340_larger", Vector2i(1080, 2340), 1.15 * 1.32],
			["phone_landscape_2340x1080", Vector2i(2340, 1080), 1.15], ["phone_landscape_2340x1080_larger", Vector2i(2340, 1080), 1.15 * 1.32],
			["phone_portrait_720x1600", Vector2i(720, 1600), 1.15], ["tablet_2048x1536", Vector2i(2048, 1536), 1.15]]
	for c in cases:
		if render: DisplayServer.window_set_size(c[1])
		root.size = c[1]
		root.content_scale_factor = base * float(c[2])
		await frames(2)
		host.lifestyle.open_collection()
		await frames(4)
		var cs: Control = host.lifestyle.panel
		await measure(cs, str(c[0]))
		if render:
			cs.tab = TITLES[0]
			cs.refresh()
			await frames(3)
			for k in cs.rows:
				if cs.entries[k].kind == "provider":
					cs.select(k)
					break
			await frames(6)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("collection_%s%s.png" % [c[0], "_touch" if touch else ""]))
			print("B36C STILL ", c[0])
			cs.tab = "Gear"
			cs.refresh()
			await frames(6)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("collection_%s%s_gear.png" % [c[0], "_touch" if touch else ""]))
		host.lifestyle.close_panel()
		await frames(2)
	for p in provs: p.queue_free()
	print("B36C done: %d passed, %d failed" % [passes, failures])
	quit(1 if failures > 0 else 0)

func measure(cs: Control, label: String):
	var vis := cs.get_viewport().get_visible_rect()
	var tag := "%s (visible %dx%d, dp %.2f)" % [label, int(vis.size.x), int(vis.size.y), cs.dp]
	var tabs: Array = cs.tabs_row.get_children()
	check(tabs.size() >= 13, "%s: %d tabs (built-ins + %d providers)" % [tag, tabs.size(), TITLES.size()])
	# walk every tab (the long ones too) and check the whole screen on each
	var ok_all := true
	var why := ""
	var cu: Node = root.get_node("ControllerUI")
	for i in tabs.size():
		var t: Button = cs.tabs_row.get_children()[i]
		if i == 0: t.pressed.emit()
		else: cu.cycle_tab(cs, 1)
		await frames(3)
		var r := _problems(cs, vis)
		if r != "":
			ok_all = false
			why += " [%s] %s" % [cs.tab, r]
	check(ok_all, "%s: panel, tabs, list and detail inside the screen on every tab%s" % [tag, why])
	check(cs.tab == str(cs.tabs_row.get_children()[-1].get_meta("tab_key")), "%s: RB walked to the last tab (%s)" % [tag, cs.tab])
	cu.cycle_tab(cs, 1)
	await frames(2)
	check(cs.tab == str(cs.tabs_row.get_children()[0].get_meta("tab_key")), "%s: RB wraps back to the first tab" % tag)
	cu.cycle_tab(cs, -1)
	await frames(2)
	check(cs.tab == str(cs.tabs_row.get_children()[-1].get_meta("tab_key")), "%s: LB goes back" % tag)
	var focus: Control = cs.get_viewport().gui_get_focus_owner()
	check(focus != null and cs.is_ancestor_of(focus), "%s: something in the Collection has D-pad focus (%s)" % [tag, focus.name if focus else "none"])
	print("B36C %s: mode %s, tab rows %d" % [tag, cs.tabs_row.name, _rows(cs.tabs_row)])

func _rows(row: Container) -> int:
	var ys := {}
	for t in row.get_children(): ys[int(t.position.y)] = true
	return ys.size()

func _problems(cs: Control, vis: Rect2) -> String:
	var bad := []
	if not inside(cs.get_global_rect(), vis): bad.append("panel %s" % cs.get_global_rect())
	var strip: bool = cs.tabs_row == cs.tab_hbox
	var row_rect: Rect2 = cs.tab_strip.get_global_rect() if strip else cs.tab_flow.get_global_rect()
	if not inside(row_rect, cs.get_global_rect()): bad.append("tab row %s" % row_rect)
	for t: Button in cs.tabs_row.get_children():
		var r := t.get_global_rect()
		if not strip and not inside(r, row_rect): bad.append("tab %s %s" % [t.text, r])
		if strip and t.button_pressed and not inside(r, row_rect.grow(1.0)): bad.append("active tab %s scrolled out %s" % [t.text, r])
		var font: Font = t.get_theme_font("font")
		var fs := t.get_theme_font_size("font_size")
		var need := font.get_string_size(t.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var sb: StyleBox = t.get_theme_stylebox("normal")
		var room := r.size.x - sb.get_margin(SIDE_LEFT) - sb.get_margin(SIDE_RIGHT)
		if need > room + 1.0 and t.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING: bad.append("tab %s clipped with no ellipsis" % t.text)
		if room < fs * 2.0: bad.append("tab %s squashed to %d px" % [t.text, int(room)])
	for n in ["Detail"]:
		var d: Control = cs.body.get_node(n)
		if not inside(d.get_global_rect(), cs.get_global_rect()): bad.append("detail %s" % d.get_global_rect())
		if d.size.y < 60.0: bad.append("detail only %d px tall" % int(d.size.y))
	if not inside(cs.scroll.get_global_rect(), cs.get_global_rect()): bad.append("list %s" % cs.scroll.get_global_rect())
	if cs.scroll.size.y < 80.0: bad.append("list only %d px tall" % int(cs.scroll.size.y))
	if cs.action.visible and not inside(cs.action.get_global_rect(), cs.get_global_rect()): bad.append("action button %s" % cs.action.get_global_rect())
	if not inside(cs.close.get_global_rect(), cs.get_global_rect()): bad.append("close %s" % cs.close.get_global_rect())
	if cs.tab_note.visible and not inside(cs.tab_note.get_global_rect(), cs.get_global_rect()): bad.append("tab note")
	return ", ".join(bad)
