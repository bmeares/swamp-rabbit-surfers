extends PanelContainer
# b36 DISTRICT: the Build the District screen (district/build_mode.gd owns the logic). Full-rect, mouse-transparent
# except its cards; it is lifestyle.panel while open (ControllerUI treats it as a screen, manages_pad_focus: the mode
# drives the pad). Cards: the stage (top left), the "Land put to work" meter (top right), the bar (bottom: ◀ ▶ ·
# Rotate · Snap · Work / Place · Brief · Leave, and the device hint), a stage banner, toasts, a fact card for each
# building, and the opening summary.
var PROMPTS: Script  # res://ui/input_prompts.gd, loaded at run time (the ui scripts need the autoloads)
const GOLD := Color("e4bc75")
const BG := Color("10251ee8")
var mode: Node
var dp := 1.0
var stage_card: PanelContainer
var stage_title: Label
var stage_sub: Label
var stage_hover: Label
var meter_card: PanelContainer
var meter_rows := {}
var bar: PanelContainer
var bar_row: HFlowContainer
var hint: Label
var btn_work: Button
var btn_rot: Button
var btn_snap: Button
var btn_pick: Button
var btn_undo: Button
var btn_reset: Button
var btn_auto: Button
var banner: PanelContainer
var banner_title: Label
var banner_text: Label
var toast: Label
var _toast_t := 0.0
var fact: PanelContainer
var fact_title: Label
var fact_text: Label
var _fact_t := 0.0
var summary: PanelContainer
var _shown := {}
var cv: Control            # the full-screen canvas the cards sit on (a PanelContainer fits its one child)

func manages_pad_focus() -> bool: return true

func _ready():
	name = "DistrictBuildUI"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	cv = Control.new()
	cv.name = "canvas"
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cv)
	PROMPTS = load("res://ui/input_prompts.gd")
	var touch: bool = load("res://ui/touch_controls.gd").wanted()
	dp = load("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	var m: Node = mode.district.main
	if m and m.get("menus") and m.menus.has_method("touch_theme"): theme = m.menus.touch_theme(dp)
	# stage card
	stage_card = _card()
	cv.add_child(stage_card)
	var col := VBoxContainer.new()
	stage_card.add_child(col)
	stage_title = _label("", 22, GOLD)
	stage_title.theme_type_variation = "Heading"
	col.add_child(stage_title)
	stage_sub = _label("", 15, Color(1, 1, 1, 0.9))
	col.add_child(stage_sub)
	stage_hover = _label("", 15, Color("cfe7c4"))
	col.add_child(stage_hover)
	# meter
	meter_card = _card()
	cv.add_child(meter_card)
	var mc := VBoxContainer.new()
	meter_card.add_child(mc)
	var mt := _label(str(mode.district.data.meter.title), 18, GOLD)
	mc.add_child(mt)
	for k in [["surface", "Surface parking"], ["under", "Cars underground"], ["people", "People a day"], ["park", "Park added"], ["stars", "Planner's stars"]]:
		var row := HBoxContainer.new()
		var l := _label(k[1], 14, Color(1, 1, 1, 0.8))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var v := _label("", 15, Color.WHITE)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(v)
		mc.add_child(row)
		var pb := ProgressBar.new()
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 6 * dp)
		pb.max_value = 1.0
		pb.step = 0.001
		var fg := StyleBoxFlat.new()
		fg.bg_color = Color("8fc46a") if k[0] != "surface" else Color("9a9d9f")
		fg.set_corner_radius_all(3)
		var bgs := StyleBoxFlat.new()
		bgs.bg_color = Color(1, 1, 1, 0.12)
		bgs.set_corner_radius_all(3)
		pb.add_theme_stylebox_override("fill", fg)
		pb.add_theme_stylebox_override("background", bgs)
		mc.add_child(pb)
		meter_rows[k[0]] = [v, pb]
	var note := _label("people: " + str(mode.district.data.meter.people_note), 12, Color(1, 1, 1, 0.55))
	mc.add_child(note)
	# bar
	bar = _card()
	cv.add_child(bar)
	var bc := VBoxContainer.new()
	bar.add_child(bc)
	bar_row = HFlowContainer.new()
	bar_row.add_theme_constant_override("h_separation", int(6 * dp))
	bar_row.add_theme_constant_override("v_separation", int(4 * dp))
	bar_row.alignment = FlowContainer.ALIGNMENT_CENTER
	bc.add_child(bar_row)
	_btn("◀", func(): mode.next_task(-1))
	_btn("▶", func(): mode.next_task(1))
	btn_rot = _btn("Rotate", func(): mode.rotate_ghost(1))
	btn_snap = _btn("Snap to pad", func(): mode.snap_to_pad())
	btn_pick = _btn("Pick up", func(): mode.pick_up())
	btn_undo = _btn("Undo", func(): mode.undo())
	btn_reset = _btn("Reset this stage", func(): mode.reset_stage())
	btn_auto = _btn("Auto-place remaining", func(): mode.auto_place())
	btn_work = _btn("Work here", func(): mode.act())
	_btn("Brief", func(): show_banner(mode.stage_info(mode.stage), false))
	_btn("Leave (saved)", func(): mode.leave())
	hint = _label("", 13, Color(1, 1, 1, 0.72))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bc.add_child(hint)
	# banner
	banner = _card()
	cv.add_child(banner)
	var bnc := VBoxContainer.new()
	banner.add_child(bnc)
	banner_title = _label("", 28, GOLD)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bnc.add_child(banner_title)
	banner_text = _label("", 16, Color.WHITE)
	banner_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bnc.add_child(banner_text)
	banner.visible = false
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# toast
	toast = _label("", 17, Color.WHITE)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.08))
	toast.add_theme_constant_override("outline_size", int(6 * dp))
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(toast)
	# fact card
	fact = _card()
	cv.add_child(fact)
	var fc := VBoxContainer.new()
	fact.add_child(fc)
	fact_title = _label("", 17, GOLD)
	fc.add_child(fact_title)
	fact_text = _label("", 14, Color.WHITE)
	fact_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fc.add_child(fact_text)
	fact.visible = false
	fact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_layout)
	_layout()

func _card() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.border_color = GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(12 * dp)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", int(size * dp))
	l.add_theme_color_override("font_color", col)
	return l

func _btn(text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 46 * dp)
	b.pressed.connect(f)
	bar_row.add_child(b)
	return b

func _layout():
	var view := get_viewport().get_visible_rect().size
	var m := 14.0 * dp
	stage_card.position = Vector2(m, m)
	stage_card.custom_minimum_size.x = minf(420 * dp, view.x * 0.42)
	stage_card.reset_size()
	meter_card.custom_minimum_size.x = minf(300 * dp, view.x * 0.34)
	meter_card.reset_size()
	meter_card.position = Vector2(view.x - meter_card.size.x - m, m)
	var w := minf(view.x - 2.0 * m, 1100 * dp)
	bar.custom_minimum_size.x = w
	bar.reset_size()
	bar.position = Vector2((view.x - w) * 0.5, view.y - bar.size.y - m)
	var bw := minf(view.x - 2.0 * m, 720 * dp)
	banner.custom_minimum_size.x = bw
	banner.reset_size()
	banner.position = Vector2((view.x - bw) * 0.5, view.y * 0.22)
	toast.size = Vector2(view.x, 30 * dp)
	toast.position = Vector2(0, bar.position.y - 44 * dp)
	fact.custom_minimum_size.x = minf(380 * dp, view.x * 0.4)
	fact.reset_size()
	fact.position = Vector2(m, stage_card.position.y + stage_card.size.y + m)
	if summary:
		summary.reset_size()
		summary.position = (view - summary.size) * 0.5

func over(p: Vector2) -> bool:
	for c in [stage_card, meter_card, bar, summary]:
		if c and c.visible and c.get_global_rect().has_point(p): return true
	return false

func show_banner(info: Dictionary, first: bool):
	var i: int = mode.district.STAGES.find(str(info.get("id", "")))
	var n: int = mode.district.STAGES.size() - 1
	banner_title.text = ("Stage %d of %d · " % [i + 1, n] if i >= 0 else "") + str(info.get("name", ""))
	banner_text.text = str(info.get("brief", "")) + ("\nEverything you do is saved as you go." if first else "")
	banner.visible = true
	banner.modulate.a = 1.0
	mode.banner_t = 5.5
	_layout()

func flash(t: String):
	toast.text = t
	_toast_t = 3.2

func show_fact(title: String, text: String):
	if text == "": return
	fact_title.text = title
	fact_text.text = text
	fact.visible = true
	_fact_t = 6.0
	_layout()

func refresh():
	var dt := get_process_delta_time()
	_toast_t = maxf(0.0, _toast_t - dt)
	toast.modulate.a = clampf(_toast_t / 0.6, 0.0, 1.0)
	_fact_t = maxf(0.0, _fact_t - dt)
	fact.visible = _fact_t > 0.0
	banner.visible = mode.banner_t > 0.0
	banner.modulate.a = clampf(mode.banner_t / 0.8, 0.0, 1.0)
	var d: Node = mode.district
	var info: Dictionary = mode.stage_info(mode.stage)
	var i: int = d.STAGES.find(mode.stage)
	stage_title.text = str(info.get("name", ""))
	var left: int = mode.tasks.size()
	var bstage: bool = mode.building_stage()
	if mode.finished:
		stage_sub.text = "The district is open."
	elif bstage:
		var b: Dictionary = d.spec(mode.sel_building) if mode.sel_building != "" else {}
		stage_sub.text = "Stage %d of %d · placing: %s" % [i + 1, d.STAGES.size() - 1, str(b.get("name", "…"))]
	else:
		stage_sub.text = "Stage %d of %d · %d to go" % [i + 1, d.STAGES.size() - 1, left]
		if mode.stage == "clear":
			var cs := float(mode.S.get("clear_secs", 0.0))
			var gm: Dictionary = d.data.meter.medals.clear_secs
			stage_sub.text += "   ⏱ %d:%02d · %s" % [int(cs) / 60, int(cs) % 60, ("gold pace (under %d:%02d)" % [int(gm.gold) / 60, int(gm.gold) % 60]) if cs <= float(gm.gold) else (("silver pace (under %d:%02d)" % [int(gm.silver) / 60, int(gm.silver) % 60]) if cs <= float(gm.silver) else "no rush")]
	if bstage and mode.sel_building != "":
		var mtxt: String = {"gold": "★★★ Gold fit", "silver": "★★ Silver fit", "bronze": "★ Bronze fit"}.get(mode.ghost_medal, "Off the plan")
		stage_hover.text = ("%s · %d%% on the pad" % [mtxt, roundi(mode.ghost_iou * 100.0)]) if mode.ghost_ok else mode.ghost_reason
		if mode.ghost_ok and mode.ghost_warn != "": stage_hover.text += "\nThis covers the %s's pad: fine while there is still room for it." % mode.ghost_warn
		stage_hover.add_theme_color_override("font_color", Color("ffe08a") if mode.ghost_fit else (Color("cfe7c4") if mode.ghost_ok else Color("ffb4a0")))
	elif bstage:
		stage_hover.text = str(mode.hover.get("label", "")) if not mode.hover.is_empty() else "All placed. Click a building to pick it up, or wait to go on."
		stage_hover.add_theme_color_override("font_color", Color("cfe7c4"))
	else:
		stage_hover.text = str(mode.hover.get("label", "")) if not mode.hover.is_empty() else ""
		stage_hover.add_theme_color_override("font_color", Color("cfe7c4"))
	var p: Dictionary = d.progress(mode.S)
	_meter("surface", "%d spaces" % p.surface_spaces, float(p.surface_spaces) / maxf(1.0, d.surface_spaces()))
	_meter("under", "%d / %d" % [p.underground, int(d.data.garage.spaces)], float(p.underground) / maxf(1.0, float(d.data.garage.spaces)))
	_meter("people", "%d" % p.people, float(p.people) / 5000.0)
	_meter("park", "%.1f / %.1f acres" % [p.park_acres, p.park_acres_total], float(p.park_acres) / maxf(0.1, p.park_acres_total))
	var nb: int = d.data.buildings.size()
	_meter("stars", "★ %d / %d" % [int(p.stars), 3 * nb], float(p.stars) / (3.0 * nb))
	var clear: bool = mode.stage == "clear" and not mode.finished
	btn_rot.visible = bstage
	btn_snap.visible = bstage
	btn_pick.visible = bstage and not mode.finished
	btn_undo.visible = bstage and not mode.finished and not mode._undo.is_empty()
	btn_reset.visible = not mode.finished
	btn_reset.text = "Reset this stage (again to confirm)" if mode._confirm == "reset" and mode._confirm_t > 0.0 else "Reset this stage"
	btn_auto.visible = mode.auto_ready()
	btn_auto.text = "Auto-place (again to confirm)" if mode._confirm == "auto" and mode._confirm_t > 0.0 else "Auto-place remaining"
	btn_work.text = "Place" if bstage else "Work here"
	match PROMPTS.device():
		"pad": hint.text = "Left stick aim · A %s (hold to sweep) · LB / RB %s · %sRight stick turn / zoom · LT reset stage · Start brief · B leave (saved)" % ["place / pick up" if bstage else "work", "building" if bstage else "next job", "Y rotate · X snap to pad · R3 pick up · Back undo · RT auto-place · " if bstage else "X next · "]
		"touch": hint.text = "Tap a job to do it · drag to pan · pinch to zoom" + (" · tap a spot, tap again to place · tap a placed building to pick it up" if bstage else "")
		_: hint.text = "Mouse aim · click %s (hold and sweep) · WASD pan · Q / E turn · wheel zoom · Tab next%s · Esc leave (saved)" % ["to place or pick up" if bstage else "to work", " · R rotate · G snap to pad · P pick up · U undo · N auto-place · Del reset stage" if bstage else " · Del reset stage"]

func _meter(k: String, text: String, f: float):
	var r: Array = meter_rows[k]
	(r[0] as Label).text = text
	var pb := r[1] as ProgressBar
	pb.value = lerpf(pb.value, clampf(f, 0.0, 1.0), 0.15)

# --- the opening summary ------------------------------------------------------------------------------------------------
func summary_open() -> bool:
	return summary != null and is_instance_valid(summary) and summary.visible

func show_summary(sm: Dictionary):
	summary = _card()
	cv.add_child(summary)
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", int(8 * dp))
	summary.add_child(c)
	summary.custom_minimum_size.x = minf(640 * dp, get_viewport().get_visible_rect().size.x - 28 * dp)
	var text_w: float = summary.custom_minimum_size.x - 26.0 * dp  # autowrap labels need a width, or the card grows past the screen with its text off it
	var t := _label("★ The Falls Park Conference District is built ★", 24, GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = text_w
	c.add_child(t)
	var d: Node = mode.district
	var lines := [
		"%d surface parking spaces became %d spaces underground." % [d.surface_spaces(), int(d.data.garage.spaces)],
		"About %d people a day put the land to work (a game estimate)." % int(sm.get("people", 0)),
		"%.1f acres of new park join Falls Park and the Reedy." % float(sm.get("park_acres", 0.0)),
		"Planner's stars: %d of %d" % [int(sm.get("stars", 0)), 3 * d.data.buildings.size()]]
	var md: Dictionary = sm.get("medal", {})
	if not md.is_empty():
		lines.append("District medal: %s%s" % [str(md.medal).capitalize(), (" · +%d Rabbit Bucks" % int(sm.bucks)) if int(sm.get("bucks", 0)) > 0 else ""])
		if str(md.medal) != "gold":
			lines.append("For gold: %d+ stars, the lot cleared at silver pace or better, and %d people a day. Rebuild any time from the district plaque." % [int(d.data.meter.medals.district.gold.stars), int(md.people_gold)])
	for l in lines:
		var ll := _label(l, 16, Color.WHITE)
		ll.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ll.custom_minimum_size.x = text_w
		c.add_child(ll)
	var q: Dictionary = d.data.quotes.knox
	var ql := _label("“%s”\n— %s" % [q.text, q.speaker], 15, Color("e8dcc0"))
	ql.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ql.custom_minimum_size.x = text_w
	c.add_child(ql)
	var b := Button.new()
	b.text = "Open the district"
	b.custom_minimum_size = Vector2(0, 50 * dp)
	b.pressed.connect(close_summary)
	c.add_child(b)
	b.grab_focus.call_deferred()
	bar.visible = false
	_layout()
	_layout.call_deferred()  # once the wrapped labels know their height

func close_summary():
	if summary and is_instance_valid(summary):
		summary.queue_free()
	summary = null
	mode.summary_closed()
