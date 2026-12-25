extends CanvasLayer
## The way from the title into Party Mode (games/show.tscn) and the way back. Going in, a green cloth comes down, the city is put
## away behind it, and the party begins with its own curtain in the same green. The door stands beside both scenes in the tree:
## for a few pictures there is neither, so that everything that looks after the city (people, weather, festivals, the hands of the
## rider) notices that it is gone and lets go of it, before show.gd sends those helpers to rest.
const GREEN := Color("5f8a3c")
const SHOW := "res://games/show.tscn"
const FADE := .35
const EMPTY := 4              # pictures without a scene

static func open(main: Node, device: int, code := "", secs := FADE):
	var door := new()
	door.name = "PartyDoor"
	main.get_tree().root.add_child(door)
	door._go(main, device, code, secs)

## The party paints with a simpler brush. What it changed about the window and world/env.gd never touches goes back to the
## project's own values. (A normal start has them already.)
static func picture_back(v: Viewport):
	v.use_taa = ProjectSettings.get_setting_with_override("rendering/anti_aliasing/quality/use_taa")
	v.use_occlusion_culling = ProjectSettings.get_setting_with_override("rendering/occlusion_culling/use_occlusion_culling")
	v.positional_shadow_atlas_size = ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/positional_shadow/atlas_size")

func _init():
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS

# Last in the tree, so first to hear: whoever keeps pressing buttons no longer reaches the title.
func _input(_e: InputEvent):
	get_viewport().set_input_as_handled()

func _go(main: Node, device: int, code: String, secs: float):
	var tree := get_tree()
	var cloth := ColorRect.new()
	cloth.color = GREEN
	cloth.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(cloth)
	if secs > 0.0:
		cloth.modulate.a = 0.0
		var t := create_tween()
		t.tween_property(cloth, "modulate:a", 1.0, secs)
		await t.finished
	await tree.process_frame
	while is_instance_valid(main) and not main.let_go(): await tree.process_frame
	if tree.current_scene == main: tree.unload_current_scene()
	elif is_instance_valid(main): main.queue_free()
	get_node("/root/Events").put_away()
	for i in EMPTY: await tree.process_frame
	var lobby := load("res://games/lobby.gd")
	lobby.opener = device
	lobby.invited = code
	if tree.change_scene_to_file(SHOW) != OK: tree.change_scene_to_file("res://main.tscn")      # no party: back to the title, not a green cloth forever
	while tree.current_scene == null: await tree.process_frame
	var sky = get_node("/root/Weather").rig
	if is_instance_valid(sky): sky.hide()  # at rest from now on; on the title it shows its rain and snow again by itself
	await tree.process_frame
	queue_free()
