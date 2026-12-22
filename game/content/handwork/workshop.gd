extends Node3D
# The errands of the World Missions that are done by hand (sites.gd): planting a habitat, loading the welcome cart, pulling
# a print. One place at a time stands in the world, when she is near it; what she made there stays and can be visited.
# This opens and closes the place, hands Use, prompts and marks to it, and keeps the save. Everybody on this couch may
# carry things.
#   save: {"handwork": {place: {set, done, day}}, "prints": {design: {a, b, n}}}
const SITES = preload("res://content/handwork/sites.gd")
const ERRAND = preload("res://content/handwork/errand.gd")
const TABLE = preload("res://content/handwork/print_table.gd")
const SOUNDS = preload("res://content/handwork/sounds.gd")
const RECORD := "handwork"
const PRINT_BOOK := "prints"
const SHOW_M := 78.0
const HIDE_M := 96.0
const NEAR_M := 15.0
const LEASH_M := 26.0        # a thing does not go farther than this from its place
const LOOK_S := .12
var wm: Node                 # content/world_missions.gd, which owns this node
var place: Node3D            # errand.gd or print_table.gd
var place_id := ""
var _spots := {}             # place -> Vector3
var _heights := {}
var _slow_t := 0.0
var _look_t := 0.0
var _pressed := {}
var _ring: MeshInstance3D

func _ready():
	name = "Handwork"
	process_physics_priority = 110      # after the riders have moved
	process_priority = 110

func _exit_tree():
	_close()

func main() -> Node: return wm.main
func rider() -> Node3D: return main().me()
func today() -> int:
	var events := get_node_or_null("/root/Events")
	return events.now_day() if events else 0

func _available() -> bool:
	var m := main()
	if not is_instance_valid(m) or m.get("content") == null or m.get("lifestyle") == null or m.content.get("_world_entities_ready") != true: return false
	if rider() == null or m.party_session or m.travel_pending: return false
	if m.lifestyle.inside or preload("res://party/input_guard.gd").competition_active(m): return false
	var coop: Node = m.get_node_or_null("StoryCoop")
	return not (coop and coop.guest())

func blocked() -> bool:
	if get_tree().paused or ControllerUI.blocks_gameplay(): return true
	var m := main()
	if m.get("cutscenes") and m.cutscenes.active(): return true
	if m.get("menus") and (m.menus.title_ui != null or m.menus.get("pause_ui") != null): return true
	if m.content.talk.visible or m.content.get("photo_cam") != null: return true
	if is_instance_valid(m.get("map")) and m.map.visible: return true
	if is_instance_valid(m.content.get("mission_complete")) and m.content.mission_complete.active(): return true
	return is_instance_valid(m.lifestyle.get("panel")) or wm.arena.active()

# --- the save ---------------------------------------------------------------------------------------------------------------
func record(id: String) -> Dictionary:
	var book: Dictionary = wm.state().get_or_add(RECORD, {})
	if not book.get(id) is Dictionary: book[id] = {"set": {}, "done": false, "day": 0}
	if not book[id].get("set") is Dictionary: book[id].set = {}
	return book[id]

func _done(id: String) -> bool:
	var book = wm.state().get(RECORD, {})
	return book is Dictionary and book.get(id) is Dictionary and book[id].get("done", false) == true

func save():
	main().content.commit("")

# Her print of this block. only_hers: empty when she has not made one (an old save that finished the button grid).
func print_of(design: String, only_hers := false) -> Dictionary:
	var row = wm.state().get(PRINT_BOOK, {}).get(design)
	if row is Dictionary and row.has("a") and row.has("b"): return row
	return {} if only_hers else preload("res://content/handwork/prints.gd").FIRST[design]

func keep_print(design: String, row: Dictionary):
	row["n"] = int(print_of(design, true).get("n", 0)) + 1
	(wm.state().get_or_add(PRINT_BOOK, {}) as Dictionary)[design] = row
	save()

# --- which place stands here ---------------------------------------------------------------------------------------------------
func _step(quest: String) -> int:
	var q = wm.state().get("quests", {}).get(quest)
	return int(q.get("step", -1)) if q is Dictionary else -1

# "work" while the mission asks for it, "stays" once she has made it, "" when nothing stands there. A print table moves in
# for good when the whole mission is over: the relay's table stands where the repair bench stands on another day.
func _state_of(id: String) -> String:
	var s: Dictionary = SITES.SITES[id]
	var step := _step(s.quest)
	if step == int(s.step) and not main().free_play(): return "work"
	var over: bool = step < 0 and wm.completed(s.quest)
	return "stays" if s.stays and (over or _done(id) and not s.has("print")) else ""

func spot(id: String) -> Vector3:
	if not _spots.has(id):
		var s: Dictionary = SITES.SITES[id]
		var at: Vector3 = wm._place(s.place)
		if not at.is_finite(): return at
		_spots[id] = main().ground(Vector2(at.x, at.z) + s.at, true)
	return _spots[id]

func gap(p: Node3D) -> float:
	if place == null: return INF
	return Vector2(p.global_position.x - place.global_position.x, p.global_position.z - place.global_position.z).length()

func height(q: Vector2) -> float:
	var i := Vector2i((q * 4.0).round())
	if not _heights.has(i): _heights[i] = main().ground(q, true).y
	return _heights[i]

func _choose():
	var here: Vector3 = rider().global_position
	var round_on: bool = wm.arena.active()      # its ramps and goals need the room
	if place and (round_on or gap(rider()) > HIDE_M or (_state_of(place_id) == "work") != bool(place.working)): _close()
	if round_on or place and place.working: return
	for id in SITES.SITES:
		var now := _state_of(id)
		if now == "" or place and now != "work": continue      # what she has just finished stays until she has gone, unless there is work
		var at := spot(id)
		if not at.is_finite() or Vector2(at.x - here.x, at.z - here.z).length() > SHOW_M: continue
		_close()
		_open(id, now == "work")
		return

func _open(id: String, working: bool):
	var s: Dictionary = SITES.SITES[id]
	var rec := record(id)
	if working and rec.done:      # a save that starts the mission over: a fresh bed
		rec.done = false
		rec.set = {}
	elif not working and not rec.done: rec = {"set": ERRAND.told(s), "done": true, "day": 0}      # made in the story before this was done by hand
	for key in rec.set.keys(): if not s.get("things", {}).has(key): rec.set.erase(key)
	place = TABLE.new() if s.has("print") else ERRAND.new()
	place_id = id
	add_child(place)
	_spots.erase(id)      # measured again now that she is here
	place.global_position = spot(id)
	place.rotation.y = deg_to_rad(s.turn)
	place.build(self, id, s, rec, working)
	place.reset_physics_interpolation()

func _close():
	if is_instance_valid(place):
		place.close()
		place.queue_free()
	place = null
	place_id = ""
	_heights.clear()
	if is_instance_valid(_ring): _ring.hide()

# The step is done: what she made is kept, and the mission goes on.
func finish(id: String):
	var s: Dictionary = SITES.SITES[id]
	var rec := record(id)
	rec.done = true
	rec.day = today()
	if _step(s.quest) != int(s.step):
		save()
		return
	wm.state().quests[s.quest].erase(wm.WORK_KEY)      # what the old list or button grid had kept
	main().content.advance(s.quest)
	main().lifestyle.progression.toast(s.title, s.done)      # the message line already tells her where to go next

# --- every tick --------------------------------------------------------------------------------------------------------------------
func _physics_process(dt: float):
	if not _available():
		if place: _close()
		return
	_slow_t -= dt
	if _slow_t <= 0.0:
		_slow_t = .5
		_choose()
	if place == null or gap(rider()) > NEAR_M * 3.0 or blocked(): return
	place.tick(dt)
	if place == null: return
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = LOOK_S
		for q in main().local_riders(): if gap(q) < NEAR_M: place.look(q)
		_light_up()
	_other_players()

func _process(dt: float):
	if place and place.has_method("see"): place.see(dt)

func _light_up():
	var at: Array = place.light() if gap(rider()) < NEAR_M * 2.0 else []
	if at.is_empty():
		if is_instance_valid(_ring): _ring.hide()
		return
	if not is_instance_valid(_ring):
		_ring = MeshInstance3D.new()
		_ring.mesh = PlaneMesh.new()
		_ring.mesh.size = Vector2.ONE
		_ring.material_override = ShaderMaterial.new()
		_ring.material_override.shader = preload("res://content/valet/spot.gdshader")
		_ring.set_instance_shader_parameter("size", Vector2(1.0, 1.0))
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_ring)
	_ring.show()
	_ring.global_position = at[0]
	_ring.scale = Vector3.ONE * at[1]

# --- hooks (world_missions.gd) --------------------------------------------------------------------------------------------------------
func by_hand(sp: Dictionary) -> bool:
	return sp.get("activity", "") in ["plan", "stencil"]

func use(p: Node3D) -> bool:
	if place == null or not _available() or blocked() or gap(p) > NEAR_M: return false
	var frame := Engine.get_process_frames()
	if _pressed.get(p, -1) == frame: return true
	if not place.press(p): return false
	_pressed[p] = frame
	_look_t = 0.0
	return true

func prompt() -> String:
	return place.line(rider()) if place and _available() and not blocked() else ""

func instruction(quest: String) -> String:
	var id := SITES.at_step(quest, _step(quest))
	if id == "": return ""
	if place and place_id == id and gap(rider()) < NEAR_M * 2.0: return place.instruction()
	return str(SITES.SITES[id].far)

# She stands at the place this mission sent her to.
func here(quest: String) -> bool:
	return place != null and place.working and SITES.SITES[place_id].quest == quest and gap(rider()) < NEAR_M

# From far away the mark stands at the place itself; near it she can see for herself.
func marks(quest: String) -> Array:
	var id := SITES.at_step(quest, _step(quest))
	if id == "" or here(quest) or not spot(id).is_finite(): return []
	var at := spot(id)
	return [{"xz": Vector2(at.x, at.z), "position": at, "label": SITES.SITES[id].begin, "near_action": "Here"}]

func _other_players():
	var coop = main().get("coop")
	if coop == null: return
	for m in coop.members:
		var q: Node3D = m.rider
		if not is_instance_valid(q) or gap(q) > NEAR_M: continue
		if q._ijp("use"): use(q)
		var words: String = place.line(q) if place else ""
		if words != "":
			m.note = words.replace("F to ", "X to ")
			m.note_t = .3

# The camera this rider looks through: their half of a divided picture, or the one picture everybody shares.
func lens_of(p: Node3D) -> Camera3D:
	var coop = main().get("coop")
	if coop and coop.split_active():
		if p == rider(): return coop.p1_view().get("cam")
		for m in coop.members: if m.rider == p: return m.get("cam")
	return rider().get("cam") as Camera3D

func sound(event: String, at = null, db := 0.0, pitch := 1.0):
	SOUNDS.play(self, event, at, db, pitch)
