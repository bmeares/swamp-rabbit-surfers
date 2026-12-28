extends MarginContainer
## A page of the paused ride. Explore and ControllerUI already share focus, Back and Escape here.
const PICKS = preload("res://events/tonight.gd")
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const HUD = preload("res://ui/hud.gd")
const SCROLL = preload("res://ui/touch_scroll.gd")
const STAMPS = preload("res://ui/greenville_stamps.gd")
var ex: Node
var main: Node
var dp: float
var body := VBoxContainer.new()
var scroll := SCROLL.new()

func _init(explore: Node, scale_dp: float):
	name = "Tonight"
	ex = explore
	main = ex.main
	dp = scale_dp

func _ready():
	get_parent().get_node("SafeArea").hide()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", P.cover(dp, 18.0))
	panel.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(panel)
	panel.add_child(scroll)
	scroll.follow_focus = true
	if preload("res://ui/touch_controls.gd").wanted(): scroll.show_position(dp)
	scroll.add_child(body)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", roundi(8*dp))
	var ev: Node = get_node("/root/Events")
	var wx: Node = get_node("/root/Weather")
	var done := PICKS.progress(ev, ex.st())
	var rows := PICKS.suggestions(ex, done)
	var guide: Node = main.lifestyle.guide
	var routing: bool = main.free_play() and main.bakery.is_empty() and guide != null
	var blocked: String = main.map_block_reason()
	var action := "Choose a ride for directions" if routing else "Choose a place to pin on the map"
	body.add_child(_line("Tonight in Greenville", ART.heading(), 30, P.PAPER))
	body.add_child(_line("%s   ·   %s   ·   %s   ·   %s" % [ev.date_text(), HUD.clock_text(main.env.hour),
		str(main.env.season).capitalize(), wx.LABEL[wx.state]], ART.bold(), 17, P.HONEY))
	body.add_child(_line(action if blocked.is_empty() else blocked, ART.body(), 17, P.OAT))
	var first: Button
	for stop in rows:
		var b: Button = main.menus._choice_button(stop.title, stop.label, dp, _go.bind(stop, routing))
		b.name = stop.id.trim_prefix(PICKS.PREFIX)
		b.accessibility_name = "%s. %s. %s" % [stop.title, stop.label, "Get directions" if routing else "Show on map"]
		b.disabled = not blocked.is_empty()
		b.get_child(0).add_theme_constant_override("margin_right", roundi(50*dp))
		b.find_child("Name", true, false).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var icon := TextureRect.new()
		icon.texture = ART.ICONS.texture("pushpin" if routing else "map", roundi(23*dp), P.HONEY)
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		icon.position.x -= 16*dp
		b.add_child(icon)
		body.add_child(b)
		if first == null and not b.disabled: first = b
	if guide and str(guide.outing.get("id", "")).begins_with(PICKS.PREFIX):
		var stop := Button.new()
		stop.name = "Stop"
		stop.text = "Stop directions"
		stop.custom_minimum_size.y = 48*dp
		stop.pressed.connect(func(): guide.set_outing({}); close_book())
		body.add_child(stop)
	if ev.day_match(ev.defs.ice_on_main.when, ev.now_day()) or ev.christmas.santa_out() or ev.is_active("holiday_lights") or ev.is_active("ice_on_main"):
		_outing(done, ev)
	var back := Button.new()
	back.name = "Close"
	back.text = "Back"
	back.icon = ART.ICONS.texture("back", roundi(19*dp), P.HONEY)
	back.custom_minimum_size.y = 48*dp
	back.pressed.connect(close_book)
	body.add_child(back)
	body.minimum_size_changed.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()
	(first if first else back).grab_focus()

func _line(text: String, font: Font, px: int, color: Color) -> Label:
	var line := Label.new()
	line.text = text
	ART.type(line, font, roundi(px*dp), color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return line

func _outing(done: Array, ev: Node):
	var title := HBoxContainer.new()
	title.name = "ChristmasOuting"
	title.add_theme_constant_override("separation", roundi(10*dp))
	var stamp := Control.new()
	stamp.custom_minimum_size = Vector2.ONE * 48*dp
	stamp.mouse_filter = MOUSE_FILTER_IGNORE
	stamp.draw.connect(func():
		var center := stamp.size*.5
		stamp.draw_circle(center, 23*dp, Color(PICKS.FRAME.border), true, -1, true)
		STAMPS.imprint(stamp, center, 23*dp, PICKS.FRAME))
	title.add_child(stamp)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.add_child(_line("Christmas outing   ·   %d / 4" % done.size(), ART.bold(), 19, P.HONEY))
	var reward := "Your %s frame is in the camera." if done.size() == 4 else "Finish all four to earn the %s postcard frame."
	words.add_child(_line(reward % PICKS.FRAME.name, ART.body(), 16, P.PAPER))
	title.add_child(words)
	body.add_child(title)
	var list := GridContainer.new()
	list.columns = 2
	list.add_theme_constant_override("h_separation", roundi(10*dp))
	var found: Array = ex.st().get("seasonal", {}).get("found", {}).get(PICKS.ORNAMENTS, [])
	var labels := {"ornaments":"Ornaments %d/8" % found.size(), "santa":"Santa’s garland", "ice_on_main":"A lap on the ice", "holiday_lights":"Liberty Bridge lights"}
	var hints := {"ornaments":"Nov 20 – Jan 1", "santa":"Dec, 4 – 10:30 pm", "ice_on_main":"11 am – 10 pm", "holiday_lights":"Dec, after dark"}
	if not main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		hints.santa = "Offline only"
	elif is_instance_valid(ev.christmas.santa) and ev.christmas.santa.busy():
		hints.santa = "Take it by the river"
	elif ev.date().month == 12 and ev.christmas._festival_on_main():
		hints.santa = "After festival day"
	for id in labels:
		var text: String = labels[id] + "   ·   " + ("Done" if id in done else hints[id])
		var line := _line(text, ART.bold() if id in done else ART.body(), 16, P.HONEY if id in done else P.OAT)
		line.size_flags_horizontal = SIZE_EXPAND_FILL
		list.add_child(line)
	body.add_child(list)

func _fit():
	var vp := get_viewport()
	var ins := HUD.safe_insets(vp)
	var ratio := SCROLL.dp(vp)/dp if preload("res://ui/touch_controls.gd").wanted() else 1.
	SCROLL.scale_sheet(self,ratio)
	var target := vp.get_visible_rect().size/ratio
	offset_right = target.x
	offset_bottom = target.y
	var room := target - Vector2(ins[0]+ins[2], ins[1]+ins[3])/ratio
	var pad := maxf(10*dp, (room.x - 640*dp)*.5)
	add_theme_constant_override("margin_left", roundi(pad+ins[0]/ratio))
	add_theme_constant_override("margin_right", roundi(pad+ins[2]/ratio))
	add_theme_constant_override("margin_top", roundi(ins[1]/ratio))
	add_theme_constant_override("margin_bottom", roundi(ins[3]/ratio))
	scroll.custom_minimum_size.y = minf(body.get_combined_minimum_size().y, maxf(40*dp, room.y-60*dp))

func close_book():
	ex.page = null
	get_parent().get_node("SafeArea").show()
	var original: Control = get_parent().find_child("TonightButton", true, false)
	if original: original.grab_focus()
	queue_free()

func _go(stop: Dictionary, routing: bool):
	if is_queued_for_deletion() or not main.map_block_reason().is_empty(): return
	if routing and main.content.guide_visit(""):
		main.lifestyle.guide.set_outing(stop)
		main.menus.close_pause()
	else:
		# Preserve the story objective and any delivery already on the road.
		main.menus.close_pause()
		var at := Vector2(stop.position.x, stop.position.z)
		main.map.open_at(at, 10.0)
		main.map._set_pending(at, stop.title)
