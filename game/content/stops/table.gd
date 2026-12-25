extends RefCounted
# The stops of the World Mission routes and what she does at each of them with one press: she sketches the view, plants
# a flag, puts up a little sign, records a sound, hands over a parcel, draws with chalk. stops.gd plays them. The places,
# their order and the words of the goal line are the checkpoints in quests.json.
#   kind      sketch / flag / sign / record / hand / chalk; "gate" is ridden through (Reedy Relay)
#   line      the button hint
#   stays     what she made can still be seen when the mission is over
#   at        one row per checkpoint: [m from the story place (x, z), which way it faces in degrees (+Z is her side), what]
const ROUTES := {
	"q_world_unity_wetlands": {1: {"kind": "sketch", "line": "F to sketch the view", "stays": true, "at": [
		[Vector2(-1.5, 2.5), 150.0, "wet_river"], [Vector2(-3.5, 1.4), 144.0, "wet_path"], [Vector2(-3.4, -2.2), 127.0, "wet_bridge"]]}},
	"q_world_cleveland_pollinators": {0: {"kind": "sketch", "line": "F to sketch what grows here", "stays": true, "at": [
		[Vector2(0.8, 3.4), -165.0, "gar_milkweed"], [Vector2(-4.6, -2.6), 10.0, "gar_shade"], [Vector2(0.4, 3.2), 160.0, "gar_water"]]}},
	"q_world_west_end_print": {0: {"kind": "sketch", "line": "F to sketch the pattern", "stays": true, "at": [
		[Vector2(1.2, 0), -90.0, "we_brick"], [Vector2(-0.8, -1.2), 25.0, "we_windows"], [Vector2(0, 4), 0.0, "we_street"]]}},
	"q_world_unity_welcome": {2: {"kind": "flag", "line": "F to plant the flag", "stays": true, "at": [
		[Vector2(3.4, 0.8), -80.0, "flag_play"], [Vector2(6.5, 7.0), -135.0, "flag_splash"], [Vector2(3.4, 2.6), -55.0, "flag_bridge"], [Vector2(1.0, 3.4), -160.0, "flag_tower"]]}},
	"q_world_cleanville": {
		0: {"kind": "sign", "line": "F to put up the sign", "stays": true, "at": [[Vector2(0, -6.6), 0.0, ["Picnic path", "bring a blanket"]]]},
		1: {"kind": "sign", "line": "F to put up the sign", "stays": true, "at": [[Vector2(0, -2.6), 0.0, ["Playground", "this way"]]]},
		2: {"kind": "sign", "line": "F to put up the sign", "stays": true, "at": [[Vector2(0.55, 4.3), 144.0, ["Welcome", "neighbors"]]]}},
	"q_world_furman_echoes": {3: {"kind": "record", "line": "F to record the sound", "at": [
		[Vector2(-2.5, -0.5), 60.0, "mockingbird"], [Vector2(-2.5, 0), 90.0, "bee"], [Vector2(-4.2, 1.0), 60.0, "cardinal"]]}},
	"q_world_hampton_relay": {2: {"kind": "hand", "line": "F to hand it over", "at": [
		[Vector2(2.9, 0), -90.0, ["tool_roll", "nico_vance"]], [Vector2(-2.8, 1.5), 118.0, ["tube_box", "jo_pemberton"]], [Vector2(0, 0.8), 20.0, ["snack_parcel", "abby_lusk"]]]}},
	"q_world_springer_cleanup": {
		0: {"kind": "chalk", "line": "F to draw on the trail", "stays": true, "at": [[Vector2(0.2, 0.1), 59.0, "chalk_rabbit"]]},
		1: {"kind": "chalk", "line": "F to draw on the trail", "stays": true, "at": [[Vector2(4.0, 0.6), 24.0, "chalk_sun"]]}},
	"q_world_reedy_relay": {0: {"kind": "gate", "at": [
		[Vector2(1.2, 2.6), 30.0, ""], [Vector2(0, 0), 80.0, ""], [Vector2(-3.2, 0.6), 104.0, ""], [Vector2(-1.8, 1.2), -33.0, ""], [Vector2(0, 0), 79.0, ""], [Vector2(0, 0), 54.0, ""]]}},
}
# What simply stands at one step of a mission, with nothing to begin (stand.gd). It stays when the mission is over.
#   at, turn   m from the story place, degrees; the bells have +Z on her side
#   goal       the goal line
const STANDS := {
	"q_world_unity_welcome": {4: {"what": "ramps", "place": "story:world_unity_tower_view", "at": Vector2(-14, -30), "turn": 0.0, "goal": "Ride the ramps and pop the balloons"}},
	"q_world_reedy_field_notes": {4: {"what": "oak", "place": "story:world_cleveland_desk", "at": Vector2(30, 12), "turn": 0.0, "goal": "Climb the oak and hang up your pictures"}},
	"q_world_furman_echoes": {1: {"what": "bells", "place": "story:world_furman_listen", "at": Vector2(0, .6), "turn": 180.0, "goal": "Ring the three bells by the lake"}},
}
const SECS := {"sketch": 4.4, "flag": 1.5, "sign": 1.5, "record": 2.8, "hand": 1.9, "chalk": 2.6}
const STAND := {"sketch": .40, "flag": .46, "sign": .55, "record": .52, "hand": .95, "chalk": .62}      # m in front of it

static func row(quest: String, step: int) -> Dictionary:
	return ROUTES.get(quest, {}).get(step, {})

static func stand(quest: String, step: int) -> Dictionary:
	return STANDS.get(quest, {}).get(step, {})
