extends RefCounted
# Every errand of the World Missions that is done by hand: where it is, what stands there, what she carries and where it
# may go, and who comes to look at it. errand.gd plays them; print_table.gd plays the ones with a "print".
#   quest, step   the mission step (quests.json; the step keeps its number, so old saves go on where they were)
#   at, turn      m from the story place, and which way it faces (degrees); +Z is the side she comes from
#   stage         what stands there: name -> [model, where, turn]. "early" pieces are cleared away on later days, "later" ones have come up by then
#   things        what she carries: from / to are [stage piece, where on it, turn, tilt]; without "to" any free spot will do
#   guest         [who, where it settles, what it looks at], from the spot the thing was put
#   stays         it can still be seen afterwards
#   far, begin, carry    the mission card from far away, beside it and with full hands; "over" is where the thing goes
#   title, done   the notice at the end
const SITES := {
	"garden": {
		"quest": "q_world_cleveland_pollinators", "step": 1, "place": "story:world_cleveland_desk", "at": Vector2(-4.2, 4.4), "turn": 153.0, "stays": true,
		"stage": {"bed": ["garden_bed", Vector3.ZERO, 0.0], "cart": ["handcart", Vector3(-4.3, 0, 1.5), .5], "sprouts": ["sprouts", Vector3.ZERO, 0.0]}, "early": ["cart"], "later": ["sprouts"],
		"spots": [["bed", Vector3(-1.06, .13, -.04)], ["bed", Vector3(-.36, .14, .30)], ["bed", Vector3(.36, .14, -.28)], ["bed", Vector3(1.06, .13, .10)]],
		"things": {
			"milkweed": {"name": "the milkweed", "piece": "milkweed", "pot": "pot", "small": .72, "from": ["cart", Vector3(-.30, .425, -.17)],
				"guest": ["butterfly_monarch", Vector3(0, .72, 0), Vector3.INF]},
			"coneflower": {"name": "the coneflower", "piece": "coneflower", "pot": "pot", "small": .72, "from": ["cart", Vector3(.28, .425, -.17)],
				"guest": ["bee", Vector3(0, .70, .05), Vector3.INF]},
			"shrub": {"name": "the little shrub", "piece": "shrub", "pot": "pot", "small": .60, "from": ["cart", Vector3(-.02, .425, .17)],
				"guest": ["cardinal", Vector3(-.03, .60, .02), Vector3(.4, .2, 2.0)]},
			"bowl": {"name": "the water bowl", "piece": "water_bowl", "small": 1.0, "from": ["ground", Vector3(-3.0, .03, 1.9)], "half": .30, "grip": .10, "line": "F to set it down here", "sound": "splash",
				"guest": ["swamp_rabbit", Vector3(.10, -.13, 1.22), Vector3(0, 0, 0)]},
		},
		"sign": ["stake_sign", Vector3(1.55, 0, 1.28), -.35, [["Pocket habitat", Vector3(0, .69, .060), .080], ["planted by hand", Vector3(0, .585, .060), .062]]],
		"line": "F to plant it here", "over": "to the garden bed", "how": "plant",
		"far": "Plant a pocket habitat in Cleveland Park", "begin": "Plant the garden bed", "carry": "Plant it wherever you like", "title": "The garden is planted", "done": "It has its first guests, and it will be fuller next time you come by."},
	"river": {
		"quest": "q_world_unity_wetlands", "step": 3, "place": "story:world_unity_fielddesk", "at": Vector2(-6.6, -.4), "turn": 135.0, "stays": true,
		"stage": {"bed": ["river_bed", Vector3.ZERO, 0.0], "cart": ["handcart", Vector3(-4.4, 0, 1.0), .4]}, "early": ["cart"],
		"spots": [["bed", Vector3(-1.28, .09, 0)], ["bed", Vector3(-.42, .10, 0)], ["bed", Vector3(.44, .10, 0)]],
		"things": {
			"grass": {"name": "the tall grass", "piece": "grass_clump", "pot": "burlap", "small": .74, "from": ["cart", Vector3(-.32, .425, -.12)], "guest": ["bee", Vector3(.1, .86, .1), Vector3.INF]},
			"irises": {"name": "the irises", "piece": "irises", "pot": "burlap", "small": .82, "from": ["cart", Vector3(.02, .425, .16)], "guest": ["butterfly_swallowtail", Vector3(0, .80, 0), Vector3.INF]},
			"grass_two": {"name": "the other grass", "piece": "grass_clump", "pot": "burlap", "small": .74, "from": ["cart", Vector3(.36, .425, -.10)], "guest": ["mockingbird", Vector3(.2, .10, .72), Vector3(0, 0, 3)]},
			"sign": {"name": "the path sign", "piece": "path_sign", "small": 1.0, "from": ["ground", Vector3(-3.1, .02, 1.9), .5], "to": ["bed", Vector3(1.28, .08, 0), -.12], "hold": .34, "half": .07, "grip": .62,
				"line": "F to put up the sign", "guest": ["swamp_rabbit", Vector3(.05, -.08, 1.45), Vector3(0, 0, 0)],
				"words": [["Please stay on the path", Vector3(0, .975, .082), .072], ["The river likes a little room", Vector3(0, .865, .082), .055]]},
		},
		"line": "F to plant it here", "over": "to the bed", "how": "plant",
		"far": "Plant the riverside bed in Unity Park", "begin": "Plant the riverside bed", "carry": "Plant it wherever you like", "title": "The riverside bed is planted", "done": "The river has its room back, and somebody is already reading the sign."},
	"cart": {
		"quest": "q_world_unity_welcome", "step": 0, "place": "story:world_unity_welcome", "at": Vector2(3.4, -3.4), "turn": -45.0, "stays": true,
		"stage": {"cart": ["welcome_cart", Vector3.ZERO, 0.0]},
		"things": {
			"map": {"name": "the park map", "piece": "map_stand", "from": ["ground", Vector3(-3.4, 0, 1.3), .4], "to": ["cart", Vector3(-.55, .80, .05)], "half": .26, "grip": .16},
			"water": {"name": "the water", "piece": "water_jug", "from": ["ground", Vector3(-4.1, 0, .5), .5], "to": ["cart", Vector3(.15, .80, .12)], "half": .16, "grip": .2,
				"guest": ["dog_corgi", Vector3(-1.05, -.80, 1.05), Vector3(.6, 0, 6)]},
			"games": {"name": "the games", "piece": "game_box", "from": ["ground", Vector3(-4.3, 0, 1.7), .2], "to": ["cart", Vector3(.62, .80, .02)], "half": .24, "grip": .10,
				"guest": ["grey_squirrel", Vector3(.7, -.80, 1.25), Vector3(0, 0, 0)]},
			"shade": {"name": "the sunshade", "piece": "sunshade", "from": ["ground", Vector3(3.3, 0, .9)], "to": ["cart", Vector3(-.02, .85, -.26)], "becomes": "sunshade_open", "hold": .30, "half": .07, "grip": .85,
				"line": "F to put up the sunshade", "sound": "flutter"},
		},
		"line": "F to set it on the cart", "over": "to the welcome cart", "how": "set",
		"far": "Load the welcome cart in Unity Park", "begin": "Load the welcome cart", "carry": "Put it on the welcome cart", "title": "The welcome cart is ready", "done": "A map, water, games and a little shade for everybody."},
	"bike": {
		"quest": "q_world_hampton_relay", "step": 0, "place": "story:world_hampton_workshop", "at": Vector2(-1.1, 3.5), "turn": 40.0, "stays": false,
		"stage": {"bench": ["repair_bench", Vector3(-2.3, 0, -.3), .25], "bike": ["cargo_bike", Vector3(1.5, 0, .3), 1.15]},
		"things": {
			"tools": {"name": "the tool roll", "piece": "tool_roll", "from": ["bench", Vector3(-.42, .75, .05)], "to": ["bike", Vector3(-.05, .0, .02), 1.57], "half": .24, "grip": .07},
			"tubes": {"name": "the spare tubes", "piece": "tube_box", "from": ["bench", Vector3(.05, .75, .05)], "to": ["bike", Vector3(.02, .15, -.06), .1], "half": .19, "grip": .09},
			"snacks": {"name": "the snacks", "piece": "snack_parcel", "from": ["bench", Vector3(.50, .75, .05)], "to": ["bike", Vector3(.0, .15, .17), .2], "half": .14, "grip": .15,
				"guest": ["grey_squirrel", Vector3(.95, -1.0, .75), Vector3(0, 0, 0)]},
		},
		"line": "F to load it on the bike", "over": "to the cargo bike", "how": "set",
		"far": "Load the repair-day bike at Hampton Station", "begin": "Load the bike for repair day", "carry": "Load it on the cargo bike", "title": "The bike is loaded", "done": "Tools, tubes and snacks. One squirrel is a little disappointed."},
	"display": {
		"quest": "q_world_west_end_print", "step": 4, "place": "story:world_west_end_print_drop", "at": Vector2(-3.4, -2.6), "turn": 62.0, "stays": true,
		"stage": {"easel": ["easel", Vector3(-.45, 0, 0), .06], "table": ["display_table", Vector3(.72, 0, .22), 0.0], "cart": ["handcart", Vector3(-3.8, 0, 1.3), .4]}, "early": ["cart"],
		"things": {
			"print": {"name": "your print", "piece": "print_board", "print": "west_end", "from": ["cart", Vector3(-.12, .46, -.05), .3, -.5], "to": ["easel", Vector3(0, .765, .09), 0.0, -.16], "half": .37, "grip": .40, "hold": .70,
				"line": "F to put it on the easel", "guest": ["mockingbird", Vector3(.12, .85, -.06), Vector3(0, 0, 3)]},
			"card": {"name": "the name card", "piece": "caption_card", "from": ["cart", Vector3(.42, .43, .16)], "to": ["table", Vector3(-.05, .62, .10)], "half": .20, "grip": .10,
				"words": [["West End", Vector3(0, .165, .008), .050, -.22], ["Printed by hand", Vector3(0, .110, .020), .036, -.22]]},
			"flowers": {"name": "the flowers", "piece": "flower_jar", "from": ["cart", Vector3(.44, .43, -.16)], "to": ["table", Vector3(.14, .62, -.10)], "half": .10, "grip": .10},
		},
		"line": "F to set it on the table", "over": "to the display", "how": "set",
		"far": "Set up your print at the exchange in the West End", "begin": "Set up the small display", "carry": "Put it where people can see it", "title": "Your print is on display", "done": "It already has a visitor."},
	"west_end": {"print": "west_end", "quest": "q_world_west_end_print", "step": 2, "place": "story:world_west_end_workshop", "at": Vector2.ZERO, "turn": 60.0, "stays": true,
		"far": "Pull a print at the table on the Riverwalk", "begin": "Pull a print at the table", "title": "Your West End print", "done": "The ink is dry. You can take it with you."},
	"bell_tower": {"print": "bell_tower", "quest": "q_world_furman_echoes", "step": 4, "place": "story:world_furman_desk", "at": Vector2(0, -1.6), "turn": 121.0, "stays": true,
		"far": "Print the postcard sleeve at Furman Lake", "begin": "Print the sleeve for the postcard", "title": "Your Bell Tower print", "done": "Now the postcard looks the way it sounds."},
	"relay": {"print": "relay", "quest": "q_world_hampton_relay", "step": 4, "place": "story:world_hampton_workshop", "at": Vector2(-1.1, 3.5), "turn": 40.0, "stays": true,
		"far": "Print the relay emblem at Hampton Station", "begin": "Print the relay emblem", "title": "Your relay print", "done": "One for every wheel. The crew will like it."},
}

static func at_step(quest: String, step: int) -> String:
	for id in SITES: if SITES[id].quest == quest and int(SITES[id].step) == step: return id
	return ""
