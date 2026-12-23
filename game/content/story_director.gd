extends Node
# Short, skippable chapter and civic-site scenes. Never move the player for a shot.
var life: Node
var queue: Array = []
var panel: Control
var camera: Camera3D
var previous_camera: Camera3D
var player: Node3D
var was_parked := false
var elapsed := 0.0
var callback := Callable()
var poses: Array[Transform3D] = []
var initial := Transform3D.IDENTITY
var caption: Label
var subtitle: Label
var skip: Button
var lower: PanelContainer
var upper: PanelContainer
var hold := 6.0  # b40 STORYTEXT: the chapter scene's reading time (mission_complete.gd hold_for, at least 6 s)
var borrowed := false  # b34: panel is a cutscene's root (content/cutscenes.gd), lent so other systems wait for it
func enqueue(title: String, text: String, finished := Callable()):
	queue.append({"title":title,"text":text,"finished":finished})
# b34: a data-driven cutscene (cutscenes.json id) waits its turn here like a chapter scene.
func enqueue_cutscene(id: String, finished := Callable()):
	queue.append({"title":"","text":"","cutscene":id,"finished":finished})
func borrow(root: Control):
	if panel and not borrowed: finish(false)
	panel = root
	borrowed = true
func release(root: Control):
	if borrowed and (root == null or panel == root):
		panel = null
		borrowed = false
func _process(dt):
	if borrowed:
		if not is_instance_valid(panel): release(null)
		return
	if life.main.menus == null or life.main.menus.title_ui != null or not life.main.me():  # a dedicated server has no menus
		queue.clear()
		if panel: finish(false)
		return
	if not panel:
		if queue.is_empty() or ControllerUI.blocks_gameplay() or life.inside or not life.concert_return.is_empty(): return
		var vc = life.main.content.get("mission_complete") if life.main.content else null
		if is_instance_valid(vc) and vc.active(): return  # b40: never over the victory card (layer 22 would cover it)
		var next: Dictionary = queue.pop_front()
		if next.has("cutscene") and life.main.get("cutscenes"):
			life.main.cutscenes.play(next.cutscene, next.finished)
			return
		begin(next)
		return
	elapsed += dt
	if elapsed >= hold:
		finish()
		return
	var t := smoothstep(0.0,1.0,clampf(elapsed/2.8,0,1))
	camera.global_transform = initial.interpolate_with(poses[0],t) if elapsed<3 else poses[0].interpolate_with(poses[1],smoothstep(0,1,(elapsed-3)/3))
func begin(scene: Dictionary):
	player = life.main.me()
	if not player: return
	was_parked = player.parked
	player.parked = true
	player.velocity = Vector3.ZERO
	previous_camera = get_viewport().get_camera_3d()
	camera = Camera3D.new()
	life.main.add_child(camera)
	camera.fov = 52
	initial = previous_camera.global_transform if previous_camera else player.global_transform
	camera.global_transform = initial
	camera.make_current()
	var focus := player.global_position + Vector3.UP*1.2
	var facing := -player.global_basis.z
	facing.y = 0
	facing = facing.normalized()
	var side := facing.cross(Vector3.UP)
	poses = [shot(focus,focus-facing*5+side*3+Vector3.UP*2.2),shot(focus,focus-facing*3-side*2+Vector3.UP*.7)]
	callback = scene.finished
	elapsed = 0
	hold = maxf(6.0, preload("res://ui/mission_complete.gd").hold_for(str(scene.title) + " " + str(scene.text)) + 1.0)
	panel = Control.new()
	panel.name = "StoryScene"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	life.layer.add_child(panel)
	var frame := VBoxContainer.new()
	frame.add_theme_constant_override("separation",0)
	panel.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	upper = PanelContainer.new()
	frame.add_child(upper)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(space)
	lower = PanelContainer.new()
	frame.add_child(lower)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	lower.add_child(column)
	caption = Label.new()
	caption.text = scene.title
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_color_override("font_color",Color("ffdb89"))
	upper.add_child(caption)
	subtitle = Label.new()
	subtitle.text = scene.text
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_color_override("font_color",Color("fffaf0"))
	column.add_child(subtitle)
	skip = Button.new()
	skip.text = "Continue"
	skip.icon = preload("res://ui/icons.gd").texture("arrow_right",20,Color.WHITE)
	skip.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip.pressed.connect(finish)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(skip)
	panel.resized.connect(layout)
	layout()
	ControllerUI.focus_screen(panel)
func layout():
	if not panel: return
	var dp: float = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0
	panel.theme = life.main.menus.touch_theme(dp)
	caption.add_theme_font_size_override("font_size",int(24*dp))  # b40: 20 / 18 were too small to read on a Deck or phone
	subtitle.add_theme_font_size_override("font_size",int(22*dp))
	skip.custom_minimum_size = Vector2(180,48)*dp
	for matte in [upper,lower]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("091710f5")
		style.content_margin_left = 24*dp
		style.content_margin_right = 24*dp
		style.content_margin_top = 12*dp
		style.content_margin_bottom = 12*dp
		matte.add_theme_stylebox_override("panel",style)

func shot(focus: Vector3, desired: Vector3) -> Transform3D:
	var ray := PhysicsRayQueryParameters3D.create(focus,desired)
	ray.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty(): desired = hit.position + hit.normal*.3
	if desired.distance_to(focus)<.3: desired = focus+Vector3.UP
	return Transform3D(Basis(),desired).looking_at(focus)
func finish(deliver := true):
	if borrowed:  # Back on a cutscene: it holds to skip instead (ui/cutscene_player.gd)
		var cs = life.main.get("cutscenes") if is_instance_valid(life) and is_instance_valid(life.main) else null
		if is_instance_valid(cs): cs.abort()
		return
	if not panel: return
	if is_instance_valid(previous_camera): previous_camera.make_current()
	if is_instance_valid(camera): camera.queue_free()
	if is_instance_valid(player): player.parked = was_parked and player.parked
	panel.queue_free()
	panel = null
	camera = null
	var done := callback
	callback = Callable()
	if deliver and done.is_valid(): done.call_deferred()
func _exit_tree():
	finish(false)
