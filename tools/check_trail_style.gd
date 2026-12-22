extends SceneTree
## Run with tools/run_check.sh check_trail_style, or pass --out=... to capture.
const Fonts := preload("res://ui/ui_fonts.gd")
const Icons := preload("res://ui/icons.gd")

class Loader extends Node:
	var next := 0
	var loading_stage := "Preparing nearby scenery"
	var tips: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/tips.json")).tips
	func loading_tip():
		var tip: String = tips[next % tips.size()].text
		next += 1
		return tip

var failures := 0
var out := ""
func check(ok: bool, msg: String):
	if ok: return
	printerr("STYLE FAIL ",msg)
	failures += 1

func _initialize(): call_deferred("run")

func run():
	var Menu = load("res://ui/menus.gd")
	var Art = load("res://ui/hud_art.gd")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	var dummy := Loader.new()
	root.add_child(dummy)
	var menus = Menu.new()
	dummy.add_child(menus)
	menus.main = dummy
	menus.progress_src = func(): return .74
	var theme = Menu.make_theme()
	check(theme.get_font("font","Heading") == Art.heading(),"shared headings")
	check(theme.get_font("font","Button") == Art.bold(),"shared controls")
	check(theme.get_font("font","Tip") == Art.body(),"shared tip font")
	check(Fonts.covers(Art.body(), "★".unicode_at(0)), "symbol fallback still available")
	var gear := Icons.texture("gear",26).get_image()
	check(gear.get_pixel(13,13).a < .01 and gear.get_pixel(13,5).a > .9,"settings gear has a transparent spindle and opaque rim")
	var screen = menus.show_loading()
	var sign: Control = screen.get_node("Sign")
	await process_frame
	for tip in menus._facts: tip.free()
	menus._facts.clear()
	for data in dummy.tips:
		var tip = Menu._loading_fact(data.text)
		sign.add_child(tip)
		menus._facts.append(tip)
	var wrapped := 0
	# These are logical sizes after UI scaling. Also exercise portrait and
	# unusually short windows without changing the user's preferences.
	for size in [Vector2(1280,800), Vector2(1024,640), Vector2(854,534), Vector2(650,430), Vector2(410,760), Vector2(802,270)]:
		screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
		screen.size = size
		menus._layout_loading(screen)
		await process_frame
		var card := Rect2(sign.position, sign.size * sign.scale)
		check(Rect2(Vector2.ZERO,size).encloses(card),"postcard stays on screen at %s" % size)
		check(sign.get_node("Status").get_rect().end.x <= sign.get_node("Percent").position.x, "status fits at %s" % size)
		for tip in menus._facts:
			var r: Rect2 = tip.get_rect()
			var tag := "%s %s" % [size,tip.text.left(25)]
			check(tip.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and absf(r.get_center().x - sign.size.x/2.) <= 1., "centered " + tag)
			check(r.position.x >= 35 and r.end.x <= sign.size.x-35 and r.position.y > 80 and r.end.y <= sign.size.y-18,"paper margins " + tag)
			check(tip.get_minimum_size().y <= r.size.y and tip.get_visible_line_count() >= tip.get_line_count(),"all lines visible " + tag)
			if tip.get_line_count() > 1: wrapped += 1
		if not out.is_empty() and size.x == 1280 and DisplayServer.get_name() != "headless":
			for tip in menus._facts: tip.modulate.a = 1. if "Poinsett Hotel" in tip.text else 0.
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("wrapping.png"))
	check(wrapped > 0,"long stories wrap")
	print("STYLE ",dummy.tips.size()," facts at 6 sizes, ",wrapped," wrapped, failures=",failures)
	dummy.free()
	quit(1 if failures else 0)
