extends CanvasLayer
# Hidden recording tools, available in release builds. No eval or remote RPC entry point.
# Slash or Ctrl+Shift+F10 opens the overlay. State edits are local single-player only.
const DIFF = preload("res://content/difficulty.gd")
var main: Node
var panel: PanelContainer
var output: RichTextLabel
var command: LineEdit
var history: Array[String] = []
var history_index := 0
var was_paused := false
var mouse_mode := Input.MOUSE_MODE_VISIBLE
var previous_focus: Control
var backed_up := false

func _ready():
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	name = "DeveloperConsole"

func is_open() -> bool:
	return is_instance_valid(panel) and panel.visible

func _input(event: InputEvent):
	if event is InputEventKey and event.pressed and not event.echo:
		var slash: bool = (event.keycode==KEY_SLASH or event.physical_keycode==KEY_SLASH or event.unicode==47) and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed
		if (slash and not is_open() and not (get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit)) or (event.physical_keycode == KEY_F10 and event.ctrl_pressed and event.shift_pressed):
			toggle()
			get_viewport().set_input_as_handled()
			return
		if is_open():
			if event.physical_keycode == KEY_ESCAPE:
				close()
			elif event.physical_keycode in [KEY_UP, KEY_DOWN]:
				history_index = clampi(history_index + (-1 if event.physical_keycode == KEY_UP else 1), 0, history.size())
				command.text = history[history_index] if history_index < history.size() else ""
				command.caret_column = command.text.length()
			else: return
			get_viewport().set_input_as_handled()

func _build():
	panel = PanelContainer.new()
	panel.name = "ConsolePanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	panel.offset_left = 24
	panel.offset_top = 24
	panel.offset_right = -24
	panel.offset_bottom = 370
	panel.add_theme_stylebox_override("panel", preload("res://ui/menus.gd")._box(Color("101820"), Color("829477"), 1, 8, 16, 16))
	add_child(panel)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	var title := Label.new()
	title.text = "Developer console · / to open · Esc to close"
	rows.add_child(title)
	output = RichTextLabel.new()
	output.custom_minimum_size.y = 220
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output.scroll_following = true
	output.bbcode_enabled = false
	rows.add_child(output)
	command = LineEdit.new()
	command.placeholder_text = "help"
	rows.add_child(command)
	command.text_submitted.connect(func(line: String):
		if line.strip_edges().is_empty(): return
		history.append(line)
		history_index = history.size()
		output.add_text("> " + line + "\n" + execute(line) + "\n")
		command.clear())
	output.add_text("help · missions · mission <chapter or quest_id> [step] · bucks <amount> · bucks set <amount> · goto <place>\nMission jumps stop before the NPC; add a step to stage an active step. Steps start at 1. bucks adds an amount; negative amounts subtract. Changes save to this slot.\n")

func toggle():
	if is_open():
		close()
		return
	if not is_instance_valid(panel): _build()
	previous_focus = get_viewport().gui_get_focus_owner()
	was_paused = get_tree().paused
	mouse_mode = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	panel.show()
	command.grab_focus()

func close():
	if not is_open(): return
	panel.hide()
	command.release_focus()
	get_tree().paused = was_paused
	Input.mouse_mode = mouse_mode
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree(): previous_focus.grab_focus()

func execute(line: String) -> String:
	var words := line.strip_edges().split(" ", false)
	if words.is_empty(): return ""
	match words[0].to_lower():
		"help": return "missions | mission <chapter or quest_id> [step] | bucks <delta> | bucks set <amount> | goto <place> | clear\nExample: mission 3 2; bucks 5000; bucks set 1200; goto story:mikes_pizza\nRun one command per line. The first edit backs up your slot to <slot>.console-backup."
		"clear":
			if output: output.clear()
			return ""
		"missions":
			if main == null or main.content == null: return "Load a game first."
			var lines: Array[String] = []
			for id in main.content.data.quests:
				var q: Dictionary = main.content.data.quests[id]
				var chapter: int = main.content.STORY_CHAIN.find(id) + 1
				lines.append("%s%s · %s (%d steps)" % ["%d: " % chapter if chapter > 0 else "", id, q.title, q.steps.size()])
			return "\n".join(lines)
	var issue := _editable()
	if issue != "": return issue
	match words[0].to_lower():
		"bucks":
			var set_value := words.size() == 3 and words[1] == "set"
			var number := words[2] if set_value else (words[1] if words.size() == 2 else "")
			if not number.is_valid_int(): return "Usage: bucks <delta> or bucks set <amount>"
			var amount := number.to_int()
			if absi(amount) > 1000000000: return "Amount must be between -1000000000 and 1000000000."
			if not _backup(): return "Could not back up this slot. Check the save folder."
			var save: Dictionary = main.content.st()
			save.bucks = clampi(amount if set_value else int(save.get("bucks", 0)) + amount, 0, 1000000000)
			main.content.commit("")
			return "Rabbit Bucks: %d" % save.bucks
		"mission": return _mission(words)
		"goto":
			if words.size() != 2: return "Usage: goto <place>, e.g. goto story:mikes_pizza"
			var at = main.content.place(words[1])
			if not at is Vector3 or not at.is_finite(): return "Unknown place: " + words[1]
			_resume_for_travel()
			main.teleport(at)
			return "Traveling to " + words[1]
	return "Unknown command. Type help."

func _editable() -> String:
	if main == null or main.content == null or main.me() == null or main.begin_pending: return "Load a game first."
	if not (main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer) or main.party_session: return "Use a single-player slot for recording tools."
	if main.travel_pending or main.content._mission_resetting: return "Wait for the current transition to finish."
	if main.cutscenes and main.cutscenes.active(): return "Finish or skip the cutscene first."
	return ""

func _backup() -> bool:
	if backed_up: return true
	if FileAccess.file_exists(main.SAVE):
		if DirAccess.copy_absolute(main.SAVE, main.SAVE + ".console-backup") != OK: return false
	backed_up = true
	return true

func _mission(words: PackedStringArray) -> String:
	if words.size() < 2 or words.size() > 3: return "Usage: mission <chapter or quest_id> [step]"
	var c: Node = main.content
	var id: String = words[1]
	if id.is_valid_int():
		var chapter := id.to_int()
		if chapter < 1 or chapter > c.STORY_CHAIN.size(): return "Chapter must be 1–%d." % c.STORY_CHAIN.size()
		id = c.STORY_CHAIN[chapter - 1]
	if not c.data.quests.has(id): return "Unknown mission. Type missions."
	var q: Dictionary = c.data.quests[id]
	if words.size() == 3 and not words[2].is_valid_int(): return "Step must be a whole number."
	var step := words[2].to_int() - 1 if words.size() == 3 else 0
	if step < 0 or step >= q.steps.size(): return "Step must be 1–%d." % q.steps.size()
	if not c.quest_reachable(q): return "That mission is outside the playable map."
	if not _backup(): return "Could not back up this slot. Check the save folder."
	main._release_travel_activities(main.me())
	c.close_talk()
	if main.world_missions:
		main.world_missions.arena.cancel()
		main.world_missions.cleanup_game.clear()
		main.world_missions._cancel_session(false)
		main.world_missions._last_route = ""
	if main.lifestyle:
		main.lifestyle.director.queue.clear()
		main.lifestyle.director.finish(false)
	if is_instance_valid(c.mission_complete):
		c.mission_complete.cancel()
	for ring in c.rings:
		if is_instance_valid(ring[0]): ring[0].queue_free()
	c.rings.clear()
	var save: Dictionary = c.st()
	save.free_play = false
	var chapter: int = c.STORY_CHAIN.find(id)
	if chapter >= 0:
		for other in c.STORY_CHAIN:
			save.quests.erase(other)
			for key in ["done", "story_completed"]:
				var completed: Array = save.get_or_add(key, [])
				completed.erase(other)
				if c.STORY_CHAIN.find(other) < chapter: completed.append(other)
			if c.STORY_CHAIN.find(other) < chapter:
				for field in ["unlock", "vehicle_reward"]:
					var value = c.data.quests[other].get(field)
					var reward: String = str(value) if value != null else ""
					if reward != "" and reward not in save.owned: save.owned.append(reward)
	else:
		save.quests.erase(id)
		save.done.erase(id)
		save.get_or_add("story_completed", []).erase(id)
	for key in ["pre:" + id, "post:" + id, "finale"]: save.get_or_add("cutscenes_seen", []).erase(key)
	# With no step, prepare the chapter but leave its acceptance to the NPC.
	# An explicit step still stages that step for recordings, without opening an activity.
	if words.size()==3:
		save.quests[id] = {"step": step, "n": 0.0, "v": 62, "tier": DIFF.level(main), "elapsed": 0.0}
		if main.world_missions: main.world_missions.on_started(q)
		c._step_begin(id)
	c._paid_tier.erase(id)
	c.spawn_npcs()
	c.commit("")
	var at: Vector3 = c.story_meeting(q.giver)
	var giver: Node3D = c.npcs.get(q.giver)
	var forward: Vector3 = -giver.basis.z if is_instance_valid(giver) else Vector3(0,0,1)
	var approach: Vector3 = at+forward*2.5
	_resume_for_travel()
	if at.is_finite():
		main.teleport(approach + Vector3.UP, q.giver == "mary_mcgowan")
		_face_giver_after_travel(at)
	return "%s · %s" % [q.title, "step %d/%d staged; talk to the NPC" % [step+1,q.steps.size()] if words.size()==3 else "ready to begin; talk to the NPC"]

func _resume_for_travel():
	close()
	if main.menus.pause_ui: main.menus.close_pause()
	get_tree().paused = false

func _face_giver_after_travel(at: Vector3):
	while main.travel_pending: await get_tree().process_frame
	var player: Node3D=main.me()
	if is_instance_valid(player):
		player.rotation.y=atan2(player.global_position.x-at.x,player.global_position.z-at.z)
		player.velocity=Vector3.ZERO
		player.cam_yaw=0.0
		player._cam_fresh=true
