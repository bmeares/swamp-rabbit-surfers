extends SceneTree
var failures := 0
func check(ok: bool, message: String):
	print("FOCUS_CACHE ","PASS " if ok else "FAIL ",message)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	var ui: Node=root.get_node("ControllerUI")
	ui.set_process(false)
	var panel:=Control.new()
	panel.name="FocusFixture"
	root.add_child(panel)
	var controls: Array[Button]=[]
	for i in 3:
		var button:=Button.new()
		button.name="Choice%d" % i
		button.size=Vector2(100,40)
		button.position=[Vector2(20,20),Vector2(20,80),Vector2(160,20)][i]
		panel.add_child(button)
		controls.append(button)
	await process_frame
	ui.focus_screen(panel)
	check(controls[0].get_node(controls[0].focus_neighbor_bottom)==controls[1] and controls[0].get_node(controls[0].focus_neighbor_right)==controls[2],"fresh spatial neighbors follow actual button layout")
	var before: Array=ui._focus_layout_signature.duplicate(true)
	controls[0].release_focus()
	ui.focus_screen(panel)
	check(root.gui_get_focus_owner()==controls[0] and ui._focus_layout_signature==before,"cache hit restores missing focus without rebuilding unchanged neighbors")
	controls[2].position=Vector2(20,140)
	ui.focus_screen(panel)
	check(controls[0].get_node(controls[0].focus_neighbor_right)==controls[0] and ui._focus_layout_signature!=before,"moving a control invalidates cached spatial neighbors")
	controls[1].disabled=true
	ui.focus_screen(panel)
	check(controls[0].get_node(controls[0].focus_neighbor_bottom)==controls[2],"disabling a button invalidates its navigation membership")
	controls[2].hide()
	ui.focus_screen(panel)
	check(controls[0].get_node(controls[0].focus_neighbor_bottom)==controls[0],"hidden controls are removed from cached neighbors")
	controls[1].disabled=false
	controls[2].show()
	ui.focus_screen(panel)
	controls[1].grab_focus()
	controls[1].hide()
	ui.focus_screen(panel)
	check(root.gui_get_focus_owner()==controls[0],"hidden focused button restores visible first focus")
	controls[1].show()
	var nested:=Control.new()
	nested.name="Nested"
	panel.add_child(nested)
	controls[2].reparent(nested)
	ui.focus_screen(panel)
	check(controls[0].get_node(controls[0].focus_neighbor_bottom)==controls[1] and controls[1].get_node(controls[1].focus_neighbor_bottom)==controls[2],"reparented control paths invalidate cached neighbors")
	var other:=Control.new()
	other.name="OtherScreen"
	root.add_child(other)
	var other_button:=Button.new()
	other.add_child(other_button)
	ui.focus_screen(other)
	check(root.gui_get_focus_owner()==other_button,"changing screens restores that screen's focus")
	panel.free()
	other.free()
	print("FOCUS_CACHE DONE failures=",failures)
	quit(1 if failures else 0)
