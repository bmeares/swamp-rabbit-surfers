extends Node
# Her first evening in Greenville, from Mike's oven to her own porch. The delivery ends at a door (content/first_door.gd);
# after Mike's thanks the way leads home first (content/home_visit.gd) and the evening ends in her rocking chair
# (content/porch_evening.gd). Reedy Rides is the stop after that. main.gd and content.gd ask this node, and it knows whom to ask.
#
# A new story begins in October with the light already turning gold, whatever the month is outside: its first chapters
# are the weeks before Fall for Greenville. The sun then waits for her, a hand above the hills, until she sits on her
# porch, so nobody brings home her first evening in the dark. It waits on the first day only, and only so long.
const MONTH := 10
const HOUR := 17.5
const GOLDEN := 18.68      # the warmest minute of the day
const PATIENCE := 1500.0   # s
const KEY := "first_day"   # save: how long the sun has waited; gone once the evening has moved on
const GEAR = preload("res://player/gear_visuals.gd")
const DOOR = preload("res://content/first_door.gd")
const BOARD = preload("res://content/mikes_board.gd")
const TOMATO := "tomato"   # save: Walt's tomato is on its way to Mike
const HAIL_M := 4.4        # content.conversation_spot takes her in from up to 4.5 m
const GARDEN := "story:mchan_garden"           # in front of the beds of McHan Street's garden (content/community.gd)
const TOMATOES := Vector2(-1.0, -6.8)          # from there he looks over to them

var content: Node
var door: Node
var visit: Node
var porch: Node
var _t := 0.0
var _crate: Node3D
var _board: Node3D
var _waiting := ""         # who a chapter is sending her to right now

func _ready():
	name = "FirstHour"
	door = DOOR.new()
	visit = preload("res://content/home_visit.gd").new()
	porch = preload("res://content/porch_evening.gd").new()
	for part in [door, visit, porch]:
		part.content = content
		add_child(part)
	visit.porch = porch

# main.create_slot, main.begin: the first evening of a new story.
static func new_story(save: Dictionary):
	save["calendar_month"] = MONTH
	save["time"] = {"season": "fall", "hour": HOUR, "day": 0, "frozen": false}
	save[KEY] = 0.0

# main.gd's prompt line and its Use button.
func prompt(p: Node3D) -> String:
	var said: String = door.prompt(p)
	if said == "": said = visit.prompt(p)
	return said if said != "" else porch.prompt(p)

func use(p: Node3D) -> bool:
	return door.use(p) or visit.use(p) or porch.use(p)

# content.nearby_speaker: whoever a chapter is sending her to answers from a little further off. Mike stands between two
# restaurants, and otherwise one of their menus opens when she rolls up to thank him.
func expected(p: Node3D) -> String:
	var n = content.npcs.get(_waiting) if _waiting != "" else null
	return _waiting if is_instance_valid(n) and n.visible and n.global_position.distance_to(p.global_position) < HAIL_M else ""

func _who_waits() -> String:
	for id in content.st().get("quests", {}):
		if content.is_chapter(id) and content.step(id).get("type", "") == "talk_to": return str(content.step(id).npc)
	if not content.story_mission_active() and not content.going_home():
		var nxt: Dictionary = content.next_mission()
		if not nxt.is_empty(): return str(nxt.get("giver", ""))
	return ""

# content.slot: after that evening Walt spends his late afternoons in the garden on McHan Street. The tomato came from
# there, and so do the next ones ("" for everybody else, and for any other hour).
func slot(id: String) -> String:
	if id != DOOR.WHO or content.main.hour < 16.0 or content.main.hour >= 19.0: return ""
	if DOOR.FLAG not in content.st().get("flags", []) or not content.quest_completed(DOOR.QUEST): return ""
	if not content.stands.has(GARDEN):
		var at = content.place(GARDEN)
		if at == null or not at.is_finite(): return ""
		content.stands[GARDEN] = [{"at": [at.x, at.y, at.z], "look": [at.x + TOMATOES.x, at.z + TOMATOES.y]}]
	return GARDEN

func _process(dt: float):
	_t += dt
	if _t < 0.25: return
	var passed := _t
	_t = 0.0
	if content.main.me() == null or content.main.env == null: return
	_waiting = _who_waits()
	_hold_the_sun(passed)
	_tomato_on_the_rack()
	_board_at_mikes()

func _hold_the_sun(passed: float):
	var save: Dictionary = content.st()
	if not save.has(KEY): return
	var env: Node3D = content.main.env
	if env.day != 0 or env.season != "fall" or env.hour > GOLDEN + 0.02 or env.hour < HOUR - 1.0 or float(save[KEY]) > PATIENCE:
		save.erase(KEY)    # it has set, or she has turned the clock herself
	elif env.hour > GOLDEN and not env.still() and not get_tree().paused:
		save[KEY] = float(save[KEY]) + passed
		env.hour = GOLDEN

# --- Walt's tomato -----------------------------------------------------------------------------------------------------
# It rides where the pizza rode, and Mike has it in his hand when he thanks her (cutscenes.json, "prop": "tomato").
func _tomato_on_the_rack():
	var p: Node3D = content.main.me()
	var on: bool = content.st().get(TOMATO, false) and p.mode in ["bike", "ebike"] and is_instance_valid(p.visual)
	if not on:
		if is_instance_valid(_crate): _crate.queue_free()
		_crate = null
		return
	if is_instance_valid(_crate) and _crate.is_inside_tree(): return
	_crate = Node3D.new()
	_crate.name = "Gear_tomato"      # gear_visuals.tint_vehicle leaves Gear_* alone
	_crate.position = preload("res://content/pizza_prop.gd").RACK_AT
	GEAR.box(_crate, Vector3(0.16, 0.02, 0.36), Vector3.ZERO, Color("2d2f33"))
	for x in [-0.07, 0.07]: GEAR.box(_crate, Vector3(0.015, 0.46, 0.015), Vector3(x, -0.22, 0.08), Color("2d2f33"), Vector3(-12, 0, 0))
	for z in [-0.10, 0.10]: GEAR.box(_crate, Vector3(0.24, 0.07, 0.012), Vector3(0, 0.045, z), Color("c79a5e"))
	for x in [-0.12, 0.12]: GEAR.box(_crate, Vector3(0.012, 0.07, 0.212), Vector3(x, 0.045, 0), Color("b98a50"))
	GEAR.box(_crate, Vector3(0.24, 0.01, 0.2), Vector3(0, 0.015, 0), Color("a87a45"))
	var ripe := DOOR.tomato_model()
	ripe.position = Vector3(0.01, 0.075, 0.0)
	_crate.add_child(ripe)
	p.visual.add_child(_crate)

# And then there is a new pizza on his board.
func _board_at_mikes():
	var far: float = content.xz(content.main.me().global_position).distance_squared_to(BOARD.AT)
	if is_instance_valid(_board):
		if far > 14400.0: _board.queue_free()
		return
	if far > 8100.0 or DOOR.FLAG not in content.st().get("flags", []) or content.st().get("quests", {}).has(DOOR.QUEST) \
			or not content.quest_completed(DOOR.QUEST) or content.main.cutscenes.active(): return
	var at: Vector3 = content.main.ground(BOARD.AT)
	if not at.is_finite(): return
	_board = BOARD.build()
	add_child(_board)
	_board.global_transform = Transform3D(Basis(Vector3.UP, atan2(BOARD.FACE.x, BOARD.FACE.y)), at)
