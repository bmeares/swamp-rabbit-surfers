# b36: title-first start-up for -s check harnesses. A slot choice on the title (Continue, New Game -> slot -> Story /
# Free play) ends in main.select_slot(), which writes the slot index, sets the tree's "start_slot" meta and reloads the
# scene; a harness that instantiated main.tscn itself has no current scene to reload. after_select() does what the
# reloaded main.gd does on that path (_ready: SAVE from slots.json, the save loaded, begin(false)) on the same instance.
# Usage: if HARNESS.after_select(self, main): await HARNESS.wait_begin(self, main)
extends RefCounted

static func after_select(tree: SceneTree, main: Node) -> bool:
	if not tree.has_meta("start_slot"): return false
	tree.remove_meta("start_slot")
	var index = JSON.parse_string(FileAccess.get_file_as_string(main.SLOT_INDEX)) if FileAccess.file_exists(main.SLOT_INDEX) else null
	if index is Dictionary: main.SAVE = "user://slot_%d.json" % clampi(int(index.get("active", 1)), 1, 6)
	var loaded = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE)) if FileAccess.file_exists(main.SAVE) else null
	if loaded is Dictionary: main.save = loaded
	main.begin(false)
	return true

static func wait_begin(tree: SceneTree, main: Node, frames := 6000):
	var n := 0
	while (main.get("begin_pending") or main.me() == null) and n < frames:
		await tree.process_frame
		n += 1

# New Game through the real title widgets: Game Slots -> the first empty slot -> Story (or Free play).
static func new_game(tree: SceneTree, main: Node, mode := "Story") -> bool:
	var tu: Control = main.menus.title_ui
	if tu == null: return false
	tu.find_child("NewGame", true, false).pressed.emit()
	var dlg: Node = tu.get_node_or_null("ModeChoice")
	if dlg == null: return false
	var slot: Button = null
	for b in dlg.find_children("*", "Button", true, false):
		if b.text.ends_with("New game"):
			slot = b
			break
	if slot == null: return false
	slot.pressed.emit()
	var modes: Node = null
	for c in tu.get_children():
		if c.name == "ModeChoice" and not c.is_queued_for_deletion() and c.find_child(mode.replace(" ", ""), true, false): modes = c
	if modes == null: return false
	modes.find_child(mode.replace(" ", ""), true, false).pressed.emit()
	return after_select(tree, main)
