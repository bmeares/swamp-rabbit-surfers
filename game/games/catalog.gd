extends RefCounted
## All games of the party: what they are called, what the card before them says, how long they take.
## how: [button, what it does]. Buttons: stick a b x y rt lt. Keep it to three.
const GAMES := {
	"soccer": {"script": "res://games/play/soccer.gd", "title": "Big Ball", "place": "Unity Park", "teams": true, "secs": 120, "music": "cloud_candy", "color": "6fae45",
		"goal": "Score in the other team's goal. Lead by five to win early.", "how": [["stick", "Run"], ["a", "Kick · hold for power"], ["x", "Slide"]]},
	"market": {"script": "res://games/play/market.gd", "title": "Market Rush", "place": "Saturday Market, Main Street", "teams": true, "secs": 100, "music": "alleycat_shuffle", "color": "dd6b3f",
		"goal": "Fill your stall's orders before the other team does.", "how": [["stick", "Run"], ["a", "Pick up · put down"], ["x", "Throw"]]},
	"lily": {"script": "res://games/play/lily.gd", "title": "Lily Pad Bump", "place": "Reedy River", "teams": false, "secs": 90, "music": "boardwalk_bounce", "color": "2f8f8a",
		"goal": "Hold the lotus pad for points. Bump rivals into the river for two.", "how": [["stick", "Run"], ["a", "Hop"], ["x", "Bump"]]},
	"fort": {"script": "res://games/play/fort.gd", "title": "Fort Fight", "place": "Fluor Field", "teams": true, "secs": 110, "music": "ballpark_soda", "color": "3d6fb0",
		"goal": "Knock down their fort. Hold to aim, then release to throw.", "how": [["stick", "Run"], ["a", "Pick up · throw"], ["x", "Dodge"]]},
	"dark": {"script": "res://games/play/dark.gd", "title": "After Dark", "place": "Main Street at night", "teams": false, "secs": 100, "music": "manhunt", "color": "4b3a75",
		"goal": "Gather fireflies. Stop by a jar to score before the fox catches you.", "how": [["stick", "Run"], ["a", "Hop"], ["x", "Dash"]]},
	"ducks": {"script": "res://games/play/ducks.gd", "title": "Duck Derby", "race": true, "place": "Reedy River Falls", "teams": false, "secs": 120, "music": "rabbit_rally", "color": "e0a52c",
		"goal": "Ride your duck down the river. First over the falls wins.", "how": [["stick", "Steer"], ["a", "Hop"], ["x", "Paddle hard"]]},
}
const CUPS := {
	"cup_trail": {"script": "res://games/cup/race.gd", "track": "trail", "title": "Swamp Rabbit Run", "place": "Unity Park", "teams": false, "secs": 0, "music": "trail_dash", "color": "6fae45",
		"goal": "Race three laps. Take the blue ramp to jump the depot!", "how": [["rt", "Drive"], ["rb", "Hop · hold to drift"], ["x", "Use item"]]},
	"cup_main": {"script": "res://games/cup/race.gd", "track": "main", "title": "Main Street Dash", "place": "Downtown", "teams": false, "secs": 0, "music": "race", "color": "dd6b3f",
		"goal": "Race three laps. Fly over the hotel or grab a crate below.", "how": [["rt", "Drive"], ["rb", "Hop · hold to drift"], ["x", "Use item"]]},
	"cup_falls": {"script": "res://games/cup/race.gd", "track": "falls", "title": "Falls Park Plunge", "place": "Falls Park", "teams": false, "secs": 0, "music": "bulldog", "color": "2f8f8a",
		"goal": "Race three laps. Catch a crate above Wyche Pavilion!", "how": [["rt", "Drive"], ["rb", "Hop · hold to drift"], ["x", "Use item"]]},
}
const STAGE_CARROTS := [5, 3, 2, 1]          # places 1, 2, 3, everybody else
const TEAM_CARROTS := [4, 1, 2]              # won, lost, tied
const CUP_CARROTS := [15, 12, 10, 8, 7, 6, 5, 4, 3, 2, 1, 1]

static func of(id: String) -> Dictionary: return GAMES.get(id, CUPS.get(id, {}))
static func ready(id: String) -> bool: return ResourceLoader.exists(of(id).get("script", ""))
static func games() -> Array: return GAMES.keys().filter(ready)

## A night: `n` stops, team games and single games in turn, never the same twice, the ducks last.
static func night(n: int, rng: RandomNumberGenerator) -> Array:
	var pool := games()
	pool.erase("ducks")
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = pool[i]; pool[i] = pool[j]; pool[j] = t
	var out := []
	while out.size() < n - 1 and not pool.is_empty():
		var want_team: bool = out.is_empty() or not of(out[-1]).teams
		var pick = null
		for g in pool: if of(g).teams == want_team: pick = g; break
		if pick == null: pick = pool[0]
		pool.erase(pick)
		out.append(pick)
	if ready("ducks"): out.append("ducks")
	return out

## Places from points: [[ids of the first], [ids of the second] ...]
static func places(points: Dictionary) -> Array:
	var values := []
	for v in points.values(): if v not in values: values.append(v)
	values.sort(); values.reverse()
	return values.map(func(v): return points.keys().filter(func(k): return points[k] == v))
