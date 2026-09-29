extends RefCounted
# One gate for gameplay hotkeys while the player types (map address search, chat, name fields...).
# typing(vp) is true when a LineEdit / TextEdit owns GUI focus. main._input calls swallow_key() first, which clears the
# action state a typed letter would otherwise raise, so polled Input.is_action_just_pressed(...) hotkeys anywhere
# (map M, bike taxi C, use F, vehicle keys...) cannot fire from "4 McHan". Esc (pause / close) is exempt.

static func typing(vp: Viewport) -> bool:
	if vp == null:
		return false
	var f := vp.gui_get_focus_owner()
	return f is LineEdit or f is TextEdit

static func swallow_key(vp: Viewport, e: InputEvent) -> bool:
	if not (e is InputEventKey) or not typing(vp):
		return false
	if e.keycode == KEY_ESCAPE or e.physical_keycode == KEY_ESCAPE:
		return false
	for a in InputMap.get_actions():
		if String(a).begins_with("ui_") or a == &"pause":
			continue
		if e.is_action(a):
			Input.action_release(a)
	return true
