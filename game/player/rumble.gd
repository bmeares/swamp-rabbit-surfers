extends RefCounted
# Small, soft touches of the gamepad: a landing, a bump, the bell, the planks of a wooden bridge, something found. Everybody
# feels their own on their own pad. Settings > Comfort > "Vibration" switches them off; at the keyboard there is nothing to feel.
const COMFORT = preload("res://ui/comfort_prefs.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const TOUCHES := {  # light motor, heavy motor, seconds
	"landing": [.15, .25, .08],
	"bump": [.2, .5, .12],
	"bell": [.1, 0.0, .04],
	"find": [.25, 0.0, .06],
	"splash": [.3, .4, .2],
	"planks": [.06, 0.0, .1],
}
const LOOK_S := .25  # s between two looks around

var rider: CharacterBody3D
var _look_t := 0.0
var _wet := false
var _purse := -1  # Rabbit Bucks and rabbit ears at the last look

func _init(p: CharacterBody3D):
	rider = p
	p.landed.connect(func(impact: float): give("landing", clampf(impact / 7.0, .6, 1.4)))
	p.wall_hit.connect(func(pace: float): give("bump", clampf(pace / 14.0, .5, 1.0)))
	p.knocked.connect(func(_side: float): give("bump"))

func give(what: String, strength := 1.0):
	if not COMFORT.on("vibration"): return
	var device := _pad()
	if device < 0: return
	var touch: Array = TOUCHES[what]
	Input.start_joy_vibration(device, touch[0] * strength, touch[1] * strength, touch[2])

# Four times a second for player 1: what has no signal of its own.
func tick(dt: float):
	_look_t -= dt
	if _look_t > 0.0: return
	_look_t = LOOK_S
	var main := rider.get_node_or_null("/root/Main")
	if main == null or rider.coop_index > 0 or main.me() != rider: return
	var water: Node = rider.get_node("/root/Interact").get("swim") if rider.has_node("/root/Interact") else null
	var wet: bool = water != null and water.swimming
	var bag = main.get("save")
	var purse: int = int(bag.get("bucks", 0)) + bag.get("rabbit_ears", []).size() if bag is Dictionary else -1
	if purse > _purse and _purse >= 0:
		give("find")
		if main.coop:  # one purse for everybody on the couch
			for member: Dictionary in main.coop.members:
				if is_instance_valid(member.rider): member.rider.rumble.give("find")
	elif wet and not _wet:
		give("splash")
	elif rider.mode != "walk" and absf(rider.speed) > 2.0 and rider.is_on_floor():
		var audio := rider.get_node_or_null("/root/Audio")
		if audio and audio.surface == "boards": give("planks")
	_wet = wet
	_purse = purse

# The pad in this rider's hands; -1 for the keyboard, the screen, other houses and party bots.
func _pad() -> int:
	var main := rider.get_node_or_null("/root/Main")
	if main == null: return -1
	if rider.coop_index > 0:
		for member: Dictionary in main.coop.members:
			if member.rider == rider: return -1 if member.get("disconnected", false) else int(member.device)
		return -1
	if main.me() != rider or not PROMPTS.pad(): return -1
	var own: int = main.coop.host_device() if main.coop else -1
	if own >= 0: return own
	own = int(rider.get_node("/root/ControllerUI")._menu_device)
	if main.coop:  # she plays at the keyboard and the pad is a guest's
		for member: Dictionary in main.coop.members:
			if int(member.device) == own: return -1
	return own
