extends Node
# Modal focus and Back are shared by keyboard, native pads, and Steam Input.
# b33 (Steam Deck): the UI size (ui/ui_size.gd, "Large" on a Deck) is applied here at boot. Every open screen
# also gets: a readable font floor (no text under 18 real px at the Deck default), a nudge back inside the
# 16:10 screen if it was laid out for 16:9, LB / RB to switch tabs (rows tagged with the "pad_tabs" meta),
# the right stick to scroll long pages (help, lore, journal text that has no buttons to focus), and an
# in-tree confirm panel ("Confirm") that B cancels. docs/CHECKPOINT-b33-deck-ui.md.
const UISIZE = preload("res://ui/ui_size.gd")
const FLOOR_PX := 18.0   # real pixels
const FLOOR_MAX := 15    # design units: never raise text past this (the floor only lifts captions / small caps)
var pad_active := false
var _last_screen: Node
var _refresh := 0.0
var _sweep := 0.0
var _scroll_acc := 0.0
var _focus_layout_signature: Array = []
var _menu_device := -1
const SLIDER_REPEAT_DELAY := 0.35
const SLIDER_REPEAT_INTERVAL := 0.10
var _slider_hold := {}
var _slider_app_focused := true

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	preload("res://player/feel_prefs.gd").ensure_view_action()
	# A firm push on the left stick also clicks it, and that click opened the Actions menu in the middle of a ride.
	# D-pad right opens the same menu.
	for event in InputMap.action_get_events("hammock"):
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_LEFT_STICK: InputMap.action_erase_event("hammock", event)
	pad_active = not Input.get_connected_joypads().is_empty()
	_share_menu_bindings()
	Input.joy_connection_changed.connect(_pad_connection_changed)
	UISIZE.apply(get_tree().root)
	var A11Y = preload("res://ui/a11y_prefs.gd")
	if not A11Y.bindings().is_empty(): A11Y.apply_bindings()  # b40 UX: the player's own keys and buttons
	if OS.get_cmdline_user_args().has("--controller-check"):
		add_child.call_deferred(load("res://debug/controller_check.gd").new())

func _pad_connection_changed(device: int, connected: bool):
	if connected:
		pad_active = true
		if _menu_device < 0: _menu_device = device
		_focus_connected_pad.call_deferred()
	else:
		if not _slider_hold.is_empty() and int(_slider_hold.device) == device: _slider_hold.clear()
		if _menu_device == device: _menu_device = -1

func _focus_connected_pad():
	var root := screen()
	if root: focus_screen(root)

func _notification(what):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_slider_app_focused = false
		_slider_hold.clear()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN: _slider_app_focused = true

# Menu navigation belongs to everyone, independently of gameplay seat ownership.
static func _share_menu_bindings():
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_"): continue
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				event.device = -1

# Asked some thirty times for every picture: the names below are written as &"" and ^"" so that none is made anew each time.
func screen() -> Node:
	var tree := get_tree()
	var keyboard := tree.get_first_node_in_group(&"controller_keyboard")
	if keyboard and not keyboard.is_queued_for_deletion(): return keyboard
	var m := get_node_or_null(^"/root/Main")
	var tools := m.get_node_or_null(^"GameTools") if m else null
	if tools and tools.is_open(): return tools.panel
	var updater := get_node_or_null(^"/root/GameUpdate")
	if updater and is_instance_valid(updater.panel): return updater.panel
	var guest_wardrobe := tree.get_first_node_in_group(&"coop_wardrobe")
	if guest_wardrobe and not guest_wardrobe.is_queued_for_deletion(): return guest_wardrobe
	var coop_join := tree.get_first_node_in_group(&"coop_join_panel")  # b48 local co-op: Add player (B: meta on_back)
	if coop_join and not coop_join.is_queued_for_deletion(): return coop_join
	if m == null: return null
	var party := m.get_node_or_null(^"Party")
	if party:
		var replay: Node = party.get("_replay")
		if is_instance_valid(replay) and replay.active(): return replay
	if m.menus:
		var wardrobe: Node = m.menus.get_node_or_null(^"Wardrobe")
		if wardrobe and not wardrobe.is_queued_for_deletion(): return wardrobe
		if m.menus.title_ui:
			var title: Control = m.menus.title_ui
			var choice := title.get_node_or_null("ModeChoice")
			if choice and not choice.is_queued_for_deletion(): return choice
			var settings := title.get_node_or_null("SettingsPanel")
			if settings and settings.visible: return settings
			return title
	# b36 (Deck: LB opened the map during Steve's concert and nothing closed it): the map draws over every panel and
	# mini-game track (its own layer 8), so it owns the pad while it is open; only the pause menu (layer 10) is above it.
	if m.map and m.map.is_visible_in_tree() and not (m.menus and m.menus.pause_ui): return m.map
	if m.lifestyle and m.lifestyle.director and is_instance_valid(m.lifestyle.director.panel): return m.lifestyle.director.panel
	if m.lifestyle and is_instance_valid(m.lifestyle.panel): return m.lifestyle.panel
	if m.menus and m.menus.pause_ui:
		var confirm: Node = m.menus.pause_ui.get_node_or_null("Confirm")
		if confirm and not confirm.is_queued_for_deletion(): return confirm
		var friends: Node = m.menus.pause_ui.get_node_or_null("FriendsPage")  # b51 Pause > Friends (B: meta on_back)
		if friends and not friends.is_queued_for_deletion(): return friends
		var ix := get_node_or_null("/root/Interact")
		if ix and ix.explore and is_instance_valid(ix.explore.page) and not ix.explore.page.is_queued_for_deletion(): return ix.explore.page
		return m.menus.pause_ui
	if party and party.state.get("phase", "") == "results" and not party.state.get("vote_open", false):
		var results = party.get(&"_results_scroll")
		if is_instance_valid(results) and results.is_visible_in_tree():
			results.set_meta("on_back", party.open_menu)
			return results
	var crowd := get_node_or_null(^"/root/Crowd")
	if crowd and crowd.pedicab and is_instance_valid(crowd.pedicab.phone): return crowd.pedicab.phone
	if m.map and m.map.is_visible_in_tree(): return m.map
	if m.content:
		for n in [m.content.talk, m.content.menu, m.content.log_panel]:
			if n and n.is_visible_in_tree(): return n
	for n in [m.travel, m.menu]:
		if n and n.is_visible_in_tree(): return n
	for selector in tree.get_nodes_in_group(&"vehicle_selector"):
		if selector.is_open and not selector.is_queued_for_deletion(): return selector
	return null

func blocks_gameplay() -> bool:
	return screen() != null

# A stick or the mouse sends hundreds of movements each second. They share one answer for each picture. (Asked anew for every
# one of them, a long page like the journal stuttered for seconds: the longer a picture took, the more movements waited for the next.)
var _free_frame := -1
func no_menu() -> bool:
	var frame := Engine.get_process_frames()
	if _free_frame != frame and _screen_for_move() == null: _free_frame = frame
	return _free_frame == frame

var _move_frame := -1
var _move_free := false
var _move_screen: Node
func _screen_for_move() -> Node:
	var frame := Engine.get_process_frames()
	if _move_frame != frame or not _move_free and (not is_instance_valid(_move_screen) or _move_screen.is_queued_for_deletion()):
		_move_frame = frame
		_move_screen = screen()
		_move_free = _move_screen == null
	return null if _move_free else _move_screen

# A button or a key may have changed what is open: it asks for itself, and so does the next movement.
func screen_for(e: InputEvent) -> Node:
	if e is InputEventJoypadMotion or e is InputEventMouseMotion: return _screen_for_move()
	_move_frame = -1
	return screen()

var _focus_frame := -1
func _focus_for(e: InputEvent, root: Node):
	var frame := Engine.get_process_frames()
	if (e is InputEventJoypadMotion or e is InputEventMouseMotion) and _focus_frame == frame: return
	_focus_frame = frame
	focus_screen(root)

func _focusables(n: Node, out: Array[Control]):
	if n.is_queued_for_deletion(): return
	if n is CanvasItem and not n.is_visible_in_tree(): return
	if n is CanvasLayer and not n.visible: return
	if n is Control and n.focus_mode == Control.FOCUS_ALL and not (n is BaseButton and n.disabled):
		out.append(n)
	for child in n.get_children(): _focusables(child, out)

func focus_screen(root: Node):
	if not is_instance_valid(root): return
	if root.has_method("manages_pad_focus") and root.manages_pad_focus(): return  # the map drives its own reticle / keyboard
	var controls: Array[Control] = []
	_focusables(root, controls)
	if controls.is_empty(): return
	var owner := get_viewport().gui_get_focus_owner()
	if owner == null or not owner.is_visible_in_tree() or not (owner == root or root.is_ancestor_of(owner)):
		controls[0].grab_focus()
	# Stick events can arrive several times per frame. Reuse spatial neighbors while
	# the same controls have the same geometry and scroll-group membership.
	var signature: Array = [root.get_instance_id(), root.get_viewport().get_visible_rect()]
	for control in controls:
		var sc := _scroll_of(control)
		signature.append([control.get_instance_id(), control.get_path(), control.get_global_rect(), sc.get_instance_id() if sc else 0, sc.get_global_rect() if sc else Rect2()])
	if signature == _focus_layout_signature: return
	_focus_layout_signature = signature
	# Arrow keys and D-pad follow the visible layout; Tab retains reading order.
	for i in controls.size():
		var c := controls[i]
		c.focus_neighbor_top = c.get_path_to(_directional_neighbor(c, controls, Vector2.UP))
		c.focus_neighbor_bottom = c.get_path_to(_directional_neighbor(c, controls, Vector2.DOWN))
		c.focus_neighbor_left = c.get_path_to(_directional_neighbor(c, controls, Vector2.LEFT))
		c.focus_neighbor_right = c.get_path_to(_directional_neighbor(c, controls, Vector2.RIGHT))
		c.focus_next = c.get_path_to(controls[(i + 1) % controls.size()])
		c.focus_previous = c.get_path_to(controls[(i - 1 + controls.size()) % controls.size()])
	for c in controls:
		var parent := c.get_parent()
		while parent and parent != root:
			if parent is ScrollContainer: parent.follow_focus = true
			parent = parent.get_parent()
	get_tree().call_group("pad_wired", "_wire_page")  # a page that knows its own way (the journal's lists) has the last word

# b48 (Deck: the Wardrobe cursor "got lost" going Down onto the ‹ › steppers): a plain forward + 3 x lateral score of
# centres let Down from a swatch skip a stepper row (its arrows sit at the row's ends, a label between them) for the
# next swatch row, let Right from ‹ jump a row up instead of reaching ›, and could pick rows clipped out of a scroll
# under the footer. Now: inside a ScrollContainer, the move stays in that scroll while it has a target (follow_focus
# brings it into view); Up / Down go to the NEAREST row (everything overlapping the closest target's band), then the
# horizontally nearest control in it; Left / Right stay in the same row first, then fall back to the old score but
# only within a cone ahead, else focus stays put (never on something off to the side or hidden).
func _directional_neighbor(c: Control, controls: Array[Control], direction: Vector2) -> Control:
	var sc := _scroll_of(c)
	if sc:
		var inner: Array[Control] = []
		for o in controls: if o == c or sc.is_ancestor_of(o): inner.append(o)
		var hit := _neighbor_in(c, inner, direction)
		if hit != c: return hit
		# b93: at the end of a scrolled list, step out from where the control shows (clamped into the scroll's view), not
		# from its unscrolled spot below the fold: the footer (Back, Done) sat "above" the list's tail and was unreachable.
		var view := sc.get_global_rect()
		var r := c.get_global_rect()
		var at := Vector2(clampf(r.position.x, view.position.x, maxf(view.position.x, view.end.x - r.size.x)),
			clampf(r.position.y, view.position.y, maxf(view.position.y, view.end.y - r.size.y)))
		var outer: Array[Control] = []
		for o in controls: if not sc.is_ancestor_of(o): outer.append(o)
		return _neighbor_in(c, outer, direction, Rect2(at, r.size))
	return _neighbor_in(c, controls, direction)

func _scroll_of(c: Control) -> ScrollContainer:
	var p := c.get_parent()
	while p:
		if p is ScrollContainer: return p
		if p == get_tree().root: return null
		p = p.get_parent()
	return null

func _neighbor_in(c: Control, controls: Array[Control], direction: Vector2, from := Rect2()) -> Control:
	var rect := from if from.has_area() else c.get_global_rect()
	var centre := rect.get_center()
	var vertical := direction.y != 0
	var axis := 1 if vertical else 0      # the axis we move along
	var cross := 0 if vertical else 1
	var ahead: Array = []                 # [control, rect, forward]
	for other in controls:
		if other == c: continue
		var target := other.get_global_rect()
		var forward := (target.get_center() - centre).dot(direction)
		# A same-row option must never be reached by pressing Down.
		var slack := minf(rect.size[axis], target.size[axis]) * 0.45
		if forward <= maxf(1.0, slack): continue
		ahead.append([other, target, forward])
	if ahead.is_empty(): return c
	var band: Array = []
	if vertical:
		# the nearest row: the target whose near edge is closest, plus everything overlapping its band
		var near: Rect2 = ahead[0][1]
		for a in ahead:
			if _edge_gap(rect, a[1], direction) < _edge_gap(rect, near, direction): near = a[1]
		for a in ahead:
			if a[1].position.y < near.end.y - 0.5 and a[1].end.y > near.position.y + 0.5: band.append(a)
	else:
		# the same row: anything overlapping this control's own vertical span
		for a in ahead:
			var t: Rect2 = a[1]
			var overlap := minf(t.end.y, rect.end.y) - maxf(t.position.y, rect.position.y)
			if overlap > minf(t.size.y, rect.size.y) * 0.5: band.append(a)
	var best := c
	var score := INF
	if not band.is_empty():
		for a in band:
			var t: Rect2 = a[1]
			var gap: float = _span_gap(rect.position[cross], rect.end[cross], t.position[cross], t.end[cross])
			var s: float = (gap * 4.0 + absf(t.get_center()[cross] - centre[cross])) if vertical else a[2]
			if s < score:
				score = s
				best = a[0]
		return best
	for a in ahead:  # Left / Right with nothing in this row: the old score, inside a cone ahead
		var lateral := absf(a[1].get_center()[cross] - centre[cross])
		if lateral > a[2] * 1.5: continue
		var s: float = a[2] + lateral * 3.0
		if s < score:
			score = s
			best = a[0]
	return best

static func _edge_gap(from: Rect2, to: Rect2, direction: Vector2) -> float:
	if direction.y > 0: return to.position.y - from.end.y
	if direction.y < 0: return from.position.y - to.end.y
	if direction.x > 0: return to.position.x - from.end.x
	return from.position.x - to.end.x

static func _span_gap(a0: float, a1: float, b0: float, b1: float) -> float:
	return maxf(0.0, maxf(b0 - a1, a0 - b1))

func _process(dt: float):
	_slider_repeat(dt)
	_refresh += dt
	_sweep += dt
	var active_screen:=screen()
	var hands_active: bool=active_screen!=null and (active_screen.has_meta("coop_lobby") or active_screen.has_meta("participant_cards"))
	if pad_active and not hands_active: _scroll_stick(dt)
	if _refresh < 0.15: return
	_refresh = 0.0
	var root := screen()
	if root and (root != _last_screen or _sweep > 0.5):
		_sweep = 0.0
		readable(root)
		dress(root)
		fit(root)
	if not pad_active:
		_last_screen = root
		return
	var owner := get_viewport().gui_get_focus_owner()
	if root and (root != _last_screen or owner == null or not owner.is_visible_in_tree()): focus_screen(root)
	_last_screen = root

# --- b33 Deck helpers ---------------------------------------------------------------------------------------

# The design-unit font floor for this window: 15 at the Deck default (x1.2), none on a 1080p+ screen (x1.5).
func font_floor() -> int:
	var k: float = get_tree().root.get_final_transform().x.x
	return mini(FLOOR_MAX, ceili(FLOOR_PX / maxf(k, 0.01) - 0.01))

static func _lift(c: Control, key: String, floor: int):
	if c.get_theme_font_size(key) < floor: c.add_theme_font_size_override(key, floor)

# Raise any caption below the floor (panels built in other systems keep their own sizes otherwise).
func readable(n: Node, floor := -1):
	if floor < 0: floor = font_floor()
	if floor <= 0 or not is_instance_valid(n) or n.is_queued_for_deletion(): return
	if n.has_method("manages_pad_focus"): return  # the map sizes its labels by zoom band itself
	if n is CanvasItem and not n.visible: return
	if n is Label or n is Button or n is LineEdit or n is ItemList: _lift(n, "font_size", floor)
	elif n is RichTextLabel:
		for key in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]: _lift(n, key, floor)
	for child in n.get_children(): readable(child, floor)

# A panel laid out for 1280x720 can hang off a 16:10 (or "Large") screen: slide it back inside.
func fit(root: Node):
	if root is CanvasLayer:  # e.g. the Bike Taxi phone: fit its top-level boxes
		for c in root.get_children(): if c is Control: fit(c)
		return
	if not (root is Control) or root.has_method("manages_pad_focus") or not root.is_visible_in_tree(): return
	var c: Control = root
	if c.anchor_left == 0.0 and c.anchor_top == 0.0 and c.anchor_right == 1.0 and c.anchor_bottom == 1.0: return
	var m := 22.0 if c.has_meta("deck_dressed") else 8.0
	var view := c.get_viewport_rect().size
	var r := c.get_global_rect()
	var shift := Vector2.ZERO
	if r.end.y > view.y - m: shift.y = -minf(r.end.y - (view.y - m), maxf(0.0, r.position.y - m))
	if r.end.x > view.x - m: shift.x = -minf(r.end.x - (view.x - m), maxf(0.0, r.position.x - m))
	if r.position.y < m: shift.y = m - r.position.y
	if r.position.x < m: shift.x = m - r.position.x
	if shift != Vector2.ZERO: c.global_position += shift

# Legacy menus that are a bare column of buttons (fast travel, Bike Taxi) get the
# themed panel drawn behind them, so nothing reads as Godot's grey squares floating over the world.
func dress(root: Node):
	if root is CanvasLayer:
		for c in root.get_children(): if c is BoxContainer: dress(c)
		return
	if not (root is BoxContainer) or root.has_meta("deck_dressed"): return
	var p := root.get_parent()
	while p:
		if p is PanelContainer: return
		p = p.get_parent()
	root.set_meta("deck_dressed", true)
	if root.anchor_left == 0.5 and root.anchor_right == 0.5:  # centre-anchored columns grew rightwards from the centre
		root.grow_horizontal = Control.GROW_DIRECTION_BOTH
		root.offset_left = -root.size.x * 0.5
		root.offset_right = root.size.x * 0.5
	var sb := preload("res://ui/menus.gd")._box(Color(preload("res://ui/menus.gd").INK, 0.86), Color(preload("res://ui/menus.gd").ACCENT, 0.4), 1, 10)
	sb.shadow_color = Color(0, 0, 0, 0.3)
	sb.shadow_size = 14
	root.draw.connect(func(): root.draw_style_box(sb, Rect2(Vector2(-16, -14), root.size + Vector2(32, 28))))
	root.queue_redraw()

# Long pages scroll with the right stick (look_up / look_down), whatever has focus.
func _scroll_stick(dt: float):
	var root := screen()
	if root == null or root.has_method("manages_pad_focus"): return
	var device: int = root.pad_device if root.is_in_group("coop_wardrobe") else _menu_device
	var v := Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y) if device >= 0 else 0.0
	if device>=0 and root.has_method("turn_preview"):
		var h := Input.get_joy_axis(device, JOY_AXIS_RIGHT_X)
		if absf(h)>.22 and absf(h)>absf(v):
			root.turn_preview(signf(h)*(absf(h)-.22)*dt*4.8)
			return
	if absf(v) < 0.2: return
	var sc := scroller(root)
	if sc == null: return
	_scroll_acc += signf(v) * (absf(v) - 0.15) * 1100.0 * dt
	var step := int(_scroll_acc)
	_scroll_acc -= step
	sc.scroll_vertical += step

func scroller(root: Node) -> ScrollContainer:
	if root.has_method("preferred_scroller"):
		var preferred = root.preferred_scroller()
		if preferred is ScrollContainer and is_instance_valid(preferred) and preferred.is_visible_in_tree(): return preferred
	var owner := get_viewport().gui_get_focus_owner()
	var p: Node = owner
	while p and p != root:
		if p is ScrollContainer and p.get_v_scroll_bar().max_value > p.size.y + 1: return p
		p = p.get_parent()
	var best: ScrollContainer = null
	for sc in root.find_children("*", "ScrollContainer", true, false):
		if sc.is_visible_in_tree() and sc.get_v_scroll_bar().max_value > sc.size.y + 1 and (best == null or sc.size.y > best.size.y): best = sc
	return best

# LB / RB: the screen's tab row (any container with set_meta("pad_tabs", true)) moves one tab.
func cycle_tab(root: Node, step: int) -> bool:
	for row in root.find_children("*", "Container", true, false):
		if not row.has_meta("pad_tabs") or not row.is_visible_in_tree(): continue
		var folded: bool = row.get_meta("folded_tabs",false)
		var tabs: Array = row.get_children().filter(func(b): return b is BaseButton and (folded or b.is_visible_in_tree()) and not b.disabled and b.toggle_mode and not b.get_meta("pad_skip",false))
		if tabs.size() < 2: continue
		var at := 0
		for i in tabs.size(): if tabs[i].button_pressed: at = i
		var next: BaseButton = tabs[posmod(at + step, tabs.size())]
		next.button_pressed = true
		next.pressed.emit()
		focus_screen(root)
		var first: Control = root.page_focus() if root.has_method("page_focus") else null
		if first == null: first = _first_content_focus(root, row)
		if first: first.grab_focus()
		return true
	return false

func _first_content_focus(root: Node, row: Node) -> Control:
	var controls: Array[Control] = []
	_focusables(root, controls)
	for c in controls:
		if not row.is_ancestor_of(c) and c.name != "Resume" and c.name != "Close": return c
	return null

func back() -> bool:
	var root := screen()
	if root == null: return false
	var m := get_node("/root/Main")
	if root.name == "Updates":
		get_node("/root/GameUpdate").close_menu()
	elif root.name == "StoryScene": m.lifestyle.director.finish()
	elif root.name == "Confirm":
		root.name = "Closing"
		root.queue_free()
		var resume: Control = m.menus.pause_ui.find_child("Resume", true, false) if m.menus.pause_ui else null
		if resume: resume.grab_focus()
	elif root.name == "Wardrobe": root.back() if root.has_method("back") else root.finish()
	elif root.has_meta("on_back"): root.get_meta("on_back").call()  # b39 title sub-screens: one step back
	elif m.lifestyle and root == m.lifestyle.panel:
		m.lifestyle.end_story_concert()
		m.lifestyle.reading = false
		if m.me(): m.me().hold_clip = ""
		m.lifestyle.close_panel()
	elif root is CanvasLayer:
		get_node("/root/Crowd").pedicab.toggle_phone()
	elif root.has_method("close_book"): root.close_book()
	elif m.content and root == m.content.talk: m.content.close_talk()
	elif m.menus and root == m.menus.pause_ui: m.menus.close_pause()
	elif m.menus and m.menus.title_ui and m.menus.title_ui.is_ancestor_of(root):
		if root.name == "ModeChoice": root.queue_free()
		else: root.hide()
		var back_to: Control = m.menus.title_ui.get_node_or_null("Menu/Settings") if root.name == "SettingsPanel" else null
		m.menus._focus_title("Settings" if back_to else str(root.get_meta("return_button","NewGame")))
	elif m.menus and root == m.menus.title_ui:
		# Nested title pages already expose a Back button. Never quit on B.
		var buttons := root.find_children("*", "Button", true, false)
		for b in buttons:
			if b.is_visible_in_tree() and String(b.text).begins_with("Back"):
				b.pressed.emit()
				break
	elif root == m.map or root == m.menu or root == m.travel or (m.content and root in [m.content.menu, m.content.log_panel]): root.hide()
	else:
		root.queue_free()
		get_node("/root/Interact").explore.page = null
	m._pause_escape_frame = Engine.get_process_frames()
	return true

# Godot handles the first slider step, keyboard, pointer, and vertical focus navigation.
# Joypads have no native held-axis repeat: add only that repeat, for one focused slider.
func _track_slider_hold(root: Node, event: InputEvent):
	var slider := get_viewport().gui_get_focus_owner() as HSlider
	if not _slider_app_focused or slider == null or not slider.editable:
		_slider_hold.clear()
		return
	var direction := 0
	var source := ""
	var button := -1
	if event is InputEventJoypadButton:
		if event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			if event.pressed:
				if event.is_action_pressed("ui_left"): direction = -1
				elif event.is_action_pressed("ui_right"): direction = 1
				source = "button"
				button = event.button_index
			elif not _slider_hold.is_empty() and int(_slider_hold.device) == event.device and _slider_hold.source == "button" and int(_slider_hold.button) == event.button_index:
				_slider_hold.clear()
		elif event.pressed: _slider_hold.clear()
	elif event is InputEventJoypadMotion:
		if event.axis == JOY_AXIS_LEFT_X:
			if event.is_action_pressed("ui_left"): direction = -1
			elif event.is_action_pressed("ui_right"): direction = 1
			source = "axis"
			if direction == 0 and not _slider_hold.is_empty() and int(_slider_hold.device) == event.device and _slider_hold.source == "axis": _slider_hold.clear()
		elif event.axis == JOY_AXIS_LEFT_Y and absf(event.axis_value) > 0.35: _slider_hold.clear()
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch:
		_slider_hold.clear()
	if direction == 0: return
	if not _slider_hold.is_empty() and _slider_hold.slider.get_ref() == slider and int(_slider_hold.device) == event.device and _slider_hold.source == source and int(_slider_hold.direction) == direction:
		return  # another packet from the held stick must not restart the delay or add a step
	_slider_hold = {"slider":weakref(slider),"screen":weakref(root),"device":event.device,"source":source,"button":button,"direction":direction,"remaining":SLIDER_REPEAT_DELAY}

func _slider_repeat(dt: float):
	if _slider_hold.is_empty(): return
	var slider: HSlider = _slider_hold.slider.get_ref()
	var held_screen: Node = _slider_hold.screen.get_ref()
	if not _slider_app_focused or not is_instance_valid(slider) or not is_instance_valid(held_screen) or held_screen.is_queued_for_deletion() or screen() != held_screen or get_viewport().gui_get_focus_owner() != slider or not slider.is_visible_in_tree() or not slider.editable:
		_slider_hold.clear()
		return
	_slider_hold.remaining -= dt
	if float(_slider_hold.remaining) > 0.0: return
	var increment := slider.step if slider.step > 0.0 else (slider.max_value-slider.min_value)/100.0
	slider.value = clampf(slider.value + int(_slider_hold.direction)*increment, slider.min_value, slider.max_value)
	_slider_hold.remaining = SLIDER_REPEAT_INTERVAL  # at most one repeat per frame, even after a loading hitch

func _input(e: InputEvent):
	var main := get_node_or_null(^"/root/Main")
	var coop: Node = main.get(&"coop") if main else null
	if (e is InputEventJoypadMotion or e is InputEventMouseMotion) and (coop == null or coop.alone()) and no_menu():
		if e is InputEventJoypadMotion and absf(e.axis_value) > 0.35:
			pad_active = true
			_menu_device = e.device
		return
	var owned_screen := screen_for(e)
	if coop and coop.has_method("handle_join_input") and coop.handle_join_input(e):
		get_viewport().set_input_as_handled()
		return
	# Route seat input before shared focus, including guest A/B and stick input.
	# Node input order must never decide whose rider a controller edits.
	if owned_screen and owned_screen.has_meta("coop_lobby") and (e is InputEventJoypadButton or e is InputEventJoypadMotion):
		var lobby: Node=owned_screen.get_meta("coop_lobby")
		if is_instance_valid(lobby) and lobby.handle_input(e):
			get_viewport().set_input_as_handled()
			return
	if owned_screen and owned_screen.name == "PartyGames":
		var crew = owned_screen.get_meta("participant_cards") if owned_screen.has_meta("participant_cards") else null
		if crew and is_instance_valid(crew.seat_controls) and crew.seat_controls.handle_input(e):
			get_viewport().set_input_as_handled()
			return
	# A text-entry overlay keeps the underlying guest's exclusive controller.
	if owned_screen and owned_screen.is_in_group("controller_keyboard"):
		var wardrobe := get_tree().get_first_node_in_group("coop_wardrobe")
		if wardrobe and not wardrobe.is_queued_for_deletion() and wardrobe.pad_input(e):
			get_viewport().set_input_as_handled()
			return
	if owned_screen and owned_screen.is_in_group("coop_wardrobe") and owned_screen.pad_input(e):
		get_viewport().set_input_as_handled()
		return
	if screen_for(e) == null and (e is InputEventJoypadButton or e is InputEventJoypadMotion) and Engine.has_meta("coop_pads") and e.device in Engine.get_meta("coop_pads"):
		return  # During gameplay, guests keep their own actions and Party ballots.
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.35) or (e is InputEventKey and e.pressed and e.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_TAB]):
		pad_active = true
		if e is InputEventJoypadButton or e is InputEventJoypadMotion: _menu_device = e.device
		var root := screen_for(e)
		if root: _focus_for(e, root)
	elif e is InputEventMouseButton or e is InputEventScreenTouch: pad_active = false
	var root := screen_for(e)
	if root == null: return
	var keyboard_owned := root.is_in_group("controller_keyboard")
	if root.has_method("pad_input") and root.pad_input(e):  # the map's reticle / keyboard
		if keyboard_owned:
			for action in ["jump", "use", "interact", "cycle_mode", "pause", "map", "photo", "gear", "jet_down", "bell"]:
				if e.is_action(action): Input.action_release(action)
		get_viewport().set_input_as_handled()
		return
	_focus_for(e, root)
	var field := get_viewport().gui_get_focus_owner() as LineEdit
	if e is InputEventJoypadButton and e.is_action_pressed("ui_accept") and field and field.editable and not field.get_parent() is SpinBox and not root.is_in_group("controller_keyboard"):
		load("res://ui/controller_keyboard.gd").open(field, str(field.get_meta("controller_keyboard_title", field.placeholder_text)))
		Input.action_release("ui_accept")
		Input.action_release("jump")
		get_viewport().set_input_as_handled()
		return
	_track_slider_hold(root, e)
	if e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] and root.name != "ConcertTrack":
		if cycle_tab(root, -1 if e.button_index == JOY_BUTTON_LEFT_SHOULDER else 1):
			for action in ["map", "photo", "photo_zoom_in", "photo_zoom_out", "yaw_left", "yaw_right"]: Input.action_release(action)
			get_viewport().set_input_as_handled()
			return
	# B is the red concert lane, not Back. The track owns all four face buttons.
	if root.name == "ConcertTrack" and e is InputEventJoypadButton and e.button_index in [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_X,JOY_BUTTON_Y]: return
	# b40 UX: in the new-game Wardrobe the pad's Start / Menu button is Start game (B and Esc still go back)
	if root.name == "Wardrobe" and (root.get("new_game") or int(root.get("guest_player")) > 0) and e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
		Input.action_release("pause")
		get_viewport().set_input_as_handled()
		root.finish()
		return
	if e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause") or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START) or (root == get_node("/root/Main").map and e.is_action_pressed("map")):
		if back():
			for action in ["gear", "jet_down", "dive"]: Input.action_release(action)
			Input.action_release("pause")
			Input.action_release("map")
			get_viewport().set_input_as_handled()
		return
	if root.name == "ConcertTrack": return
	# GUI input also updates Input's polled actions; consume gameplay aliases of A/X/Y.
	for action in ["jump", "use", "interact", "cycle_mode", "photo", "read_book", "hammock", "call_taxi", "gear", "quest_log", "jet_down", "bell", "dive", "map"]:
		if e.is_action(action): Input.action_release(action)
