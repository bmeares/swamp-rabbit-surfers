extends PanelContainer
# b39: the arbiter (ui/ui_layout.gd) places it top centre as a notice: never over the mission card or another notice.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # b39: it must run while paused to hide under the pause menu
	preload("res://ui/ui_layout.gd").add(self, "tr", 10, {"group": "notice", "coop": true, "patience": 15.0, "drop": queue_free})
# b36 W-UI: the unlock / friendship toast (collection_screen.make_toast) hides while the pause menu, the map or any
# full-screen panel is open, and shows again after (it used to draw over the pause menu).
func _process(_dt: float) -> void:
	# b39: while the arbiter holds it (another notice or the tutorial tip is up), its clock in progression.gd waits too
	if preload("res://ui/ui_layout.gd").held(self):
		var mm := get_tree().root.get_node_or_null("Main")
		var prog = mm.lifestyle.get("progression") if mm and mm.get("lifestyle") else null
		if prog and prog.get("_toast") == self and prog.get("_toast_t") != null:
			prog._toast_t = minf(prog._toast_t, 0.3)
	var m := get_tree().root.get_node_or_null("Main")
	var cu := get_tree().root.get_node_or_null("ControllerUI")
	var blocked := false
	if m != null:
		if m.get("travel_pending") == true or m.get("begin_pending") == true: blocked = true
		if m.get("menus") != null and (m.menus.pause_ui != null or m.menus.title_ui != null): blocked = true
		if m.get("map") != null and m.map != null and m.map.visible: blocked = true
		if m.get("lifestyle") != null and m.lifestyle != null and is_instance_valid(m.lifestyle.get("panel")): blocked = true
	if cu != null and cu.has_method("blocks_gameplay") and cu.blocks_gameplay(): blocked = true
	if visible == blocked: visible = not blocked
