extends PanelContainer
# b48 (Deck): the decorating editor, rebuilt controller first (it replaces the b36 bottom bar). docs/CHECKPOINT-b36-home.md
# has the room rules; home/home.gd still owns the 3D cursor, ghost, overview camera and every placement rule.
# Three levels, B always steps back one:
#   BROWSE   the storage drawer on the left. D-pad up / down browses, LB / RB switch category (furniture, rugs, lamps ...,
#            plus Wall paint and Flooring), A takes the piece (or paints), Y or D-pad right goes into the room to move
#            what's already placed, Start opens the Cottage Catalog, B finishes.
#   ARRANGE  a cursor in the room. D-pad / left stick moves it, A picks up the piece under it, Y turns it, X puts it away.
#   HOLD     a piece in hand. D-pad / left stick moves it, A puts it down, Y turns it, X puts it away, LB / RB swap to the
#            previous / next piece of the category (from storage only), B puts it back where it came from.
#   The right stick (Z / X, the "Turn view" button) turns the overview a step either way in every level.
# Keyboard: arrows / WASD, Enter / Space / F = A, Esc = B, Tab = Y (R also turns), Delete = X, Q / E = LB / RB, K = Start.
# Mouse: click a drawer row, hover / click the room, right click or wheel turns. Touch: tap a row, tap a spot and tap it
# again to place; the legend along the bottom is tappable on every device.
# The root is a transparent full-screen PanelContainer (lifestyle.panel is typed PanelContainer); the drawer and the legend
# sit on a plain Control inside it.
# It is lifestyle.panel while open (a ControllerUI screen) but drives its own pad focus (manages_pad_focus): a drawer row
# always holds focus, also while the cursor is in the room, and it is restored after every list rebuild.
const P = preload("res://ui/palette.gd")
const ART = preload("res://ui/hud_art.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const MENUS = preload("res://ui/menus.gd")
enum { BROWSE, ARRANGE, HOLD }
const WALLS := "Wall paint"
const FLOORS := "Flooring"
const EMPTY := "Storage"
const DIRS := {"ui_up": Vector2i(0, -1), "ui_down": Vector2i(0, 1), "ui_left": Vector2i(-1, 0), "ui_right": Vector2i(1, 0)}
const KB := {"a": "Enter", "b": "Esc", "x": "Del", "y": "Tab", "rotate": "R", "lb": "Q", "rb": "E", "start": "K", "dpad": "Arrows", "rs": "Z / X", "lb_rb": "Q / E", "browse": "↑ ↓"}

var home: Node
var mode := BROWSE
var from_room := false           # HOLD came from ARRANGE (a placed piece being moved), not from the drawer
var more := false                # just put the last new piece down: until the next press Y goes back to its shelf in the shop
var cat := ""
var cats: Array = []
var cards: Array = []            # [{key, kind, id, name, n, color}], parallel to list's buttons
var sel := 0
var dp := 1.0
var side: PanelContainer
var list: VBoxContainer
var scroll: ScrollContainer
var cat_l: Label
var cat_prev: Button
var cat_next: Button
var rating_l: Label
var preview_box: SubViewportContainer
var viewport: SubViewport
var cam: Camera3D
var model: Node3D
var swatch: ColorRect
var name_l: Label
var desc_l: Label
var foot: PanelContainer
var status_l: Label
var bar: HFlowContainer          # the button legend (kept as "bar" for the checks)
var hint: Label
var legend: Array = []           # [[glyph, label, button]] currently shown
var _flash := 0.0
var _flash_text := ""
var _held_dir := ""
var _dir_key := false
var _rep := 0.0
var _rs := false
var _t := 0.0
var _legend_sig := ""
var _preview_key := ""
var preview_controls: RefCounted
var _preview := {}

func _fit_preview():
	if preview_controls and is_instance_valid(_preview.get("model")) and _preview.model==model:
		preview_controls.frame_piece(cam,_preview,preview_box)

var camera_bar: HBoxContainer

func manages_pad_focus() -> bool: return true
# main.gd skips its LB map toggle while a "shoulder_capture" node says so (LB / RB switch categories here)
func is_capturing_shoulder_input() -> bool: return is_instance_valid(home) and home.placing == self

# --- build ------------------------------------------------------------------------------------------------------------
func _ready():
	name = "HomePlacement"
	add_to_group("shoulder_capture")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	theme = home.main.menus.touch_theme(dp)
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var canvas := Control.new()
	canvas.name = "Canvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	# the drawer
	side = PanelContainer.new()
	side.name = "Drawer"
	side.mouse_filter = Control.MOUSE_FILTER_STOP
	side.add_theme_stylebox_override("panel", _panel_box())
	canvas.add_child(side)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8 * dp)
	side.add_child(col)
	var title := Label.new()
	title.text = "Decorating"
	title.theme_type_variation = "Heading"
	ART.type(title,ART.heading(),roundi(25*dp),P.PAPER)
	col.add_child(title)
	rating_l = Label.new()
	rating_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(rating_l,ART.bold(),roundi(16*dp),P.HONEY)
	rating_l.add_theme_color_override("font_color", MENUS.ACCENT)
	col.add_child(rating_l)
	var cat_row := HBoxContainer.new()
	cat_row.name = "Category"
	cat_row.add_theme_constant_override("separation", 6 * dp)
	col.add_child(cat_row)
	cat_prev = _category_arrow(-1)
	cat_row.add_child(cat_prev)
	cat_l = Label.new()
	cat_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ART.type(cat_l,ART.bold(),roundi(18*dp),P.GOLD)
	cat_l.add_theme_color_override("font_color", MENUS.GOLD)
	cat_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cat_row.add_child(cat_l)
	cat_next = _category_arrow(1)
	cat_row.add_child(cat_next)
	scroll = preload("res://ui/touch_scroll.gd").new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	col.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6 * dp)
	scroll.add_child(list)
	preview_box = SubViewportContainer.new()
	preview_box.stretch = true
	preview_box.resized.connect(_fit_preview)
	preview_box.mouse_filter = Control.MOUSE_FILTER_STOP
	preview_box.gui_input.connect(func(event):
		if preview_controls and preview_controls.input(event, preview_box.size.y): preview_box.accept_event())
	preview_box.custom_minimum_size = Vector2(0, 132 * dp)
	col.add_child(preview_box)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	preview_box.add_child(viewport)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_CLEAR_COLOR
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color("fff4e0")
	we.environment.ambient_light_energy = 0.7
	viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -28, 0)
	viewport.add_child(sun)
	cam = Camera3D.new()
	viewport.add_child(cam)
	swatch = ColorRect.new()
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.set_anchors_preset(Control.PRESET_FULL_RECT)
	swatch.offset_left = 40 * dp
	swatch.offset_right = -40 * dp
	swatch.offset_top = 18 * dp
	swatch.offset_bottom = -18 * dp
	preview_box.add_child(swatch)
	name_l = Label.new()
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.add_theme_font_size_override("font_size", int(19 * dp))
	col.add_child(name_l)
	desc_l = Label.new()
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.max_lines_visible = 3
	desc_l.add_theme_font_size_override("font_size", int(16 * dp))
	desc_l.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.78))
	col.add_child(desc_l)
	# the legend along the bottom
	foot = PanelContainer.new()
	foot.name = "Legend"
	foot.mouse_filter = Control.MOUSE_FILTER_STOP
	foot.add_theme_stylebox_override("panel", _panel_box())
	canvas.add_child(foot)
	camera_bar = HBoxContainer.new()
	camera_bar.name = "CameraControls"
	canvas.add_child(camera_bar)
	for entry in [["−", 0.18], ["+", -0.18], ["Reset view", 0.0]]:
		var button := Button.new()
		button.text = entry[0]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(48, 44) * dp
		var amount: float = entry[1]
		button.pressed.connect(func():
			if amount == 0.0: home.reset_view()
			else: home.zoom_view(amount))
		camera_bar.add_child(button)
	var fcol := VBoxContainer.new()
	fcol.add_theme_constant_override("separation", 4 * dp)
	foot.add_child(fcol)
	status_l = Label.new()
	status_l.clip_text = true
	status_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_l.add_theme_font_size_override("font_size", int(18 * dp))
	status_l.add_theme_color_override("font_color", MENUS.GOLD)
	fcol.add_child(status_l)
	bar = HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 8 * dp)
	bar.add_theme_constant_override("v_separation", 6 * dp)
	fcol.add_child(bar)
	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", int(15 * dp))
	hint.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.7))
	fcol.add_child(hint)
	get_viewport().size_changed.connect(_layout)
	foot.minimum_size_changed.connect(func(): _layout.call_deferred())
	cat = ""
	if not home.held.is_empty():  # begin_placement(id) from the Catalog: open on that piece, already in hand
		cat = str(home.items[str(home.held.id)].cat)
		mode = HOLD
	_rebuild(str(home.held.get("id", "")))
	_refresh()
	_layout()
	_layout.call_deferred()

func _panel_box() -> StyleBoxFlat:
	var sb: StyleBoxFlat = MENUS._box(Color(P.WALNUT,.97),P.OAT,2,roundi(19*dp),roundi(14*dp),roundi(10*dp))
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = int(14 * dp)
	return sb

func _layout():
	if not is_inside_tree(): return
	var view := get_viewport().get_visible_rect().size
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = view
	var m := 14.0 * dp
	foot.size = Vector2(view.x - 2 * m, 0)
	foot.size.y = foot.get_combined_minimum_size().y
	foot.position = Vector2(m, view.y - foot.size.y - m)
	var sw := clampf(view.x * 0.305, minf(286.0 * dp, view.x*.44), 365.0 * dp)
	side.position = Vector2(m, m)
	side.size = Vector2(sw, maxf(200.0 * dp, foot.position.y - 2 * m))
	camera_bar.position = Vector2(view.x - camera_bar.get_combined_minimum_size().x - m, m)
	camera_bar.size = camera_bar.get_combined_minimum_size()
	preview_box.visible = side.size.y > 388.0 * dp
	preview_box.custom_minimum_size.y = clampf(side.size.y*.268,94.*dp,142.*dp)
	desc_l.visible = side.size.y > 400.0 * dp
	# the overview camera: centre the room in the space the drawer and the legend leave
	if is_instance_valid(home) and is_instance_valid(home.place_cam):
		var fov := 54.0  # a touch wider than b36's 48: the drawer and legend take a third of the screen
		var dist: float = home.view_controls.distance if home.view_controls else 11.4
		var px := 2.0 * dist * tan(deg_to_rad(fov) * 0.5) / maxf(1.0, view.y)
		home.frame_overview(fov, -(sw + m) * 0.5 * px, -(foot.size.y + m) * 0.5 * px)
	_scroll_to_sel.call_deferred()

func _exit_tree():
	if is_instance_valid(home) and home.is_inside_tree() and home.placing == self: home.end_placement()

# --- the drawer ---------------------------------------------------------------------------------------------------------
# The piece in hand from storage (not one being moved) keeps its row, so its drawer doesn't vanish under it.
func _held_new() -> String:
	return str(home.held.get("id", "")) if not home.held.is_empty() and home.held_from.is_empty() else ""

func _cats() -> Array:
	var have := {}
	for e in home.storage(): have[str(e.cat)] = true
	if _held_new() != "": have[str(home.items[_held_new()].cat)] = true
	var out := []
	for c in home.data.get("categories", []): if have.has(c): out.append(c)
	for c in have: if c not in out: out.append(c)
	if out.is_empty(): out.append(EMPTY)
	return out + [WALLS, FLOORS]

func _cards_for(c: String) -> Array:
	var out := []
	match c:
		EMPTY:
			out.append({"key": "shop", "kind": "shop", "id": "", "name": "More from the shop", "n": 0})
		WALLS, FLOORS:
			var h: Dictionary = home.state()
			var k := "walls" if c == WALLS else "floors"
			var cur := str(h.wall if c == WALLS else h.floor)
			for e in home.data[k]:
				out.append({"key": k + ":" + str(e.id), "kind": k, "id": str(e.id), "name": str(e.name), "n": 1 if str(e.id) == cur else 0, "color": Color(str(e.color))})
		_:
			var hn := _held_new()
			for it in home.data.items:
				var id := str(it.id)
				var n: int = home.stored_n(id)
				if str(it.cat) == c and (n > 0 or id == hn): out.append({"key": "item:" + id, "kind": "item", "id": id, "name": str(it.name), "n": n})
	return out

# Rebuild the category list and the rows; focus stays on the same piece (by id), or the nearest row if it's gone.
func _rebuild(focus_id := ""):
	var old_key: String = cards[sel].key if sel < cards.size() else ""
	if focus_id != "": old_key = "item:" + focus_id
	var old_sel := sel
	var old_cats := cats
	cats = _cats()
	if cat not in cats:  # first open, or the last piece of this category went into the room: the one before it
		var at := old_cats.find(cat)
		cat = cats[clampi(at - 1, 0, cats.size() - 1)] if at > 0 else cats[0]
	cards = _cards_for(cat)
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	sel = clampi(old_sel, 0, maxi(0, cards.size() - 1))
	for i in cards.size():
		var cd: Dictionary = cards[i]
		if cd.key == old_key: sel = i
		list.add_child(_row(i, cd))
	cat_l.text = cat
	_focus_sel()
	_show_detail()

func _row(i: int, cd: Dictionary) -> Button:
	var b := Button.new()
	b.name = "Row%d" % i
	b.text = str(cd.name)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 54 * dp)
	b.focus_mode = Control.FOCUS_ALL
	b.set_meta("card", cd.key)
	b.add_theme_font_size_override("font_size", int(19 * dp))
	var right := ""
	match str(cd.kind):
		"item": right = ("×%d" % int(cd.n)) if int(cd.n) > 0 else "in hand"
		"walls", "floors": right = "●" if int(cd.n) > 0 else ""
		"shop": right = "▸"
	b.add_theme_constant_override("h_separation", int(10 * dp))
	var tag := Label.new()
	tag.text = right
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_font_size_override("font_size", int(17 * dp))
	tag.add_theme_color_override("font_color", MENUS.ACCENT)
	tag.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	tag.anchor_left = 1.0
	tag.anchor_right = 1.0
	tag.offset_left = -64 * dp
	tag.offset_right = -14 * dp
	tag.offset_top = -14 * dp
	tag.offset_bottom = 14 * dp
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(tag)
	if cd.has("color"):
		var sw := ColorRect.new()
		sw.color = cd.color
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.anchor_left = 1.0
		sw.anchor_right = 1.0
		sw.anchor_top = 0.5
		sw.anchor_bottom = 0.5
		sw.offset_left = -78 * dp
		sw.offset_right = -42 * dp
		sw.offset_top = -12 * dp
		sw.offset_bottom = 12 * dp
		b.add_child(sw)
	b.pressed.connect(func(): _row_pressed(i))
	b.focus_entered.connect(func():
		if sel != i and i < cards.size():
			sel = i
			_show_detail())
	return b

func _row_pressed(i: int):  # mouse / touch on a row (pad A goes through _press)
	if mode == HOLD:
		_put_back()
	mode = BROWSE
	sel = clampi(i, 0, cards.size() - 1)
	_activate()
	_refresh()

func _focus_sel():
	if list.get_child_count() == 0: return
	var b: Control = list.get_child(clampi(sel, 0, list.get_child_count() - 1))
	if b.is_queued_for_deletion(): return
	if b.is_visible_in_tree(): b.grab_focus()
	_scroll_to_sel.call_deferred()

func _scroll_to_sel():
	if not is_inside_tree() or list.get_child_count() == 0: return
	var b: Control = list.get_child(clampi(sel, 0, list.get_child_count() - 1))
	if is_instance_valid(b) and b.is_inside_tree(): scroll.ensure_control_visible(b)

func _show_detail():
	var cd: Dictionary = cards[sel] if sel < cards.size() else {}
	var key: String = cd.get("key", "")
	if key == _preview_key: return
	_preview_key = key
	if is_instance_valid(model): model.queue_free()
	model = null
	preview_controls = null
	swatch.visible = false
	match str(cd.get("kind", "")):
		"item":
			var it: Dictionary = home.items[cd.id]
			name_l.text = str(it.name)
			desc_l.text = str(it.get("desc", ""))
			var pv: Dictionary = home.preview(str(cd.id))
			model = pv.model
			viewport.add_child(model)
			preview_controls = preload("res://home/inspect_camera.gd").new()
			_preview = pv
			_fit_preview()
		"walls", "floors":
			name_l.text = str(cd.name)
			desc_l.text = ("Paint the walls this color." if cd.kind == "walls" else "Lay this floor.") + (" It's on now." if int(cd.n) > 0 else "")
			swatch.visible = true
			swatch.color = cd.color
		"shop":
			name_l.text = "Everything is in its place"
			desc_l.text = "The Cottage Catalog has more. Or move what is already in the room."
		_:
			name_l.text = ""
			desc_l.text = ""

func _cat_step(step: int):
	if cats.is_empty(): return
	cat = cats[posmod(cats.find(cat) + step, cats.size())]
	sel = 0
	cards = []
	_rebuild()

func _move_sel(step: int):
	if cards.is_empty(): return
	sel = clampi(sel + step, 0, cards.size() - 1)
	_focus_sel()
	_show_detail()

func _activate():
	if sel >= cards.size(): return
	var cd: Dictionary = cards[sel]
	match str(cd.kind):
		"item":
			if home.hold_new(str(cd.id)):
				mode = HOLD
				from_room = false
		"walls":
			home.set_colors(str(cd.id), "")
			_say("Walls: " + str(cd.name))
			_preview_key = ""
			_rebuild()
		"floors":
			home.set_colors("", str(cd.id))
			_say("Floor: " + str(cd.name))
			_preview_key = ""
			_rebuild()
		"shop": _catalog("Shop")

# LB / RB with a piece from storage in hand: the previous / next piece of this category.
func _swap_piece(step: int):
	var items := cards.filter(func(c): return c.kind == "item")
	if items.size() < 2: return
	var at := 0
	for i in items.size(): if items[i].id == str(home.held.get("id", "")): at = i
	var nxt: Dictionary = items[posmod(at + step, items.size())]
	home.cancel()
	home.hold_new(str(nxt.id))
	sel = cards.find(nxt)
	_focus_sel()
	_show_detail()

# --- actions ------------------------------------------------------------------------------------------------------------
func _say(t: String):
	_flash_text = t
	_flash = 2.4

func _put_back():
	if home.cancel(): _say("Put back.")

# One press of a (logical) button, in the current level.
func _press(b: String):
	if not is_instance_valid(home) or home.placing != self: return
	var after_piece := more
	more = false
	match mode:
		BROWSE:
			match b:
				"a": _activate()
				"b": _done(); return
				"y" when after_piece: _catalog("Shop"); return
				"y", "right": mode = ARRANGE
				"up": _move_sel(-1)
				"down": _move_sel(1)
				"lb": _cat_step(-1)
				"rb": _cat_step(1)
				"start": _catalog(); return
				"turn-": home.turn_view(-1)
				"turn+": home.turn_view(1)
				"turn": home.cycle_view()
		ARRANGE:
			match b:
				"a":
					if home.primary():
						mode = HOLD
						from_room = true
					elif home.last_reason != "": _say(home.last_reason)
				"y", "rotate":
					home.last_reason = ""
					home.rotate_held(1)
					if home.last_reason != "": _say(home.last_reason)
				"x":
					var piece_name := str(home.status().hover)
					var piece_id := str(home.hovered().get("id", ""))
					if home.store():
						_say("%s put away." % piece_name if piece_name != "" else "Put away.")
						cat = str(home.items[piece_id].cat)  # the drawer opens where it went, on its row
						_rebuild(piece_id)
					elif home.last_reason != "": _say(home.last_reason)
					else: _say("Nothing here to put away.")
				"b": mode = BROWSE
				"lb", "rb":
					mode = BROWSE
					_cat_step(-1 if b == "lb" else 1)
				"start": _catalog(); return
				"up", "down", "left", "right": home.move_cursor(DIRS["ui_" + b])
				"turn-": home.turn_view(-1)
				"turn+": home.turn_view(1)
				"turn": home.cycle_view()
		HOLD:
			match b:
				"a":
					var id := str(home.held.get("id", ""))
					if home.primary():
						_say("Placed.")
						_rebuild(id)
						if home.held.is_empty():
							mode = ARRANGE if from_room else BROWSE
							more = not from_room and (home.shopping or home.storage().is_empty())
					elif home.last_reason != "": _say(home.last_reason)
				"y", "rotate": home.rotate_held(1)
				"x":
					var held_id := str(home.held.get("id", ""))
					home.store()
					if held_id != "": cat = str(home.items[held_id].cat)
					_say("Put away.")
					_rebuild(held_id)
					mode = ARRANGE if from_room else BROWSE
				"b":
					var was: Dictionary = home.held_from.duplicate()
					_put_back()
					mode = ARRANGE if from_room else BROWSE
					if not was.is_empty():  # the cursor goes back with it, so A picks it straight up again
						if int(was.get("wall", -1)) >= 0: home.cursor = {"wall": int(was.wall), "u": int(was.u), "c": home._wall_to_cell(int(was.wall), int(was.u))}
						else: home.cursor = {"wall": -1, "c": Vector2i(int(was.x), int(was.z)), "u": 0}
				"lb", "rb": if not from_room: _swap_piece(-1 if b == "lb" else 1)
				"start": _catalog(); return
				"up", "down", "left", "right": home.move_cursor(DIRS["ui_" + b])
				"turn-": home.turn_view(-1)
				"turn+": home.turn_view(1)
				"turn": home.cycle_view()
	if home.held.is_empty() and mode == HOLD: mode = ARRANGE if from_room else BROWSE
	_refresh()

func _catalog(tab := ""):
	var h := home
	h.end_placement()
	h.open_catalog(tab)

func _done():
	var life = home.main.lifestyle
	home.end_placement()
	if life: life.close_panel()

# --- the legend ---------------------------------------------------------------------------------------------------------
func _legend_rows() -> Array:
	var dev := PROMPTS.device()
	var out := []
	match mode:
		BROWSE:
			var kind: String = cards[sel].kind if sel < cards.size() else ""
			out.append(["browse", "Browse", ""])
			out.append(["lb_rb", "Category", "rb"])
			out.append(["a", {"item": "Place", "walls": "Paint", "floors": "Lay floor", "shop": "Shop"}.get(kind, "Choose"), "a"])
			out.append(["y", "More from the shop" if more else "Move things", "y"])
			out.append(["start", "Catalog", "start"])
			out.append(["b", "Done", "b"])
		ARRANGE:
			out.append(["dpad", "Move", ""])
			out.append(["a", "Pick up", "a"])
			out.append(["y" if dev == "pad" else "rotate", "Turn", "rotate"])
			out.append(["x", "Put away", "x"])
			out.append(["rs", "Turn view", "turn"])
			out.append(["b", "Back", "b"])
		HOLD:
			out.append(["dpad", "Move", ""])
			out.append(["a", "Place", "a"])
			out.append(["y" if dev == "pad" else "rotate", "Turn", "rotate"])
			out.append(["x", "Put away", "x"])
			if not from_room: out.append(["lb_rb", "Swap piece", "rb"])
			out.append(["rs", "Turn view", "turn"])
			out.append(["b", "Cancel", "b"])
	if dev == "touch": out = out.filter(func(r): return r[2] != "")  # touch: tap the room to move
	return out

# The legend as plain text, e.g. "A Place · Y Move things · B Done" (checks, and the screen reader / tests).
func legend_text() -> String:
	var dev := PROMPTS.device()
	return " · ".join(_legend_rows().map(func(r): return ((Glyph.pad_text(r[0]) if dev == "pad" else KB.get(r[0], "")) + " " + r[1]).strip_edges()))

func _build_legend():
	var rows := _legend_rows()
	var sig := PROMPTS.device() + str(rows)
	if sig == _legend_sig: return
	_legend_sig = sig
	for c in bar.get_children():
		bar.remove_child(c)
		c.queue_free()
	legend = []
	for r in rows:
		var intent: String = r[2]
		var b := _glyph_button(r[0], r[1], func(): if intent != "": _press(intent))
		b.disabled = false
		if intent == "": b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(b)
		legend.append([r[0], r[1], b])
	_layout.call_deferred()

# Binding hints live in the footer. Only the arrow needs horizontal
# space here, including when the Deck is using the largest UI scale.
func _category_arrow(direction: int) -> Button:
	var left := direction<0
	var b := P.arrow(direction,"Previous category" if left else "Next category",dp)
	b.focus_mode = Control.FOCUS_NONE
	var key := "lb" if left else "rb"
	b.set_meta("glyph",key)
	b.pressed.connect(func(): _press(key))
	return b

# A legend chip: a FOCUS_NONE button (tap / click works; it never takes pad focus) with the device's glyph drawn at left.
func _glyph_button(glyph: String, text: String, f: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.text = text
	b.custom_minimum_size = Vector2(0, 46 * dp)
	b.add_theme_font_size_override("font_size", int(17 * dp))
	var g := Glyph.new()
	g.kind = glyph
	g.dp = dp
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.custom_minimum_size = g.want_size()
	var blank := Image.create(maxi(1, int(g.custom_minimum_size.x)), maxi(1, int(g.custom_minimum_size.y)), false, Image.FORMAT_RGBA8)
	b.icon = ImageTexture.create_from_image(blank)
	b.add_theme_constant_override("h_separation", int(8 * dp))
	g.position = Vector2(int(12 * dp), 0)
	b.add_child(g)
	b.resized.connect(func(): g.position = Vector2(b.get_theme_stylebox("normal").get_margin(SIDE_LEFT), (b.size.y - g.custom_minimum_size.y) * 0.5); g.size = g.custom_minimum_size)
	b.pressed.connect(f)
	b.set_meta("glyph", glyph)
	return b

class Glyph extends Control:
	var kind := ""
	var dp := 1.0
	static var _font: Font
	const FACE := {"a": Color(0.34, 0.62, 0.3), "b": Color(0.78, 0.3, 0.26), "x": Color(0.27, 0.47, 0.8), "y": Color(0.86, 0.7, 0.24)}
	static func pad_text(k: String) -> String:
		return {"a": "A", "b": "B", "x": "X", "y": "Y", "rotate": "Y", "lb": "LB", "rb": "RB", "lb_rb": "LB RB", "start": "Start", "dpad": "D-pad", "browse": "D-pad", "rs": "R-stick"}.get(k, k)
	func _dev() -> String: return PROMPTS.device()
	func want_size() -> Vector2:
		match _dev():
			"touch": return Vector2(1, 1)
			"pad":
				if kind in ["a", "b", "x", "y", "rotate"]: return Vector2(30, 30) * dp
				if kind in ["dpad", "browse"]: return Vector2(30, 30) * dp
				if kind == "lb_rb": return Vector2(86, 28) * dp
				return Vector2(56 if kind in ["start", "rs"] else 42, 28) * dp
			_:
				var t: String = KB.get(kind, "")
				return Vector2(maxf(30.0, 18.0 + t.length() * 9.0), 30) * dp
	func _ready():
		draw.connect(_paint)
	func _process(_dt: float):
		var w := want_size()
		if w != custom_minimum_size:
			custom_minimum_size = w
			size = w
			queue_redraw()
	static func font() -> Font:
		if _font == null: _font = MENUS._face(MENUS.SOURCE_SANS, {"wght": 720})
		return _font
	func _text(t: String, c: Vector2, fs: int, col: Color):
		var sz := font().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font(), c + Vector2(-sz.x * 0.5, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	func _pill(r: Rect2, t: String):
		var sb: StyleBoxFlat = MENUS._box(Color(0.22, 0.2, 0.19), Color(1, 1, 1, 0.32), 1, int(r.size.y * 0.5))
		draw_style_box(sb, r)
		_text(t, r.get_center(), int(15 * dp), Color(1, 1, 1))
	func _paint():
		var dev := _dev()
		if dev == "touch": return
		var c := size * 0.5
		if dev != "pad":
			var t: String = KB.get(kind, "")
			var r := Rect2(Vector2.ZERO, size)
			var cap := StyleBoxFlat.new()
			cap.bg_color = Color(MENUS.TEXT, 0.95)
			cap.set_corner_radius_all(int(6 * dp))
			cap.border_width_bottom = int(3 * dp)
			cap.border_color = Color(0.72, 0.62, 0.48)
			cap.anti_aliasing = true
			draw_style_box(cap, r)
			_text(t, c - Vector2(0, 1 * dp), int(15 * dp), MENUS.INK)
			return
		match kind:
			"a", "b", "x", "y", "rotate":
				var k := "y" if kind == "rotate" else kind
				var rad := size.y * 0.5 - 1
				draw_circle(c + Vector2(0, 1.5) * dp, rad, Color(0, 0, 0, 0.45))
				draw_circle(c, rad, FACE[k])
				draw_arc(c, rad - 0.5, 0, TAU, 32, Color(1, 1, 1, 0.35), 1.2 * dp, true)
				_text(k.to_upper(), c, int(16 * dp), Color(1, 1, 1) if k != "y" else Color(0.15, 0.1, 0.05))
			"dpad", "browse":
				var a := size.x / 3.0
				var col := Color(0.22, 0.2, 0.19)
				draw_rect(Rect2(Vector2(a, 0), Vector2(a, size.y)), col)
				draw_rect(Rect2(Vector2(0, a), Vector2(size.x, a)), col)
				var hi := Color(1, 1, 1, 0.85)
				if kind == "browse":
					draw_colored_polygon(PackedVector2Array([Vector2(c.x, 2 * dp), Vector2(c.x - 4 * dp, 8 * dp), Vector2(c.x + 4 * dp, 8 * dp)]), hi)
					draw_colored_polygon(PackedVector2Array([Vector2(c.x, size.y - 2 * dp), Vector2(c.x - 4 * dp, size.y - 8 * dp), Vector2(c.x + 4 * dp, size.y - 8 * dp)]), hi)
				else:
					draw_circle(c, 3 * dp, hi)
			"lb_rb":
				var w := (size.x - 4 * dp) * 0.5
				_pill(Rect2(Vector2.ZERO, Vector2(w, size.y)), "LB")
				_pill(Rect2(Vector2(w + 4 * dp, 0), Vector2(w, size.y)), "RB")
			_:
				_pill(Rect2(Vector2.ZERO, size), pad_text(kind))

# --- per frame ----------------------------------------------------------------------------------------------------------
func _refresh():
	if not is_instance_valid(home) or home.placing != self: return
	side.modulate = Color(1, 1, 1, 1.0 if mode == BROWSE else 0.6)
	var r: Dictionary = home.rating()
	rating_l.text = "%s  ·  %d cozy points" % [r.tier_name, int(r.score)]
	var s: Dictionary = home.status()
	var line := ""
	match mode:
		BROWSE:
			line = "Choose a piece from storage" if not cards.is_empty() and cards[0].kind == "item" else ("Pick a color" if cat in [WALLS, FLOORS] else "Nothing in storage")
		ARRANGE:
			line = str(s.hover) if s.hover != "" else "Point at a piece to move it"
		HOLD:
			line = str(s.held) + ("" if s.ok else "  ·  " + str(s.reason))
	if _flash > 0.0: line = _flash_text
	status_l.text = line
	var dev := PROMPTS.device()
	# Movement, turning and cancel already have chips. Keep the camera
	# hint on one line so the room has space on small screens.
	hint.text = {
		"pad":"D-pad to browse  ·  R stick to orbit  ·  LT / RT to zoom" if mode==BROWSE else "D-pad to move  ·  R stick to orbit  ·  Hold R3 and move to pan",
		"touch":"Drag to orbit  ·  Pinch to zoom  ·  Use two fingers to pan",
		"kb":"Drag to orbit  ·  Scroll to zoom  ·  Shift-drag to pan"
	}[dev]
	_build_legend()

func _process(dt: float):
	if not is_instance_valid(home) or home.placing != self: return
	_t += dt
	_flash = maxf(0.0, _flash - dt)
	# The preview stays where the player turns it.
	# held directions: the stick (no events to count) and a held D-pad repeat here; keys repeat by echo
	var held := ""
	for a in DIRS:
		if Input.is_action_pressed(a): held = a
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if held == "" and stick.length() > 0.5:  # in case a binding dropped the stick from the ui_ actions
		held = ("ui_right" if stick.x > 0.0 else "ui_left") if absf(stick.x) > absf(stick.y) else ("ui_down" if stick.y > 0.0 else "ui_up")
	for device in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(device, JOY_BUTTON_RIGHT_STICK): held = ""
	if held == "":
		_held_dir = ""
	elif held != _held_dir:
		_held_dir = held
		_dir_key = false
		_rep = 0.36
		_press(held.trim_prefix("ui_"))
	elif not _dir_key:
		_rep -= dt
		if _rep <= 0.0:
			_rep = 0.13
			_press(held.trim_prefix("ui_"))
	var look := Vector2(Input.get_axis("look_left", "look_right"), Input.get_axis("look_up", "look_down"))
	if look.length() > 0.15: home.orbit_view(look * dt * 150.0)
	for device in Input.get_connected_joypads():
		var zoom := Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT)
		if absf(zoom) > 0.12: home.zoom_view(zoom * dt)
		if Input.is_joy_button_pressed(device, JOY_BUTTON_RIGHT_STICK):
			var pan := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
			if pan.length() > 0.15: home.pan_view(pan * dt * 300.0)
	# focus never gets lost: a drawer row always holds it while this is the screen
	var cui := get_node_or_null("/root/ControllerUI")
	if cui == null or cui.screen() == self:
		var owner := get_viewport().gui_get_focus_owner()
		if owner == null or not owner.is_visible_in_tree() or not list.is_ancestor_of(owner) or owner.is_queued_for_deletion(): _focus_sel()
	_refresh()

# --- input --------------------------------------------------------------------------------------------------------------
func _over_ui(p: Vector2) -> bool:
	return side.get_global_rect().has_point(p) or foot.get_global_rect().has_point(p) or camera_bar.get_global_rect().has_point(p)

func _handled():
	get_viewport().set_input_as_handled()

func _key_button(e: InputEventKey) -> String:
	match e.physical_keycode:
		KEY_W, KEY_UP: return "up"
		KEY_S, KEY_DOWN: return "down"
		KEY_A, KEY_LEFT: return "left"
		KEY_D, KEY_RIGHT: return "right"
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F: return "a"
		KEY_ESCAPE, KEY_BACKSPACE: return "b"
		KEY_DELETE: return "x"
		KEY_TAB: return "y"
		KEY_R: return "rotate"
		KEY_Q: return "lb"
		KEY_E: return "rb"
		KEY_K: return "start"
		KEY_Z: return "turn-"
		KEY_X: return "turn+"
		KEY_HOME: return "reset"
	return ""

func _input(e: InputEvent):
	if not is_instance_valid(home) or home.placing != self: return
	PROMPTS.note_event(e)
	# Click/tap places; dragging orbits. Middle/Shift-drag pans; wheel/pinch zooms.
	if e is InputEventMouseButton or e is InputEventMouseMotion or e is InputEventScreenTouch or e is InputEventScreenDrag:
		if _over_ui(e.position) and home.view_controls._drag == 0 and home.view_controls._touches.is_empty(): return
		if home.view_controls.input(e, get_viewport().get_visible_rect().size.y):
			if home.view_controls.tapped:
				if home.view_controls.tap_button == MOUSE_BUTTON_LEFT:
					if mode == BROWSE: mode = ARRANGE
					var before: Dictionary = home.cursor.duplicate()
					if home.cursor_from_screen(e.position) and (not (e is InputEventScreenTouch) or before == home.cursor): _press("a")
				elif home.view_controls.tap_button == MOUSE_BUTTON_RIGHT and mode != BROWSE: _press("rotate")
			_layout()
			_refresh()
			_handled()
			return
		if e is InputEventMouseMotion and mode != BROWSE: home.cursor_from_screen(e.position)
		return
	if e is InputEventKey:
		var k := _key_button(e)
		if k == "": return
		if k == "reset":
			if e.pressed: home.reset_view()
			_handled()
			return
		if e.pressed:
			if k in ["up", "down", "left", "right"]:
				_held_dir = "ui_" + k
				_dir_key = true
				_press(k)
			elif not e.echo:
				_press(k)
		if k in ["b", "start"]: _swallow_pause()
		_handled()
		return
	# pad and synthetic actions (InputEventAction): read through the input map
	var b := ""
	if e.is_action("ui_cancel"): b = "b"
	elif e.is_action("ui_accept"): b = "a"
	elif e.is_action("yaw_left") or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_LEFT_SHOULDER): b = "lb"
	elif e.is_action("yaw_right") or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_RIGHT_SHOULDER): b = "rb"
	elif e.is_action("cycle_mode"): b = "y"
	elif e.is_action("use"): b = "x"
	elif e.is_action("pause"): b = "start"
	else:
		for a in DIRS:
			if e.is_action(a):
				if e.is_pressed() and not (e is InputEventJoypadMotion) and _held_dir != a:
					_held_dir = a
					_dir_key = false
					_rep = 0.36
					_press(a.trim_prefix("ui_"))
				_handled()
				return
	if b == "":
		if e is InputEventJoypadButton or e is InputEventJoypadMotion: _handled()  # the editor owns the pad
		return
	if e.is_pressed() and not e.is_echo():
		_press(b)
	if b in ["b", "start"]: _swallow_pause()
	for action in ["jump", "use", "interact", "cycle_mode", "photo", "map", "pause", "read_book", "bell", "gear", "jet_down", "dive", "hammock"]: Input.action_release(action)
	_handled()

func _swallow_pause():
	if is_instance_valid(home) and home.main: home.main._pause_escape_frame = Engine.get_process_frames()
	Input.action_release("pause")
