extends RefCounted
## An optional circuit for Free Play. Each neighbor knows the next person along
## the ride. Their locations come from the live actors, including schedule swaps.
## Only meetings go in the slot. The active destination belongs to this outing.
const STOPS := {
	"ty_houck": {
		"place": "Unity Park",
		"hello": "See that line on the board? That’s the Swamp Rabbit Trail. I’m Ty. I work on the greenways out in the county.",
		"ask": "Who drew the other lines?",
		"tip": "Calin’s right here. I like to trace the trail with my finger and let him take over when we get to a city street.",
		"memory": "Two hands tracing one trail on the board.",
	},
	"calin_owens": {
		"place": "Unity Park",
		"hello": "Hey, I’m Calin. I work on the city’s part of the trail. I like finding the little links between the path and your front door.",
		"ask": "Where can I see an old map?",
		"tip": "Ask Shanna at Hughes Main Library. Try to find your way home on an old map. The river is a good place to start.",
		"memory": "Look for the river first on an old map.",
	},
	"shanna_raines": {
		"place": "Hughes Main Library",
		"hello": "Come sit a spell. I’m Shanna, from the South Carolina Room. We have old photographs, family stories and maps you could get lost in all afternoon.",
		"ask": "Where would you take a picture?",
		"tip": "One City Plaza. Find Tina there and ask where she’d sit. Come back in a year and take another picture from the very same spot.",
		"memory": "A photograph from the same spot, a year apart.",
	},
	"tima_belge": {
		"place": "One City Plaza",
		"hello": "I’m Tina. I’d pick a seat in the shade, right where I can see the little ones play. Where would you sit?",
		"ask": "Somewhere with a snack!",
		"tip": "Then I know just the place. Look for Mike on West Washington. See if he’ll tell you what he does with the last bit of pizza dough.",
		"memory": "A seat in the shade at One City Plaza.",
	},
	"main_st_mike": {
		"place": "W Washington St",
		"hello": "You’re just in time! I’ve got one little scrap of dough left. Two snips with the scissors and it’s a rabbit. See the ears?",
		"ask": "Who gets the little rabbit?",
		"tip": "I save it for Cameron. She’s usually in Court Square at the foot of that big clock. Tell her it’s almost out of the oven.",
		"memory": "Two tiny snips turn pizza dough into rabbit ears.",
	},
	"cameron_campbell": {
		"place": "Court Square",
		"hello": "I’m Cameron. I help look after downtown. If you see me checking the clock, I’m probably wondering if Mike’s finished baking.",
		"ask": "What’s your favorite view?",
		"tip": "Stand back and look up at the top of the Poinsett. Then try it from Shannon’s side of the square, over by City Hall.",
		"memory": "The Poinsett roofline above the clock.",
	},
	"shannon_lavrine": {
		"place": "City Hall",
		"hello": "Welcome to City Hall! I’m Shannon. On my way down Main I like to guess how close I am to the river with my eyes shut.",
		"ask": "What do you listen for?",
		"tip": "On a quiet day, the falls. On a good day, Steve’s guitar. He’s down at the TD Stage by the Peace Center.",
		"memory": "The sound of water at the end of Main.",
	},
	"steve_eager": {
		"place": "TD Stage",
		"hello": "Hey there. Steve Eager. I’ve been working on a little tune, and the river keeps trying to sing along.",
		"ask": "Where’s the best seat?",
		"tip": "Try the bridge. The sound carries right along the water. Mary’s by the bike valet under South Main if you want to get off and stretch.",
		"memory": "A guitar duet with the Reedy River.",
	},
	"mary_mcgowan": {
		"place": "Bike valet",
		"hello": "Hi, I’m Mary from Bike Walk Greenville. There’s room for your bike here under South Main. You picked a good day for the river.",
		"ask": "What’s worth a walk?",
		"tip": "Head into Falls Park. Walk out onto Liberty Bridge, then look back at the bank. Find Knox nearby and ask him about that view.",
		"memory": "A few steps off the bike for the view from Liberty Bridge.",
	},
	"knox_white": {
		"place": "Falls Park",
		"hello": "Glad you made it down to the falls. I’m Knox. I like standing here and watching someone catch their first glimpse of the water.",
		"ask": "Where does the trail go?",
		"tip": "Upstream takes you toward Unity Park. Look for Ty at the trail board. He can show you how the rest of the county fits together.",
		"memory": "Someone’s very first glimpse of the falls.",
	},
}

static func next(id: String) -> String:
	var order := STOPS.keys()
	return order[(order.find(id) + 1) % order.size()]

static func met(slot: Dictionary, id: String) -> bool:
	# Include visits in older saves, before every speaker kept a flag.
	return "met_" + id in slot.get("flags", []) or slot.get("friends", {}).get(id, {}).has("talk_day")

static func stamp(slot: Dictionary, id: String) -> bool:
	var flag := "met_" + id
	if not STOPS.has(id) or flag in slot.flags: return false
	slot.flags.append(flag)
	return true
