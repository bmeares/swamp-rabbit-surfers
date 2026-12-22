extends CanvasLayer
# A driver is good company: a hello at the curb, a sentence every twenty seconds or so on the way, a word about what goes by,
# and a goodbye. The words are theirs (content/small_talk.gd), ui/ride_card.gd shows them. A ride is the talk of the day, and
# what a best friend says once is said here, on the way. On the trolley Ray keeps her company in the same way.
const TURN = preload("res://content/turn_head.gd")
const VOICE = preload("res://ui/talk_voice.gd")
const GEO = preload("res://crowd/geo.gd")
const LOOK_S := 0.25
const HELLO := 3.5          # s after setting off
const PAUSE := 20.0         # s from one sentence to the next
const QUIET := 34.0         # the same once they have told her a few things: company does not have to talk all the time
const CHATTY := 4           # sentences before it gets quieter
const MOST := 9             # sentences in one ride; after that only what goes by
const BREATH := 9.0         # s after a sentence before a place may interrupt
const PLACES := {"fluor_field": 150.0, "peace_center": 110.0, "hughes_main_library": 110.0, "falls_park": 170.0, "liberty_bridge": 130.0}   # m to its middle
const ON_MAIN := 9.0        # m from the middle of Main Street
const RAY := "trolley_driver"
var crowd: Node
var card: Control
var _id := ""               # who drives her
var _cab := {}              # node, and for a Bike Taxi line and s
var _next := 0.0            # s until the next sentence
var _told := 0
var _gone_by := {}          # places of this ride that are done with
var _moment: Array = []     # what a new best friend still has to say
var _best := false
var _look := 0.0
var _turned := 0.0
var _speaker: Node3D

func _ready():
	name = "RideTalk"
	layer = 1               # with the hellos, under the HUD
	card = preload("res://ui/ride_card.gd").new()
	add_child(card)

func _friends() -> Node:
	var m = crowd.main if crowd else null
	var c = m.get("content") if is_instance_valid(m) else null
	return c.friends if is_instance_valid(c) and c.get("friends") else null

# The cab stands beside her.
func hello(id: String, node: Node3D):
	var f := _friends()
	if f: _say(f, id, f.small_talk.hop_in(id), node, 3.0)

# She is in. Once a day it counts like any talk.
func set_off(id: String, cab: Dictionary):
	var f := _friends()
	if f == null: return
	_id = id
	_cab = cab
	_told = 0
	_gone_by = {}
	_next = HELLO
	f.last_level_up = {}
	var first: String = f.small_talk.hop_in(id) if id == RAY else ""   # a trolley does not stop beside her first
	if f.on_talk(id): f.content.commit(crowd.main.msg)
	f.small_talk.end()
	_moment = f.ride_moment(id).duplicate()
	_best = not _moment.is_empty()
	if first != "":
		_say(f, id, first, cab.node)
		_next = PAUSE * 0.6

# She gets out, there or on the way.
func goodbye():
	var f := _friends()
	if f and _id != "":
		_say(f, _id, f.small_talk.turn(_id, "dropoff"), _cab.node, 3.0)
		if _best and _moment.is_empty(): f.best_friends(_id)
		elif _best: f.rec(_id).erase("moment_played")   # they did not get to it: next time
	_id = ""
	_best = false
	_moment = []

func hush():
	_id = ""
	_best = false
	_moment = []
	card.hush()

func _say(f: Node, id: String, words: String, node: Node3D, look_s := 1.7):
	if words == "": return
	var up: Dictionary = f.last_level_up
	var fresh: bool = not up.is_empty() and up.npc == id and not up.shown
	if fresh: up.shown = true
	card.pitch = VOICE.pitch(f.content.npc(id))
	card.say(id, f.npc_name(id), words, f.level(id), f.progress(id), fresh)
	if id != RAY and crowd.player:   # over the shoulder, for a moment
		_speaker = node
		_turned = look_s
		TURN.look(node, crowd.player.global_position + Vector3.UP * 1.4)

func _process(dt: float):
	if _turned > 0.0:
		_turned -= dt
		if _turned <= 0.0: TURN.look(_speaker, Vector3.INF)
	_look -= dt
	if _look > 0.0: return
	_look = LOOK_S
	var f := _friends()
	if f == null: return
	visible = crowd.main.hud == null or crowd.main.hud.get_parent().visible
	var aboard: bool = crowd.trolley != null and crowd.trolley.riding_me()
	if aboard and _id == "": set_off(RAY, crowd.trolley.t)
	elif _id == RAY and not aboard: goodbye()
	if _id != "" and not get_node("/root/ControllerUI").blocks_gameplay(): _keep_company(f)

func _keep_company(f: Node):
	_next -= LOOK_S
	if card.speaking() or _nearly_there(): return
	if not _moment.is_empty():
		if _next <= 0.0:
			_say(f, _id, str(_moment.pop_front()), _cab.node)
			_next = PAUSE if _moment.is_empty() else BREATH
		return
	if _next < PAUSE - BREATH:
		var words := _going_by(f)
		if words != "":
			_say(f, _id, words, _cab.node)
			_next = PAUSE
			return
	if _next > 0.0: return
	_next = PAUSE if _told < CHATTY else QUIET
	if _told >= MOST: return
	_told += 1
	_say(f, _id, f.small_talk.on_the_way(_id), _cab.node)

func _nearly_there() -> bool:
	return _id != RAY and _cab.line.len - _cab.s < 32.0

# Something they have to say about a place near the road, ahead or beside her. Each place once a ride.
func _going_by(f: Node) -> String:
	var at := Vector2(_cab.node.global_position.x, _cab.node.global_position.z)
	var ahead := -Vector2(_cab.node.global_basis.z.x, _cab.node.global_basis.z.z)
	for place in PLACES:
		if _gone_by.has(place) or not crowd.main.lm.has(place): continue
		var to := Vector2(crowd.main.lm[place].x, crowd.main.lm[place].z) - at
		if to.length() > PLACES[place] or to.dot(ahead) < -25.0: continue
		_gone_by[place] = true
		var words: String = f.small_talk.goes_by(_id, place)
		if words != "": return words
	if not _gone_by.has("main_street") and not crowd.trolley.line.is_empty() and GEO.dist(crowd.trolley.line, at) < ON_MAIN:
		_gone_by["main_street"] = true
		return f.small_talk.goes_by(_id, "main_street")
	return ""
