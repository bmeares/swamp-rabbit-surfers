extends Node3D
# b48 LOCAL CO-OP (Bennett 2026-10-10): more riders on one device, each on their own controller.
#
# Joining: Pause > Add player (or the title's Local co-op). A controller that is not player 1's presses Start, picks a game
#   slot (its own Rabbit Bucks, ears and friendships grow while playing) or Guest, and gets a rider beside player 1.
#   Its View / Back button (or "Remove" in the panel) leaves; the screen goes back to one view.
# Devices: player 1 keeps the keyboard, the mouse, touch and the first controller used intentionally. Each other player owns
#   one pad: its actions are runtime copies ("p2_jump", ...) bound to that device only; player 1's "any pad" bindings
#   (a rebind) follow that controller. project.godot is never touched.
# Views: split screen by default (up to twelve views on every device), or Settings > Display > Shared camera: one
#   view framing everyone, with a calm hop back beside player 1 for whoever drifts too far.
#   Player 1 keeps the root viewport's current camera (the world streams, the moon and labels follow it); in split mode a
#   mirror of it renders into player 1's SubViewport and the root viewport's 3D is off. Every split view shares the
#   World3D, at the selected 3D resolution in real display pixels, and the heavy screen effects (SDFGI, SSR, volumetric fog,
#   far shadow cascades) are off until the split ends.
# Calm rule: player 1 talks to people and starts missions; every controller can use the menus. While a conversation, scene, menu or the map is
#   up, the screen is player 1's full view and every rider waits.
# Rewards: everyone shares what the party earns. A player on a slot gets the same Rabbit Bucks, Rabbit power-ups and friendship
#   points as player 1 into that slot; a guest's earnings show for the session only.

const PLAYER = preload("res://player/player.gd")
const FIRST_PERSON = preload("res://player/first_person_visual.gd")
const ENV = preload("res://world/env.gd")
const FOCUS = preload("res://world/focus.gd")
const SAVE_FILE = preload("res://save_file.gd")
const PREFS := "user://coop.json"
const SEATS = preload("res://coop/seat_limits.gd")
const COLORS = SEATS.COLORS
const INK := Color(0.07, 0.045, 0.03)
const TEXT := Color(0.97, 0.92, 0.83)
const DROP_IDLE := 12.0       # s: a drop-in chooser (a controller pressed Start during play) closes if nothing happens
const SPLIT_LOD := 1.5        # mesh LOD threshold (px) multiplier in split views
const SPLIT_SHADOW_M := 120.0 # sun shadow reach while split
const TELEPORT_M := 40.0      # player 1 moved this far in one tick (fast travel, map travel): everyone comes along
const PATCH_FROM := 46.0      # m from player 1: beyond Terrain3D's collision ring, a co-op rider brings its own ground
const SAVE_EVERY := 30.0
const PILL_S := .25          # s between two looks at what the friends' pills say
const PANE_HUD = preload("res://coop/pane_hud.gd")

var main: Node
var _interact: Node           # the autoload that knows the water
var members: Array = []       # {index, device, rider, slot, save, earned, view, cam, tag, note, dirty}
var shared := false
var join_panel: Control
var _choosers := {}           # device -> {sel, choices}: a pad that pressed Start and is picking a slot
var _layer: CanvasLayer
var _views: Control
var _p1 := {}                 # player 1's split view: {box, vp, cam, pill}
var _split := false
var _root3d_off := false
var _fx := {}                 # the effects cut while split: their values before
var _host_prev := {}
var _p1_last := Vector3.INF
var _narrowed: Array = []     # original gameplay pad event devices (restored on scene exit)
var _sync_t := 0.0
var _save_t := 0.0
var _pill_t := 0.0
var _one := preload("res://coop/shared_view.gd").new()   # the one picture for everybody, and when it is divided
var hands: Node               # hands.gd: what the friends do with their own buttons, and the seat of the trishaw
var _patches := {}            # member index -> StaticBody3D (a terrain collision patch round a far rider)
var _map_dots: Control
var _pill_layer: CanvasLayer
var _pills: GridContainer
var _p1_tag: Label3D
var _joy_axis_armed := {}
var _toast_layer: CanvasLayer
var _toast: PanelContainer
var _save_warning := ""
var _why_t := 0                # msec: the last "can't join now" note from a drop-in press
var guest_wardrobe: Control
var _wardrobe_layer: CanvasLayer
var _wardrobe_queue: Array[int] = []
var _wardrobe_index := -1
var _wardrobe_was_paused := false
var _wardrobe_focus: WeakRef
var _was_solo_stage := false

# Twelve seats everywhere; each additional rider still needs its own controller.
static func max_players() -> int:
	return SEATS.MAX_PLAYERS

static func _prefs() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(PREFS)) if FileAccess.file_exists(PREFS) else null
	return d if d is Dictionary else {}

static func _set_pref(k: String, v):
	var d := _prefs()
	d[k] = v
	var f := FileAccess.open(PREFS, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d))

static func shared_pref() -> bool:
	return bool(_prefs().get("shared_camera", false))

static func set_shared_pref(on: bool):
	_set_pref("shared_camera", on)

# b51: two players side by side (default) or stacked top / bottom; three mirror it (player 1 gets the long half).
const HUD_SIZES := {"Small": 0.62, "Medium": 0.78, "Normal": 1.0}
static func stacked_pref() -> bool:
	return str(_prefs().get("split", "side")) == "stacked"

static func set_stacked_pref(on: bool):
	_set_pref("split", "stacked" if on else "side")

# b51: the co-op HUD size while the screen is split (Pause > Friends). Small by default: four HUDs share one screen.
static func hud_size() -> String:
	var s := str(_prefs().get("hud_size", "Small"))
	return s if HUD_SIZES.has(s) else "Small"

static func set_hud_size(s: String):
	_set_pref("hud_size", s)

static func hud_scale() -> float:
	return float(HUD_SIZES[hud_size()])

func _init():
	_ensure_trick_action()  # before host narrowing or any guest action copies
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100          # after the riders: the shared camera and the mirrors see this frame's poses
	process_physics_priority = 100
	shared = shared_pref()
	if host_device() >= 0: _narrow_p1()

# Content updates must also register new controls on existing installers,
# whose project input map predates this action. Preserve any runtime rebind.
static func _ensure_trick_action():
	if InputMap.has_action("trick"): return
	InputMap.add_action("trick", 0.2)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	InputMap.action_add_event("trick", key)
	var pad := InputEventJoypadButton.new()
	pad.device = -1
	pad.button_index = JOY_BUTTON_RIGHT_STICK
	InputMap.action_add_event("trick", pad)

func _ready():
	_interact = get_node_or_null("/root/Interact")
	Input.joy_connection_changed.connect(_joy_connection_changed)

func _joy_connection_changed(device: int, connected: bool):
	if connected: return
	if _choosers.has(device):
		_choosers.erase(device)
		_joy_axis_armed.erase(device)
		_publish_pads()
		_refresh_join()
	for member in members.duplicate():
		if int(member.device) == device:
			for action in InputMap.get_actions():
				if String(action).begins_with("p%d_" % member.index): Input.action_release(action)
			member.disconnected = true
			_make_actions(member.index, 2147483647)
			if is_instance_valid(member.rider):
				member.rider.velocity = Vector3.ZERO
				member.rider.speed = 0.0
			if main: main.msg = "Player %d controller disconnected · Press Start on a controller to reconnect" % member.index
			_refresh_join()
	if device != host_device(): return
	Engine.remove_meta("coop_host_device")
	_widen_p1()
	_narrow_p1()
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and not _local_action(String(action)):
			Input.action_release(action)

func _exit_tree():
	for member in members: _drop_actions(int(member.index))
	if _root3d_off:
		var viewport := get_viewport()
		if viewport:
			viewport.disable_3d = is_instance_valid(main) and bool(main.begin_pending)
		_root3d_off = false
	_widen_p1()
	_release_pads()

# --- queries ------------------------------------------------------------------------------------------------------

func riders() -> Array:
	var out := []
	for m in members:
		if is_instance_valid(m.rider): out.append(m.rider)
	return out

func active() -> bool:
	return not members.is_empty()

func online() -> bool:
	var mp := get_tree().get_multiplayer() if is_inside_tree() else null
	return mp != null and mp.multiplayer_peer != null and not (mp.multiplayer_peer is OfflineMultiplayerPeer)

func why_not() -> String:  # "" when another player may join now
	if online(): return "Local co-op is off while playing online."
	if members.size() + 1 >= max_players():
		return "Every spot is taken (%d players on this device)." % max_players()
	return ""

func split_active() -> bool:
	return _split

# Player 1's split view for screen-space UI (ui/mission_guide.gd's edge pointer): {cam, rect}, {} when not split.
func p1_view() -> Dictionary:
	if not _split or _p1.is_empty() or not is_instance_valid(_p1.box): return {}
	return {"cam": _p1.cam, "rect": Rect2(_p1.box.position, _p1.box.size)}

# P1's transient cards share this space with the fixed navigation controls.
func navigation_rects() -> Array:
	var out := []
	if _split and not _p1.is_empty():
		for c: Control in [_p1.pill, _p1.pill.minimap]:
			if c.is_visible_in_tree(): out.append(c.get_global_rect())
	return out

func effective_shared() -> bool:
	return shared and not _one.apart

func set_shared(on: bool):
	shared = on
	set_shared_pref(on)
	_one.reset()
	for m in members:
		_ensure_camera(m)

# --- devices and actions --------------------------------------------------------------------------------------------

func _pads() -> Array:
	var out := []
	for m in members: out.append(m.device)
	for d in _choosers: out.append(d)
	return out

func _publish_pads():
	Engine.set_meta("coop_pads", _pads())  # gameplay belongs to these devices; shared menus accept them too

func _release_pads():
	if Engine.has_meta("coop_pads"): Engine.remove_meta("coop_pads")

static func _local_action(action: String) -> bool:
	var end := action.find("_")
	return action.begins_with("p") and end > 1 and action.substr(1,end-1).is_valid_int() and int(action.substr(1,end-1)) >= 2

# Engine metadata lasts through title -> save-slot scene reloads, but not a new game process.
static func host_device() -> int:
	return int(Engine.get_meta("coop_host_device", -1))

func _claim_host(device: int):
	if device < 0 or host_device() >= 0: return
	Engine.set_meta("coop_host_device", device)
	_narrow_p1()

func _intentional_pad(e: InputEvent) -> bool:
	if e is InputEventJoypadButton: return e.pressed
	return e is InputEventJoypadMotion and e.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] and absf(e.axis_value) > 0.6

func _narrow_p1():
	var device := host_device()
	if device < 0:
		if members.is_empty(): return
		device = 2147483647  # keep guests isolated while P1 waits for a replacement controller
	for a in InputMap.get_actions():
		if String(a).begins_with("ui_") or _local_action(String(a)): continue
		for e in InputMap.action_get_events(a):
			if not (e is InputEventJoypadButton or e is InputEventJoypadMotion): continue
			if e.device == device: continue
			if not _narrowed.any(func(original): return original.event == e):
				_narrowed.append({"event": e, "device": e.device})
			e.device = device

func _widen_p1():
	for original in _narrowed:
		if is_instance_valid(original.event): original.event.device = original.device
	_narrowed.clear()

# Settings replace the global events synchronously. Rebuild every owned map
# before another input event can see an any-device binding or a stale alias.
func refresh_input_bindings():
	_widen_p1()
	_narrow_p1()
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_"): Input.action_release(action)
	for member in members:
		_make_actions(int(member.index), 2147483647 if member.get("disconnected", false) else int(member.device))

# Consuming an event does not clear Input's already updated polled gameplay actions.
func _release_gameplay(e: InputEvent, prefix: String = ""):
	for action in InputMap.get_actions():
		var name := String(action)
		if name.begins_with("ui_"): continue
		if prefix != "" and not name.begins_with(prefix): continue
		if e.is_action(action): Input.action_release(action)

func _make_actions(index: int, device: int):
	var pre := "p%d_" % index
	for a in InputMap.get_actions():
		var n := String(a)
		if n.begins_with("ui_") or _local_action(n): continue
		var mine := StringName(pre + n)
		if InputMap.has_action(mine):
			Input.action_release(mine)
			InputMap.erase_action(mine)
		InputMap.add_action(mine, InputMap.action_get_deadzone(a))
		Input.action_release(mine)  # an erased action can retain polled state when its seat is reused
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				var d: InputEvent = e.duplicate()
				d.device = device
				InputMap.action_add_event(mine, d)

func _drop_actions(index: int):
	var pre := "p%d_" % index
	for a in InputMap.get_actions():
		if String(a).begins_with(pre):
			Input.action_release(a)
			InputMap.erase_action(a)

# --- joining ----------------------------------------------------------------------------------------------------

func _free_index() -> int:
	for i in range(2, max_players() + 1):
		if not members.any(func(m): return m.index == i): return i
	return -1

func slot_player(slot: int) -> int:
	if slot > 0:
		for member in members:
			if int(member.slot) == slot: return int(member.index)
	return 0

func _slot_choices() -> Array:
	var out := [{"slot": 0, "text": "Guest (nothing is saved)"}]
	var host := int(String(main.SAVE).trim_prefix("user://slot_").trim_suffix(".json")) if String(main.SAVE).begins_with("user://slot_") else 1
	for s in main.slots():
		if not s.exists or s.get("unreadable", false) or slot_player(s.id) > 0: continue
		if int(s.id) == host: continue  # player 1's slot (on the title: the one Continue opens)
		var d: Dictionary = s.data
		var mode := "Free Play" if bool(d.get("free_play", false)) else "Story"
		out.append({"slot": int(s.id), "text": "Game slot %d · %s · %d Rabbit Bucks" % [int(s.id), mode, int(d.get("bucks", 0))]})
	return out

func join(device: int, slot: int) -> Dictionary:
	if device < 0 or device == host_device(): return {}
	if why_not() != "" or device in members.map(func(m): return m.device): return {}
	# Direct programmatic joins keep the existing host-zero convention if no pad has claimed P1.
	if host_device() < 0:
		if device == 0: return {}
		_claim_host(0)
	var index := _free_index()
	if index < 0: return {}
	var m := {"index": index, "device": device, "rider": null, "slot": slot, "save": {}, "earned": 0, "dirty": false}
	if slot > 0:
		var path := "user://slot_%d.json" % slot
		if path == main.SAVE or slot_player(slot) > 0 or not FileAccess.file_exists(path): return {}
		var d = SAVE_FILE.read(path)
		if not d is Dictionary: return {}
		m.save = d
		SAVE_FILE.activated(path)
	m.appearance = PLAYER.saved_look(m.save) if not m.save.is_empty() else _guest_look(index)
	if members.is_empty():
		_narrow_p1()
		_snapshot()
	else:
		_share()  # Only the riders already here earned the last part of the ride.
	members.append(m)
	_make_actions(index, device)
	_publish_pads()
	if main.world_ready and main.me() != null and not main.begin_pending:
		_spawn(m)
	else:  # on the title: the rider arrives with the world (the slot load reloads the scene; the tree keeps this list)
		var pend: Array = get_tree().get_meta("coop_pending", [])
		pend.append({"device": device, "slot": m.slot, "appearance": m.appearance})
		get_tree().set_meta("coop_pending", pend)
	_refresh_join()
	return m

func restore_pending():
	var pend: Array = get_tree().get_meta("coop_pending", [])
	get_tree().remove_meta("coop_pending")
	for p in pend:
		if _pending_device_connected(int(p.device)):
			var existing: Array = members.filter(func(m): return int(m.device) == int(p.device))
			var member: Dictionary = existing[0] if not existing.is_empty() else join(int(p.device), int(p.slot))
			if member.is_empty(): continue
			if p.get("appearance") is Dictionary: member.appearance = PLAYER.story_look(p.appearance)
			if not is_instance_valid(member.rider) and main.me(): _spawn(member)
			if is_instance_valid(member.rider): member.rider.appearance = member.appearance

func _pending_device_connected(device: int) -> bool:
	return Input.get_connected_joypads().has(device) or DisplayServer.get_name() == "headless"

func _join_with_wardrobe(device: int, slot: int) -> Dictionary:
	var member := join(device, slot)
	if not member.is_empty():
		_wardrobe_queue.append(int(member.index))
		_open_next_wardrobe.call_deferred()
	return member

func edit_member_look(index: int):
	if not members.any(func(member):return member.index==index):return
	if index not in _wardrobe_queue:_wardrobe_queue.append(index)
	_open_next_wardrobe.call_deferred()

func pair_connected_controllers():
	var devices:=Input.get_connected_joypads()
	if devices.is_empty():
		main.msg="No controllers detected. Connect controllers in your system settings, then press Start here."
		return
	if host_device()<0:_claim_host(devices[0])
	for device in devices:
		if device!=host_device() and not members.any(func(member):return member.device==device):
			_join_with_wardrobe(device,0)
	_refresh_join()

func _open_next_wardrobe():
	if is_instance_valid(guest_wardrobe) or _wardrobe_queue.is_empty(): return
	var index: int = _wardrobe_queue.pop_front()
	var matches := members.filter(func(m): return int(m.index) == index)
	if matches.is_empty():
		_open_next_wardrobe.call_deferred()
		return
	var member: Dictionary = matches[0]
	if not is_instance_valid(_wardrobe_layer):
		_wardrobe_layer = CanvasLayer.new()
		_wardrobe_layer.name = "GuestWardrobes"
		_wardrobe_layer.layer = 30
		add_child(_wardrobe_layer)
	_wardrobe_was_paused = get_tree().paused
	var focused := get_viewport().gui_get_focus_owner()
	_wardrobe_focus = weakref(focused) if focused else null
	get_tree().paused = true
	_wardrobe_index = index
	guest_wardrobe = load("res://ui/wardrobe.gd").new(main.menus, member.appearance, {"guest_player": index, "pad_device": member.device, "foreign_pad": _wardrobe_foreign_input})
	guest_wardrobe.add_to_group("coop_wardrobe")
	guest_wardrobe.done.connect(func(look):
		_commit_member_look(member, look)
		_close_guest_wardrobe())
	guest_wardrobe.cancelled.connect(_close_guest_wardrobe)
	_wardrobe_layer.add_child(guest_wardrobe)

func _commit_member_look(member: Dictionary, look: Dictionary):
	if not members.has(member): return
	member.appearance = PLAYER.normalize(look)
	if is_instance_valid(member.rider): member.rider.appearance = member.appearance
	if int(member.slot) > 0 and not member.save.is_empty():
		member.save.appearance = member.appearance.duplicate(true)
		member.save.outfit = member.appearance.outfit
		member.dirty = true
		_save_member(member)
	var pending: Array = get_tree().get_meta("coop_pending", [])
	for entry in pending:
		if int(entry.device) == int(member.device): entry.appearance = member.appearance.duplicate(true)

func _close_guest_wardrobe():
	if is_instance_valid(guest_wardrobe):
		guest_wardrobe.remove_from_group("coop_wardrobe")
		guest_wardrobe.queue_free()
	guest_wardrobe = null
	_wardrobe_index = -1
	get_tree().paused = _wardrobe_was_paused
	var focused: Control = _wardrobe_focus.get_ref() if _wardrobe_focus else null
	if is_instance_valid(focused) and focused.is_inside_tree(): focused.grab_focus.call_deferred()
	_wardrobe_focus = null
	_open_next_wardrobe.call_deferred()

func _wardrobe_foreign_input(event: InputEvent):
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion): return
	_release_gameplay(event)
	if _reconnect_member(event): return
	if host_device() < 0 and event.device not in _pads() and _intentional_pad(event):
		_claim_host(event.device)
		return
	# Other controllers may explicitly join and wait their turn without editing this rider.
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		if event.device != host_device() and event.device not in _pads() and why_not() == "":
			_join_with_wardrobe(event.device, 0)

func _guest_look(index: int) -> Dictionary:
	var looks := [{}, {}, {"build": "female", "outfit": "cycling", "hair": "ponytail", "hair_colour": 2, "skin_tone": 2},
		{"build": "male", "outfit": "furman", "hair": "crop", "hair_colour": 0, "skin_tone": 4},
		{"build": "female", "outfit": "cycling", "hair": "bob", "hair_colour": 3, "skin_tone": 1},
		{"build": "male", "outfit": "cycling", "hair": "curly", "hair_colour": 1, "skin_tone": 3},
		{"build": "female", "outfit": "furman", "hair": "crop", "hair_colour": 0, "skin_tone": 0}]
	var a: Dictionary = PLAYER.normalize(looks[clampi(index, 0, looks.size()-1)])
	a.helmet_colour = clampi(index, 0, PLAYER.HELMET_COLOURS.size() - 1)
	return a

func _spawn(m: Dictionary):
	var host: Node = main.me()
	var p: CharacterBody3D = PLAYER.new()
	p.name = "Local%d" % m.index
	p.coop_index = m.index
	p.input_prefix = "p%d_" % m.index
	p.appearance = m.get("appearance", PLAYER.saved_look(m.save) if not m.save.is_empty() else _guest_look(m.index))
	p.appearance = PLAYER.story_look(p.appearance)
	p.free_play = main.free_play()
	p.position = _beside_spot(m.index, []) if host else Vector3.ZERO  # never inside player 1, even for one tick
	p.set_meta("coop_color", COLORS[m.index - 1])
	p.process_mode = Node.PROCESS_MODE_PAUSABLE  # this manager runs while paused (menus); its riders pause with the world
	add_child(p)
	p.add_to_group("coop_riders")
	main._apply_play(p)  # the host's vehicles and modes: friends ride what player 1 has
	if host:
		p.mode = host.mode if host.mode in p.allowed and host.mode != "plane" else "walk"
		p.rotation.y = host.rotation.y
	m.rider = p
	p.selector = preload("res://coop/ride_picker.gd").new(self, p)
	p.add_child(p.selector)
	if hands == null:
		hands = preload("res://coop/hands.gd").new(self)
		add_child(hands)
	m.tag = _tag(p, m.index)
	_tag_p1()
	_ensure_camera(m)
	_sync_t = 0.0  # the views' 3D scale follows the view count at once
	main.msg = "Player %d joined%s." % [m.index, "" if m.slot == 0 else " (game slot %d)" % m.slot]
	print("COOP joined player=%d device=%d slot=%d" % [m.index, m.device, m.slot])

func leave(index: int) -> bool:
	for m in members.duplicate():
		if m.index != index: continue
		_share()
		if not _save_member(m): return false
		_remove_member(m)
		break
	return true

func _remove_member(m: Dictionary):
	var index: int = m.index
	_wardrobe_queue.erase(index)
	if _wardrobe_index == index: _close_guest_wardrobe()
	if get_tree().has_meta("coop_pending"):
		var pending: Array = get_tree().get_meta("coop_pending", []).filter(func(entry): return int(entry.device) != int(m.device))
		if pending.is_empty(): get_tree().remove_meta("coop_pending")
		else: get_tree().set_meta("coop_pending", pending)
	_despawn_member(m)
	_drop_actions(index)
	members.erase(m)
	if main and main.me(): main.msg = "Player %d left. See you next ride!" % index
	print("COOP left player=%d" % index)
	_publish_pads()
	_sync_t = 0.0
	if members.is_empty():
		_end()
	_refresh_join()

func leave_all() -> bool:
	# Keep the whole party together until every slot is safe to unload.
	if not save_profiles(): return false
	_wardrobe_queue.clear()
	if is_instance_valid(guest_wardrobe): _close_guest_wardrobe()
	for m in members.duplicate(): _remove_member(m)
	if get_tree() and get_tree().has_meta("coop_pending"): get_tree().remove_meta("coop_pending")
	return true

func _despawn_member(member: Dictionary):
	if is_instance_valid(member.rider):
		member.rider.set_physics_process(false)
		if _interact and _interact.swim: _interact.swim.forget(member.rider)
		if hands: hands.forget(member.rider)
		member.rider.queue_free()
	if member.get("cam") and is_instance_valid(member.cam): member.cam.queue_free()
	if member.get("view") and is_instance_valid(member.view.box): member.view.box.queue_free()
	if _patches.has(int(member.index)):
		if is_instance_valid(_patches[member.index]): _patches[member.index].queue_free()
		_patches.erase(member.index)
	member.rider = null
	for key in ["cam", "view", "tag"]: member.erase(key)

func _end():
	# Keep P1 ownership when the last guest leaves.
	_release_pads()
	if hands: hands.rest()   # nobody is left to sit behind him, not even player 1
	_one.reset()
	_one.rest()
	_set_split(false)
	_split_fx(false)
	if is_instance_valid(_p1_tag): _p1_tag.queue_free()
	if is_instance_valid(_pill_layer): _pill_layer.queue_free()
	_p1_tag = null
	_pill_layer = null
	_was_solo_stage = false
	var p1: Node = main.me() if main else null
	if p1 and p1.cam: p1._cam_fresh = true

# --- the join panel (pause menu / title) --------------------------------------------------------------------------

func open_join(host: Control) -> Control:
	if host == null: return null
	close_join()
	var shade := Control.new()
	shade.name = "LocalCoopJoin"
	shade.add_to_group("coop_join_panel")  # ui/controller_ui.gd: a screen of its own, B closes it (meta on_back)
	shade.set_meta("on_back", close_join)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.process_mode = Node.PROCESS_MODE_ALWAYS
	var veil := ColorRect.new()
	veil.color = Color(INK, 0.66)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = minf(760,get_viewport().get_visible_rect().size.x-32)
	center.add_child(panel)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.name = "Column"
	col.add_theme_constant_override("separation", 10)
	col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	var fit:=func():scroll.custom_minimum_size.y=minf(col.get_combined_minimum_size().y,maxf(120,get_viewport().get_visible_rect().size.y-64))
	col.minimum_size_changed.connect(fit.call_deferred)
	shade.resized.connect(fit)
	host.add_child(shade)
	join_panel = shade
	_refresh_join()
	return shade

func close_join():
	for d in _choosers.keys(): _choosers.erase(d)
	_publish_pads()
	if is_instance_valid(join_panel):
		var host := join_panel.get_parent()
		join_panel.queue_free()
		join_panel = null
		var back: Control = host.find_child("AddPlayer", true, false) if host else null
		if back == null and host: back = host.find_child("Resume", true, false)
		if back == null and host: back = host.find_child("LocalCoop", true, false)
		if back and back.is_visible_in_tree(): back.grab_focus()
	join_panel = null

func _refresh_join():
	_refresh_toast()
	if not is_instance_valid(join_panel): return
	var col: VBoxContainer = join_panel.get_node("CenterContainer/PanelContainer/Column") if join_panel.has_node("CenterContainer/PanelContainer/Column") else null
	if col == null:
		col = join_panel.find_child("Column", true, false)
	if col == null: return
	var had_focus := join_panel.get_viewport().gui_get_focus_owner() if join_panel.is_inside_tree() else null
	var focus_name := String(had_focus.name) if had_focus and join_panel.is_ancestor_of(had_focus) else ""
	# b51 (Deck crash): this runs from a button's own pressed signal (Remove), so never free() the emitter mid-signal
	for c in col.get_children():
		col.remove_child(c)
		c.queue_free()
	var mn: Node = main.menus
	col.add_child(mn._label("Add a player", "Heading"))
	col.add_child(mn._rule(240))
	var why := why_not()
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if why != "" and _choosers.is_empty():
		body.text = why
	else:
		body.text = "On another controller, press Start to join (up to %d players). Player 1 keeps the keyboard and the first controller used, talks to people and starts missions. Everyone shares the Rabbit Bucks." % max_players()
	col.add_child(body)
	col.add_child(pad_row())
	var pair: Button=mn._button("Pair connected controllers as players",pair_connected_controllers)
	pair.name="PairConnectedControllers"
	pair.disabled=why!=""
	col.add_child(pair)
	var p1row := HBoxContainer.new()
	p1row.add_theme_constant_override("separation", 10)
	var sw1 := ColorRect.new()
	sw1.color = COLORS[0]
	sw1.custom_minimum_size = Vector2(14, 14)
	sw1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p1row.add_child(sw1)
	var l1 := Label.new()
	l1.text = "Player 1 · You"
	p1row.add_child(l1)
	col.add_child(p1row)
	for m in members:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var sw := ColorRect.new()
		sw.color = COLORS[m.index - 1]
		sw.custom_minimum_size = Vector2(14, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sw)
		var l := Label.new()
		l.text = "Player %d · %s" % [m.index, "Guest" if m.slot == 0 else "Game slot %d" % m.slot]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var idx: int = m.index
		var wardrobe: Button=mn._button("Wardrobe",func():edit_member_look(idx))
		wardrobe.name="Wardrobe%d" % idx
		row.add_child(wardrobe)
		var b: Button = mn._button("Remove", func(): leave.call_deferred(idx))  # deferred: leave() rebuilds this panel
		b.name = "Remove%d" % idx
		row.add_child(b)
		col.add_child(row)
	for d in _choosers:
		var ch: Dictionary = _choosers[d]
		var box := VBoxContainer.new()
		box.name = "Chooser%d" % d
		var head := Label.new()
		var pad_name := Input.get_joy_name(d)
		head.text = "Player %d%s · D-pad to choose, A to start, B to cancel" % [ch.index, (" (" + pad_name + ")") if pad_name != "" else ""]
		head.add_theme_color_override("font_color", COLORS[ch.index - 1])
		box.add_child(head)
		for i in ch.choices.size():
			var opt := Label.new()
			opt.text = ("▸ " if i == ch.sel else "    ") + ch.choices[i].text
			if i == ch.sel: opt.add_theme_color_override("font_color", COLORS[ch.index - 1])
			box.add_child(opt)
		col.add_child(box)
	var taken := members.map(func(x): return x.index)
	for d in _choosers: taken.append(_choosers[d].index)
	var shown_open:=false
	for i in range(2, max_players() + 1):
		if i in taken: continue
		if shown_open:continue
		shown_open=true
		var open := HBoxContainer.new()
		open.name = "Open%d" % i
		open.add_theme_constant_override("separation", 10)
		var swo := ColorRect.new()
		swo.color = Color(COLORS[i - 1], 0.35)
		swo.custom_minimum_size = Vector2(14, 14)
		swo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		open.add_child(swo)
		var lo := Label.new()
		lo.text = "%d open seats · press Start on another controller" % (max_players()-taken.size()-1)
		lo.add_theme_color_override("font_color", Color(TEXT, 0.6))
		open.add_child(lo)
		col.add_child(open)
	var cam := CheckButton.new()
	cam.name = "SharedCamera"
	cam.text = "Shared camera (one view for everyone)"
	cam.button_pressed = shared
	cam.toggled.connect(set_shared)
	col.add_child(cam)
	var done: Button = mn._button("Done", close_join)
	done.name = "Done"
	done.alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(done)
	var again: Control = col.find_child(focus_name, true, false) if focus_name != "" else null
	if again is Control and again.focus_mode != Control.FOCUS_NONE: again.grab_focus()
	else: done.grab_focus()

func _next_chooser_index() -> int:
	var used := members.map(func(m): return m.index)
	for d in _choosers: used.append(_choosers[d].index)
	for i in range(2, max_players() + 1):
		if i not in used: return i
	return -1

func _setup_join_allowed(screen: Node) -> bool:
	if screen == null or main == null or main.menus == null: return false
	if screen == main.menus.title_ui or screen == main.menus.pause_ui: return true
	if screen.name == "FriendsPage": return true
	if screen.name == "ModeChoice": return str(screen.get_meta("screen", "")) != "join_friend"
	return screen.name == "Wardrobe" and bool(screen.get("new_game")) and int(screen.get("guest_player")) == 0

func _swallow_solo_stage(event: InputEvent) -> bool:
	if not _solo_stage() or get_tree().paused or is_instance_valid(join_panel) or is_instance_valid(guest_wardrobe):
		return false
	if host_device() < 0 or event.device < 0 or event.device == host_device():
		return false
	_release_gameplay(event)
	if event is InputEventJoypadButton and main.get("lifestyle"):
		var track = main.lifestyle.get("panel")
		if is_instance_valid(track) and track.has_method("friend_input"): track.friend_input(event)
	if event.is_action_pressed("ui_cancel"):
		Engine.set_meta("coop_swallowed_cancel_frame", Engine.get_process_frames())
	for action in ["ui_accept", "ui_cancel", "ui_up", "ui_down", "ui_left", "ui_right"]:
		if event.is_action(action): Input.action_release(action)
	return true

# Shared menu Back and private editors must give an unpaired pad's Start to
# co-op first, regardless of scene-tree input order. Chooser input also stays
# with its owner when ControllerUI runs before this node.
func handle_join_input(event: InputEvent) -> bool:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion): return false
	if _choosers.has(event.device):
		_input(event)
		return true
	if _reconnect_member(event): return true
	if _swallow_solo_stage(event): return true
	if not event is InputEventJoypadButton or not event.pressed or event.button_index != JOY_BUTTON_START: return false
	if event.device < 0 or event.device == host_device(): return false
	if members.any(func(member): return int(member.device) == event.device and not member.get("disconnected", false)): return false
	if host_device() < 0 and active():
		# A replacement takes the empty host seat even when a private
		# editor sees Start first. Consume this press before it can edit.
		_input(event)
		return true
	if is_instance_valid(guest_wardrobe):
		_wardrobe_foreign_input(event)
		return true
	var screen: Node = get_node("/root/ControllerUI").screen()
	if screen != null and not (_setup_join_allowed(screen) or screen == join_panel):
		_release_gameplay(event)
		return true
	_input(event)
	return true

func _reconnect_member(event: InputEvent) -> bool:
	if not event is InputEventJoypadButton or not event.pressed or event.button_index != JOY_BUTTON_START:
		return false
	var device: int = event.device
	if device < 0 or device == host_device() or _choosers.has(device) or members.any(func(member): return int(member.device) == device and not member.get("disconnected", false)):
		return false
	# Matching an old device ID is unambiguous, even when several pads went
	# away together. An unfamiliar pad first restores missing P1; otherwise it
	# replaces the oldest waiting guest without changing that rider's seat/look.
	var waiting: Array = members.filter(func(member): return member.get("disconnected", false) and int(member.device) == device)
	if waiting.is_empty():
		if host_device() < 0: return false
		waiting = members.filter(func(member): return member.get("disconnected", false))
	if waiting.is_empty(): return false
	var member: Dictionary = waiting[0]
	var previous_device: int = member.device
	member.device = device
	member.disconnected = false
	_make_actions(member.index, device)
	# A title/loading join is restored later by device, so the queued crew
	# must follow the replacement rather than resurrecting an old controller.
	for entry: Dictionary in get_tree().get_meta("coop_pending", []):
		if int(entry.device) == previous_device: entry.device = device
	if _wardrobe_index == int(member.index) and is_instance_valid(guest_wardrobe):
		guest_wardrobe.pad_device = device
	member.note = "Controller reconnected · Back to the adventure"
	member.note_t = 3.0
	_publish_pads()
	_release_gameplay(event)
	_refresh_join()
	get_viewport().set_input_as_handled()
	return true

func alone() -> bool:   # nobody has joined and nobody is choosing a rider
	return members.is_empty() and _choosers.is_empty()

func _input(e: InputEvent):
	if not (e is InputEventJoypadButton or e is InputEventJoypadMotion): return
	var dev: int = e.device
	if e is InputEventJoypadMotion and dev == host_device() and alone() and get_node(^"/root/ControllerUI").no_menu(): return
	if _reconnect_member(e): return
	if _swallow_solo_stage(e):
		get_viewport().set_input_as_handled()
		return
	if host_device() < 0 and dev not in _pads() and _intentional_pad(e):
		_claim_host(dev)
		if get_node("/root/ControllerUI").blocks_gameplay(): _release_gameplay(e)
		else:
			# Input already processed this event against the previous map; apply its newly owned action once.
			for action in InputMap.get_actions():
				if not String(action).begins_with("ui_") and not _local_action(String(action)) and e.is_action_pressed(action):
					Input.action_press(action, e.get_action_strength(action))
		if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START:
			get_viewport().set_input_as_handled()
		return  # the first controller belongs to P1, including a touchscreen-started game
	var screen: Node = get_node("/root/ControllerUI").screen_for(e)
	var menu_open := screen != null
	var setup_join_allowed := _setup_join_allowed(screen)
	if menu_open and screen.name not in ["ConcertTrack", "ParadeTrack"]: _release_gameplay(e)
	# A guest can finish editing while another controller joins the queue.
	# Let the wardrobe and ControllerUI handle Start in either input order.
	if is_instance_valid(guest_wardrobe): return
	if dev in members.map(func(m): return m.device):
		if is_instance_valid(join_panel) and e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_BACK:
			for m in members:
				if m.device == dev:
					leave(m.index)
					break
			get_viewport().set_input_as_handled()
			return
		if menu_open:
			return  # shared UI gets the event; its gameplay aliases stay released
		if _split and e is InputEventJoypadButton and e.pressed:
			for m in members:
				if m.device == dev and e.is_action_pressed("p%d_quest_log" % m.index):
					m.peek_t = 6.0
					_pill_t = 0.0
		if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START and main and main.menus and not _solo_stage():
			_release_gameplay(e)
			main.menus.toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if dev == host_device(): return
	if _choosers.has(dev):
		_release_gameplay(e)
		var ch: Dictionary = _choosers[dev]
		var step := 0
		if e is InputEventJoypadButton and e.pressed:
			match e.button_index:
				JOY_BUTTON_DPAD_UP: step = -1
				JOY_BUTTON_DPAD_DOWN: step = 1
				JOY_BUTTON_A, JOY_BUTTON_START:
					_choosers.erase(dev)
					_join_with_wardrobe(dev, int(ch.choices[ch.sel].slot))
					_refresh_toast()
				JOY_BUTTON_B:
					_choosers.erase(dev)
					_publish_pads()
					_refresh_join()
		elif e is InputEventJoypadMotion and e.axis == JOY_AXIS_LEFT_Y:
			if absf(e.axis_value) < 0.3: _joy_axis_armed[dev] = true
			elif absf(e.axis_value) > 0.6 and _joy_axis_armed.get(dev, true):
				_joy_axis_armed[dev] = false
				step = 1 if e.axis_value > 0 else -1
		if step != 0 and _choosers.has(dev):
			ch.sel = clampi(ch.sel + step, 0, ch.choices.size() - 1)
			ch.t = Time.get_ticks_msec()
			_refresh_join()
		get_viewport().set_input_as_handled()
		return
	# Start is an explicit opt-in; A remains ordinary menu acceptance and gameplay.
	if menu_open and not is_instance_valid(join_panel) and not setup_join_allowed:
		_release_gameplay(e)
		return
	if not is_instance_valid(join_panel) and not setup_join_allowed and not _drop_in_ok(): return
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START and why_not() != "" and not is_instance_valid(join_panel):
		if Time.get_ticks_msec() - _why_t > 4000:
			_why_t = Time.get_ticks_msec()
			main.msg = "Local players are off while playing online." if online() else why_not()
		return
	if e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START and why_not() == "":
		var index := _next_chooser_index()
		if index < 0 or members.size() + _choosers.size() + 1 >= max_players(): return
		_release_gameplay(e)
		if setup_join_allowed and not is_instance_valid(join_panel): open_join(screen as Control)
		_choosers[dev] = {"index": index, "sel": 0, "choices": _slot_choices(), "btn": e.button_index, "t": Time.get_ticks_msec()}
		_publish_pads()
		_refresh_join()
		get_viewport().set_input_as_handled()

const PAD_GLYPH = preload("res://coop/pad_glyph.gd")
# The local seats as controller glyphs: P1-P12 in their colors, filled = playing, pulsing outline = press Start to join.
func pad_row() -> GridContainer:
	var row := GridContainer.new()
	row.columns = 3 if is_inside_tree() and get_viewport().get_visible_rect().size.x<480 else 6
	row.name = "Seats"
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	var picking := {}
	for d in _choosers: picking[int(_choosers[d].index)] = true
	for i in range(1, max_players() + 1):
		var taken := i == 1 or members.any(func(m): return m.index == i)
		var text := "P%d" % i if taken else ("Choosing" if picking.has(i) else "Press Start")
		var g := PAD_GLYPH.new(COLORS[i - 1], taken, text)
		g.name = "Seat%d" % i
		row.add_child(g)
	return row

func _drop_in_ok() -> bool:
	if main == null or not main.world_ready or main.begin_pending or main.me() == null: return false
	if main.menus and main.menus.title_ui != null: return false
	return not get_tree().paused

# The drop-in picker: a small panel at the top of the screen, one block per controller that pressed Start during play.
func _refresh_toast():
	var picking := not _choosers.is_empty() and not is_instance_valid(join_panel)
	if not picking and _save_warning.is_empty():
		if is_instance_valid(_toast_layer): _toast_layer.visible = false
		return
	if not is_instance_valid(_toast_layer):
		_toast_layer = CanvasLayer.new()
		_toast_layer.name = "DropIn"
		_toast_layer.layer = 12
		add_child(_toast_layer)
		var top := CenterContainer.new()
		top.set_anchors_preset(Control.PRESET_TOP_WIDE)
		top.offset_top = 24
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_toast_layer.add_child(top)
		_toast = PanelContainer.new()
		_toast.name = "Toast"
		_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(INK, 0.86)
		sb.set_corner_radius_all(12)
		sb.set_content_margin_all(14)
		sb.border_width_bottom = 3
		sb.border_color = Color("#E8C547")
		_toast.add_theme_stylebox_override("panel", sb)
		top.add_child(_toast)
		var v := VBoxContainer.new()
		v.name = "Lines"
		v.add_theme_constant_override("separation", 4)
		_toast.add_child(v)
	_toast_layer.visible = true
	var lines: VBoxContainer = _toast.get_node("Lines")
	for c in lines.get_children():
		lines.remove_child(c)
		c.queue_free()
	# The normal HUD is hidden on the title and in the Friends menu.
	if not _save_warning.is_empty():
		var warning := Label.new()
		warning.text = _save_warning
		warning.custom_minimum_size.x = minf(360.0, get_viewport().get_visible_rect().size.x - 56.0)
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warning.add_theme_color_override("font_color", TEXT)
		lines.add_child(warning)
	if not picking: return
	lines.add_child(pad_row())
	for d in _choosers:
		var ch: Dictionary = _choosers[d]
		var head := Label.new()
		head.name = "Head%d" % d
		head.text = "Controller %d: press A to join as Player %d" % [d + 1, ch.index]
		head.add_theme_font_size_override("font_size", 20)
		head.add_theme_color_override("font_color", COLORS[ch.index - 1])
		lines.add_child(head)
		for i in ch.choices.size():
			var opt := Label.new()
			opt.text = ("▸ " if i == ch.sel else "    ") + ch.choices[i].text
			opt.add_theme_font_size_override("font_size", 18)
			opt.add_theme_color_override("font_color", COLORS[ch.index - 1] if i == ch.sel else TEXT)
			lines.add_child(opt)
		var hint := Label.new()
		hint.text = "D-pad to choose · B to cancel"
		hint.add_theme_font_size_override("font_size", 16)
		hint.add_theme_color_override("font_color", Color(TEXT, 0.7))
		lines.add_child(hint)

func toast_text() -> String:  # checks
	if not (is_instance_valid(_toast_layer) and _toast_layer.visible): return ""
	return "\n".join(_toast.get_node("Lines").get_children().filter(func(c): return not c.is_queued_for_deletion() and c is Label).map(func(c): return c.text))

func _tick_drop_in():
	if _choosers.is_empty() or is_instance_valid(join_panel): return
	var gone := false
	for d in _choosers.keys():
		if Time.get_ticks_msec() - int(_choosers[d].t) > DROP_IDLE * 1000.0 or not _drop_in_ok():
			_choosers.erase(d)
			gone = true
	if gone:
		_publish_pads()
		_refresh_toast()

# --- per-frame ----------------------------------------------------------------------------------------------------

func _batting_active() -> bool:
	var wm = main.get("world_missions") if main else null
	var bg = wm.get("batting_game") if wm else null
	return is_instance_valid(bg) and not bool(bg.get("disposed"))

func _photo_active() -> bool:
	if main and main.content and main.content.get("photo_cam") != null: return true
	var ix := get_node_or_null("/root/Interact")
	return ix != null and ix.get("explore") != null and ix.explore.photo != null and ix.explore.photo.active

func _solo_stage() -> bool:
	if main == null or not main.world_ready or main.begin_pending or main.me() == null: return false
	if _photo_active(): return true
	if _batting_active(): return true
	var root_cam := main.get_viewport().get_camera_3d()
	# The cottage camera belongs to everyone. A photo or decorating camera
	# in the same room still owns its input exclusively.
	var house = main.me().get("house_view")
	if is_instance_valid(house) and root_cam == house.cam: return false
	var p1_cam = main.me().get("cam")
	var own_view = main.me().get_meta("own_view") if main.me().has_meta("own_view") else null
	return is_instance_valid(root_cam) and is_instance_valid(p1_cam) and root_cam != p1_cam and not is_same(root_cam, own_view)   # (own_view is only "true" until the fishing camera stands)

func _want_full() -> bool:
	if main == null or not main.world_ready or main.begin_pending or main.me() == null: return true
	if main.freecam: return true
	if get_tree().paused or get_tree().root.has_meta("srs_capture"): return true
	if main.cutscenes and main.cutscenes.active(): return true
	if get_node("/root/ControllerUI").blocks_gameplay(): return true
	if main.map and main.map.visible: return true
	if main.lifestyle and main.lifestyle.inside: return true
	if _solo_stage(): return true
	return false

func _process(dt: float):
	_sync_t -= dt
	var sync := _sync_t <= 0.0
	if sync:
		_sync_t = 1.0
		_narrow_p1()
	_tick_drop_in()
	if is_instance_valid(_layer) and _layer.visible != _split: _layer.visible = _split
	if members.is_empty() or main == null: return
	if online():
		if (_save_warning.is_empty() or sync) and leave_all():
			main.msg = "Local co-op ended: online play has one rider per device."
		return
	for m in members:
		if not is_instance_valid(m.rider) and main.world_ready and main.me() != null and not main.begin_pending: _spawn(m)
	var want_split := not effective_shared() and not _want_full() and not riders().is_empty()
	_set_split(want_split)
	_split_fx(not effective_shared() and not riders().is_empty())
	if _split:
		_layout()
		if main.get("arrow"): main.arrow.hide() # the delivery now has a pointer in each pane
	_mirror_p1()
	var photo := _photo_active()
	var batting := _batting_active()
	for m in members:
		var r: Node3D = m.rider
		if not is_instance_valid(r): continue
		if photo:
			if not r.has_meta("coop_photo_parked"):
				r.set_meta("coop_photo_parked", r.parked)
				r.parked = true
			r.set_physics_process(false)
		elif r.has_meta("coop_photo_parked"):
			r.parked = bool(r.get_meta("coop_photo_parked")) and r.parked
			r.remove_meta("coop_photo_parked")
			r.set_physics_process(not main.travel_pending and not batting and not m.get("disconnected", false))
	var hide_tags := _solo_stage()
	if hide_tags != _was_solo_stage:
		_was_solo_stage = hide_tags
		_pill_t = 0.0
	for tag in [_p1_tag] + members.map(func(m): return m.get("tag")):
		if not is_instance_valid(tag): continue
		if hide_tags:
			if tag.visible:
				tag.visible = false
				tag.set_meta("stage_hid", true)
		elif tag.has_meta("stage_hid"):
			tag.visible = true
			tag.remove_meta("stage_hid")
	for m in members:
		m.note_t = maxf(0.0, float(m.get("note_t", 0.0)) - dt)
		m.peek_t = maxf(0.0, float(m.get("peek_t", 0.0)) - dt)
	_pill_t -= dt
	if _pill_t <= 0.0: _tick_pills()
	if sync:
		_sync_views()
		_share()
		_keep_vehicle_detail()
		if not effective_shared(): _split_fx_recheck()
	_save_t += dt
	if _save_t > SAVE_EVERY:
		_save_t = 0.0
		save_profiles()

func _physics_process(dt: float):
	if members.is_empty() or main == null: return
	var batting := _batting_active()
	var photo := _photo_active()
	for m in members:
		var r: Node3D = m.rider
		if not is_instance_valid(r): continue
		if batting:
			if r.visible:
				r.visible = false
				r.set_meta("coop_batting_hid", true)
		elif r.has_meta("coop_batting_hid"):
			r.visible = true
			r.remove_meta("coop_batting_hid")
	var p1: Node3D = main.me()
	if p1 == null: return
	var at := p1.global_position
	var jumped := _p1_last.is_finite() and at.distance_to(_p1_last) > TELEPORT_M
	_p1_last = at
	var paused_world: bool = get_node("/root/ControllerUI").blocks_gameplay() or (main.cutscenes != null and main.cutscenes.active())
	if hands: hands.tick(dt, not paused_world and not main.travel_pending)
	for m in members:
		var r: Node3D = m.rider
		if not is_instance_valid(r): continue
		r.set_physics_process(not main.travel_pending and not batting and not photo and not m.get("disconnected",false))
		if batting or photo: continue
		if r.indoors and p1.indoors: continue  # Home places guests on open floor within the walls.
		if jumped:
			# A guest may already be at the destination, e.g. carrying a delivery
			# to a door. Keep their spot unless the group would overlap.
			var delta := r.global_position - at
			if not delta.is_finite() or delta.length_squared() > 16.0 * 16.0 or absf(delta.y) > 2.5 \
					or _taken_by_rider(r.global_position, [r.get_rid()]):
				_place_beside(r, m.index)
				continue
		var d := Vector2(r.global_position.x - at.x, r.global_position.z - at.z).length()
		var xz := Vector2(r.global_position.x, r.global_position.z)
		if not FOCUS.contains(xz):
			var back := FOCUS.nearest(xz, 12.0)
			r.global_position = main.ground(back) + Vector3.UP * 0.1
			r.velocity = Vector3.ZERO
			m.note = "Back toward town"
			m.note_t = 3.0
		_ground_patch(m, r, d)
		if not paused_world and _interact and _interact.swim: _interact.swim.tick_friend(r, dt)   # friends swim as well
		var g: Vector3 = main.ground(xz, false, false, r.global_position.y)
		if g.is_finite() and r.global_position.y < g.y - 6.0 and not r.parked and not r.indoors:
			# A missing terrain collider can leave a rider standing on lower
			# geometry. Recover even when their falling velocity is already zero.
			r.global_position = main.ground(xz,false,true,r.global_position.y) + Vector3.UP * 0.2
			r.velocity = Vector3.ZERO
			r.speed = 0.0
			r._cam_fresh = true
			r.reset_physics_interpolation()
			m.note = "Back above ground"
			m.note_t = 3.0
	var full := _want_full()
	if shared and not full and _one.look(p1, members, dt):
		for m in members: _ensure_camera(m)
	if effective_shared() and not full: _frame_shared(p1, dt)
	else: _one.rest()

# The part of the screen in which this rider is seen; everything while they share one picture.
func room_of(r: Node3D) -> Rect2:
	var all := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	if not _split: return all
	if r == main.me(): return p1_view().get("rect", all)
	for m in members:
		if m.rider == r and m.get("view") and is_instance_valid(m.view.box): return Rect2(m.view.box.position, m.view.box.size)
	return all

# Where the friends' lines begin at the lower left of a shared picture.
func lines_top() -> float:
	return _pills.position.y if is_instance_valid(_pills) else main.get_viewport().get_visible_rect().size.y - 40.0

# One short line for one of the friends, where his pill is.
func say_to(r: Node3D, words: String, secs := 2.6):
	for m in members:
		if m.rider != r: continue
		m.note = words
		m.note_t = secs

func place_beside(r: Node3D):
	_place_beside(r, r.coop_index)

# Where somebody stands who gets out of a trishaw's seat: beside it, on the side where there is room.
func step_down(r: Node3D, from: Node3D) -> Vector3:
	var wide := from.global_basis.x
	var long := from.global_basis.z
	for way: Vector3 in [wide * 1.5, -wide * 1.5, wide * 1.4 - long * 1.2, -wide * 1.4 - long * 1.2, long * 2.4, -long * 2.6]:
		var at := from.global_position + way
		var g: Vector3 = main.ground(Vector2(at.x, at.z), false, false, from.global_position.y)
		at.y = g.y + .1 if g.is_finite() and absf(g.y - from.global_position.y) < 1.2 else from.global_position.y + .1
		if _clear_at(at, [r.get_rid(), from.get_rid()], r.collision_mask): return at
	return from.global_position + wide * 1.5 + Vector3.UP * .1

func _place_beside(r: Node3D, index: int):
	var p1: Node3D = main.me()
	if p1 == null: return
	r.global_position = _beside_spot(index, [r.get_rid()])
	r.rotation.y = p1.rotation.y
	r.velocity = Vector3.ZERO
	r.speed = 0.0
	r._cam_fresh = true
	r.reset_physics_interpolation()

func regroup_local_players():
	if main==null or main.me()==null:return
	for member in members:
		if not is_instance_valid(member.rider):_spawn(member)
		var rider: Node3D=member.rider
		if rider.parked:continue
		_place_beside(rider,int(member.index))
		rider.visible=true
		_ensure_camera(member)
		member.note="Back with the group";member.note_t=3.0
	_one.reset()

# A clear spot beside player 1 for rider `index` (spawn, fast travel, the shared camera's hop back). A rider must never
# appear inside another body even for one tick: player 1 would stand on it and ride along when it moves (platform carry).
func _beside_spot(index: int, exclude: Array) -> Vector3:
	var p1: Node3D = main.me()
	var right := p1.global_basis.x
	var back := p1.global_basis.z
	var side := 1.0 if index % 2 == 0 else -1.0
	var tries: Array = [right * side * 1.8, -right * side * 1.8, back * 1.8, back * 1.8 + right * side * 1.8, -back * 1.8]
	for k in range(1, 5):
		for a in 8: tries.append(Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 8.0) * (1.5 + k * 1.5))
	for off: Vector3 in tries:
		var xz := Vector2(p1.global_position.x + off.x, p1.global_position.z + off.z)
		if not FOCUS.contains(xz): continue
		var g: Vector3 = main.ground(xz, false, true, p1.global_position.y)
		if not g.is_finite() or absf(g.y - p1.global_position.y) > 2.5: continue
		var cand := g + Vector3.UP * 0.05
		if not _taken_by_rider(cand, exclude) and _clear_at(cand, exclude, 1):
			return cand
	print("COOP no clear spot beside player 1: behind")
	var row := float(maxi(index - 2, 0))
	return p1.global_position + back * (1.6 + 0.45 * row) + right * side * (0.65 * fposmod(row, 2.0)) + Vector3.UP * 0.3

func _taken_by_rider(pos: Vector3, exclude: Array) -> bool:
	var p1: Node3D = main.me()
	var all: Array = [p1] if is_instance_valid(p1) else []
	for m in members:
		if is_instance_valid(m.rider): all.append(m.rider)
	for other: Node3D in all:
		if other.get_rid() in exclude: continue
		var d := other.global_position - pos
		if Vector2(d.x, d.z).length() < 1.15 and absf(d.y) < 2.2: return true
	return false

func _clear_at(pos: Vector3, exclude: Array, mask: int) -> bool:  # a rider's capsule fits here (no wall, prop or rider)
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.5
	q.shape = cap
	q.transform = Transform3D(Basis(), pos + Vector3.UP * 1.1)  # from knee height up: a curb or the slope underfoot never counts
	q.collision_mask = mask
	q.exclude = exclude
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _frame_shared(p1: Node3D, dt: float):
	if p1.get("cam") == null: return
	p1.cam.global_transform = _one.pose(main.get_node_or_null("World"), p1, members, dt)

# The passenger of a trishaw looks about in the picture for everybody (coop/seat.gd).
func look_along(stick: Vector2, dt: float):
	_one.gaze(stick, dt)

# --- split views ----------------------------------------------------------------------------------------------

func _new_view(index: int) -> Dictionary:
	# HUD and gameplay projection use canvas coordinates. Only the image's
	# inner container cancels UI stretch to allocate physical display pixels.
	var box := Control.new()
	box.name = "View%d" % index
	box.clip_contents = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var image := SubViewportContainer.new()
	image.name = "Picture"
	image.stretch = true
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(image)
	var vp := SubViewport.new()
	vp.name = "Viewport"
	vp.world_3d = main.get_viewport().find_world_3d()
	vp.audio_listener_enable_3d = false  # sound stays with player 1's camera (the root viewport)
	vp.gui_disable_input = true
	vp.handle_input_locally = false
	# Hidden split cameras must not render behind the title, loading screen,
	# pause menu or a shared camera. _set_split enables only visible views.
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _split else SubViewport.UPDATE_DISABLED
	image.add_child(vp)
	_views.add_child(box)
	var pill := PANE_HUD.new()
	pill.install(box, main, index)
	return {"box": box, "vp": vp, "pill": pill}

func _ensure_layer():
	if is_instance_valid(_layer): return
	_layer = CanvasLayer.new()
	_layer.name = "SplitViews"
	_layer.layer = -1  # under the HUD (2), main's ui (1) and every menu
	_layer.visible = _split  # loading/shared mode can create views before the first split transition
	add_child(_layer)
	_views = Control.new()
	_views.name = "Views"
	_views.set_anchors_preset(Control.PRESET_FULL_RECT)
	_views.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_views)
	var bg := ColorRect.new()
	bg.color = INK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_views.add_child(bg)

func _ensure_camera(m: Dictionary):
	var r: Node = m.rider
	if not is_instance_valid(r): return
	if effective_shared():
		r.cam = null   # their own picture stays ready for when they part
		return
	_ensure_layer()
	if not (m.get("view") and is_instance_valid(m.view.box)):
		m.view = _new_view(m.index)
		m.view.box.visible = _split
	if not (m.get("cam") and is_instance_valid(m.cam)):
		var cam := Camera3D.new()
		cam.name = "Camera%d" % m.index
		cam.far = 3000
		cam.fov = PLAYER.CAM_FOV
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
		m.view.vp.add_child(cam)
		cam.global_transform = r.cam_xf if r.cam_xf.origin != Vector3.ZERO else Transform3D(Basis(), r.global_position + Vector3(0, 2.2, 6))
		cam.make_current()
		m.cam = cam
		r._cam_fresh = true
	if r.cam != m.cam:
		if _one.apart:   # it opens in the direction of the picture they shared: the stick goes on meaning what it meant
			r.cam_yaw = wrapf(main.me()._cam_heading - r.rotation.y, -PI, PI)
			r._cam_heading = main.me()._cam_heading
			r._cam_fresh = false
		r.cam = m.cam

func _set_split(on: bool):
	if on and not is_instance_valid(_layer): _ensure_layer()
	if on and _p1.is_empty():
		_p1 = _new_view(1)
		var cam := Camera3D.new()
		cam.name = "Player1Mirror"
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # it copies the interpolated pose itself
		_p1.vp.add_child(cam)
		cam.make_current()
		_p1.cam = cam
		_sync_views()
	var root_vp := main.get_viewport()
	if on != _split:
		_split = on
		_pill_t = 0.0
		if is_instance_valid(_layer): _layer.visible = on
		if not _p1.is_empty():
			_p1.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
		for m in members:
			if m.get("view") and is_instance_valid(m.view.box):
				m.view.box.visible = on
				m.view.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
		if not on:
			_hud_area(Rect2())
	if on:  # 2D composition only; the visible viewports own 3D.
		if not root_vp.disable_3d:
			root_vp.disable_3d = true
			_root3d_off = true
	elif _root3d_off:
		# Loading owns its own cover and switches the picture on again by itself.
		# Fast travel never does: it only lays a sheet over the picture, which must be there when the sheet is lifted.
		root_vp.disable_3d = bool(main.begin_pending)
		_root3d_off = false

func _rects(n: int, s: Vector2) -> Array:
	var gap := 3.0
	var h := (s.x - gap) * 0.5
	if stacked_pref() and n in [2, 3]:  # b51: top / bottom
		var v := (s.y - gap) * 0.5
		if n == 2: return [Rect2(0, 0, s.x, v), Rect2(0, v + gap, s.x, v)]
		return [Rect2(0, 0, s.x, v), Rect2(0, v + gap, h, v), Rect2(h + gap, v + gap, h, v)]
	match n:
		2: return [Rect2(0, 0, h, s.y), Rect2(h + gap, 0, h, s.y)]
		3:
			var v := (s.y - gap) * 0.5
			return [Rect2(0, 0, h, s.y), Rect2(h + gap, 0, h, v), Rect2(h + gap, v + gap, h, v)]
		4:
			var v := (s.y - gap) * 0.5
			return [Rect2(0, 0, h, v), Rect2(h + gap, 0, h, v), Rect2(0, v + gap, h, v), Rect2(h + gap, v + gap, h, v)]
	if n >= 5 and n <= max_players():
		var cols := (3 if n <= 6 else 4) if s.x >= s.y else (2 if n <= 6 else 3)
		var rows := ceili(float(n)/cols)
		var cell := Vector2((s.x-gap*(cols-1))/cols,(s.y-gap*(rows-1))/rows)
		var out := []
		for i in n: out.append(Rect2(Vector2(i%cols,i/cols)*(cell+Vector2.ONE*gap),cell))
		return out
	return [Rect2(Vector2.ZERO, s)]

func _layout():
	var s: Vector2 = main.get_viewport().get_visible_rect().size
	var live := members.filter(func(m): return m.get("view") and is_instance_valid(m.view.box))
	live.sort_custom(func(a, b): return a.index < b.index)
	var rects := _rects(live.size() + 1, s)
	_place_box(_p1.box, rects[0])
	_hud_area(rects[0])
	for i in live.size():
		_place_box(live[i].view.box, rects[i + 1])

func _place_box(box: Control, r: Rect2):
	if box.position != r.position: box.position=r.position
	if box.size != r.size:
		box.size = r.size
		_pill_t = 0.0
	preload("res://ui/viewport_pixels.gd").fit(box.get_node("Picture"),Rect2(Vector2.ZERO,r.size))

func _hud_area(r: Rect2):
	var hud: Node = main.get_node_or_null("HUD") if main else null
	if hud and hud.has_method("set_area"): hud.set_area(r)

# Player 1's split view: a mirror of the real (root-viewport) camera, so every system that asks the root viewport for
# its camera still sees player 1's.
func _mirror_p1():
	if not _split or _p1.is_empty(): return
	var p1: Node = main.me()
	if not is_instance_valid(p1): return
	var src: Camera3D = p1.cam
	if p1.has_meta("own_view") and is_instance_valid(p1.get_meta("own_view")): src = p1.get_meta("own_view")   # while she fishes (interact/fishing/shot.gd)
	if src == null: src = main.get_viewport().get_camera_3d()
	if src == null: return
	var cam: Camera3D = _p1.cam
	cam.global_transform = src.get_global_transform_interpolated() if get_tree().physics_interpolation else src.global_transform
	cam.fov = src.fov
	cam.near = src.near
	cam.far = src.far
	# The pane already labels its owner. Keep the other riders' name tags
	# while hiding the owner's tag in both camera modes.
	cam.cull_mask = src.cull_mask & ~FIRST_PERSON.head_layer(p1)
	cam.attributes = src.attributes
	cam.environment = src.environment
	for m in members:
		if m.get("cam") and is_instance_valid(m.cam):
			m.cam.cull_mask = FIRST_PERSON.camera_mask(m.rider,src.cull_mask) & ~FIRST_PERSON.head_layer(m.rider)
			m.cam.attributes = src.attributes

func _sync_views():
	var root: Viewport = main.get_viewport()
	var vps := []
	if not _p1.is_empty(): vps.append(_p1.vp)
	for m in members:
		if m.get("view") and is_instance_valid(m.view.vp): vps.append(m.view.vp)
	for vp: SubViewport in vps:
		vp.msaa_3d = root.msaa_3d
		vp.screen_space_aa = root.screen_space_aa
		vp.use_taa = root.use_taa
		vp.use_debanding = root.use_debanding
		vp.scaling_3d_mode = root.scaling_3d_mode
		vp.scaling_3d_scale = root.scaling_3d_scale
		vp.fsr_sharpness = root.fsr_sharpness
		vp.mesh_lod_threshold = root.mesh_lod_threshold * SPLIT_LOD
		vp.positional_shadow_atlas_size = root.positional_shadow_atlas_size
		vp.texture_mipmap_bias = root.texture_mipmap_bias
		vp.anisotropic_filtering_level = root.anisotropic_filtering_level
		vp.use_occlusion_culling = root.use_occlusion_culling

# The split preset: the screen-space effects that cost per view go while the screen is split; restored after.
func _split_fx(on: bool):
	var e: Node = main.env if main else null
	if e == null or e.get("world_env") == null: return
	if on == not _fx.is_empty(): return
	var env: Environment = e.world_env.environment
	if on:
		_fx = {"sdfgi": env.sdfgi_enabled, "ssr": env.ssr_enabled, "vol": env.volumetric_fog_enabled,
			"sun_m": e.sun.directional_shadow_max_distance, "sun_mode": e.sun.directional_shadow_mode,
			"moon_m": e.moon.directional_shadow_max_distance, "moon_mode": e.moon.directional_shadow_mode}
		_cut_fx()
	else:
		env.sdfgi_enabled = _fx.sdfgi
		env.ssr_enabled = _fx.ssr
		env.volumetric_fog_enabled = _fx.vol
		e.sun.directional_shadow_max_distance = _fx.sun_m
		e.sun.directional_shadow_mode = _fx.sun_mode
		e.moon.directional_shadow_max_distance = _fx.moon_m
		e.moon.directional_shadow_mode = _fx.moon_mode
		_fx = {}

func _cut_fx():
	var e: Node = main.env
	var env: Environment = e.world_env.environment
	env.sdfgi_enabled = false
	env.ssr_enabled = false
	env.volumetric_fog_enabled = false
	for l: DirectionalLight3D in [e.sun, e.moon]:
		l.directional_shadow_max_distance = minf(l.directional_shadow_max_distance, SPLIT_SHADOW_M)
		if l.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS:
			l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS

func _split_fx_recheck():  # a quality change while split (env.apply) turned them back on: take the new values, cut again
	if _fx.is_empty() or main.env == null: return
	var e: Node = main.env
	var env: Environment = e.world_env.environment
	if env.sdfgi_enabled or env.ssr_enabled or env.volumetric_fog_enabled or e.sun.directional_shadow_max_distance > SPLIT_SHADOW_M:
		_fx = {}
		_split_fx(true)

# --- a far rider's own ground (split views) -------------------------------------------------------------------
# Terrain3D's collision follows one camera (player 1's). A co-op rider beyond it gets a 33 x 33 m HeightMapShape3D
# from the same heights (holes where the terrain has them: the Falls gorge has its own colliders), rebuilt as it rides.
func _ground_patch(m: Dictionary, r: Node3D, d_p1: float):
	var idx: int = m.index
	var body: StaticBody3D = _patches.get(idx)
	if d_p1 < PATCH_FROM:
		if is_instance_valid(body): body.queue_free()
		_patches.erase(idx)
		return
	var w := main.get_node_or_null("World")
	var t = w.get("terrain") if w else null
	if t == null or not t.has_method("height"): return
	var c := Vector2(roundf(r.global_position.x), roundf(r.global_position.z))
	if is_instance_valid(body) and Vector2(body.position.x, body.position.z).distance_to(c) < 7.0: return
	var n := 33
	var data := PackedFloat32Array()
	data.resize(n * n)
	var sunk: float = float(t.SUNK_Y) if "SUNK_Y" in t else -90.0
	for z in n:
		for x in n:
			var wx := c.x + float(x - n / 2)
			var wz := c.y + float(z - n / 2)
			var h: float = t.height(wx, wz)
			if t.has_method("opened") and t.opened(wx, wz): h = sunk
			data[z * n + x] = h if is_finite(h) else sunk
	if not is_instance_valid(body):
		body = StaticBody3D.new()
		body.name = "CoopGround%d" % idx
		var cs := CollisionShape3D.new()
		cs.shape = HeightMapShape3D.new()
		body.add_child(cs)
		add_child(body)
		_patches[idx] = body
	var shape: HeightMapShape3D = body.get_child(0).shape
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = data
	body.position = Vector3(c.x, 0.0, c.y)

# b51 (Deck: player 2's bike "disappeared"): the split views render with a coarser mesh LOD threshold (SPLIT_LOD, and the
# Deck's own floor of 6 px) in half / quarter size views, so the thin tubes of a bike, the skates' wheels and the scooter
# collapsed to nothing in the automatic LODs. Every local rider's vehicle and rider keep their full detail (lod_bias).
func _keep_vehicle_detail():
	var all: Array = riders()
	if main.me(): all.append(main.me())
	for r in all:
		var v: Node3D = r.get("visual")
		if v == null or v.get_meta("lod_kept", false): continue
		v.set_meta("lod_kept", true)
		for mi: GeometryInstance3D in v.find_children("*", "GeometryInstance3D", true, false):
			mi.lod_bias = 8.0

# --- tags, pills, map dots ----------------------------------------------------------------------------------------


func _tag(r: Node3D, index: int) -> Label3D:
	var l := Label3D.new()
	l.name = "CoopTag"
	l.text = "P%d" % index
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.layers = FIRST_PERSON.head_layer(r)
	l.pixel_size = 0.0020
	l.visibility_range_end = 50.0
	l.font_size = 32
	l.outline_size = 10
	l.modulate = COLORS[index - 1]
	l.outline_modulate = Color(INK, 0.85)
	l.no_depth_test = false  # a name behind a wall or another rider must not paint over them
	l.position = Vector3.UP * 2.25
	r.add_child(l)
	return l

# The names over two heads, off while they sit in one trishaw (seat.gd).
func name_tags(one, other, on: bool):
	for r in [one, other]:
		var tag = r.get_node_or_null("CoopTag") if is_instance_valid(r) else null
		if tag:
			if not on and tag.has_meta("stage_hid"): tag.remove_meta("stage_hid")
			tag.visible = on

func _tag_p1():
	var p1: Node3D = main.me()
	if p1 and not is_instance_valid(_p1_tag):
		_p1_tag = _tag(p1, 1)

func _bucks_of(m: Dictionary) -> int:
	return int(m.save.get("bucks", 0)) if not m.save.is_empty() else int(m.earned)

func _line_of(m: Dictionary) -> String:
	return "P%d · %d Bucks" % [m.index, _bucks_of(m)]

# These are the same destinations that take over the host's guide. An empty
# target on a hands-on step clears the previous marker, leaving the task text.
func _objective(rider: Node3D) -> Dictionary:
	var delivery = main.get("target")
	if delivery is Vector3 and delivery.is_finite():
		return {"point": Vector2(delivery.x, delivery.z), "objective": "Delivery"}
	var life = main.get("lifestyle")
	var guide = life.get("guide") if life else null
	if is_instance_valid(guide) and guide.visiting() and guide.target.is_finite():
		return {"point": Vector2(guide.target.x, guide.target.z), "objective": guide.card.text}
	if main.save.get("mission_guidance_hidden", false): return {}
	var story := main.get_node_or_null("StoryCoop")
	var task: Dictionary = story.guidance(rider) if story else {}
	var at: Array = task.get("target", [])
	if at.size() == 3: task.point = Vector2(at[0], at[2])
	return task

func _split_pills():
	var host: Node3D = main.me()
	var partner: Node3D
	var farthest := -1.0
	var k := hud_scale()
	for m in members:
		var rider: Node3D = m.rider
		if not is_instance_valid(rider) or not m.get("view"): continue
		var gap := host.global_position.distance_squared_to(rider.global_position)
		if gap > farthest and not m.get("disconnected", false):
			farthest = gap
			partner = rider
		var note := "Controller disconnected · Press Start to reconnect" if m.get("disconnected",false) else String(m.get("note", "")) if float(m.get("note_t", 0.0)) > 0.0 else ""
		var task := _objective(rider)
		var peek := float(m.get("peek_t", 0.0)) > 0.0
		if note == "" and peek:
			note = str(task.get("progress_label", ""))
			if note == "": note = str(task.get("objective", ""))
			if note == "": note = "Pause › Friends › Regroup"
		var bucks := _bucks_of(m) if task.is_empty() or peek else -1
		m.view.pill.update_view(rider, m.cam, host, task, note, bucks, k)
	# P1 can wait for the farthest friend. Every guest follows P1 even in a
	# large party, and keeps the same seat color when someone else leaves.
	if partner == null and not riders().is_empty(): partner = riders().front()
	if partner:
		_p1.pill.update_view(host, _p1.cam, partner, _objective(host), "", -1, k)

func _tick_pills():
	_pill_t = PILL_S
	var waiting: bool = get_node("/root/ControllerUI").blocks_gameplay() or (main.cutscenes and main.cutscenes.active())
	if _split: _split_pills()
	# shared camera (or a full view): one pill per co-op player, bottom left, over player 1's HUD
	var want := effective_shared() or not _split
	if want and not is_instance_valid(_pill_layer):
		_pill_layer = CanvasLayer.new()
		_pill_layer.layer = 3
		add_child(_pill_layer)
		_pills = GridContainer.new()
		_pills.columns = 1
		_pills.add_theme_constant_override("v_separation", 6)
		_pill_layer.add_child(_pills)
	if is_instance_valid(_pill_layer):
		_pill_layer.visible = want and not waiting and not get_tree().paused and main.menus and main.menus.title_ui == null and not (main.cutscenes and main.cutscenes.active()) and not _solo_stage()
		while _pills.get_child_count() < members.size():
			var l := Label.new()
			l.add_theme_font_size_override("font_size", 17)
			l.add_theme_color_override("font_outline_color", Color(INK, 0.85))
			l.add_theme_constant_override("outline_size", 6)
			_pills.add_child(l)
		while _pills.get_child_count() > members.size():
			var gone := _pills.get_child(_pills.get_child_count() - 1)
			_pills.remove_child(gone)
			gone.queue_free()
		for i in members.size():
			var m: Dictionary = members[i]
			var l: Label = _pills.get_child(i)
			var note := String(m.get("note", "")) if float(m.get("note_t", 0.0)) > 0.0 else ""
			l.text = _line_of(m).replace("\n", " · ") + ("  ·  " + note if note != "" else "")
			l.add_theme_color_override("font_color", COLORS[m.index - 1])
		var s: Vector2 = main.get_viewport().get_visible_rect().size
		_pills.reset_size()
		var minimum := _pills.get_combined_minimum_size()
		_pills.position = Vector2(20, maxf(20.0, s.y - 40.0 - minimum.y))

func _ensure_map_dots():
	if main.map == null or is_instance_valid(_map_dots): return
	_map_dots = Control.new()
	_map_dots.name = "CoopDots"
	_map_dots.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var map: Control = main.map
	_map_dots.draw.connect(func():
		if not map.has_method("to_map"): return
		for m in members:
			var r: Node3D = m.rider
			if not is_instance_valid(r): continue
			var at: Vector2 = map.to_map(Vector2(r.global_position.x, r.global_position.z))
			_map_dots.draw_circle(at, 9.0, Color(INK, 0.85))
			_map_dots.draw_circle(at, 6.5, COLORS[m.index - 1])
			_map_dots.draw_string(map.get_theme_default_font(), at + Vector2(10, 5), "P%d" % m.index, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COLORS[m.index - 1]))
	map.add_child(_map_dots)

# --- shared rewards ---------------------------------------------------------------------------------------------

# Called before changing the wallet. Settle even small rewards, then move the
# baseline by the signed receipt so neither checkout nor undo counts as income.
func exclude_order(change: int):
	if members.is_empty() or _host_prev.is_empty(): return
	_share()
	_host_prev.bucks += change

func _snapshot():
	var s: Dictionary = main.save
	var fr := {}
	if s.get("friends") is Dictionary:
		for id in s.friends:
			if s.friends[id] is Dictionary: fr[id] = int(s.friends[id].get("pts", 0))
	_host_prev = {"bucks": int(s.get("bucks", 0)), "ears": (s.get("rabbit_ears", []) as Array).duplicate() if s.get("rabbit_ears") is Array else [], "friends": fr}
	_host_prev.profile = main.get("SAVE")
	for key in ["rabbit_tails", "rabbit_legs"]:
		_host_prev[key] = s[key].duplicate() if s.get(key) is Array else []

# Local riders share the host's equipment and retain any stronger collection from their own slot.
func powerup_count(rider: Node, key: String, host_count: int) -> int:
	for member in members:
		if member.rider != rider: continue
		var owned = member.save.get(key, [])
		if owned is Array:
			var unique := {}
			for id in owned: unique[id] = true
			return maxi(host_count, unique.size())
	return host_count

func _share():
	if _host_prev.is_empty(): return  # No earnings until the first join takes its snapshot.
	if _host_prev.get("profile") != main.get("SAVE"):
		_snapshot()
		return
	var s: Dictionary = main.save
	var gain := int(s.get("bucks", 0)) - int(_host_prev.bucks)
	var ears: Array = s.get("rabbit_ears", []) if s.get("rabbit_ears") is Array else []
	for m in members:
		if gain > 0:
			m.earned += gain
			if not m.save.is_empty():
				m.save.bucks = int(m.save.get("bucks", 0)) + gain
				m.dirty = true
		if m.save.is_empty(): continue
		var mine: Array = m.save.get_or_add("rabbit_ears", [])
		for e in ears:
			if e not in _host_prev.ears and e not in mine:
				mine.append(e)
				m.dirty = true
		for key in ["rabbit_tails", "rabbit_legs"]:
			var found: Array = s[key] if s.get(key) is Array else []
			var kept: Array = m.save.get_or_add(key, [])
			for id in found:
				if id not in _host_prev.get(key, []) and id not in kept:
					kept.append(id)
					m.dirty = true
		if s.get("friends") is Dictionary:
			var theirs: Dictionary = m.save.get_or_add("friends", {})
			for id in s.friends:
				if not s.friends[id] is Dictionary: continue
				var d := int(s.friends[id].get("pts", 0)) - int(_host_prev.friends.get(id, 0))
				if d <= 0: continue
				if not theirs.get(id) is Dictionary: theirs[id] = {"pts": 0, "lvl": 0}
				theirs[id].pts = int(theirs[id].get("pts", 0)) + d  # levels (and their gifts) arrive when that slot next plays
				m.dirty = true
	_snapshot()

func _update_save_warning():
	var failed := PackedStringArray()
	for m in members:
		if m.get("save_failed", false): failed.append("Player %d (slot %d)" % [m.index, m.slot])
	if main.msg == _save_warning: main.msg = ""
	_save_warning = ""
	if not failed.is_empty():
		_save_warning = "Couldn’t save %s. Check your storage and try again." % ", ".join(failed)
		main.msg = _save_warning
	_refresh_toast()

func _save_member(m: Dictionary) -> bool:
	if m.slot <= 0 or not m.dirty: return true
	var path := "user://slot_%d.json" % m.slot
	if m.save.is_empty() or path == main.SAVE or not FileAccess.file_exists(path) or not SAVE_FILE.write(path, m.save):
		m.save_failed = true
		_update_save_warning()
		return false
	m.dirty = false
	if m.erase("save_failed"): _update_save_warning()
	return true

func save_profiles() -> bool:
	if members.is_empty(): return true
	_share()
	var ok := true
	for m in members:
		if not _save_member(m): ok = false
	return ok
