extends PanelContainer
# b36 W-UI: the unlock / friendship toast (collection_screen.make_toast) hides while the pause menu, the map or any
# full-screen panel is open, and shows again after (it used to draw over the pause menu).
func _process(_dt: float) -> void:
	var m := get_tree().root.get_node_or_null("Main")
	var cu := get_tree().root.get_node_or_null("ControllerUI")
	var blocked := false
	if m != null:
		if m.get("menus") != null and (m.menus.pause_ui != null or m.menus.title_ui != null): blocked = true
		if m.get("map") != null and m.map != null and m.map.visible: blocked = true
		if m.get("lifestyle") != null and m.lifestyle != null and is_instance_valid(m.lifestyle.get("panel")): blocked = true
	if cu != null and cu.has_method("blocks_gameplay") and cu.blocks_gameplay(): blocked = true
	if visible == blocked: visible = not blocked
